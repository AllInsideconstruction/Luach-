// Lets the Music app open with no internet. The songs themselves are kept in IndexedDB, not here.
const V = "music-app-1", FILES = ["./", "index.html", "manifest.webmanifest", "icon.svg", "icon-192.png", "icon-512.png", "apple-touch-icon.png"];
self.addEventListener("install", e => e.waitUntil(caches.open(V).then(c => c.addAll(FILES)).then(() => self.skipWaiting())));
self.addEventListener("activate", e => e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith("music-app-") && k !== V).map(k => caches.delete(k)))).then(() => self.clients.claim())));
// Newest version first, saved copy when offline.
self.addEventListener("fetch", e => {
  const r = e.request;
  if (r.method !== "GET" || new URL(r.url).origin !== location.origin) return;
  e.respondWith(fetch(r).then(n => {
    if (n.ok) { const copy = n.clone(); e.waitUntil(caches.open(V).then(c => c.put(r, copy))); }
    return n;
  }).catch(() => caches.open(V).then(c => c.match(r, {ignoreSearch: true})).then(m => m || Response.error())));
});
