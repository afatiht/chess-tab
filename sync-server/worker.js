import { DurableObject } from "cloudflare:workers";

// ChessTab rölesi: canlı senkron ve gerçek rakiple oyun. Odaların içeriğini göremez: istemciler uçtan uca şifreler.
// Oda kimliği gizli anahtardan türetilen 256 bitlik değerdir; bilmeyen odaya giremez.
// Tek istisna salondur: tanımadık iki oyuncuyu eşleştirirken masanın kodunu burada üretir, saklamaz.

const MAX_MESSAGE = 96 * 1024;
const MAX_SOCKETS = 8;
const KEEP_MS = 180 * 24 * 3600 * 1000;
// İstemci 30 saniyede bir ping atar.
const LOBBY_SILENCE = 75 * 1000;
const RATE = { burst: 30, perSecond: 3 };

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (pathname === "/health") return new Response("ok");
    const room = pathname.match(/^\/v1\/rooms\/([0-9a-f]{64})$/)?.[1];
    const hall = pathname.match(/^\/v1\/lobby\/([a-z0-9]{1,24})$/)?.[1];
    if (!(room || hall) || request.method !== "GET") return new Response("not found", { status: 404 });
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket")
      return new Response("websocket required", { status: 426 });
    const ip = request.headers.get("CF-Connecting-IP") ?? "";
    if (env.CONNECTS && !(await env.CONNECTS.limit({ key: ip })).success)
      return new Response("slow down", { status: 429 });
    if (hall) return env.LOBBY.get(env.LOBBY.idFromName(hall)).fetch(request);
    return env.ROOMS.get(env.ROOMS.idFromName(room)).fetch(request);
  },
};

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch() {
    if (this.ctx.getWebSockets().length >= MAX_SOCKETS) return new Response("room full", { status: 409 });
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server);
    server.send(JSON.stringify({ type: "state", ...(await this.current()) }));
    this.announce();
    return new Response(null, { status: 101, webSocket: client });
  }

  async current() {
    return (await this.ctx.storage.get("state")) ?? { rev: 0, blob: null };
  }

  /** Odadaki açık cihaz sayısını bildirir. */
  announce(leaving) {
    const open = this.ctx.getWebSockets().filter((s) => s !== leaving && s.readyState === WebSocket.OPEN);
    for (const s of open) this.send(s, { type: "peers", count: open.length });
  }

  send(socket, message) {
    try { socket.send(JSON.stringify(message)); } catch {}
  }

  allow(socket) {
    const now = Date.now();
    const b = socket.deserializeAttachment() ?? { tokens: RATE.burst, at: now };
    b.tokens = Math.min(RATE.burst, b.tokens + ((now - b.at) / 1000) * RATE.perSecond) - 1;
    b.at = now;
    socket.serializeAttachment(b);
    return b.tokens >= 0;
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

    const now = await this.current();
    if (m.base !== now.rev) return this.send(socket, { type: "conflict", ...now });
    const next = { rev: now.rev + 1, blob: m.blob };
    await this.ctx.storage.put("state", next);
    await this.ctx.storage.setAlarm(Date.now() + KEEP_MS);
    this.send(socket, { type: "ack", rev: next.rev });
    for (const s of this.ctx.getWebSockets()) if (s !== socket) this.send(s, { type: "state", ...next });
  }

  webSocketClose(socket, code) {
    try { socket.close(code === 1005 || code === 1006 ? 1000 : code); } catch {}
    this.announce(socket);
  }
  webSocketError(socket) { this.announce(socket); }

  // 180 gün dokunulmayan oda silinir.
  async alarm() { await this.ctx.storage.deleteAll(); }
}

/** Salon: bekleyen iki oyuncuya aynı rastgele masa kodunu verir. Kayıt tutmaz. */
export class Lobby extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  fetch(request) {
    const id = new URL(request.url).searchParams.get("id") ?? "";
    if (!/^[A-Za-z0-9]{8,32}$/.test(id)) return new Response("bad id", { status: 400 });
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
