import { DurableObject } from "cloudflare:workers";

// ChessTab rölesi: canlı senkron ve gerçek rakiple oyun. Odaların içeriğini göremez: istemciler uçtan uca şifreler.
// Oda kimliği gizli anahtardan türetilen 256 bitlik değerdir; bilmeyen odaya giremez.
// Tek istisna salondur: tanımadık iki oyuncuyu eşleştirirken masanın kodunu burada üretir, saklamaz.

const MAX_MESSAGE = 96 * 1024;
const MAX_SOCKETS = 8;
const DAY_MS = 24 * 3600 * 1000;
const KEEP_MS = 180 * DAY_MS;
// İstemci yaklaşık 40 saniyede bir ping atar.
const LOBBY_SILENCE = 75 * 1000;
const ROOM_SILENCE = 100 * 1000;
// Tek bağlantının iletileri; aşan kapatılır.
const RATE = { burst: 30, perSecond: 3 };
// Odanın bütün yazmaları. Aşan yazma reddedilmez, sırası gelene dek bekletilir.
const ROOM_RATE = { burst: 60, perSecond: 0.5 };
const ROOM_DAILY = 5000;
const CLIENT_ID = /^[A-Za-z0-9]{8,32}$/;

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (pathname === "/health") return new Response("ok");
    const room = pathname.match(/^\/v1\/rooms\/([0-9a-f]{64})$/)?.[1];
    const hall = pathname.match(/^\/v1\/lobby\/([a-z0-9]{1,24})$/)?.[1];
    if (!(room || hall) || request.method !== "GET") return new Response("not found", { status: 404 });
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket")
      return new Response("websocket required", { status: 426 });
    const key = network(request.headers.get("CF-Connecting-IP") ?? "");
    if (env.CONNECTS && !(await env.CONNECTS.limit({ key })).success)
      return new Response("slow down", { status: 429 });
    if (hall) return env.LOBBY.get(env.LOBBY.idFromName(hall)).fetch(request);
    return env.ROOMS.get(env.ROOMS.idFromName(room)).fetch(request);
  },
};

/** Sınırın sayıldığı ağ: IPv4 adresi ya da bir aboneye verilen IPv6 /64 bloğu. */
function network(ip) {
  const v4 = ip.match(/^(?:::ffff:)?(\d+\.\d+\.\d+\.\d+)$/i)?.[1];
  if (v4 || !ip.includes(":")) return v4 ?? ip;
  const [left, right] = ip.split("::").map((side) => side.split(":").filter(Boolean));
  const zeros = right ? Array(Math.max(0, 8 - left.length - right.length)).fill("0") : [];
  return [...left, ...zeros, ...(right ?? [])].slice(0, 4).map((group) => parseInt(group, 16).toString(16)).join(":") + "::/64";
}

/**
 * Tek satırlık kayıt: { rev, blob } istemciye gider; gerisi rölenin sayaçlarıdır:
 * alarm (silinme anı), tokens ve at (yazma hızı), day ve writes (günlük kota).
 */
