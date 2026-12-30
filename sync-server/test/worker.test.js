import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, test } from "node:test";
import { Miniflare } from "miniflare";

// Röleyi yerelde, workerd içinde çalıştırır; canlı röleye hiç bağlanmaz.

const source = readFileSync(new URL("../worker.js", import.meta.url), "utf8");
const running = [];
after(() => Promise.all(running.map((mf) => mf.dispose())));

/** `constants`: beklenmesin diye küçültülen sınırlar */
async function relay(constants = {}, connects = 1000, patch = (script) => script) {
  let script = patch(source);
  for (const [name, value] of Object.entries(constants)) {
    const line = new RegExp(`^const ${name} = .*;$`, "m");
    assert.match(script, line, name);
    script = script.replace(line, `const ${name} = ${value};`);
  }
  const mf = new Miniflare({
    modules: true, script, compatibilityDate: "2026-01-01",
    durableObjects: { ROOMS: { className: "Room", useSQLite: true }, LOBBY: { className: "Lobby", useSQLite: true } },
    ratelimits: { CONNECTS: { namespace_id: "7301", simple: { limit: connects, period: 60 } } },
  });
  running.push(mf);
  await mf.ready;
  return mf;
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const room = (letter, id) => `rooms/${letter.repeat(64)}${id ? `?id=${id}` : ""}`;

/** Yalnız durum kodu dönen bağlantı denemesi */
async function status(mf, path, ip) {
  const headers = { Upgrade: "websocket", ...(ip && { "CF-Connecting-IP": ip }) };
  const response = await mf.dispatchFetch(`http://relay/v1/${path}`, { headers });
  response.webSocket?.accept();
  return response.status;
}

class Client {
  static async connect(mf, path) {
    const response = await mf.dispatchFetch(`http://relay/v1/${path}`, { headers: { Upgrade: "websocket" } });
    assert.equal(response.status, 101);
    const client = new Client();
    client.log = [];
    client.socket = response.webSocket;
    client.socket.addEventListener("message", ({ data }) => client.log.push(data === "pong" ? { type: "pong" } : JSON.parse(data)));
    client.socket.addEventListener("close", ({ code }) => { client.closed = code; });
    client.socket.accept();
    await client.until((c) => c.last("state"));
    return client;
  }
  last(type) { return this.log.findLast((m) => m.type === type); }
  async until(isReady, within = 5000) {
    for (const end = Date.now() + within; Date.now() < end; await sleep(5)) if (isReady(this)) return;
    assert.fail(`beklenen olmadı: ${isReady} ${JSON.stringify(this.log.slice(-4))} ${this.closed ?? ""}`);
  }
  send(message) { this.socket.send(typeof message === "string" ? message : JSON.stringify(message)); }
  /** Yazar ve yanıtını bekler. */
  async put(base, blob = "AAAA") {
    const count = this.log.length;
    this.send({ type: "put", base, blob });
    const answer = () => this.log.slice(count).find((m) => m.type === "ack" || m.type === "conflict");
    await this.until(() => answer());
    return answer();
  }
}

test("1.0–1.3 istemcilerinin iletileri değişmedi", async () => {
  const mf = await relay();
  assert.equal(await (await mf.dispatchFetch("http://relay/health")).text(), "ok");
  assert.equal((await mf.dispatchFetch("http://relay/v1/rooms/abc")).status, 404);
  assert.equal((await mf.dispatchFetch(`http://relay/v1/${room("a")}`)).status, 426);

  const a = await Client.connect(mf, room("a"));
  assert.deepEqual(a.log[0], { type: "state", rev: 0, blob: null });
  const b = await Client.connect(mf, room("a"));
  await a.until((c) => c.last("peers")?.count === 2);
  assert.deepEqual(await a.put(0, "AQID"), { type: "ack", rev: 1 });
  await b.until((c) => c.last("state").rev === 1);
  assert.deepEqual(b.last("state"), { type: "state", rev: 1, blob: "AQID" });
  assert.deepEqual(await b.put(0, "BBBB"), { type: "conflict", rev: 1, blob: "AQID" });
  assert.deepEqual(await b.put(1, "BBBB"), { type: "ack", rev: 2 });
  a.send("ping");
  await a.until((c) => c.last("pong"));
  b.socket.close(1000);
  await a.until((c) => c.last("peers").count === 1);
  assert.deepEqual((await Client.connect(mf, room("a"))).log[0], { type: "state", rev: 2, blob: "BBBB" });
  a.send("{");
  await a.until((c) => c.closed === 1007);
});

test("eski rölenin kaydının üstüne yazılır", async () => {
  // Eski kayıtta yalnız rev ve blob vardı.
  const mf = await relay({}, 1000, (script) => script.replace("?? { rev: 0, blob: null }", '?? { rev: 41, blob: "ZXNraQ==" }'));
  const a = await Client.connect(mf, room("b"));
  assert.deepEqual(a.log[0], { type: "state", rev: 41, blob: "ZXNraQ==" });
  assert.deepEqual(await a.put(41), { type: "ack", rev: 42 });
  assert.deepEqual(await a.put(42), { type: "ack", rev: 43 });
});

test("aynı tabana yazan sekiz istemciden biri kazanır", async () => {
  const mf = await relay();
  const clients = await Promise.all(Array.from({ length: 8 }, () => Client.connect(mf, room("c"))));
  assert.equal(await status(mf, room("c")), 409);
  const answers = await Promise.all(clients.map((c, i) => c.put(0, `AAA${i}`)));
  assert.equal(answers.filter((m) => m.type === "ack").length, 1);
});

test("aynı istemcinin eski bağlantısı rakip sayılmaz", async () => {
  const mf = await relay();
  const old = await Client.connect(mf, room("d", "ayniistemci1"));
  const again = await Client.connect(mf, room("d", "ayniistemci1"));
  await again.until((c) => c.last("peers")?.count === 1);
  await again.put(0);
  await sleep(100);
  assert.equal(old.last("state").rev, 0);
  await Client.connect(mf, room("d", "otekiistemci"));
  await again.until((c) => c.last("peers").count === 2);
  // Geçersiz kimlik yok sayılır.
  await Client.connect(mf, room("d", "x"));
  await again.until((c) => c.last("peers").count === 3);
});

test("sesi kesilen bağlantı sayılmaz ve yer tutmaz", async () => {
  const mf = await relay({ ROOM_SILENCE: 600 });
  const silent = await Promise.all(Array.from({ length: 7 }, () => Client.connect(mf, room("e"))));
  const alive = await Client.connect(mf, room("e"));
  const pings = setInterval(() => alive.send("ping"), 100);
  await sleep(800);
  const late = await Client.connect(mf, room("e"));
  clearInterval(pings);
  await late.until((c) => c.last("peers")?.count === 2);
  await late.put(0);
  await alive.until((c) => c.last("state").rev === 1);
  assert.ok(silent.every((c) => c.last("state").rev === 0));
});

test("dürüst patlama beklemeden geçer, sürekli yazma yavaşlar ama kapanmaz", async () => {
  const mf = await relay({ RATE: "{ burst: 1000, perSecond: 1000 }", ROOM_RATE: "{ burst: 20, perSecond: 10 }" });
  const a = await Client.connect(mf, room("f")), b = await Client.connect(mf, room("f"));
  const started = Date.now();
  for (let rev = 0; rev < 20; rev++) assert.equal((await (rev % 2 ? a : b).put(rev)).type, "ack");
  assert.ok(Date.now() - started < 1500, "patlama gecikti");
  // Beklerken ikisi birden yazar: biri kazanır, öteki yeni hali alır.
  for (let rev = 20; rev < 30; rev++) {
    const answers = await Promise.all([a.put(rev), b.put(rev)]);
    assert.deepEqual(answers.map((m) => m.type).sort(), ["ack", "conflict"]);
  }
  // Baştan ölçülür: patlama yavaş makinede uzarsa hak o sırada da birikir. 30 yazma, 20 hak, saniyede 10 yeni hak: en az 1 sn.
  assert.ok(Date.now() - started > 950, "sınır işlemedi");
  assert.equal(a.closed ?? b.closed, undefined);
});

test("tek bağlantı röleyi ileti yağmuruna tutamaz", async () => {
  const mf = await relay();
  const a = await Client.connect(mf, room("1"));
  for (let i = 0; i < 40; i++) a.send({ type: "put", base: 99, blob: "AAAA" });
  await a.until((c) => c.closed === 1008);
});

test("günlük kota dolan oda ertesi güne dek kapanır, ötekiler çalışır", async () => {
  const mf = await relay({ ROOM_DAILY: 3 });
  const a = await Client.connect(mf, room("2"));
  for (let rev = 0; rev < 3; rev++) await a.put(rev);
  a.send({ type: "put", base: 3, blob: "AAAA" });
  await a.until((c) => c.closed === 1013);
  assert.equal(await status(mf, room("2")), 429);
  assert.equal(await status(mf, room("3")), 101);
});

test("süresi dolan oda silinir ve bağlılar yeniden bağlanır", async () => {
  const mf = await relay({ KEEP_MS: 500, DAY_MS: 300 });
  const a = await Client.connect(mf, room("4"));
  await a.put(0);
  await a.until((c) => c.closed === 1000);
  assert.deepEqual((await Client.connect(mf, room("4"))).log[0], { type: "state", rev: 0, blob: null });
});

test("bağlantı sınırı IPv6'da /64 bloğuna göre sayılır", async () => {
  const mf = await relay({}, 3);
  for (const ip of ["2001:db8:1:2::1", "2001:db8:1:2:aaaa::9", "2001:0db8:0001:0002:1:2:3:4"]) assert.equal(await status(mf, room("5"), ip), 101);
  assert.equal(await status(mf, room("5"), "2001:db8:1:2:ffff:ffff:ffff:ffff"), 429);
  assert.equal(await status(mf, room("5"), "2001:db8:1:3::1"), 101);
  for (const ip of ["203.0.113.7", "::ffff:203.0.113.7", "203.0.113.7"]) assert.equal(await status(mf, room("6"), ip), 101);
  assert.equal(await status(mf, room("6"), "::ffff:203.0.113.7"), 429);
  assert.equal(await status(mf, room("6"), "203.0.113.8"), 101);
});

test("salon iki kişiyi aynı koda oturtur", async () => {
  const mf = await relay();
  const seat = async (id) => {
    const response = await mf.dispatchFetch(`http://relay/v1/lobby/deneme?id=${id}`, { headers: { Upgrade: "websocket" } });
    const log = [];
    response.webSocket.addEventListener("message", ({ data }) => log.push(JSON.parse(data)));
    response.webSocket.accept();
    return log;
  };
  const one = await seat("oyuncu0001"), two = await seat("oyuncu0002");
  await sleep(200);
  assert.equal(one[0].type, "waiting");
  assert.match(two[0].secret, /^[0-9a-f]{20}$/);
  assert.equal(one[1].secret, two[0].secret);
});
