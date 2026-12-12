// Skjuler nyhetsbrev-bokser, varselspørsmål og annet mas (Tor 12.12.2026). Reglene kommer fra
// uBlock Origins filterlister (GPL-3.0, vendor/ublock/). bakgrunn.js regner ut hvilke som gjelder siden.
// «La popups være her» i menyen (tv.mas.unntak) og bryteren i Innstillinger skrur det av.
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement)) return;
  const send = globalThis.TV_SEND || chrome.runtime.sendMessage.bind(chrome.runtime);
  let stil = null;

  async function oppdater() {
    let svar = null;
    try { svar = await send({ tv: 'mas' }); } catch (e) { /* utvidelsen ble lastet på nytt */ }
    const css = (svar && svar.css) || '';
    if (!css) { if (stil) stil.remove(); stil = null; return; }
    if (!stil) {
      stil = document.createElement('style');
      stil.className = 'tv-mas';
    }
    stil.textContent = css;
    if (!stil.isConnected) (document.head || document.documentElement).appendChild(stil);
  }

  oppdater();
  chrome.storage.onChanged.addListener((c, omraade) => {
    if (omraade === 'sync' && (c['tv.mas.popups'] || c['tv.mas.unntak'])) oppdater();
  });
})();
