// Reddit (Tor 19.12.2026): gamle Reddit (old.reddit.com, eller www med gammelt utseende valgt). Fungerer ved siden av RES.
// 1) Det du har sett, blir borte: et innlegg som har vært på skjermen i X sekunder, merkes som sett. Det lagres i
//    registeret (moduler/reddit-sett.js) og skjules med Reddits egen Hide, så appen deres følger med. Det forsvinner
//    ikke mens du ser på siden (da hopper alt), men neste gang en liste lastes.
// 2) Duplikater: innlegg med samme bilde (fingeravtrykk av miniatyren) eller samme lenke som noe du har sett,
//    tas bort og skjules på Reddit også.
// 3) Forsiden blander inn Top (i dag) og Best mellom Hot-innleggene, bare det du ikke har sett.
// 4) Uten flair i lister og uten sidefeltet til høyre.
// Hver del har sin bryter under Reddit på innstillingssiden. // balanse-ok (parentesene i regex-ene for stiene)
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement) || !globalThis.TV) return;
  if (TV.nettsted(location.hostname) !== 'reddit.com') return;

  const NOKLER = ['tv.reddit.morkeBilder', 'tv.reddit.videoAuto', 'tv.reddit.kolonner', 'tv.reddit.sammendrag', 'tv.mork.modus', 'tv.mork.sider', 'tv.reddit.sett', 'tv.reddit.settSek', 'tv.reddit.duplikater', 'tv.reddit.bland',
    'tv.reddit.utenFlair', 'tv.reddit.utenSidefelt'];
  const valg = {};
  // Når utvidelsen lastes på nytt (ny versjon), mister åpne faner kontakten med bakgrunnen. Det som merkes som sett
  // da, legges i sidens localStorage og sendes neste gang siden lastes (Tor 19.12.2026: sette innlegg kom tilbake).
  const KO = 'tv-reddit-sett-ko';
  const tilKo = (innlegg) => {
    try {
      const gml = JSON.parse(localStorage.getItem(KO) || '[]');
      localStorage.setItem(KO, JSON.stringify(gml.concat(innlegg).slice(-500)));
    } catch (e) { /* */ }
  };
  const send = (m) => new Promise((ok) => {
    const feilet = () => { if (m.tv === 'redditSett') tilKo(m.innlegg || []); ok({}); };
    try {
      if (!chrome.runtime?.id) return feilet();
      chrome.runtime.sendMessage(m, (s) => { if (chrome.runtime.lastError) return feilet(); ok(s || {}); });
    } catch (e) { feilet(); }
  });
  let koSendt = Promise.resolve();
  function sendKo() {
    let ko = [];
    try { ko = JSON.parse(localStorage.getItem(KO) || '[]'); localStorage.removeItem(KO); } catch (e) { /* */ }
    // Registeret tar høyst 200 om gangen, køen kan ha 500: resten gikk før tapt (ko-chrome-09)
    if (ko.length) {
      koSendt = (async () => { for (let i = 0; i < ko.length; i += 200) await send({ tv: 'redditSett', innlegg: ko.slice(i, i + 200) }); })();
      hide(ko.map((p) => p.id));
    }
    return ko.length;
  }

  // Bare lister med innlegg: forsiden, subreddits, multireddits og sorteringene deres. Ikke kommentarsider,
  // brukersider, lagret eller skjult.
  const ER_LISTE = /^\/(r\/[^/]+\/?)?((hot|new|rising|top|best|controversial)\/?)?$/i.test(location.pathname) ||
    /^\/user\/[^/]+\/m\/[^/]+\/?((hot|new|rising|top|controversial)\/?)?$/i.test(location.pathname);
  const ER_FORSIDE = location.pathname === '/'; // bare forsiden er BestHotTopp; /hot og /best er rene

  // ---------- utseende (CSS) ----------
  const CSS = `
    html.tv-rd-uten-flair .thing.link .linkflairlabel, html.tv-rd-uten-flair .thing.link .flair { display: none !important; }
    html.tv-rd-uten-side .side { display: none !important; }
    html.tv-rd-uten-side .content[role="main"], html.tv-rd-uten-side body > .content { margin-right: 5px !important; }
    .thing .infobox, .thing table.infobox, .thing .sidebar, .thing .navbox, .thing .ambox, .thing .metadata,
    .thing .mw-editsection { display: none !important; } /* Wikipedias sidebokser i utvidede innlegg (Tor 19.12.2026) */
    html.tv-rd-venter #siteTable > .thing.link:not([data-tv-ok]) { visibility: hidden !important; }
    /* Bilder og video i utvidede innlegg: høyst halve skjermhøyden (Tor 19.12.2026) */
    /* Reddits egne forhåndsvisninger: høyst halv skjermhøyde. RES sine bilder og videoer (.res-media-independent)
       får være: RES regner ut plassen selv, og overstyring ga overlapp og stoppet dra-for-å-endre-størrelse
       (diagnose 19.12.2026). Størrelsen på dem stilles i RES (Inline Image Viewer → Max height). */
    .thing .entry img:not(.thumbnail img):not([width="16"]):not(.res-media-independent img) {
      max-height: 50vh !important; width: auto !important; height: auto !important; max-width: 100% !important; }
    .thing .entry video:not(.res-media-independent video) { max-height: 50vh !important; max-width: 100% !important; object-fit: contain; }
    /* Tekstinnlegg i lister: høyst 35 % av skjermhøyden, «Vis alt» åpner resten (Tor 19.12.2026) */
    .thing.link .expando .usertext-body.tv-rd-kort { max-height: 35vh; overflow: hidden; position: relative;
      -webkit-mask-image: linear-gradient(to bottom, #000 75%, transparent); mask-image: linear-gradient(to bottom, #000 75%, transparent); }
    .tv-rd-visalt { all: unset; cursor: pointer; color: #2563eb; font-size: 13px; margin: 4px 0 8px; display: inline-block; }
    /* To kolonner (skisse B, Tor 19.12.2026). Innleggene går i rader, venstre så høyre. */
    html.tv-rd-to #siteTable { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr); column-gap: 18px; align-items: start; grid-auto-rows: 4px; }
    html.tv-rd-to #siteTable > :not(.thing) { grid-column: 1 / -1; }
    html.tv-rd-to #siteTable > .clearleft { display: none; }
    html.tv-rd-to #siteTable > .thing { min-width: 0; max-width: 100%; margin: 0; overflow: hidden; position: relative; }
    html.tv-rd-to #siteTable .thing .entry :is(div, a, img, video, iframe, figure, span):not(.res-media-independent, .res-media-independent *) { max-width: 100% !important; }
    html.tv-rd-to #siteTable { max-width: calc(100vw - 40px); }
    html.tv-rd-to #siteTable > .thing .entry { min-width: 0; }
    #tv-rd-kol { display: inline-flex; vertical-align: middle; margin: 0 6px; border: 1px solid rgba(156, 163, 175, .4); border-radius: 5px; overflow: hidden; }
    #tv-rd-kol button { all: unset; cursor: pointer; padding: 1px 7px; font-size: 11px; color: #9ca3af; }
    #tv-rd-kol button[aria-pressed="true"] { background: #2563eb; color: #fff; }
    .tv-rd-sammendrag { margin: 6px 0 8px; padding: 8px 12px; max-width: 60em; border-left: 3px solid #2563eb;
      background: rgba(127, 127, 127, .08); border-radius: 0 6px 6px 0; font-size: 13px; line-height: 1.45; }
    .tv-rd-sammendrag p { margin: 0; color: #9ca3af; }
    .tv-rd-sammendrag ul { margin: 6px 0 0; padding-left: 18px; list-style: disc; }
    .tv-rd-sammendrag li { margin: 2px 0; }
    .tv-rd-volum { display: flex; align-items: center; gap: 8px; margin: 6px 0 4px; width: 360px; max-width: 100%; }
    .tv-rd-volum button { all: unset; cursor: pointer; width: 22px; height: 22px; color: #9ca3af; }
    .tv-rd-volum button svg { width: 22px; height: 22px; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
    .tv-rd-volum input { flex: 1; height: 16px; appearance: none; background: transparent; cursor: pointer; margin: 0; }
    .tv-rd-volum input::-webkit-slider-runnable-track { height: 3px; border-radius: 2px;
      background: linear-gradient(to right, #2563eb var(--fyll, 0%), rgba(156, 163, 175, .35) var(--fyll, 0%)); }
    .tv-rd-volum input::-webkit-slider-thumb { appearance: none; width: 12px; height: 12px; margin-top: -4.5px; border-radius: 50%; background: #2563eb; }
    .thing img.tv-rd-snudd { filter: invert(.92) hue-rotate(180deg) !important; }
    .thing img.tv-rd-dimmet { filter: brightness(.72) contrast(1.05) !important; }
    #tv-rd-nedtelling { display: inline-block; vertical-align: middle; width: 44px; height: 3px; margin: 0 6px;
      border-radius: 2px; background: rgba(37, 99, 235, .18); overflow: hidden; opacity: 0; transition: opacity .3s; }
    #tv-rd-nedtelling.paa { opacity: 1; }
    #tv-rd-nedtelling > i { display: block; height: 100%; width: 100%; background: #2563eb; border-radius: 2px; }
  `;
  function stil() {
    if (document.getElementById('tv-reddit-stil')) return;
    const s = document.createElement('style');
    s.id = 'tv-reddit-stil';
    s.textContent = CSS;
    (document.head || document.documentElement).appendChild(s);
  }
  // Siste kjente valg ligger i sidens localStorage, så utseendet kan settes før chrome.storage har svart
  // (Tor 19.12.2026: sidefeltet ble først borte etter noen sekunder).
  const LAGER = 'tv-reddit-valg';
  Object.assign(valg, Object.fromEntries(NOKLER.map((n) => [n, TV.STANDARD[n]])));
  try { Object.assign(valg, JSON.parse(localStorage.getItem(LAGER) || 'null') || {}); } catch (e) { /* */ }
  function klasser() {
    document.documentElement.classList.toggle('tv-rd-to', String(valg['tv.reddit.kolonner']) === '2' && ER_LISTE);
    const kol = document.getElementById('tv-rd-kol');
    if (kol) kol.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.v === String(valg['tv.reddit.kolonner']) ? 'true' : 'false'));
    try { localStorage.setItem(LAGER, JSON.stringify(valg)); } catch (e) { /* */ }
    document.documentElement.classList.toggle('tv-rd-uten-flair', !!valg['tv.reddit.utenFlair']);
    document.documentElement.classList.toggle('tv-rd-uten-side', !!valg['tv.reddit.utenSidefelt']);
  }

  // ---------- innleggene på siden ----------
  const gammelt = () => !!document.querySelector('#siteTable, .thing.link');
  function info(el) {
    const id = el.getAttribute('data-fullname');
    if (!id || !id.startsWith('t3_') || el.classList.contains('promoted') || el.getAttribute('data-promoted') === 'true') return null;
    let min = el.querySelector('a.thumbnail img')?.getAttribute('src') || '';
    if (min.startsWith('//')) min = 'https:' + min;
    if (!/^https:/.test(min)) min = '';
    return { id, url: el.getAttribute('data-url') || '', miniatyr: min,
      tittel: (el.querySelector('a.title')?.textContent || '').trim().slice(0, 300), sub: el.getAttribute('data-subreddit') || '' };
  }

  // ---------- Reddits egen Hide ----------
  let modhash = null;
  async function hentModhash() {
    if (modhash !== null) return modhash;
    try {
      const r = await fetch('/api/me.json', { credentials: 'include' });
      if (!r.ok) return null; // Reddit svarte ikke nå – ikke det samme som «ikke innlogget»
      modhash = (await r.json())?.data?.modhash || '';
    } catch (e) { return null; }
    return modhash;
  }
  const tilHide = new Set();
  let hideTid = null;
  function hide(ider) {
    ider.forEach((i) => tilHide.add(i));
    if (!hideTid) hideTid = setTimeout(() => { hideTid = null; sendHide(); }, 3000);
  }
  async function sendHide(kort) {
    if (!tilHide.size) return;
    const uh = kort ? modhash : await hentModhash(); // når siden lukkes, rekker vi ikke å hente den
    if (uh === null) { tilKo([...tilHide].map((id) => ({ id }))); tilHide.clear(); return; }
    if (!uh) { tilHide.clear(); return; } // ikke innlogget
    const ider = [...tilHide];
    tilHide.clear();
    for (let i = 0; i < ider.length; i += 50) {
      const del = ider.slice(i, i + 50);
      const kropp = new URLSearchParams({ id: del.join(','), uh });
      // Nådde det ikke fram, skjules de neste gang siden lastes – ellers kom de tilbake i appen (ko-chrome-09)
      const igjen = () => tilKo(del.map((id) => ({ id })));
      fetch('/api/hide', { method: 'POST', credentials: 'include', body: kropp, keepalive: !!kort })
        .then((r) => {
          if (r.ok) return;
          if (r.status === 429 || r.status >= 500) igjen();
          console.error('[Tors verktøy] Reddit hide svarte ' + r.status);
        })
        .catch((e) => { igjen(); if (!kort) console.error('[Tors verktøy] Reddit hide feilet', e); });
    }
  }
  addEventListener('pagehide', () => sendHide(true));

  // ---------- sett etter X sekunder ----------
  const paaSkjerm = new Map(); // el → tidspunkt det kom inn
  const merket = new WeakSet();
  let settKo = [];
  const obs = new IntersectionObserver((rader) => {
    const naa = Date.now();
    for (const r of rader) {
      if (r.isIntersecting && (r.intersectionRatio >= 0.5 || r.intersectionRect.height >= innerHeight * 0.5)) { if (!paaSkjerm.has(r.target)) paaSkjerm.set(r.target, naa); }
      else paaSkjerm.delete(r.target);
    }
  }, { threshold: [0, 0.1, 0.25, 0.5, 0.75, 1] });

  // Nedtellingen ved brukernavnet øverst til høyre (Tor 19.12.2026): viser tiden som er igjen for det innlegget på
  // skjermen som har lengst igjen. Kommer noe nytt til syne, starter den på nytt. Scroller du forbi noe på kortere
  // tid, telles det ikke (det forlater paaSkjerm før tiden er ute).
  function stolpe() {
    let s = document.getElementById('tv-rd-nedtelling');
    if (s) return s;
    const plass = document.querySelector('#header-bottom-right');
    if (!plass) return null;
    s = document.createElement('span');
    s.id = 'tv-rd-nedtelling';
    s.setAttribute('role', 'progressbar');
    s.appendChild(document.createElement('i'));
    plass.insertBefore(s, plass.firstChild);
    return s;
  }
  // Valget 1 eller 2 kolonner, oppe til høyre ved brukernavnet. Samme nøkkel som på innstillingssiden.
  // Murstein: rader på 4 px, og hvert innlegg spenner over så mange rader som det er høyt (+ 12 px luft).
  // Da legger rutenettet neste innlegg i kolonnen som har plass først, uten hull under korte innlegg.
  const hoyde = new ResizeObserver((rader) => {
    for (const r of rader) {
      const el = r.target;
      if (!document.documentElement.classList.contains('tv-rd-to')) { el.style.gridRowEnd = ''; continue; }
      el.style.gridRowEnd = 'span ' + Math.ceil((el.getBoundingClientRect().height + 12) / 4);
    }
  });
  function murstein() {
    document.querySelectorAll('#siteTable > .thing:not([data-tv-mur])').forEach((t) => { t.setAttribute('data-tv-mur', ''); hoyde.observe(t); });
  }
  function kolonneValg() {
    if (!ER_LISTE || document.getElementById('tv-rd-kol')) return;
    const plass = document.querySelector('#header-bottom-right');
    if (!plass) return;
    const g = document.createElement('span');
    g.id = 'tv-rd-kol';
    g.setAttribute('role', 'group');
    g.setAttribute('aria-label', 'Kolonner');
    for (const [v, t] of [['1', '1 kolonne'], ['2', '2 kolonner']]) {
      const b = document.createElement('button');
      b.dataset.v = v; b.textContent = t;
      b.addEventListener('click', () => {
        valg['tv.reddit.kolonner'] = v; klasser(); TV.sett('tv.reddit.kolonner', v).catch((e) => TV_FEIL('reddit.kolonner', e));
        document.querySelectorAll('#siteTable > .thing').forEach((t) => { hoyde.unobserve(t); hoyde.observe(t); });
      });
      g.appendChild(b);
    }
    plass.insertBefore(g, plass.firstChild);
    klasser();
  }
  function visNedtelling(igjen, grense) {
    const s = stolpe();
    if (!s) return;
    s.classList.toggle('paa', igjen > 0);
    if (igjen > 0) {
      s.firstChild.style.width = Math.max(0, Math.min(100, (igjen / grense) * 100)) + '%';
      s.title = 'Skjules om ' + Math.ceil(igjen / 1000) + ' s';
    }
  }

  // Fire ganger i sekundet, og bare når noe står på skjermen og venter (kodegjennomgang 21.12.2026: 10 i sekundet).
  let viste = false;
  setInterval(() => {
    if (!valg['tv.reddit.sett'] || !ER_LISTE) return;
    if (!paaSkjerm.size && !settKo.length) { if (viste) { viste = false; visNedtelling(0, 1); } return; }
    viste = true;
    const grense = (parseFloat(valg['tv.reddit.settSek']) || 5) * 1000;
    if (document.hidden) { visNedtelling(0, grense); return; }
    const naa = Date.now();
    let lengst = 0;
    for (const [el, fra] of paaSkjerm) {
      if (merket.has(el)) continue;
      if (naa - fra < grense) { lengst = Math.max(lengst, grense - (naa - fra)); continue; }
      const p = info(el);
      merket.add(el);
      paaSkjerm.delete(el);
      obs.unobserve(el);
      if (p) settKo.push(p);
    }
    if (settKo.length) {
      const ko = settKo; settKo = [];
      send({ tv: 'redditSett', innlegg: ko });
      hide(ko.map((p) => p.id));
    }
    visNedtelling(lengst, grense);
  }, 250);

  // ---------- ta bort det som er sett, og duplikater ----------
  const behandlet = new WeakSet();
  let venter = false;
  async function behandle() {
    venter = false;
    const nye = [...document.querySelectorAll('.thing.link[data-fullname]')].filter((el) => !behandlet.has(el));
    if (!nye.length) return;
    nye.forEach((el) => behandlet.add(el));
    const innlegg = nye.map(info).filter(Boolean);
    if (valg['tv.reddit.sett'] && ER_LISTE && innlegg.length) {
      await koSendt; // det som ble sett i en fane uten kontakt, skal være med før vi sjekker
      const { skjul = [] } = await send({ tv: 'redditSjekk', innlegg });
      const grunn = new Map(skjul.filter((s) => s.grunn === 'sett' || valg['tv.reddit.duplikater']).map((s) => [s.id, s]));
      const duplikater = [];
      for (const el of nye) {
        const id = el.getAttribute('data-fullname');
        if (!grunn.has(id)) continue;
        const g = grunn.get(id);
        if (g.grunn === 'duplikat') duplikater.push({ ...info(el), grunn: 'duplikat', av: g.av });
        fjern(el);
      }
      // Alt på den første siden er sett: hent neste, ellers blir siden tom og kan ikke rulles.
      if (antallHentet === 25 && !document.querySelector('#siteTable > .thing.link')) nesteSide();
      nye.forEach((el) => el.setAttribute('data-tv-ok', ''));
      if (duplikater.length) { send({ tv: 'redditSett', innlegg: duplikater }); hide(duplikater.map((p) => p.id)); }
    }
    nye.forEach((el) => el.setAttribute('data-tv-ok', ''));
    for (const el of nye) if (el.isConnected && !merket.has(el)) obs.observe(el);
    if (ER_FORSIDE && valg['tv.reddit.bland']) bland();
  }
  function fjern(el) {
    // Skillelinja RES/Reddit legger etter hvert innlegg går med.
    const neste = el.nextElementSibling;
    if (neste && neste.classList.contains('clearleft')) neste.remove();
    el.remove();
  }
  const planlegg = () => { if (!venter) { venter = true; setTimeout(behandle, 150); } };

  // ---------- bland Top og Best inn i Hot (forsiden) ----------
  let blandKo = null;
  const brukt = new Set();
  async function hentListe(sti) {
    try {
      const r = await fetch(sti, { credentials: 'include' });
      if (!r.ok) return [];
      const dok = new DOMParser().parseFromString(await r.text(), 'text/html');
      return [...dok.querySelectorAll('#siteTable > .thing.link[data-fullname]')];
    } catch (e) { return []; }
  }
  // Top (i dag) i sidene på 100, så Top (uke) når dagen er brukt opp (Tor 19.12.2026: «bland inn mer fra Top, si 40%»).
  let topNeste = { t: 'day', etter: '' };
  async function lagBlandKo() {
    if (!topNeste) return [];
    const alle = await hentListe('/top/?t=' + topNeste.t + '&limit=100' + (topNeste.etter ? '&after=' + topNeste.etter : ''));
    if (alle.length) topNeste.etter = alle[alle.length - 1].getAttribute('data-fullname');
    if (alle.length < 100) topNeste = topNeste.t === 'day' ? { t: 'week', etter: '' } : null;
    const unike = alle.filter((el) => { const id = el.getAttribute('data-fullname'); if (brukt.has(id)) return false; brukt.add(id); return !!info(el); });
    const { skjul = [] } = await send({ tv: 'redditSjekk', innlegg: unike.map(info) });
    const vekk = new Set(skjul.map((s) => s.id));
    return unike.filter((el) => !vekk.has(el.getAttribute('data-fullname')));
  }
  let blander = false;
  async function bland() {
    if (blander) return;
    blander = true;
    try {
      if (!blandKo) blandKo = [];
      for (let n = 0; blandKo.length < 20 && topNeste && n < 3; n++) blandKo.push(...await lagBlandKo());
      const tabell = document.querySelector('#siteTable');
      if (!tabell) return;
      const paaSiden = new Set([...document.querySelectorAll('.thing.link[data-fullname]')].map((e) => e.getAttribute('data-fullname')));
      blandKo = blandKo.filter((el) => !paaSiden.has(el.getAttribute('data-fullname')));
      // 40 % fra Top: to innblandede etter hvert tredje vanlige innlegg (3 + 2).
      const hot = [...tabell.querySelectorAll('.thing.link[data-fullname]:not([data-tv-blandet])')].filter((e) => !e.hasAttribute('data-tv-plass'));
      for (let i = 2; i < hot.length && blandKo.length; i += 3) {
        let etter = hot[i];
        for (let n = 0; n < 2 && blandKo.length; n++) {
          const inn = document.importNode(blandKo.shift(), true);
          inn.setAttribute('data-tv-blandet', '');
          const skille = document.createElement('div');
          skille.className = 'clearleft';
          etter.after(inn, skille);
          etter = skille;
        }
        hot[i].setAttribute('data-tv-plass', '');
      }
      hot.forEach((e) => e.setAttribute('data-tv-plass', ''));
    } finally { blander = false; }
  }

  // Den blandede forsiden heter BestHotTopp (Tor 19.12.2026): egen fane først i fanelista, valgt når blandingen er på.
  function besthottoppFane() {
    const meny = document.querySelector('#header-bottom-left ul.tabmenu');
    if (!meny || document.getElementById('tv-rd-bht')) return;
    const li = document.createElement('li');
    li.id = 'tv-rd-bht';
    const a = document.createElement('a');
    a.href = '/';
    a.className = 'choice';
    a.textContent = 'BestHotTopp';
    li.appendChild(a);
    if (ER_FORSIDE && valg['tv.reddit.bland']) {
      meny.querySelectorAll('li.selected').forEach((x) => x.classList.remove('selected'));
      li.classList.add('selected');
      document.title = 'BestHotTopp · reddit';
    }
    meny.insertBefore(li, meny.firstChild);
  }

  // ---------- mørke bilder av tekst (Tor 19.12.2026: «dark mode på bilder takk») ----------
  // Store bilder i utvidede innlegg (RES og Reddits egne) som nesten bare er hvitt og grått, snus. Bare når siden
  // er mørk: samme valg som mørk modus (følger systemet, eller låst for reddit.com). Klikk på et snudd bilde
  // viser det som det var.
  function morkSide() {
    const sted = (valg['tv.mork.sider'] || {})['reddit.com'];
    if (sted === 'aldri' || valg['tv.mork.modus'] === 'aldri') return false;
    if (sted === 'alltid' || valg['tv.mork.modus'] === 'alltid') return true;
    return matchMedia('(prefers-color-scheme: dark)').matches;
  }
  const sjekketBilde = new WeakSet();
  async function bilde(img) {
    if (sjekketBilde.has(img)) return;
    if (!img.complete || img.naturalWidth < 200 || img.width < 150) return; // load-hendelsen prøver igjen
    sjekketBilde.add(img);
    // Tekst på hvitt (tweets, skjermbilder, tegneserier): nesten bare hvitt/grått og nesten ingen farger → snus.
    // Lyse foto (dodo på hvit bakgrunn, Tor 19.12.2026): kan ikke snus, så hvitt dempes i stedet.
    const { hvit = 0, farge = 0, lys = 0 } = await send({ tv: 'redditLyshet', url: img.currentSrc || img.src });
    const klasse = hvit >= 0.55 && farge < 0.06 ? 'tv-rd-snudd' : (lys > 165 || hvit >= 0.3) ? 'tv-rd-dimmet' : '';
    if (!klasse) return;
    img.classList.add(klasse);
    img.addEventListener('click', (e) => {
      if (!img.classList.contains(klasse) && !img.dataset.tvVist) return;
      img.dataset.tvVist = '1';
      if (img.classList.toggle(klasse) === false) { e.preventDefault(); e.stopPropagation(); }
    }, true);
  }
  function bilder() {
    if (!valg['tv.reddit.morkeBilder'] || !morkSide()) return;
    document.querySelectorAll('.thing img:not(.thumbnail img):not([data-tv-sett])').forEach((img) => {
      if (img.closest('a.thumbnail')) return;
      img.setAttribute('data-tv-sett', '');
      if (img.complete) bilde(img);
      img.addEventListener('load', () => bilde(img));
    });
  }

  // ---------- video: aldri lyd uten at du har slått den på, lang lydstyrkelinje, utvides av seg selv ----------
  // (Tor 19.12.2026: «aldri aldri lyd på noe uten at jeg har aktivert det», «laaang volumbar slik vi har på yt»,
  // «video auto-expander ikke slik bilder gjør, men det vil jeg ha».)
  // Lyd er lov for en video først når du selv har trykket i den eller på linja under (ekte klikk/tast, isTrusted).
  // All annen avspilling og alle andre lydendringer (Reddit, RES, autoplay) gjør den stum igjen.
  const lydLov = new WeakSet();
  const LYD_PAA = '<svg viewBox="0 0 24 24"><path d="M4 9h4l5-4v14l-5-4H4z M16 9a4 4 0 0 1 0 6 M18.5 6.5a7.5 7.5 0 0 1 0 11"/></svg>';
  const LYD_AV = '<svg viewBox="0 0 24 24"><path d="M4 9h4l5-4v14l-5-4H4z M17 9l5 6 M22 9l-5 6"/></svg>';
  const boksFor = (v) => v.closest('.thing') || v.parentElement;
  document.addEventListener('pointerdown', (e) => {
    if (!e.isTrusted) return;
    const boks = e.target.closest?.('.thing');
    if (boks) boks.querySelectorAll('video').forEach((v) => lydLov.add(v));
  }, true);
  function stum(v) {
    if (lydLov.has(v)) return;
    if (!v.muted) v.muted = true;
  }
  document.addEventListener('play', (e) => { if (e.target instanceof HTMLVideoElement && boksFor(e.target)?.classList?.contains('thing')) stum(e.target); }, true);
  document.addEventListener('volumechange', (e) => {
    const v = e.target;
    if (!(v instanceof HTMLVideoElement) || !boksFor(v)?.classList?.contains('thing')) return;
    stum(v);
    oppdaterLinje(v);
  }, true);

  const linjeFor = new WeakMap();
  function oppdaterLinje(v) {
    const l = linjeFor.get(v);
    if (!l) return;
    const verdi = v.muted ? 0 : Math.round(v.volume * 100);
    l.input.value = String(verdi);
    l.input.style.setProperty('--fyll', verdi + '%');
    l.knapp.innerHTML = verdi ? LYD_PAA : LYD_AV;
    l.knapp.setAttribute('aria-label', verdi ? 'Slå av lyden' : 'Slå på lyden');
  }
  function lagLinje(v) {
    if (linjeFor.has(v)) return;
    const t = v.closest('.thing');
    if (t && t.querySelector('.tv-rd-volum')) { const f = t.querySelector('video[data-tv-video]'); if (f && f !== v) return; }
    const l = document.createElement('div');
    l.className = 'tv-rd-volum';
    const knapp = document.createElement('button');
    const input = document.createElement('input');
    input.type = 'range'; input.min = '0'; input.max = '100'; input.step = '1';
    input.setAttribute('aria-label', 'Lydstyrke');
    l.append(knapp, input);
    linjeFor.set(v, { input, knapp });
    let husk = 0.5;
    knapp.addEventListener('click', (e) => {
      if (!e.isTrusted) return;
      lydLov.add(v);
      if (v.muted || v.volume === 0) { v.volume = husk || 0.5; v.muted = false; } else { husk = v.volume; v.muted = true; }
    });
    input.addEventListener('input', (e) => {
      if (!e.isTrusted) return;
      lydLov.add(v);
      v.volume = +input.value / 100;
      v.muted = +input.value === 0;
    });
    l.addEventListener('wheel', (e) => {
      e.preventDefault();
      lydLov.add(v);
      const ny = Math.max(0, Math.min(100, Math.round((v.muted ? 0 : v.volume * 100) / 5) * 5 + (e.deltaY < 0 ? 5 : -5)));
      v.volume = ny / 100;
      v.muted = ny === 0;
    }, { passive: false });
    // Under videoen, utenfor spillerens egne lag.
    let etter = v;
    for (let p = v.parentElement; p && !p.classList.contains('entry') && p !== document.body; p = p.parentElement) {
      if (p.matches('.res-expando-box, .res-media-host, .expando, .media-preview')) { etter = p; break; }
    }
    etter.after(l);
    oppdaterLinje(v);
  }
  function videoer() {
    document.querySelectorAll('.thing video:not([data-tv-video])').forEach((v) => {
      v.setAttribute('data-tv-video', '');
      stum(v);
      lagLinje(v);
    });
    if (!valg['tv.reddit.videoAuto'] || !ER_LISTE) return;
    document.querySelectorAll('.res-media-independent :is(img.res-image-media, video):not([data-tv-maks])').forEach((m) => {
      if (!m.dataset.tvLytt) { m.dataset.tvLytt = '1'; m.addEventListener('load', resStorrelse); m.addEventListener('loadedmetadata', resStorrelse); }
    });
    // Utvid videoinnlegg (Reddits og RES sine utvid-knapper), bare én gang per innlegg.
    // Alt utvides: bilder, gallerier, video og tekst (Tor 19.12.2026: «mangler bilder til venstre?»).
    document.querySelectorAll('.thing.link:not([data-tv-utvidet])').forEach((t) => {
      // RES sin utvid-knapp (collapsedExpando) først: da får bildet og videoen RES sine kontroller (dra for å endre
      // størrelse). Reddits egen (collapsed) bare når RES ikke har noen. Vent litt, så RES rekker å utvide selv.
      t.setAttribute('data-tv-utvidet', '');
      setTimeout(() => {
        if (t.querySelector('.res-expando-box') || t.querySelector('.entry .expando-button:is(.expanded, .expandedExpando)')) return;
        const k = t.querySelector('.entry .expando-button.collapsedExpando') || t.querySelector('.entry .expando-button.collapsed');
        if (k) k.click();
      }, 1200);
    });
  }

  // ---------- oppsummering av artikler (Tor 19.12.2026: Skydance-nyheten) ----------
  // Lenker til artikler (ikke bilder, video eller Reddit selv) får en boks under innlegget med sidens beskrivelse og
  // hovedpunkter fra Chromes innebygde Summarizer – gratis, på maskinen. Hentes når innlegget nærmer seg skjermen.
  const MEDIER = /(^|\.)(redd\.it|reddit\.com|imgur\.com|youtube\.com|youtu\.be|gfycat\.com|redgifs\.com|streamable\.com|twitch\.tv|giphy\.com|tiktok\.com|instagram\.com)$|^self\./;
  const naer = new IntersectionObserver((rader) => {
    for (const r of rader) if (r.isIntersecting) { naer.unobserve(r.target); oppsummer(r.target); }
  }, { rootMargin: '600px 0px' });
  async function oppsummer(t) {
    const url = t.getAttribute('data-url') || '';
    const svar = await send({ tv: 'redditSammendrag', url });
    if (!svar || svar.feil || !t.isConnected) return;
    const { beskrivelse = '', punkter = [], utdrag = '' } = svar;
    if (!beskrivelse && !punkter.length && !utdrag) return;
    const boks = document.createElement('div');
    boks.className = 'tv-rd-sammendrag';
    const p = document.createElement('p');
    p.textContent = beskrivelse || utdrag;
    if (p.textContent) boks.appendChild(p);
    if (punkter.length) {
      const ul = document.createElement('ul');
      punkter.forEach((x) => { const li = document.createElement('li'); li.textContent = x; ul.appendChild(li); });
      boks.appendChild(ul);
    }
    (t.querySelector('.entry .flat-list.buttons') || t.querySelector('.entry'))?.after(boks);
  }
  function artikler() {
    if (!valg['tv.reddit.sammendrag'] || !ER_LISTE) return;
    document.querySelectorAll('.thing.link:not([data-tv-art])').forEach((t) => {
      t.setAttribute('data-tv-art', '');
      const dom = t.getAttribute('data-domain') || '';
      if (!dom || MEDIER.test(dom) || t.querySelector('.expando-button')) return;
      if (!/^https?:/.test(t.getAttribute('data-url') || '')) return;
      naer.observe(t);
    });
  }

  // ---------- maks tekstmengde i lister ----------
  function kortTekst() {
    if (!ER_LISTE) return;
    document.querySelectorAll('.thing.link .expando .usertext-body:not([data-tv-kort])').forEach((b) => {
      b.setAttribute('data-tv-kort', '');
      if (b.scrollHeight <= innerHeight * 0.38) return;
      b.classList.add('tv-rd-kort');
      const k = document.createElement('button');
      k.className = 'tv-rd-visalt';
      k.textContent = 'Vis alt';
      k.addEventListener('click', () => {
        const lukket = b.classList.toggle('tv-rd-kort');
        k.textContent = lukket ? 'Vis alt' : 'Vis mindre';
        if (lukket) b.closest('.thing')?.scrollIntoView({ block: 'nearest' });
      });
      b.after(k);
    });
  }

  // ---------- diagnose (19.12.2026, midlertidig): Claude får ikke åpne Reddit, så siden forteller selv hvordan
  // RES har bygget innleggene, i app_feil (sted «reddit-diagnose»). Én gang per side, 10 s etter start.
  function diagnose() {
    try {
      const st = document.querySelector('#siteTable');
      const foreldre = {};
      document.querySelectorAll('.thing.link').forEach((t) => { const p = t.parentElement; const k = p ? p.tagName + '#' + p.id + '.' + [...p.classList].join('.') : '-'; foreldre[k] = (foreldre[k] || 0) + 1; });
      const media = document.querySelector('.thing.link .entry img:not(.thumbnail img), .thing.link .entry video');
      const kjede = [];
      for (let e = media; e && !e.classList?.contains('thing'); e = e.parentElement) {
        const cs = getComputedStyle(e);
        kjede.push(e.tagName + '.' + [...e.classList].slice(0, 3).join('.') + ' pos=' + cs.position + ' w=' + Math.round(e.getBoundingClientRect().width) + ' inl=' + (e.getAttribute('style') || '').slice(0, 80));
      }
      const t = media?.closest('.thing');
      const info = { kolonner: document.documentElement.classList.contains('tv-rd-to'), stDisplay: st && getComputedStyle(st).display,
        stBredde: st && Math.round(st.getBoundingClientRect().width), foreldre, tingBredde: t && Math.round(t.getBoundingClientRect().width),
        tingOverflow: t && getComputedStyle(t).overflow, kjede };
      // Flere innlegg med media, ikke bare det første (bilder, video og galleri kan være bygget ulikt).
      info.flere = [...document.querySelectorAll('.thing.link')].slice(0, 12).map((t) => {
        const m = t.querySelector('.entry img:not(.thumbnail img), .entry video');
        const r = t.getBoundingClientRect();
        return { tittel: (t.querySelector('a.title')?.textContent || '').slice(0, 40), bredde: Math.round(r.width), hoyde: Math.round(r.height),
          span: t.style.gridRowEnd, media: m ? m.tagName + ' ' + Math.round(m.getBoundingClientRect().width) + 'x' + Math.round(m.getBoundingClientRect().height) +
            ' pos=' + getComputedStyle(m).position : '', html: (t.querySelector('.entry .expando, .entry .res-expando-box')?.outerHTML || '').replace(/\s+/g, ' ').slice(0, 600) };
      });
      send({ tv: 'redditDiagnose', info });
    } catch (e) { /* */ }
  }

  // ---------- egen uendelig rulling, én side om gangen (Tor 19.12.2026: «litt for mye av det gode») ----------
  // RES sin Never Ending Reddit lastet side etter side, fordi lista krymper når sette innlegg tas bort. Den slås av
  // her (lasteren dens fjernes), og denne henter neste side først når du er nær bunnen, høyst tre på rad.
  // Rullefeltet viser da at du nærmer deg slutten. Tor vil ikke stille noe i RES selv.
  const RES_NER = '#progressIndicator, .NERPageMarker, #NERFail, .neverEndingReddit';
  function stoppResNer() { document.querySelectorAll(RES_NER).forEach((e) => e.remove()); }
  let lasterNeste = false, paaRad = 0, sistLastet = 0, tomme = 0, ferdig = false, antallHentet = 25;
  // Siste id i siden som sist ble hentet. Uten den ble samme side hentet igjen når alt på den var sett (25.12.2026).
  let etter = null;
  function nesteUrl() {
    // Siste innlegg fra Reddits egen liste (ikke de innblandede fra Top) bestemmer «after».
    const egne = [...document.querySelectorAll('#siteTable > .thing.link[data-fullname]:not([data-tv-blandet])')];
    const siste = egne.pop();
    if (!siste && !etter) return null;
    const u = new URL(location.href);
    u.searchParams.set('count', String(antallHentet));
    u.searchParams.set('after', etter || siste.getAttribute('data-fullname'));
    u.searchParams.delete('before');
    return u.href;
  }
  // Etter tre på rad er det pause i to sekunder; så hentes mer når du ruller. Før var det stopp for godt, så lista tok slutt når
  // du hadde sett det meste på tre sider (25.12.2026). Ble alt på siden tatt bort, er det ikke noe å rulle på: da hentes neste
  // av seg selv, høyst ti tomme sider på rad.
  async function nesteSide() {
    if (lasterNeste || ferdig || !ER_LISTE) return;
    stoppResNer();
    const tabell = document.querySelector('#siteTable');
    const siste = [...(tabell?.querySelectorAll(':scope > .thing') || [])].pop();
    if (!tabell || !siste && !etter) return;
    if (siste && siste.getBoundingClientRect().bottom > innerHeight * 2.2) { paaRad = 0; return; }
    if (paaRad >= 3) {
      if (Date.now() - sistLastet < 2000) return;
      paaRad = 0;
    }
    const url = nesteUrl();
    if (!url) return;
    lasterNeste = true; paaRad++; sistLastet = Date.now();
    try {
      const r = await fetch(url, { credentials: 'include' });
      if (!r.ok) return;
      const dok = new DOMParser().parseFromString(await r.text(), 'text/html');
      const nye = [...dok.querySelectorAll('#siteTable > .thing.link[data-fullname]')];
      if (!nye.length) { ferdig = true; return; }
      antallHentet += nye.length;
      etter = nye[nye.length - 1].getAttribute('data-fullname');
      const nav = tabell.querySelector(':scope > .nav-buttons');
      const paaSiden = new Set([...tabell.querySelectorAll('.thing[data-fullname]')].map((e) => e.getAttribute('data-fullname')));
      const lagtInn = [];
      for (const t of nye) {
        if (paaSiden.has(t.getAttribute('data-fullname'))) continue;
        const inn = document.importNode(t, true);
        const skille = document.createElement('div');
        skille.className = 'clearleft';
        if (nav) nav.before(inn, skille); else tabell.append(inn, skille);
        lagtInn.push(inn);
      }
      setTimeout(() => {
        if (lagtInn.some((e) => e.isConnected) && document.documentElement.scrollHeight > innerHeight + 5) { tomme = 0; return; }
        if (++tomme <= 10) { paaRad = 0; nesteSide(); }
      }, 1500); // da er det du har sett, tatt bort
    } catch (e) { /* prøver igjen ved neste rulling */ }
    finally { lasterNeste = false; }
  }
  addEventListener('scroll', () => { if (!lasterNeste) requestAnimationFrame(nesteSide); }, { passive: true });
  let resPlan = 0;
  if (ER_LISTE) new MutationObserver(() => { if (!resPlan) resPlan = requestAnimationFrame(() => { resPlan = 0; stoppResNer(); }); })
    .observe(document.documentElement, { childList: true, subtree: true });

  // ---------- RES sine bilder og videoer: høyst halv skjermhøyde (Tor vil ikke stille det i RES) ----------
  // Settes som bredde på selve bildet, slik RES gjør når du drar, så RES regner plassen riktig og dra-for-å-endre
  // virker videre. Bare én gang per bilde: drar du det større etterpå, får det bli det.
  function resStorrelse() {
    const maks = innerHeight * 0.5;
    document.querySelectorAll('.res-media-independent :is(img.res-image-media, video):not([data-tv-maks])').forEach((m) => {
      const r = m.getBoundingClientRect();
      if (!r.height) return; // ikke lastet ennå
      m.setAttribute('data-tv-maks', '');
      if (r.height <= maks + 2) return;
      m.style.width = Math.round(r.width * maks / r.height) + 'px';
      m.style.maxWidth = 'none';
    });
  }

  // ---------- oppstart ----------
  function start() {
    hentModhash();
    sendKo();
    stil();
    klasser();
    if (!gammelt()) { document.documentElement.classList.remove('tv-rd-venter', 'tv-rd-to'); return; }
    kolonneValg();

    if (valg['tv.reddit.bland'] && /^\/((hot|best|new|rising|top|controversial)\/?)?$/i.test(location.pathname)) besthottoppFane(); // nytt Reddit-utseende: bare utseende-CSS-en (som ikke treffer noe der)
    etter = [...document.querySelectorAll('#siteTable > .thing.link[data-fullname]')].pop()?.getAttribute('data-fullname') || null;
    behandle();
    let raf = 0;
    new MutationObserver(() => { planlegg(); if (!raf) raf = requestAnimationFrame(() => { raf = 0; bilder(); videoer(); artikler(); kortTekst(); murstein(); resStorrelse(); }); }).observe(document.body, { childList: true, subtree: true });
    bilder();
    videoer();
    artikler();
  }
  // Last på nytt = alt er nytt, så start øverst (Tor 19.12.2026). Chrome husket rulleposisjonen, og RES lastet da
  // side etter side for å nå den igjen.
  if (ER_LISTE) {
    try { history.scrollRestoration = 'manual'; } catch (e) { /* */ }
    scrollTo(0, 0);
  }
  // Utseendet settes med en gang (før siden tegnes), fra hurtiglageret.
  stil();
  klasser();
  if (valg['tv.reddit.sett'] && ER_LISTE) {
    document.documentElement.classList.add('tv-rd-venter');
    setTimeout(() => document.documentElement.classList.remove('tv-rd-venter'), 4000); // sikkerhetsnett
  }
  TV.hent(NOKLER).then((v) => {
    Object.assign(valg, v);
    klasser();
    if (!valg['tv.reddit.sett']) document.documentElement.classList.remove('tv-rd-venter');
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start, { once: true });
    else start();
  });
  TV.lytt((n, v) => { if (NOKLER.includes(n)) { valg[n] = v; klasser(); } });
})();
