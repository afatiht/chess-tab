// Röle bağlantısı ve uçtan uca şifreleme. Biçim Mac uygulamasıyla aynıdır (SyncCrypto.swift, SyncSocket.swift);
// röle odayı bilir ama ne anahtarı ne içeriği görebilir.

const server = "wss://chesstab-sync.afatiht.workers.dev/v1/";
const hall = "v1";
const utf8 = new TextEncoder();

/** Röle, uykudan kalan eski bağlantımızı bununla tanır ve ikinci cihaz sanmaz. Her açılışta rastgeledir. */
const identity = () => [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, "0")).join("");

export async function keys(secret, salt) {
  const base = await crypto.subtle.importKey("raw", secret, "HKDF", false, ["deriveBits"]);
  const derive = (purpose) => crypto.subtle.deriveBits(
    { name: "HKDF", hash: "SHA-256", salt: utf8.encode(salt), info: utf8.encode(purpose) }, base, 256);
  const [room, key] = await Promise.all([derive("oda"), derive("yük")]);
  return {
    room: [...new Uint8Array(room)].map((b) => b.toString(16).padStart(2, "0")).join(""),
    key: await crypto.subtle.importKey("raw", key, "AES-GCM", false, ["encrypt", "decrypt"]),
  };
}

const toBase64 = (data) => {
  let binary = "";
  for (let i = 0; i < data.length; i += 8192) binary += String.fromCharCode(...data.subarray(i, i + 8192));
  return btoa(binary);
};
const fromBase64 = (value) => Uint8Array.from(atob(value), (c) => c.charCodeAt(0));

/** Uyuyan ya da kopan ağda soket kendiliğinden kapanmayabilir; cevap gelmezse biz kapatırız. */
class Socket {
  constructor(path, onText, onClose) {
    this.onClose = onClose;
    this.socket = new WebSocket(server + path);
    this.socket.onmessage = ({ data }) => { this.heard = Date.now(); if (typeof data === "string") onText(data); };
    this.socket.onclose = this.socket.onerror = () => this.end();
    this.timer = setTimeout(() => (this.heard ? this.watch() : this.end()), 12000);
  }
  watch() {
    this.timer = setTimeout(() => {
      const asked = Date.now();
      this.send("ping");
      this.timer = setTimeout(() => (this.heard < asked ? this.end() : this.watch()), 10000);
    }, 30000);
  }
  send(text) { if (this.socket.readyState === WebSocket.OPEN) this.socket.send(text); }
  end() {
    const { onClose } = this;
    this.close();
    onClose?.();
  }
  /** Haber vermeden kapatır. */
  close() {
    this.onClose = null;
    clearTimeout(this.timer);
    this.socket.onmessage = this.socket.onclose = this.socket.onerror = null;
    this.socket.close();
  }
}

/** `tell(id, kind, number, data)`: ct_room'un türleri */
export class Relay {
  rooms = new Map();
  lobby = null;
  guest = "";

  constructor(tell, tellLobby) { this.tell = tell; this.tellLobby = tellLobby; }

  open(id, secret, salt) {
    const room = this.rooms.get(id) ?? { identity: identity() };
    room.live = {};
    this.rooms.set(id, room);
    const live = room.live;
    const isCurrent = () => room.live === live;
    // Şifre işleri zaman uyumsuzdur; sıra bozulmasın diye hepsi tek zincirden geçer.
    live.chain = (async () => {
      const secrets = await keys(secret, salt);
      if (!isCurrent()) return;
      Object.assign(live, secrets, { aad: utf8.encode(secrets.room) });
      live.socket = new Socket(`rooms/${secrets.room}?id=${room.identity}`,
        (text) => this.queue(room, () => this.receive(id, live, text, isCurrent)),
        () => { if (isCurrent()) { room.live = null; this.tell(id, 4, 0, null); } });
    })();
  }

  queue(room, work) {
    const { live } = room;
    if (live) live.chain = live.chain.then(() => (room.live === live ? work() : null)).catch((error) => console.warn(error));
  }

  async receive(id, live, text, isCurrent) {
    if (text === "pong") return;
    const message = JSON.parse(text);
    if (message.type === "ack") return this.tell(id, 2, message.rev, null);
    if (message.type === "peers") return this.tell(id, 3, message.count, null);
    if (message.type !== "state" && message.type !== "conflict") return;
    let data = null;
    if (message.blob) {
      try {
        const blob = fromBase64(message.blob);
        data = new Uint8Array(await crypto.subtle.decrypt(
          { name: "AES-GCM", iv: blob.subarray(0, 12), additionalData: live.aad }, live.key, blob.subarray(12)));
      } catch {
        if (isCurrent()) this.tell(id, 5, 0, null);
        return;
      }
    }
    if (isCurrent()) this.tell(id, message.type === "conflict" ? 1 : 0, message.rev, data);
  }

  put(id, base, data) {
    const room = this.rooms.get(id);
    if (!room) return;
    this.queue(room, async () => {
      const { live } = room;
      const nonce = crypto.getRandomValues(new Uint8Array(12));
      const sealed = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv: nonce, additionalData: live.aad }, live.key, data));
      const blob = new Uint8Array(12 + sealed.length);
      blob.set(nonce);
      blob.set(sealed, 12);
      live.socket?.send(JSON.stringify({ type: "put", base, blob: toBase64(blob) }));
    });
  }

  close(id) {
    const room = this.rooms.get(id);
    if (!room?.live) return;
    room.live.socket?.close();
    room.live = null;
  }

  openLobby(id, isNew) {
    this.lobby?.close();
    if (isNew) this.guest = identity();
    this.lobby = new Socket(`lobby/${hall}?id=${this.guest}`, (text) => {
      if (text === "pong") return;
      const { type, secret } = JSON.parse(text);
      if (type !== "match") return;
      this.closeLobby();
      this.tellLobby(id, secret);
    }, () => { this.lobby = null; this.tellLobby(id, null); });
  }
  closeLobby() { this.lobby?.close(); this.lobby = null; }
}
