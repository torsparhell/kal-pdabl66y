// «Spør før nye faner» (Tor 18.12.2026), delen som kjører i sidens egen verden: window.open åpner ingenting
// før Tor har sagt ja i menyen på T-ikonet. Innholdsskriptet moduler/faner.js setter data-tv-faner på <html>
// («tillat» når nettstedet får åpne faner eller verktøyet er slått av) og tar imot ønsket via postMessage.
(() => {
  const ekte = window.open;
  const tillatt = () => document.documentElement && document.documentElement.dataset.tvFaner === 'tillat';
  window.open = function (url, navn, ...resten) {
    const n = String(navn || '').toLowerCase();
    if (tillatt() || n === '_self' || n === '_top' || n === '_parent') return ekte.call(this, url, navn, ...resten);
    let adr = '';
    try { if (url) adr = new URL(String(url), location.href).href; } catch (e) { /* ugyldig adresse */ }
    if (adr && /^https?:/i.test(adr)) window.postMessage({ __tvFaner: adr }, '*');
    return null; // tomme faner (reklame som fyller inn adressen etterpå) stoppes uten å spørre
  };
})();
