// Swift'ten derlenen WebAssembly'yi başlatır. Sayfa da işçiler de bunu kullanır.

const text = new TextEncoder(), words = new TextDecoder();
const none = () => 0;

/** `host`: Swift'in sayfadan istedikleri (CHost.h). İşçilerde gerekmez. */
export async function start(module, host = {}) {
  let wasm;
  const view = () => new DataView(wasm.memory.buffer);
  const bytes = (pointer, count) => new Uint8Array(wasm.memory.buffer, pointer, count);

  // Yalnız saat, rastgelelik ve hata çıktısı gerçekten kullanılır.
  const wasi = {
    clock_time_get(clock, precision, out) {
      const now = clock === 0 ? Date.now() : performance.now();
      view().setBigUint64(out, BigInt(Math.round(now * 1e6)), true);
      return 0;
    },
    clock_res_get(clock, out) { view().setBigUint64(out, 1000000n, true); return 0; },
    random_get(pointer, count) {
      for (let at = 0; at < count; at += 65536) crypto.getRandomValues(bytes(pointer + at, Math.min(65536, count - at)));
      return 0;
    },
    fd_fdstat_get(file, out) { bytes(out, 24).fill(0); view().setUint8(out, 2); return file <= 2 ? 0 : 8; },
    fd_write(file, parts, count, out) {
      let line = "", total = 0;
      for (let i = 0; i < count; i++) {
        const pointer = view().getUint32(parts + i * 8, true), size = view().getUint32(parts + i * 8 + 4, true);
        line += words.decode(bytes(pointer, size));
        total += size;
      }
      console.warn(line.trimEnd());
      view().setUint32(out, total, true);
      return 0;
    },
    environ_sizes_get(a, b) { view().setUint32(a, 0, true); view().setUint32(b, 0, true); return 0; },
    environ_get: none,
    args_sizes_get(a, b) { view().setUint32(a, 0, true); view().setUint32(b, 0, true); return 0; },
    args_get: none,
    sched_yield: none,
    proc_exit(code) { throw new Error(`Oyun durdu (${code})`); },
  };
  const fill = (known, fallback) => (name) => known[name] ?? fallback;
  const imports = { wasi_snapshot_preview1: {}, host: {} };
  for (const { module: from, name } of WebAssembly.Module.imports(module)) {
    if (imports[from]) imports[from][name] = from === "host" ? fill(host, none)(name) : fill(wasi, () => 8)(name);
  }

  wasm = (await WebAssembly.instantiate(module, imports)).exports;
  wasm._initialize();

  const engine = {
    wasm,
    /** Swift'in bırakacağı belleğe yazar: [adres, uzunluk] */
    give(value) {
      if (value == null) return [0, 0];
      const data = typeof value === "string" ? text.encode(value) : value;
      const pointer = wasm.ct_alloc(data.length);
      bytes(pointer, data.length).set(data);
      return [pointer, data.length];
    },
    /** Swift'in döndürdüğü, başında uzunluğu duran bellek; bırakılır. */
    take(pointer) {
      if (!pointer) return null;
      const data = bytes(pointer + 4, view().getUint32(pointer, true)).slice();
      wasm.ct_free(pointer);
      return data;
    },
    takeText(pointer) { return pointer ? words.decode(engine.take(pointer)) : null; },
    /** Sayfadan Swift'e dönen yazı, aynı biçimde */
    reply(value) {
      if (value == null) return 0;
      const data = text.encode(value), pointer = wasm.ct_alloc(data.length + 4);
      view().setUint32(pointer, data.length, true);
      bytes(pointer + 4, data.length).set(data);
      return pointer;
    },
    read(pointer, count) { return words.decode(bytes(pointer, count)); },
    copy(pointer, count) { return bytes(pointer, count).slice(); },
  };
  return engine;
}
