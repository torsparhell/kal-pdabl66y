// «Spør før nye faner» (Tor 18.12.2026), delen som kjører i sidens egen verden: window.open åpner ingenting
// før Tor har sagt ja i menyen på T-ikonet. Innholdsskriptet moduler/faner.js setter data-tv-faner på <html>
// («tillat» når nettstedet får åpne faner eller verktøyet er slått av) og tar imot ønsket via postMessage.
(() => {
  const ekte = window.open;
  const tillatt = () => document.documentElement && document.documentElement.dataset.tvFaner === 'tillat';
  // Målet er en ramme på samme side: ingen ny fane.
  const harRamme = (navn) => {
    const velger = `iframe[name="${CSS.escape(navn)}"], frame[name="${CSS.escape(navn)}"]`;
    for (let w = window, i = 0; w && i < 8; w = w.parent, i++) {
      try { if (w.document.querySelector(velger)) return true; } catch (e) { /* annet nettsted */ }
      if (w === w.parent) break;
    }
    return false;
  };
  // Siste trykk var på en knapp eller lenke. Reklame som åpner en tom fane, tar gjerne et trykk hvor som helst.
  let paaKnapp = 0;
  addEventListener('click', (e) => {
    const treff = e.isTrusted && e.composedPath().some((n) => n && n.matches?.('button, a, input, label, summary, [role=button]'));
    paaKnapp = treff ? Date.now() : 0;
  }, true);
  window.open = function (url, navn, ...resten) {
    const n = String(navn || '').toLowerCase();
    // Et lite vindu med mål (width/height/popup) er nesten alltid innlogging eller betaling (Google, Vipps, 3D Secure)
    // og trenger koblingen tilbake til siden som åpnet det – det slippes gjennom (kodegjennomgang 21.12.2026).
    const vindu = /\b(width|height|popup)\b/i.test(String(resten[0] || ''));
    if (tillatt() || vindu || n === '_self' || n === '_top' || n === '_parent') return ekte.call(this, url, navn, ...resten);
    let adr = '';
    try { if (url) adr = new URL(String(url), location.href).href; } catch (e) { /* ugyldig adresse */ }
    if (n && n !== '_blank' && harRamme(String(navn))) return ekte.call(this, url, navn, ...resten);
    // PDF, kvittering og utskrift laget i nettleseren (blob:, eller et tomt vindu som fylles etterpå) kan ikke
    // åpnes fra linja. Etter et ekte trykk på en knapp eller lenke slippes de gjennom (25.12.2026).
    const tomt = !url || adr === 'about:blank';
    if ((adr.startsWith('blob:') || tomt) && navigator.userActivation?.isActive && Date.now() - paaKnapp < 5000) {
      return ekte.call(this, url, navn, ...resten);
    }
    if (adr && /^https?:/i.test(adr)) window.postMessage({ __tvFaner: adr }, '*');
    return null; // andre tomme faner (reklame som fyller inn adressen etterpå) stoppes uten å spørre
  };
})();
