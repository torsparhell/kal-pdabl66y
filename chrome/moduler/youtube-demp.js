// Roligere forside på YouTube (Tor 29.12.2026). Bare forsiden – søk, kanalsider og abonnementsfeeden er urørt.
//  1. Minste antall visninger: videoer fra kanaler Tor IKKE abonnerer på, vises ikke under grensen (tv.yt.minVisninger).
//  2. Knapp oppe til høyre på miniatyren: skjuler videoen en stund (tv.yt.dempDager). Bare her i nettleseren –
//     YouTube får ikke vite det, så det teller ikke som «Ikke interessert».
// Kortene får attributtet data-tv-borte; youtube-demp.css skjuler dem og tetter hullene.
// Er vi i tvil (ukjent kanal, ukjent tall, abonnementene ikke lest), vises videoen.
(() => {
  // ---------- rene funksjoner (prøves i chrome-tester/) ----------
  const GANGER = { k: 1e3, tusen: 1e3, thousand: 1e3, m: 1e6, mill: 1e6, million: 1e6, millioner: 1e6, b: 1e9, mrd: 1e9, billion: 1e9, milliarder: 1e9 };
  // «376K», «1.2M views», «1,2 mill. visninger», «1 234 visninger», «No views» → tall. null = ikke et tall.
  function tall(tekst) {
    const t = String(tekst || '').replace(/[\s\u00a0\u202f]+/g, ' ').trim().toLowerCase();
    if (/^(no|ingen) /.test(t)) return 0;
    const m = /^(\d[\d., ]*)([a-zæøå]+)?/.exec(t);
    if (!m) return null;
    const gang = GANGER[m[2]];
    const n = gang ? parseFloat(m[1].replace(/ /g, '').replace(',', '.')) * gang : parseInt(m[1].replace(/\D/g, ''), 10);
    return Number.isFinite(n) ? Math.round(n) : null;
  }
  // biter: [[synlig tekst, aria-label], …] fra linja under tittelen. Finner den som handler om visninger (eller seere nå).
  function visninger(biter) {
    for (const [tekst, aria] of biter) {
      if (!/\b(views?|visning(er)?|watching|seere|ser på)\b/i.test(tekst + ' ' + (aria || ''))) continue;
      const n = tall(tekst) ?? tall(aria);
      if (n !== null) return n;
    }
    return null;
  }
  // «/@Navn/videos» → «/@navn», «/channel/UC…» → «UC…»
  function kanalNokkel(sti) {
    let s = String(sti || '');
    try { s = decodeURIComponent(s); } catch { /* bruk den som den er */ }
    const id = /(?:^|\/channel\/)(UC[\w-]{22})/.exec(s);
    if (id) return id[1];
    const h = /^\/(@[^/?#]+|(?:c|user)\/[^/?#]+)/.exec(s);
    return h ? '/' + h[1].toLowerCase() : '';
  }
  // Kanalene på /feed/channels. komplett = false når YouTube har delt lista i flere sider.
  function kanalerFra(html) {
    const m = /ytInitialData\s*=\s*(\{.+?\});\s*<\/script>/s.exec(html);
    if (!m) return null;
    const ut = new Set(); let komplett = true;
    const gaa = (o) => {
      if (!o || typeof o !== 'object') return;
      if (o.continuationItemRenderer) komplett = false;
      const k = o.channelRenderer;
      if (k?.channelId) {
        ut.add(k.channelId);
        const h = kanalNokkel(k.navigationEndpoint?.browseEndpoint?.canonicalBaseUrl);
        if (h) ut.add(h);
      }
      for (const v of Object.values(o)) gaa(v);
    };
    gaa(JSON.parse(m[1]));
    return { nokler: [...ut], komplett };
  }
  globalThis.TV_YT_DEMP = { tall, visninger, kanalNokkel, kanalerFra };

  // ---------- innstillinger og det som er skjult ----------
  const LAGER = 'tv.yt.dempet';   // chrome.storage.local: { videoId: tidspunktet den kommer tilbake (ms) }
  const ABO = 'tv.yt.abo';        // chrome.storage.local: { nokler: [...], tid: ms }
  const TIME = 3600e3;
  const HJEM = 'ytd-browse[page-subtype="home"]';
  const KORT = HJEM + ' ytd-rich-item-renderer';
  const valg = { 'tv.yt.minVisninger': '0', 'tv.yt.dempDager': '0' };
  let dempet = {};
  let abo = null;                 // Set, eller null når vi ikke vet (da skjules ingenting på visninger)
  let klar = false;
  const paaHjem = () => location.pathname === '/';
  const levende = () => !!chrome.runtime?.id; // falsk når utvidelsen er lastet på nytt under en åpen fane

  // ---------- abonnementene ----------
  let aboTid = 0, aboHentes = false, aboPause = 0;
  function guideAbo() { // sidemenyen, via youtube-abo-side.js. Hendelser går rett gjennom, så svaret kommer med en gang.
    let svar = [];
    const ta = (e) => { try { svar = JSON.parse(e.detail); } catch { /* */ } };
    document.addEventListener('tv-yt-abo-svar', ta, { once: true });
    document.dispatchEvent(new CustomEvent('tv-yt-abo-spor'));
    document.removeEventListener('tv-yt-abo-svar', ta);
    return svar.map(kanalNokkel).filter(Boolean);
  }
  async function oppdaterAbo() {
    if (aboHentes || !klar || !paaHjem() || !Number(valg['tv.yt.minVisninger']) || Date.now() < aboPause) return;
    if (abo && Date.now() - aboTid < TIME) return;
    aboHentes = true;
    try {
      const r = await fetch('/feed/channels', { credentials: 'include' });
      if (!r.ok) throw new Error('HTTP ' + r.status);
      const d = kanalerFra(await r.text());
      const guide = guideAbo();
      // Ikke innlogget, eller en delt liste uten sidemeny å fylle på fra: vi vet ikke nok til å skjule noe nytt.
      if (!d || !d.nokler.length || (!d.komplett && !guide.length)) { aboPause = Date.now() + 60e3; return; }
      abo = new Set([...d.nokler, ...guide]);
      aboTid = Date.now();
      chrome.storage.local.set({ [ABO]: { nokler: [...abo], tid: aboTid } });
      planlegg();
    } catch (e) {
      aboPause = Date.now() + 5 * 60e3;
      if (levende()) console.error('[Tors verktøy] YouTube-abonnementer:', e);
    } finally { aboHentes = false; }
  }
  // Abonnerer eller avslutter Tor, hentes lista på nytt neste gang forsiden vises.
  document.addEventListener('click', (e) => {
    if (e.target.closest?.('ytd-subscribe-button-renderer, yt-subscribe-button-view-model, yt-confirm-dialog-renderer')) aboTid = 0;
  }, true);

  // ---------- kortene ----------
  const lenke = (k) => k.querySelector('a[href*="/watch?v="], a[href^="/shorts/"]');
  const idFor = (k) => /(?:[?&]v=|\/shorts\/)([\w-]{11})/.exec(lenke(k)?.getAttribute('href') || '')?.[1] || '';
  function forFaa(k) {
    const grense = Number(valg['tv.yt.minVisninger']);
    if (!grense || !abo) return false;
    const kanaler = [...k.querySelectorAll('a[href^="/@"], a[href^="/channel/"], a[href^="/c/"], a[href^="/user/"]')]
      .map((a) => kanalNokkel(a.getAttribute('href'))).filter(Boolean);
    if (!kanaler.length || kanaler.some((n) => abo.has(n))) return false;
    const biter = [...k.querySelectorAll('yt-content-metadata-view-model span, #metadata-line span')]
      .filter((s) => !s.querySelector('a') && !s.closest('a')).map((s) => [s.textContent, s.getAttribute('aria-label')]);
    const n = visninger(biter);
    return n !== null && n < grense;
  }
  function gjennom() {
    if (!klar || !paaHjem()) { skjulKnapp(); return; }
    const naa = Date.now();
    for (const k of document.querySelectorAll(KORT)) {
      const id = idFor(k); // YouTube gjenbruker kortene til nye videoer, så alt regnes ut på nytt
      const borte = !!id && (dempet[id] > naa || forFaa(k));
      if (k.hasAttribute('data-tv-borte') !== borte) k.toggleAttribute('data-tv-borte', borte);
    }
    if (over && (!over.isConnected || over.hasAttribute('data-tv-borte'))) skjulKnapp(); else if (over) plasser();
    oppdaterAbo();
  }
  let planlagt = false;
  function planlegg() {
    if (planlagt) return;
    planlagt = true;
    requestAnimationFrame(() => { planlagt = false; gjennom(); });
  }

  // ---------- knappen på miniatyren ----------
  // Én knapp som flyttes til kortet musa er over. Den ligger utenfor kortet, fordi YouTubes forhåndsvisning legger seg
  // oppå miniatyren. Står til venstre for lyd- og CC-knappene som forhåndsvisningen har helt i hjørnet.
  let knapp = null, over = null;
  const dager = () => Number(valg['tv.yt.dempDager']);
  const tid = () => (dager() === 7 ? '1 uke' : dager() + ' dager');
  function lagKnapp() {
    knapp = document.createElement('button');
    knapp.className = 'tv-demp';
    knapp.hidden = true;
    const NS = 'http:/' + '/www.w3.org/2000/svg';
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('aria-hidden', 'true');
    const p = document.createElementNS(NS, 'path');
    p.setAttribute('d', 'M3 3l18 18 M10.6 5.1A10 10 0 0 1 12 5c6.5 0 10 7 10 7a17 17 0 0 1-3.3 4.2 M6.6 6.600A16.5 16.5 0 0 0 2 12s3.5 7 10 7a10 10 0 0 0 5.4-1.6 M9.9 9.900a3 3 0 0 0 4.2 4.2');
    svg.append(p);
    knapp.append(svg);
    for (const t of ['mousedown', 'pointerdown', 'mouseup', 'pointerup']) knapp.addEventListener(t, (e) => e.stopPropagation());
    knapp.addEventListener('click', (e) => { e.preventDefault(); e.stopPropagation(); if (over) demp(over); });
    document.body.append(knapp);
  }
  function skjulKnapp() { over = null; if (knapp) knapp.hidden = true; }
  function plasser() {
    const r = over.querySelector('yt-thumbnail-view-model, ytd-thumbnail')?.getBoundingClientRect();
    if (!r || !r.width) { skjulKnapp(); return; }
    knapp.style.left = Math.round(r.right + scrollX - 100) + 'px';
    knapp.style.top = Math.round(r.top + scrollY + 8) + 'px';
    knapp.hidden = false;
  }
  document.addEventListener('pointerover', (e) => {
    if (!klar || !dager() || !paaHjem() || !(e.target instanceof Element)) { if (over) skjulKnapp(); return; }
    if (e.target === knapp || knapp?.contains(e.target) || e.target.closest('ytd-video-preview')) return;
    const k = e.target.closest(KORT);
    if (!k || !idFor(k)) { skjulKnapp(); return; }
    if (k === over) return;
    if (!knapp?.isConnected) lagKnapp();
    knapp.title = 'Skjul i ' + tid();
    knapp.setAttribute('aria-label', knapp.title);
    over = k;
    plasser();
  }, true);

  // Leser lista på nytt før den skrives, så to YouTube-faner ikke sletter hverandres valg.
  async function endre(id, til) {
    if (til) dempet[id] = til; else delete dempet[id];
    planlegg();
    const naa = Date.now();
    const alle = (await chrome.storage.local.get({ [LAGER]: {} }))[LAGER];
    if (til) alle[id] = til; else delete alle[id];
    for (const [v, t] of Object.entries(alle)) if (t <= naa) delete alle[v];
    await chrome.storage.local.set({ [LAGER]: alle });
  }
  async function demp(k) {
    const id = idFor(k);
    if (!id) return;
    skjulKnapp();
    const lagre = async (til) => {
      try { await endre(id, til); return true; } catch (e) {
        TV_FEIL('youtube-demp.lagre', e);
        TV_FEILBANNER({ tjeneste: 'Skjul video', kode: levende() ? TV_FEILKODE(e) : 'last siden på nytt', provIgjen: levende() ? () => lagre(til) : null });
      }
    };
    // Forhåndsvisningen som spilte på kortet, skal ikke bli stående over videoen som hopper inn.
    document.documentElement.classList.add('tv-yt-dempet-naa');
    document.addEventListener('pointermove', () => document.documentElement.classList.remove('tv-yt-dempet-naa'), { once: true });
    const tekst = 'Skjult i ' + tid();
    if (await lagre(Date.now() + dager() * 24 * TIME)) TV_BOBLE(tekst, { knapp: 'Angre', vedKnapp: () => lagre(0) });
  }

  // ---------- start ----------
  Promise.all([TV.hent(Object.keys(valg)), chrome.storage.local.get({ [LAGER]: {}, [ABO]: null })]).then(([v, l]) => {
    Object.assign(valg, v);
    dempet = l[LAGER];
    if (l[ABO]?.nokler?.length) { abo = new Set(l[ABO].nokler); aboTid = l[ABO].tid; }
    klar = true;
    planlegg();
  }).catch((e) => console.error('[Tors verktøy] YouTube-demping:', e));
  chrome.storage.onChanged.addListener((c, omraade) => {
    if (omraade === 'sync') for (const n of Object.keys(valg)) if (c[n]) valg[n] = c[n].newValue ?? TV.STANDARD[n];
    if (omraade === 'local' && c[LAGER]) dempet = c[LAGER].newValue || {};
    if (omraade === 'local' && c[ABO]?.newValue) { abo = new Set(c[ABO].newValue.nokler); aboTid = c[ABO].newValue.tid; }
    planlegg();
  });
  document.addEventListener('yt-navigate-finish', planlegg);
  addEventListener('resize', planlegg);
  new MutationObserver(planlegg).observe(document.documentElement,
    { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ['href'] });
})();
