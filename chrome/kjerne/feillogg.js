// Feilmeldinger fra Tors verktøy havner i tabellen app_feil i Tors Supabase (app «tors-verktoy», plattform «chrome»),
// så Claude kan lese dem selv (Tor 17.12.2026: «kan ikke du bare få addonen til å skrive feilmeldingene et sted du kan lese?»).
// Innholdsskript sender feilen til bakgrunnsskriptet ({ tv: 'feil' }); bakgrunnsskriptet skriver den (bakgrunn.js).
// Bare våre egne feil: fil i chrome-extension://<vår id>/ eller console.error med «[Tors verktøy]».
// «Extension context invalidated» er bare at utvidelsen ble lastet på nytt eller slått av – den sendes ikke.
(() => {
  if (typeof chrome === 'undefined' || !chrome.runtime || !chrome.runtime.id) return;
  const VAAR = 'chrome-extension://' + chrome.runtime.id + '/';
  const ER_BAKGRUNN = typeof window === 'undefined';
  const stoy = (t) => /Extension context invalidated|Receiving end does not exist|message port closed/i.test(t || '');

  function send(f) {
    if (stoy(f.melding)) return;
    if (ER_BAKGRUNN) { globalThis.TV_LOGG_FEIL && globalThis.TV_LOGG_FEIL(f); return; }
    try {
      const s = globalThis.TV_SEND || chrome.runtime.sendMessage.bind(chrome.runtime);
      const p = s({ tv: 'feil', feil: f });
      if (p && p.catch) p.catch(() => {});
    } catch (e) { /* utvidelsen er borte */ }
  }
  const fil = (stack) => {
    const m = String(stack || '').match(/chrome-extension:\/\/[a-p]{32}\/([^\s):]+):(\d+)/);
    return m ? m[1] + ':' + m[2] : '';
  };
  const tekst = (x) => (x && x.message) || (typeof x === 'string' ? x : (() => { try { return JSON.stringify(x); } catch (e) { return String(x); } })());

  const mal = ER_BAKGRUNN ? self : window;
  mal.addEventListener('error', (e) => {
    const stack = (e.error && e.error.stack) || '';
    if (!String(e.filename || '').startsWith(VAAR) && !stack.includes(VAAR)) return;
    send({ melding: String(e.message || tekst(e.error)).slice(0, 1000), sted: fil(stack) || String(e.filename || '').replace(VAAR, '') + ':' + e.lineno, stack: stack.slice(0, 4000) });
  });
  mal.addEventListener('unhandledrejection', (e) => {
    const stack = (e.reason && e.reason.stack) || '';
    if (!stack.includes(VAAR)) return;
    send({ melding: ('Uhåndtert: ' + tekst(e.reason)).slice(0, 1000), sted: fil(stack), stack: stack.slice(0, 4000) });
  });
  const opprinnelig = console.error;
  console.error = function (...a) {
    try {
      if (typeof a[0] === 'string' && a[0].startsWith('[Tors verktøy]')) {
        const e = a.find((x) => x && x.stack);
        send({ melding: a.map(tekst).join(' ').slice(0, 1000), sted: fil(e && e.stack) || fil(new Error().stack), stack: String((e && e.stack) || '').slice(0, 4000) });
      }
    } catch (x) { /* */ }
    return opprinnelig.apply(this, a);
  };
  globalThis.TV_FEIL = (sted, e) => send({ melding: tekst(e).slice(0, 1000), sted, stack: String((e && e.stack) || '').slice(0, 4000) });
})();
