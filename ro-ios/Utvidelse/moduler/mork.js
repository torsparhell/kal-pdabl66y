// Mørk modus, del 2 – styrer Dark Reader (vendor/darkreader, MIT). Dark Reader-erstatningen på iPhone. // balanse-ok (parenteser i regulært uttrykk)
// Bryteren i appen: på = følger systemet, av = aldri. Menyen i Safari kan låse ett nettsted til Mørk eller Lys.
// Når den følger systemet, lar vi sider som alt er mørke være i fred (måler bakgrunnen når siden er lest).
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement) || !globalThis.DarkReader) return;
  const side = RO.nettsted(location.hostname);
  const mql = matchMedia('(prefers-color-scheme: dark)');
  const TEMA = { brightness: 100, contrast: 100, sepia: 0 };
  let valg = 'system'; // system | alltid | aldri
  let egenMork = null; // null = ikke målt ennå
  let oensket = false;
  let rettelser = null;

  // Stilark og bilder fra andre domener hentes av bakgrunnsskriptet.
  DarkReader.setFetchMethod(async (url) => {
    const svar = await RO.send({ ro: 'hent', url });
    if (!svar || svar.feil) throw new Error(svar ? svar.feil : 'ingen svar');
    const bin = atob(svar.b64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return new Response(bytes, { headers: { 'content-type': svar.type || 'text/plain' } });
  });

  const teppe = () => document.getElementById('ro-mork-teppe');
  const husk = (v) => { try { v ? localStorage.setItem('ro-mork', v) : localStorage.removeItem('ro-mork'); } catch (e) { /* sperret */ } };

  function lysstyrke(farge) {
    const m = /rgba?\(([^)]+)\)/.exec(farge || '');
    if (!m) return null;
    const [r, g, b, a = 1] = m[1].split(/[,\/ ]+/).filter(Boolean).map(Number);
    if (a < 0.5) return null;
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
  }

  // Er siden mørk av seg selv? Måles uten teppet og uten Dark Reader, i samme tegnerunde (ingen blink).
  function maalEgenMork() {
    const t = teppe();
    if (t) t.media = 'not all';
    const varPaa = DarkReader.isEnabled();
    if (varPaa) DarkReader.disable();
    const l = lysstyrke(getComputedStyle(document.body || document.documentElement).backgroundColor) ??
      lysstyrke(getComputedStyle(document.documentElement).backgroundColor) ?? 1;
    if (t) t.media = '';
    return l < 0.25;
  }

  function bruk() {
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
    rettelser = rettelser || RO.send({ ro: 'rettelser' }).then((r) => (r && !r.feil ? r : undefined), () => undefined);
    rettelser.then((r) => {
      if (!oensket) return;
      DarkReader.enable(TEMA, r);
      teppe()?.remove();
    });
  }

  function maalOgBruk() {
    egenMork = maalEgenMork();
    bruk();
  }

  function les(innst) {
    const j = RO.juster(innst, side);
    if (!innst.morkPaa || j.pauset) valg = 'aldri';
    else if (j.mork === 'mork') valg = 'alltid';
    else if (j.mork === 'lys') valg = 'aldri';
    else valg = 'system';
  }

  RO.hent().then((innst) => {
    les(innst);
    bruk();
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', maalOgBruk, { once: true });
    else maalOgBruk();
  });
  RO.lytt((innst) => {
    les(innst);
    if (valg === 'system') maalOgBruk(); else bruk();
  });
  mql.addEventListener('change', () => { if (valg === 'system') maalOgBruk(); });
})();
