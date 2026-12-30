// Oyunun sayfadaki yüzü: Swift'e komut verir, her değişiklikten sonra çizilecek görüntüyü alır.
import { start } from "./engine.js";
import { Relay } from "./relay.js";

const prefix = "chesstab/";

/** Bir işçi; vazgeçilen iş sürüyorsa kapatılıp yenisi açılır. */
class Helper {
  jobs = new Map();
  constructor(module) { this.module = module; this.open(); }
  open() {
    this.worker = new Worker(new URL("./worker.js", import.meta.url), { type: "module" });
    this.worker.postMessage({ module: this.module });
    this.worker.onmessage = ({ data }) => {
      const job = this.jobs.get(data.id);
      this.jobs.delete(data.id);
      job?.done(data.result);
    };
    // Belleği tükenen işçi cevapsız bırakmasın.
    this.worker.onerror = (event) => { console.warn(event.message); this.restart(true); };
  }
  ask(id, message) {
    return new Promise((done) => {
      const job = { id, ...message };
      this.jobs.set(id, { job, done });
      this.worker.postMessage(job);
    });
  }
  cancel(id) {
    if (!this.jobs.delete(id)) return;
    this.restart(false);
  }
  restart(isFailure) {
    this.worker.terminate();
    const waiting = [...this.jobs.values()];
    if (isFailure) { const failed = waiting.shift(); if (failed) { this.jobs.delete(failed.job.id); failed.done(null); } }
    this.open();
    for (const { job } of waiting) this.worker.postMessage(job);
  }
}

export class Game {
  /** Ekrandaki masa; yoksa null */
  table = null;
  onChange = () => {};
  onEvent = () => {};

  static async open(module) {
    const game = new Game();
    await game.launch(module);
    return game;
  }

  async launch(module) {
    let engine;
    const inside = (body) => (...args) => { const result = body(...args); this.changed(); return result; };
    const call = (name, ...args) => { engine.wasm[name](...args); this.changed(); };
    const rival = new Helper(module), coach = new Helper(module);
    this.studio = coach;
    this.relay = new Relay(
      (id, kind, number, data) => call("ct_room", id, kind, number, ...engine.give(data)),
      (id, secret) => call("ct_lobby", id, ...engine.give(secret)));

    engine = this.engine = await start(module, {
      read: (key, length) => engine.reply(localStorage.getItem(prefix + engine.read(key, length))),
      write: (key, length, value, size) => {
        // Oyunu başka bir sekme devraldıysa onun kaydına dokunma.
        if (this.isStopped) return 0;
        try {
          const name = prefix + engine.read(key, length);
          if (size < 0) localStorage.removeItem(name); else localStorage.setItem(name, engine.read(value, size));
          return 1;
        } catch { return 0; }
      },
      names: () => engine.reply(Object.keys(localStorage).filter((k) => k.startsWith(prefix)).map((k) => k.slice(prefix.length)).join("\n")),
      offset: (seconds) => -60 * new Date(seconds * 1000).getTimezoneOffset(),
      wake: () => queueMicrotask(() => call("ct_run")),
      timer: (job, ms) => { setTimeout(() => call("ct_fire", job), ms); },
      ask: (id, isRival, question, length) => {
        const worker = isRival ? rival : coach;
        worker.ask(id, { job: "think", question: engine.read(question, length) })
          .then((answer) => call("ct_answer", id, ...engine.give(answer)));
      },
      cancel: (id) => { rival.cancel(id); coach.cancel(id); },
      event: (name, length) => { const event = engine.read(name, length); queueMicrotask(() => this.onEvent(event)); },
      room_open: (id, secret, length, salt, size) => this.relay.open(id, engine.copy(secret, length), engine.read(salt, size)),
      room_put: (id, base, data, length) => this.relay.put(id, base, engine.copy(data, length)),
      room_close: (id) => this.relay.close(id),
      lobby_open: (id, isNew) => this.relay.openLobby(id, isNew !== 0),
      lobby_close: () => this.relay.closeLobby(),
    });
    engine.wasm.ct_start();
    this.refresh();

    this.network = inside((isOnline) => engine.wasm.ct_network(isOnline ? 1 : 0));
    addEventListener("online", () => this.network(true));
    addEventListener("offline", () => this.network(false));
    let hiddenAt = 0;
    document.addEventListener("visibilitychange", () => {
      if (document.hidden) {
        hiddenAt = Date.now();
        this.do("save");
      } else if (Date.now() - hiddenAt > 5000) {
        // Arkadayken soketler ölmüştür ama bunu geç fark ederler.
        this.do("woke");
      }
    });
    addEventListener("pagehide", () => this.do("save"));
  }

  /** `args`: App.Command'ın alanları. Görüntü hemen yenilenir. */
  do(name, args = {}) {
    const { wasm, give, takeText } = this.engine;
    const reply = JSON.parse(takeText(wasm.ct_command(...give(JSON.stringify({ name, table: this.table, ...args })))));
    this.refresh();
    return reply;
  }

  /** Oyunu değiştirmeyen soru; görüntü yenilenmez. */
  ask(name, args = {}) {
    const { wasm, give, takeText } = this.engine;
    return JSON.parse(takeText(wasm.ct_command(...give(JSON.stringify({ name, ...args })))));
  }

  changed() {
    if (this.isWaiting) return;
    this.isWaiting = true;
    queueMicrotask(() => { if (this.isWaiting) this.refresh(); });
  }

  refresh() {
    this.isWaiting = false;
    const { wasm, give, takeText } = this.engine;
    this.state = JSON.parse(takeText(wasm.ct_snapshot(...give(this.table))));
    this.onChange();
  }

  lastJob = -1;
  make(message) { return this.studio.ask(this.lastJob--, message); }
}