export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(request) {
    const id = new URL(request.url).searchParams.get("id") ?? "";
    const room = await this.current();
    if (this.isSpent(room)) return new Response("daily limit", { status: 429 });
    this.dropDead(CLIENT_ID.test(id) ? id : null);
    if (this.open().length >= MAX_SOCKETS) return new Response("room full", { status: 409 });
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server);
    // Kimlik göndermeyen eski istemcinin her bağlantısı ayrı sayılır.
    server.serializeAttachment({ id: CLIENT_ID.test(id) ? id : crypto.randomUUID(), tokens: RATE.burst, at: Date.now() });
    this.send(server, { type: "state", rev: room.rev, blob: room.blob });
    this.announce();
    return new Response(null, { status: 101, webSocket: client });
  }

  async current() {
    return (await this.ctx.storage.get("state")) ?? { rev: 0, blob: null };
  }

  open(leaving) {
    return this.ctx.getWebSockets().filter((s) => s !== leaving && s.readyState === WebSocket.OPEN);
  }

  /** Sesi kesilmiş bağlantıları ve bağlanan istemcinin eskisini kapatır; rakip sanılmasınlar, yer tutmasınlar. */
  dropDead(replacedId) {
    const now = Date.now();
    let dropped = false;
    for (const s of this.open()) {
      const guest = s.deserializeAttachment();
      const heard = Math.max(guest?.at ?? 0, this.ctx.getWebSocketAutoResponseTimestamp(s)?.getTime() ?? 0);
      if (guest?.id !== replacedId && now - heard <= ROOM_SILENCE) continue;
      try { s.close(1000, "gone"); } catch {}
      dropped = true;
    }
    return dropped;
  }

  /** Odadaki açık cihaz sayısını bildirir. */
  announce(leaving) {
    const open = this.open(leaving);
    const count = new Set(open.map((s) => s.deserializeAttachment()?.id ?? s)).size;
    for (const s of open) this.send(s, { type: "peers", count });
  }

  send(socket, message) {
    try { socket.send(JSON.stringify(message)); } catch {}
  }

  allow(socket) {
    const now = Date.now();
    const b = socket.deserializeAttachment() ?? { id: crypto.randomUUID(), tokens: RATE.burst, at: now };
    b.tokens = Math.min(RATE.burst, b.tokens + ((now - b.at) / 1000) * RATE.perSecond) - 1;
    b.at = now;
    socket.serializeAttachment(b);
    return b.tokens >= 0;
  }

  day() { return Math.floor(Date.now() / DAY_MS); }
  isSpent(room) { return room.day === this.day() && room.writes >= ROOM_DAILY; }

  /** Odanın şu an kullanabileceği yazma hakkı */
  tokens(room) {
    const idle = (Date.now() - (room.at ?? 0)) / 1000;
    return Math.min(ROOM_RATE.burst, (room.tokens ?? ROOM_RATE.burst) + idle * ROOM_RATE.perSecond);
  }

  // İstemci: {type:"put", base:<bildiği rev>, blob:<base64>}
  // Yanıt:   {type:"ack", rev} | {type:"conflict", rev, blob}; diğerlerine {type:"state", rev, blob}
  async webSocketMessage(socket, raw) {
    if (typeof raw !== "string" || raw.length > MAX_MESSAGE) return socket.close(1009, "too big");
    if (!this.allow(socket)) return socket.close(1008, "rate limit");
    let m;
    try { m = JSON.parse(raw); } catch { return socket.close(1007, "bad json"); }
    if (m?.type !== "put" || !Number.isSafeInteger(m.base) || typeof m.blob !== "string" || !/^[A-Za-z0-9+/]+=*$/.test(m.blob))
      return socket.close(1007, "bad message");

    let room, tokens;
    for (;;) {
      room = await this.current();
      if (m.base !== room.rev) return this.send(socket, { type: "conflict", rev: room.rev, blob: room.blob });
      tokens = this.tokens(room);
      if (tokens >= 1) break;
      // Beklerken başkası yazmış olabilir; yeniden okunur.
      await scheduler.wait(Math.ceil(((1 - tokens) / ROOM_RATE.perSecond) * 1000));
    }
    // Yeniden bağlanan 429 alır ve seyrek dener.
    if (this.isSpent(room)) return socket.close(1013, "daily limit");

    const now = Date.now(), day = this.day();
    const next = {
      rev: room.rev + 1, blob: m.blob, alarm: room.alarm ?? 0,
      tokens: tokens - 1, at: now, day, writes: room.day === day ? room.writes + 1 : 1,
    };
    // Alarm da bir yazmadır; günde en çok bir kez ileri alınır.
    const isDue = next.alarm < now + KEEP_MS;
    if (isDue) next.alarm = now + KEEP_MS + DAY_MS;
    await Promise.all([this.ctx.storage.put("state", next), isDue && this.ctx.storage.setAlarm(next.alarm)]);
    this.send(socket, { type: "ack", rev: next.rev });
    if (this.dropDead(null)) this.announce();
    for (const s of this.open(socket)) this.send(s, { type: "state", rev: next.rev, blob: next.blob });
  }

  webSocketClose(socket, code) {
    try { socket.close(code === 1005 || code === 1006 ? 1000 : code); } catch {}
    this.dropDead(null);
    this.announce(socket);
  }
  webSocketError(socket) { this.announce(socket); }

  // 180 gün dokunulmayan oda silinir. Numaralar baştan başlayacağından bağlı kalanlar yeniden bağlanır.
  async alarm() {
    await this.ctx.storage.deleteAll();
    for (const s of this.open()) { try { s.close(1000, "expired"); } catch {} }
  }
}

/** Salon: bekleyen iki oyuncuya aynı rastgele masa kodunu verir. Kayıt tutmaz. */
export class Lobby extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  fetch(request) {
    const id = new URL(request.url).searchParams.get("id") ?? "";
    if (!CLIENT_ID.test(id)) return new Response("bad id", { status: 400 });
    const { 0: client, 1: server } = new WebSocketPair();
    const now = Date.now();
    const waiting = [];
    for (const s of this.ctx.getWebSockets()) {
      if (s.readyState !== WebSocket.OPEN) continue;
      const guest = s.deserializeAttachment();
      const heard = Math.max(guest?.at ?? 0, this.ctx.getWebSocketAutoResponseTimestamp(s)?.getTime() ?? 0);
      // Aynı oyuncunun eski bağlantısı ya da sesi kesilmiş biri eşleşmesin.
      if (!guest || guest.matched || guest.id === id || now - heard > LOBBY_SILENCE) this.dismiss(s);
      else waiting.push({ s, at: guest.at });
    }
    this.ctx.acceptWebSocket(server);
    const rival = waiting.sort((a, b) => a.at - b.at)[0]?.s;
    server.serializeAttachment({ id, at: now, matched: !!rival });
    if (rival) {
      rival.serializeAttachment({ ...rival.deserializeAttachment(), matched: true });
      const secret = [...crypto.getRandomValues(new Uint8Array(10))].map((b) => b.toString(16).padStart(2, "0")).join("");
      for (const s of [rival, server]) { try { s.send(JSON.stringify({ type: "match", secret })); } catch {} }
    } else {
      server.send(JSON.stringify({ type: "waiting" }));
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  dismiss(socket) { try { socket.close(1000, "done"); } catch {} }
  webSocketMessage(socket) { this.dismiss(socket); }
  webSocketClose(socket) { this.dismiss(socket); }
}
