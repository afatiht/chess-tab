import assert from "node:assert/strict";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { test } from "node:test";
import { Tracker } from "../site/board.js";
import { start } from "../site/engine.js";
import { keys } from "../site/relay.js";
import { symbolNames } from "../site/symbols.js";

// Derlenmiş siteyi sınar: önce `npm run build`. Canlı röleye bağlanmaz.

const dist = new URL("../dist/", import.meta.url);
const module = await WebAssembly.compile(readFileSync(new URL("chesstab.wasm", dist)));
const { catalog } = await import(new URL("catalog.js", dist));

/** Sayfa olmadan oyun: işçinin işini ikinci bir kopya yapar. */
async function open(saved = new Map()) {
  const events = [], brain = await start(module);
  let engine;
  const host = {
    read: (key, length) => engine.reply(saved.get(engine.read(key, length))),
    write: (key, length, value, size) => {
      const name = engine.read(key, length);
      if (size < 0) saved.delete(name); else saved.set(name, engine.read(value, size));
      return 1;
    },
    names: () => engine.reply([...saved.keys()].join("\n")),
    wake: () => queueMicrotask(() => engine.wasm.ct_run()),
    timer: (job, ms) => { setTimeout(() => engine.wasm.ct_fire(job), ms).unref(); },
    ask: (id, isRival, question, length) => {
      const text = engine.read(question, length);
      setTimeout(() => engine.wasm.ct_answer(id, ...engine.give(brain.takeText(brain.wasm.ct_think(...brain.give(text))))));
    },
    event: (name, length) => { events.push(engine.read(name, length)); },
  };
  engine = await start(module, host);
  engine.wasm.ct_start();
  return {
    saved, events, engine,
    do: (name, fields) => JSON.parse(engine.takeText(engine.wasm.ct_command(...engine.give(JSON.stringify({ name, ...fields }))))),
    get state() { return JSON.parse(engine.takeText(engine.wasm.ct_snapshot(0, 0))); },
    async until(isReady, within = 15000) {
      for (const end = Date.now() + within; Date.now() < end; await new Promise((done) => setTimeout(done, 20))) if (isReady()) return;
      assert.fail(`beklenen olmadı: ${isReady}`);
    },
  };
}

test("rakip cevap verir, koç yorumlar, oyun kaldığı yerden sürer", async () => {
  const game = await open();
  assert.equal(game.state.untouched, true);
  assert.ok(game.do("newGame", { text: "white", number: 0 }).ok);
  assert.ok(game.do("drop", { square: 12, other: 28 }).ok);
  await game.until(() => game.state.game.count === 2 && game.state.game.coach?.quality);
  assert.equal(game.state.game.moves[0], "e4");
  assert.ok(game.events.includes("move"));
  game.do("save");
  const again = await open(game.saved);
  assert.deepEqual(again.state.game.moves, game.state.game.moves);
  assert.match(again.do("pgn").text, /\[Site "Web"\]/);
});

test("biten maç deftere, gelişime ve geçmişe girer", async () => {
  const game = await open(), progress = (fields) => JSON.parse(game.do("progress", { other: 10, ...fields }).text);
  const empty = progress();
  assert.deepEqual([empty.rank, empty.known, empty.points.length, empty.spans], ["Kalfa", 0, 1, [0]]);
  const version = game.state.stats.version;
  game.do("newGame", { text: "white", number: 0 });
  game.do("drop", { square: 12, other: 28 });
  await game.until(() => game.state.game.count === 2);
  game.do("drop", { square: 11, other: 19 });
  await game.until(() => game.state.game.count === 4);
  game.do("resign");
  assert.notEqual(game.state.stats.version, version);
  const { rows, points, rivalries, change, steps } = progress(), { rating } = game.state.stats;
  assert.equal(rows.length, 1);
  assert.deepEqual([rows[0].outcome, rows[0].opponent, rows[0].rating], ["loss", catalog.people[0].id, rating]);
  assert.match(rows[0].detail, /^Beyaz · 2 hamle · terk$/);
  assert.deepEqual(points.map((point) => point.rating), [800, rating]);
  assert.equal(change, rating - 800);
  assert.equal(rivalries[0].losses, 1);
  assert.equal(steps.length, 8);
  game.do("save");
  assert.equal(JSON.parse((await open(game.saved)).do("progress", { other: 10 }).text).rows[0].id, rows[0].id);
});

