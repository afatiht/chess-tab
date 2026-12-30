// Bütün dosyaları cihaza indirir; oyun internetsiz de açılır. Sürüm ve liste derlemede yazılır (build.mjs).
const version = "__VERSION__";
const files = ["__FILES__"];
const cacheName = `chesstab-${version}`;

addEventListener("install", (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(cacheName);
    // Tarayıcının kendi önbelleğindeki eski dosya yeni sürüme karışmasın.
    await cache.addAll(files.map((file) => new Request(file, { cache: "reload" })));
  })());
});

addEventListener("activate", (event) => {
  event.waitUntil((async () => {
    // Tahta dokuları sürümden bağımsızdır, kalır.
    for (const name of await caches.keys()) if (/^chesstab-[0-9a-f]+$/.test(name) && name !== cacheName) await caches.delete(name);
    await clients.claim();
  })());
});

addEventListener("message", ({ data }) => { if (data === "devral") skipWaiting(); });

addEventListener("fetch", (event) => {
  const { request } = event, url = new URL(request.url);
  if (request.method !== "GET" || url.origin !== location.origin) return;
  event.respondWith((async () => {
    const cache = await caches.open(cacheName);
    const hit = await cache.match(request.mode === "navigate" ? "./" : request, { ignoreSearch: true });
    return hit ?? fetch(request);
  })());
});
