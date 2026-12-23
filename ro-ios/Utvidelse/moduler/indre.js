// Den indre skjermen (Tor 17.12.2026): Safari viser mobilsidene like store der som på den ytre skjermen, så lite
// tekst får plass. Når telefonen er brettet ut, legger Ro siden ut bredere ved å skrive om viewport-taggen:
//   pc   – siden får et PC-vindu (1024 pt bredt) og skaleres ned til skjermen. Har siden bare en mobilutgave
//          (innholdet blir likevel smalt), zoomer Ro ut i stedet.
//   zoom – siden får skjermbredde / zoom (75 % → 669 / 0,75 ≈ 892 pt), så alt blir mindre og mer får plass.
//   safari – Ro gjør ingenting.
// «Mindre overskrifter» tar ned overskrifter som er større enn 26 px. Den ytre skjermen røres aldri, og alt tas
// tilbake når telefonen brettes sammen. Pauset nettsted = ingenting. Valg per nettsted kommer fra menyen i Safari.
(() => {
  if (window.top !== window || !(document.documentElement instanceof HTMLHtmlElement)) return;
  const side = RO.nettsted(location.hostname);
  const PC = 1024;
  const OVERSKRIFT = 26;
  let innst = RO.STANDARD;
  let mobilside = false; // PC-visning ga likevel smalt innhold
  let eget = null;       // viewport-innholdet Ro har satt
  let original = null;   // sidens eget viewport-innhold
  let stil = null;

  // Indre skjerm: smaleste side av skjermen er minst 600 pt (ytre skjerm 466, indre 669).
  const indre = () => navigator.maxTouchPoints > 0 && Math.min(screen.width, screen.height) >= 600;
  const bredde = () => (matchMedia('(orientation: landscape)').matches
    ? Math.max(screen.width, screen.height) : Math.min(screen.width, screen.height));
  const modus = () => {
    if (!indre() || RO.pauset(innst, side)) return 'safari';
    const m = RO.juster(innst, side).indre || innst.indre;
    return m === 'pc' && mobilside ? 'zoom' : m;
  };

  function viewportInnhold() {
    const m = modus();
    const b = bredde();
    if (m === 'pc') return `width=${PC}, initial-scale=${(b / PC).toFixed(3)}`;
    if (m === 'zoom') {
      const z = Math.min(100, Math.max(50, innst.indreZoom || 75)) / 100;
      return `width=${Math.round(b / z)}, initial-scale=${z}`;
    }
    return null;
  }

  function finnMeta() {
    let meta = document.querySelector('meta[name="viewport"]');
    if (!meta && document.head) {
      meta = document.createElement('meta');
      meta.name = 'viewport';
      meta.dataset.roLaget = '1';
      document.head.appendChild(meta);
    }
    return meta;
  }

  function bruk() {
    const onsket = viewportInnhold();
    const meta = document.querySelector('meta[name="viewport"]') || (onsket ? finnMeta() : null);
    if (meta) {
      if (onsket) {
        if (meta.content !== onsket) {
          if (original === null) original = meta.dataset.roLaget ? '' : meta.content;
          eget = onsket;
          meta.content = onsket;
        }
      } else if (eget !== null) {
        eget = null;
        meta.content = original || 'width=device-width, initial-scale=1';
        original = null;
      }
    }
    overskrifter(true);
  }

  // ---------- mindre overskrifter ----------
  const VELGERE = 'h1, h2, h3, [class*="headline" i], [class*="heading" i], [class*="title" i]';
  // Hvert element måles bare én gang (getComputedStyle er det tunge); små overskrifter ble før målt på nytt hvert
  // 400. ms mens siden endret seg (kodegjennomgang 21.12.2026, ro-7). Nullstilles når visningen endres.
  let maalt = new WeakSet();
  function overskrifter(paaNytt) {
    if (paaNytt) maalt = new WeakSet();
    const paa = modus() !== 'safari' && innst.indreOverskrifter;
    if (!stil) { stil = document.createElement('style'); stil.id = 'ro-indre'; }
    stil.textContent = paa
      ? `[data-ro-overskrift]{font-size:${OVERSKRIFT}px!important;line-height:1.2!important}\n`
      : '';
    if (!stil.isConnected) (document.head || document.documentElement).appendChild(stil);
    if (!paa || !document.body) return;
    for (const el of document.body.querySelectorAll(VELGERE)) {
      if (maalt.has(el) || el.hasAttribute('data-ro-overskrift') || !el.textContent.trim()) continue;
      maalt.add(el);
      if (parseFloat(getComputedStyle(el).fontSize) > OVERSKRIFT) el.setAttribute('data-ro-overskrift', '');
    }
  }

  // ---------- har siden bare en mobilutgave? ----------
  // Med PC-bredde skal innholdet fylle mer enn 60 % av vinduet. Gjør det ikke det, er siden laget bare for mobil.
  function sjekkMobilside() {
    if (modus() !== 'pc' || !document.body) return;
    let bredest = 0;
    for (const el of document.body.querySelectorAll('body > *, body > * > *, main, article')) {
      const r = el.getBoundingClientRect();
      if (r.height > 100 && r.width > bredest) bredest = r.width;
    }
    if (bredest && bredest < PC * 0.6) { mobilside = true; bruk(); }
  }

  // Siden kan legge inn eller endre sin egen viewport-tag senere – Ro holder på sin.
  const vakt = new MutationObserver(() => {
    const meta = document.querySelector('meta[name="viewport"]');
    if (eget !== null && meta && meta.content !== eget) {
      if (!meta.dataset.roLaget) original = meta.content;
      meta.content = eget;
    } else if (eget === null && meta && viewportInnhold()) bruk();
  });
  vakt.observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['content'] });

  let ventOverskrift = 0;
  new MutationObserver(() => {
    if (ventOverskrift || modus() === 'safari' || !innst.indreOverskrifter) return;
    ventOverskrift = setTimeout(() => { ventOverskrift = 0; overskrifter(); }, 400);
  }).observe(document.documentElement, { childList: true, subtree: true });

  // Brettes telefonen ut eller sammen, eller snus den, regnes alt ut på nytt.
  let sist = indre() + ':' + bredde();
  const endring = () => {
    const naa = indre() + ':' + bredde();
    if (naa !== sist) { sist = naa; bruk(); }
  };
  addEventListener('resize', endring);
  matchMedia('(orientation: landscape)').addEventListener('change', endring);

  document.addEventListener('DOMContentLoaded', () => { bruk(); setTimeout(sjekkMobilside, 300); });
  addEventListener('load', () => setTimeout(sjekkMobilside, 300));

  (async () => {
    innst = await RO.hent();
    bruk();
    RO.lytt((ny) => { innst = ny; mobilside = false; bruk(); setTimeout(sjekkMobilside, 300); });
  })();
})();