test("geçersiz komut ve hamle oyunu bozmaz", async () => {
  const game = await open();
  assert.equal(game.do("olmayan").ok, false);
  assert.equal(game.do("drop", { square: 0, other: 63 }).ok, false);
  assert.equal(game.do("join", { text: "KAHVE-1" }).ok, false);
  assert.equal(game.state.game.count, 0);
});

test("dokular ve sesler üretilir", async () => {
  const { engine } = await open();
  for (let theme = 0; theme < catalog.themes.length; theme++) assert.equal(engine.take(engine.wasm.ct_texture(theme, 64)).length, 64 * 64 * 4);
  for (let sound = 0; sound < catalog.sounds.length; sound++) {
    const samples = new Float32Array(engine.take(engine.wasm.ct_sound(sound, 0)).buffer);
    const peak = samples.reduce((most, value) => Math.max(most, Math.abs(value)), 0);
    assert.ok(peak > 0.01 && peak <= 1, `${catalog.sounds[sound].name}: ${peak}`);
  }
});

// Aynı örneği Mac uygulaması da sınar (SyncSelfTest.swift).
test("şifreleme Mac uygulamasıyla uyuşur", async () => {
  const secret = Uint8Array.from(Buffer.from("94a88ce7a00ada344bb9ffae51a9864233778e53", "hex"));
  const { room, key } = await keys(secret, "ChessTab senkron v1");
  assert.equal(room, "e2ee54f689679701d243134610e0e6c6252c59fc3b2f7a0d17e8e1f3f52e685f");
  const blob = Buffer.from("AQIDBAUGBwgJCgsMxl7RqUMe/Y8q9N4nWVF9DqIYoJ9A+g==", "base64");
  const text = await crypto.subtle.decrypt({ name: "AES-GCM", iv: blob.subarray(0, 12), additionalData: new TextEncoder().encode(room) }, key, blob.subarray(12));
  assert.equal(Buffer.from(text).toString(), "deneme");
});

test("tahtada taşlar kimliğini korur", () => {
  const place = (pieces) => { const board = Array(64).fill("."); for (const [square, piece] of Object.entries(pieces)) board[square] = piece; return board.join(""); };
  const tracker = new Tracker(place({ 4: "K", 7: "R", 48: "P", 57: "n" }));
  const id = (square) => tracker.live(square)?.id;
  const king = id(4), rook = id(7), pawn = id(48), knight = id(57);
  tracker.sync(place({ 6: "K", 5: "R", 48: "P", 57: "n" }));
  assert.deepEqual([id(6), id(5)], [king, rook], "rok");
  tracker.sync(place({ 6: "K", 5: "R", 57: "Q" }));
  assert.equal(id(57), pawn, "alarak terfi");
  assert.ok(tracker.pieces.find((piece) => piece.id === knight).isCaptured);
  tracker.sync(place({ 6: "K", 5: "R", 48: "P", 57: "n" }));
  assert.deepEqual([id(48), id(57)], [pawn, knight], "geri alma");
});

test("site eksiksiz", () => {
  const worker = readFileSync(new URL("sw.js", dist), "utf8");
  const files = JSON.parse(worker.match(/const files = (.*);/)[1]);
  assert.match(worker, /const version = "[0-9a-f]{12}"/);
  for (const file of files) if (file !== "./") assert.ok(existsSync(new URL(file, dist)), file);
  assert.equal(files.length, readdirSync(dist).length - 2); // sw.js ve _headers dışında hepsi
  for (const { symbol } of catalog.people) assert.ok(symbol, "müdavim simgesi");
  assert.ok(symbolNames.length > 40);
  for (const set of catalog.sets) assert.equal(Object.keys(set.pieces).length, 12);
});
