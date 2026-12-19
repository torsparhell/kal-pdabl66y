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

  const NOKLER = ['tv.reddit.sett', 'tv.reddit.settSek', 'tv.reddit.duplikater', 'tv.reddit.bland',
    'tv.reddit.utenFlair', 'tv.reddit.utenSidefelt'];
  const valg = {};
  const send = (m) => new Promise((ok) => {
    try { chrome.runtime.sendMessage(m, (s) => { void chrome.runtime.lastError; ok(s || {}); }); } catch (e) { ok({}); }
  });

  // Bare lister med innlegg: forsiden, subreddits, multireddits og sorteringene deres. Ikke kommentarsider,
  // brukersider, lagret eller skjult.
  const ER_LISTE = /^\/(r\/[^/]+\/?)?((hot|new|rising|top|best|controversial)\/?)?$/i.test(location.pathname) ||
    /^\/user\/[^/]+\/m\/[^/]+\/?((hot|new|rising|top|controversial)\/?)?$/i.test(location.pathname);
  const ER_FORSIDE = /^\/((hot|best)\/?)?$/i.test(location.pathname);

  // ---------- utseende (CSS) ----------
  const CSS = `
    html.tv-rd-uten-flair .thing.link .linkflairlabel, html.tv-rd-uten-flair .thing.link .flair { display: none !important; }
    html.tv-rd-uten-side .side { display: none !important; }
    html.tv-rd-uten-side .content[role="main"], html.tv-rd-uten-side body > .content { margin-right: 5px !important; }
  `;
  function stil() {
    if (document.getElementById('tv-reddit-stil')) return;
    const s = document.createElement('style');
    s.id = 'tv-reddit-stil';
    s.textContent = CSS;
    (document.head || document.documentElement).appendChild(s);
  }
  function klasser() {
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
    return { id, url: el.getAttribute('data-url') || '', miniatyr: min };
  }

  // ---------- Reddits egen Hide ----------
  let modhash = null;
  async function hentModhash() {
    if (modhash !== null) return modhash;
    try {
      const r = await fetch('/api/me.json', { credentials: 'include' });
      modhash = (await r.json())?.data?.modhash || '';
    } catch (e) { modhash = ''; }
    return modhash;
  }
  const tilHide = new Set();
  let hideTid = null;
  function hide(ider) {
    ider.forEach((i) => tilHide.add(i));
    clearTimeout(hideTid);
    hideTid = setTimeout(sendHide, 4000);
  }
  async function sendHide(kort) {
    if (!tilHide.size) return;
    const uh = await hentModhash();
    if (!uh) { tilHide.clear(); return; } // ikke innlogget
    const ider = [...tilHide];
    tilHide.clear();
    for (let i = 0; i < ider.length; i += 50) {
      const kropp = new URLSearchParams({ id: ider.slice(i, i + 50).join(','), uh });
      fetch('/api/hide', { method: 'POST', credentials: 'include', body: kropp, keepalive: !!kort })
        .then((r) => { if (!r.ok) console.error('[Tors verktøy] Reddit hide svarte ' + r.status); })
        .catch((e) => console.error('[Tors verktøy] Reddit hide feilet', e));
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
      if (r.isIntersecting && r.intersectionRatio >= 0.5) { if (!paaSkjerm.has(r.target)) paaSkjerm.set(r.target, naa); }
      else paaSkjerm.delete(r.target);
    }
  }, { threshold: [0, 0.5] });
  setInterval(() => {
    if (!valg['tv.reddit.sett'] || document.hidden) return;
    const grense = (parseFloat(valg['tv.reddit.settSek']) || 5) * 1000;
    const naa = Date.now();
    for (const [el, fra] of paaSkjerm) {
      if (naa - fra < grense || merket.has(el)) continue;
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
  }, 1000);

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
      const { skjul = [] } = await send({ tv: 'redditSjekk', innlegg });
      const grunn = new Map(skjul.filter((s) => s.grunn === 'sett' || valg['tv.reddit.duplikater']).map((s) => [s.id, s.grunn]));
      const duplikater = [];
      for (const el of nye) {
        const id = el.getAttribute('data-fullname');
        if (!grunn.has(id)) continue;
        if (grunn.get(id) === 'duplikat') duplikater.push(info(el));
        fjern(el);
      }
      if (duplikater.length) { send({ tv: 'redditSett', innlegg: duplikater }); hide(duplikater.map((p) => p.id)); }
    }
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
  async function lagBlandKo() {
    const [top, best] = await Promise.all([hentListe('/top/?t=day&limit=100'), hentListe('/best/?limit=50')]);
    const alle = [];
    for (let i = 0; i < Math.max(top.length, best.length); i++) { if (top[i]) alle.push(top[i]); if (best[i]) alle.push(best[i]); }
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
      if (!blandKo) blandKo = await lagBlandKo();
      const tabell = document.querySelector('#siteTable');
      if (!tabell) return;
      const paaSiden = new Set([...document.querySelectorAll('.thing.link[data-fullname]')].map((e) => e.getAttribute('data-fullname')));
      blandKo = blandKo.filter((el) => !paaSiden.has(el.getAttribute('data-fullname')));
      // Ett innblandet innlegg etter hvert tredje Hot-innlegg som ikke har fått et ennå.
      const hot = [...tabell.querySelectorAll('.thing.link[data-fullname]:not([data-tv-blandet])')].filter((e) => !e.hasAttribute('data-tv-plass'));
      for (let i = 2; i < hot.length && blandKo.length; i += 3) {
        const inn = document.importNode(blandKo.shift(), true);
        inn.setAttribute('data-tv-blandet', '');
        hot[i].setAttribute('data-tv-plass', '');
        hot[i].after(inn);
      }
      hot.forEach((e) => e.setAttribute('data-tv-plass', ''));
    } finally { blander = false; }
  }

  // ---------- oppstart ----------
  function start() {
    stil();
    klasser();
    if (!gammelt()) return; // nytt Reddit-utseende: bare utseende-CSS-en (som ikke treffer noe der)
    behandle();
    new MutationObserver(planlegg).observe(document.body, { childList: true, subtree: true });
  }
  TV.hent(NOKLER).then((v) => {
    Object.assign(valg, v);
    if (document.readyState === 'loading') { stil(); klasser(); document.addEventListener('DOMContentLoaded', start, { once: true }); }
    else start();
  });
  TV.lytt((n, v) => { if (NOKLER.includes(n)) { valg[n] = v; klasser(); } });
})();
