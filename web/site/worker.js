// Uzun işler: hamle aramaları, tahta dokuları ve sesler. Sayfa hiç donmaz.
import { start } from "./engine.js";

const engine = new Promise((resolve) => {
  addEventListener("message", ({ data }) => { if (data.module) resolve(start(data.module)); });
});

addEventListener("message", async ({ data }) => {
  if (data.module) return;
  const { wasm, give, take, takeText } = await engine;
  const { id, job } = data;
  if (job === "think") {
    postMessage({ id, result: takeText(wasm.ct_think(...give(data.question))) });
  } else if (job === "texture") {
    const pixels = take(wasm.ct_texture(data.theme, data.side));
    postMessage({ id, result: pixels }, [pixels.buffer]);
  } else if (job === "sound") {
    const samples = take(wasm.ct_sound(data.sound, data.variant));
    postMessage({ id, result: samples }, [samples.buffer]);
  }
});
