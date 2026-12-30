// Lar siden åpnes uten nett: henter alltid nyeste fra nettet, og bruker sist lagrede kopi når nettet er borte.
// Bare filene til denne siden (ikke Supabase-kall) mellomlagres.
// Nytt navn på lageret ved større endringer; gamle lagre slettes når den nye versjonen tar over, og lageret
// holdes til høyst 40 filer (før vokste det uten grense, gk-gjoreliste-2-22).
const LAGER = "gjoreliste-v5";
const MAKS = 40;
self.addEventListener("install", (e) => { self.skipWaiting(); e.waitUntil(caches.open(LAGER).then((c) => c.addAll(["./", "vendor/supabase-2.120.0.js", "innlogging.js", "../felles/HandleWeb/handle.js"]).catch(() => {}))); });
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys()
    .then((navn) => Promise.all(navn.filter((n) => n.startsWith("gjoreliste-") && n !== LAGER).map((n) => caches.delete(n))))
    .then(() => self.clients.claim()));
});
async function rydd() {
  const c = await caches.open(LAGER);
  const nokler = await c.keys();
  for (const k of nokler.slice(0, Math.max(0, nokler.length - MAKS))) await c.delete(k);
}
self.addEventListener("fetch", (e) => {
  const u = new URL(e.request.url);
  // Den felles handlelista ligger utenfor mappa (felles/HandleWeb/handle.js) og må også virke uten nett
  const felles = u.pathname.endsWith("/felles/HandleWeb/handle.js");
  if (e.request.method !== "GET" || u.origin !== location.origin || (!felles && !u.pathname.startsWith(new URL("./", self.registration.scope).pathname))) return;
  const nett = fetch(e.request).then((r) => {
    if (r.ok) { const kopi = r.clone(); caches.open(LAGER).then((c) => c.put(e.request, kopi)).then(rydd).catch(() => {}); }
    return r;
  }).catch(() => caches.match(e.request, { ignoreSearch: true }).then((r) => r || caches.match("./")));
  // Tregt nett: har ikke nettet svart på 3 sekunder, brukes den lagrede kopien (finnes den ikke, ventes det videre).
  // Nettsvaret lagres uansett, så neste åpning får det nye (yt-gjoreliste-11).
  const reserve = new Promise((ferdig) => setTimeout(() => caches.match(e.request, { ignoreSearch: true }).then((r) => { if (r) ferdig(r); }), 3000));
  e.respondWith(Promise.race([nett, reserve]));
});
