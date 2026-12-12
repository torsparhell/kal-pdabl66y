// Mørk modus, del 2 – styrer Dark Reader (vendor/darkreader, MIT). Se DESIGN.md «Mørk modus». // balanse-ok (parenteser i regulært uttrykk)
// Valg: system (følger maskinen), alltid, aldri. Ett nettsted kan låses i tv.mork.sider.
// I «system» lar vi sider som alt er mørke være i fred (måler bakgrunnen når siden er lest).
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement) || !globalThis.DarkReader) return;
  const sted = TV.nettsted(location.hostname);
  const mql = matchMedia('(prefers-color-scheme: dark)');
  const TEMA = { brightness: 100, contrast: 100, sepia: 0 };
  let modus = 'system';
  let sider = {};
  let egenMork = null; // null = ikke målt ennå
  let oensket = false;
  let rettelser = null;

  // Stilark og bilder fra andre domener hentes av bakgrunnsskriptet (innholdsskript får ikke lov).
  DarkReader.setFetchMethod(async (url) => {
    const svar = await TV_SEND({ tv: 'hent', url });
    if (!svar || svar.feil) throw new Error(svar ? svar.feil : 'ingen svar');
    const bin = atob(svar.b64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return new Response(bytes, { headers: { 'content-type': svar.type || 'text/plain' } });
  });

  const teppe = () => document.getElementById('tv-mork-teppe');
  const husk = (v) => { try { v ? localStorage.setItem('tv-mork', v) : localStorage.removeItem('tv-mork'); } catch (e) { /* sperret */ } };

  function lysstyrke(farge) {
    const m = /rgba?\(([^)]+)\)/.exec(farge || '');
    if (!m) return null;
    const [r, g, b, a = 1] = m[1].split(/[,\/ ]+/).filter(Boolean).map(Number);
    if (a < 0.5) return null; // gjennomsiktig – se på elementet bak
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
  }

  // Er siden mørk av seg selv? Måles uten teppet og uten Dark Reader, i samme tegnerunde (ingen blink).
  function maalEgenMork() {
    const t = teppe();
    if (t) t.media = 'not all';
    const var_paa = DarkReader.isEnabled();
    if (var_paa) DarkReader.disable();
    const l = lysstyrke(getComputedStyle(document.body || document.documentElement).backgroundColor) ??
      lysstyrke(getComputedStyle(document.documentElement).backgroundColor) ?? 1;
    if (t) t.media = '';
    return l < 0.25;
  }

  function bruk() {
    const valg = sider[sted] || modus;
    let paa;
    if (valg === 'alltid') paa = true;
    else if (valg === 'aldri') paa = false;
    else if (!mql.matches) paa = false;
    else if (egenMork === null) return; // venter på målingen, teppet ligger over så lenge
    else paa = !egenMork;

    husk(valg === 'system' ? (egenMork ? 'egen' : null) : valg);
    oensket = paa;
    if (!paa) {
      if (DarkReader.isEnabled()) DarkReader.disable();
      teppe()?.remove();
      return;
    }
    // Dark Readers rettelser for nettstedet (Google Docs og ca. 3000 andre) ligger hos bakgrunnsskriptet.
    rettelser = rettelser || TV_SEND({ tv: 'rettelser' }).then((r) => (r && !r.feil ? r : undefined), () => undefined);
    rettelser.then((r) => {
      if (!oensket) return; // slått av mens vi ventet
      DarkReader.enable(TEMA, r);
      teppe()?.remove();
    });
  }

  function maalOgBruk() {
    egenMork = maalEgenMork();
    bruk();
  }

  TV.hent(['tv.mork.modus', 'tv.mork.sider']).then((d) => {
    modus = d['tv.mork.modus'];
    sider = d['tv.mork.sider'] || {};
    bruk();
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', maalOgBruk, { once: true });
    else maalOgBruk();
  });

  TV.lytt((n, v) => {
    if (n === 'tv.mork.modus') modus = v;
    else if (n === 'tv.mork.sider') sider = v || {};
    else return;
    if ((sider[sted] || modus) === 'system') maalOgBruk(); else bruk();
  });
  mql.addEventListener('change', () => { if ((sider[sted] || modus) === 'system') maalOgBruk(); });
})();
