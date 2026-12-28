// Dra ned for å oppdatere i sidene som ruller inne i seg selv (`.main` i TOPAS-skallet, Lok og SharePoint-snarveien).
// Nettvinduet selv står stille der, så systemets dra-ned er ikke nok (Tor 28.12.2026: oppdater-knappen er borte).
// Bare iPhone-appen har denne fila. Appen laster siden på nytt, og hopper over draget når systemet alt har meldt det.
(function () {
  'use strict';
  const LANGT = 110;
  let start = null, sist = null;
  document.addEventListener('touchstart', (e) => {
    start = null;
    if (e.touches.length !== 1) return;
    const rull = e.composedPath().find((n) => n.classList && n.classList.contains('main'));
    if (!rull || rull.scrollTop > 0) return;
    start = sist = { x: e.touches[0].clientX, y: e.touches[0].clientY };
  }, { capture: true, passive: true });
  document.addEventListener('touchmove', (e) => {
    if (e.touches.length !== 1) { start = null; return; }
    if (start) sist = { x: e.touches[0].clientX, y: e.touches[0].clientY };
  }, { capture: true, passive: true });
  document.addEventListener('touchend', () => {
    const s = start;
    start = null;
    if (!s || sist.y - s.y < LANGT || Math.abs(sist.x - s.x) > (sist.y - s.y) / 2) return;
    try { window.webkit.messageHandlers.jobb.postMessage({ draNed: true }); } catch (e) { /* utenfor appen */ }
  }, { capture: true, passive: true });
  document.addEventListener('touchcancel', () => { start = null; }, { capture: true, passive: true });
})();
