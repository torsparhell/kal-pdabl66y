// Lar siden åpnes uten nett: henter alltid nyeste fra nettet, og bruker sist lagrede kopi når nettet er borte.
// Bare filene til denne siden (ikke Supabase-kall) mellomlagres.
const LAGER = "hjem-v1";
self.addEventListener("install", (e) => { self.skipWaiting(); e.waitUntil(caches.open(LAGER).then((c) => c.addAll(["./", "vendor/supabase-2.120.0.js", "../gjoreliste/innlogging.js", "../felles/HandleWeb/handle.js"]).catch(() => {}))); });
self.addEventListener("activate", (e) => { e.waitUntil(self.clients.claim()); });
self.addEventListener("fetch", (e) => {
  const u = new URL(e.request.url);
  // Den felles handlelista (felles/HandleWeb/handle.js) og innloggingen (gjoreliste/innlogging.js) ligger utenfor mappa og må også virke uten nett
  const felles = u.pathname.endsWith("/felles/HandleWeb/handle.js") || u.pathname.endsWith("/gjoreliste/innlogging.js");
  if (e.request.method !== "GET" || u.origin !== location.origin || (!felles && !u.pathname.startsWith(new URL("./", self.registration.scope).pathname))) return;
  const nett = fetch(e.request).then((r) => {
    if (r.ok) { const kopi = r.clone(); caches.open(LAGER).then((c) => c.put(e.request, kopi)); }
    return r;
  }).catch(() => caches.match(e.request, { ignoreSearch: true }).then((r) => r || caches.match("./")));
  // Tregt nett: har ikke nettet svart på 3 sekunder, brukes den lagrede kopien (finnes den ikke, ventes det videre) (yt-hjem-5)
  const reserve = new Promise((ferdig) => setTimeout(() => caches.match(e.request, { ignoreSearch: true }).then((r) => { if (r) ferdig(r); }), 3000));
  e.respondWith(Promise.race([nett, reserve]));
});
