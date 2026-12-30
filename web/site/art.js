// Taş görüntüleri, tahta dokuları ve sesler. Hepsi Mac uygulamasının çizim ve ses kodundan gelir.

export class Art {
  constructor(catalog, make) {
    this.catalog = catalog;
    this.make = make;
    this.qualities = Object.fromEntries(catalog.qualities.map((q) => [q.id, q]));
    this.images = new Map();
    for (const set of catalog.sets) for (const [letter, svg] of Object.entries(set.pieces)) {
      this.images.set(set.id + letter, `data:image/svg+xml,${encodeURIComponent(svg)}`);
    }
  }

  piece(set, letter) { return this.images.get(set + letter) ?? this.images.get(`klasik${letter}`); }
  theme(id) { return this.catalog.themes.find((t) => t.id === id) ?? this.catalog.themes[0]; }
  person(id) { return this.catalog.people.find((p) => p.id === id) ?? this.catalog.people[0]; }

  // MARK: Doku

  textures = new Map();

  /** Tuvale önce düz kareleri, hazır olunca dokuyu çizer. */
  async paint(canvas, themeID, side) {
    side = Math.min(Math.max(8, side), 2048);
    const theme = this.theme(themeID), key = `${theme.id}-${side}`;
    if (canvas.texture === key) return;
    canvas.texture = key;
    canvas.width = canvas.height = side;
    const context = canvas.getContext("2d");
    const ready = this.textures.get(key);
    if (ready && !ready.then) { context.drawImage(ready, 0, 0); return; }
    for (let i = 0; i < 64; i++) {
      context.fillStyle = `#${(i + (i >> 3)) % 2 ? theme.colors.dark : theme.colors.light}`;
      context.fillRect(((i % 8) * side) / 8, ((i >> 3) * side) / 8, side / 8 + 1, side / 8 + 1);
    }
    const image = await this.texture(theme, key, side);
    if (canvas.texture === key && image) context.drawImage(image, 0, 0);
  }

  texture(theme, key, side) {
    if (!this.textures.has(key)) this.textures.set(key, (async () => {
      const saved = await this.load(key);
      if (saved) { this.textures.set(key, saved); return saved; }
      const pixels = await this.make({ job: "texture", theme: this.catalog.themes.indexOf(theme), side });
      if (!pixels) { this.textures.delete(key); return null; }
      const image = document.createElement("canvas");
      image.width = image.height = side;
      image.getContext("2d").putImageData(new ImageData(new Uint8ClampedArray(pixels.buffer), side), 0, 0);
      this.textures.set(key, image);
      this.save(key, image);
      return image;
    })());
    return this.textures.get(key);
  }

  // Doku her açılışta yeniden hesaplanmasın; pil de zaman da kazanılır.
  async load(key) {
    try {
      const hit = await (await caches.open("chesstab-doku-1")).match(`/doku/${key}`);
      return hit ? await createImageBitmap(await hit.blob()) : null;
    } catch { return null; }
  }
  async save(key, image) {
    try {
      const blob = await new Promise((done) => image.toBlob(done, "image/png"));
      await (await caches.open("chesstab-doku-1")).put(`/doku/${key}`, new Response(blob));
    } catch { /* önbellek kapalıysa bir sonraki açılışta yine hesaplanır */ }
  }
}

const rate = 44100;

/** SoundPlayer.swift'in karşılığı: aynı çeşit art arda gelmez, ses düzeyi kulağa doğrusal gelir. */
export class Sounds {
  clips = new Map();
  last = new Map();
  volume = 0;

  constructor(catalog, make) {
    this.catalog = catalog;
    this.make = make;
    // Tarayıcı ilk dokunuştan önce ses çaldırmaz.
    for (const name of ["pointerup", "touchend", "keydown"]) addEventListener(name, () => this.unlock(), { passive: true });
  }

  setVolume(level) {
    this.volume = level;
    if (this.gain) this.gain.gain.value = level ** 1.5;
  }

  unlock() {
    if (this.volume <= 0.001) return;
    if (!this.context) {
      const Context = window.AudioContext ?? window.webkitAudioContext;
      if (!Context) return;
      // Dinlenen müziği kesmesin.
      try { navigator.audioSession.type = "ambient"; } catch { /* desteklemeyen tarayıcı */ }
      this.context = new Context();
      this.gain = this.context.createGain();
      this.gain.connect(this.context.destination);
      this.setVolume(this.volume);
      this.prepare();
    }
    if (this.context.state !== "running") this.context.resume().catch(() => {});
  }

  /** Sık duyulandan başlayarak sırayla hazırlar. */
  async prepare() { for (const { name, variants } of this.catalog.sounds) for (let v = 0; v < variants; v++) await this.clip(name, v); }

  clip(name, variant) {
    const key = `${name}${variant}`;
    if (!this.clips.has(key)) this.clips.set(key, (async () => {
      const data = await this.make({ job: "sound", sound: this.catalog.sounds.findIndex((s) => s.name === name), variant });
      if (!data) { this.clips.delete(key); return null; }
      const samples = new Float32Array(data.buffer), count = samples.length / 2;
      const buffer = this.context.createBuffer(2, count, rate);
      buffer.getChannelData(0).set(samples.subarray(0, count));
      buffer.getChannelData(1).set(samples.subarray(count));
      return buffer;
    })());
    return this.clips.get(key);
  }

  async play(name) {
    if (!this.context || this.volume <= 0.001 || document.hidden) return;
    const asked = performance.now(), count = this.catalog.sounds.find((s) => s.name === name)?.variants ?? 0;
    if (!count) return;
    let variant = Math.floor(Math.random() * count);
    if (count > 1 && variant === this.last.get(name)) variant = (variant + 1) % count;
    this.last.set(name, variant);
    const buffer = await this.clip(name, variant);
    // Geç hazırlanan ses bayatlamıştır.
    if (!buffer || performance.now() - asked > 600 || this.context.state !== "running") return;
    const source = this.context.createBufferSource(), level = this.context.createGain();
    source.buffer = buffer;
    level.gain.value = 0.9 + Math.random() * 0.1;
    source.connect(level).connect(this.gain);
    source.start();
  }
}
