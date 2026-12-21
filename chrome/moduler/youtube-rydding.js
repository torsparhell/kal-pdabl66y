// YouTube-rydding (Tor 15.12.2026): lang lydstyrkelinje, uten Spill på TV og Autoavspilling, uten anbefalte videoer
// til høyre, uten Shorts, uten raden med Custom feed på forsiden, abonnementene lukket i sidemenyen, og en
// popout-knapp (bilde-i-bilde) i spilleren. Hver del har sin bryter på innstillingssiden (kategorien YouTube).
// Selve skjulingen står i youtube-rydding.css; her settes bare klassene på <html>, pluss det CSS ikke kan gjøre.
(() => {
  const DELER = {
    'tv.yt.volum': 'tv-yt-volum',
    'tv.yt.kurve': 'tv-yt-kurve',
    'tv.yt.original': 'tv-yt-original',
    'tv.yt.kvalitet': 'tv-yt-kvalitet',
    'tv.yt.fart': 'tv-yt-fart',
    'tv.yt.utenTv': 'tv-yt-uten-tv',
    'tv.yt.utenAutoplay': 'tv-yt-uten-autoplay',
    'tv.yt.utenAnbefalt': 'tv-yt-uten-anbefalt',
    'tv.yt.utenShorts': 'tv-yt-uten-shorts',
    'tv.yt.utenFeedrad': 'tv-yt-uten-feedrad',
    'tv.yt.aboLukket': 'tv-yt-abo-lukket',
    'tv.yt.popout': 'tv-yt-popout',
  };
  const valg = {};

  function bruk() {
    for (const [n, klasse] of Object.entries(DELER)) document.documentElement.classList.toggle(klasse, !!valg[n]);
    omdirigerShorts();
    pynt();
  }

  // En lenke rett til en Short åpnes som vanlig video.
  function omdirigerShorts() {
    if (!valg['tv.yt.utenShorts']) return;
    const m = /^\/shorts\/([\w-]{11})/.exec(location.pathname);
    if (m) location.replace('/watch?v=' + m[1]);
  }

  // ---------- Abonnementer i sidemenyen ----------
  const PIL = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9l6 6 6-6" fill="none" stroke="currentColor" ' +
    'stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  function aboPil() {
    const hode = document.querySelector('ytd-guide-renderer ytd-guide-collapsible-section-entry-renderer:has(a[href="/feed/subscriptions"])');
    const seksjon = hode?.closest('ytd-guide-section-renderer');
    if (!hode || !seksjon || hode.querySelector('.tv-abo-pil')) return;
    seksjon.classList.add('tv-abo-seksjon');
    const rad = hode.querySelector('#header') || hode;
    rad.classList.add('tv-abo-hode');
    const knapp = document.createElement('button');
    knapp.className = 'tv-abo-pil';
    knapp.innerHTML = PIL;
    const merk = () => {
      const apen = seksjon.classList.contains('tv-abo-apen');
      knapp.setAttribute('aria-label', apen ? 'Skjul abonnementene' : 'Vis abonnementene');
      knapp.setAttribute('aria-expanded', apen ? 'true' : 'false');
      knapp.title = knapp.getAttribute('aria-label');
    };
    knapp.addEventListener('click', (e) => {
      e.preventDefault(); e.stopPropagation();
      seksjon.classList.toggle('tv-abo-apen');
      merk();
    }, true);
    merk();
    rad.appendChild(knapp);
  }

  // ---------- Popout (bilde-i-bilde) ----------
  const POPOUT = '<svg viewBox="0 0 36 36" aria-hidden="true"><path d="M8 11h20v14H8z" fill="none" stroke="#fff" ' +
    'stroke-width="2" stroke-linejoin="round"/><path d="M18 18h8v6h-8z" fill="#fff"/></svg>';
  function popoutKnapp() {
    const spiller = document.querySelector('#movie_player');
    const fullskjerm = spiller?.querySelector('.ytp-right-controls .ytp-fullscreen-button');
    const finnes = spiller?.querySelector('.tv-popout');
    if (!valg['tv.yt.popout'] || !document.pictureInPictureEnabled) { finnes?.remove(); return; }
    if (!fullskjerm || finnes) return;
    const knapp = document.createElement('button');
    knapp.className = 'ytp-button tv-popout';
    knapp.setAttribute('aria-label', 'Popout');
    knapp.title = 'Popout';
    knapp.innerHTML = POPOUT;
    knapp.addEventListener('click', async (e) => {
      e.stopPropagation();
      const video = spiller.querySelector('video');
      try {
        if (document.pictureInPictureElement) await document.exitPictureInPicture();
        else if (video) await video.requestPictureInPicture();
      } catch (er) { console.error('[Tors verktøy] Popout:', er); }
    });
    fullskjerm.before(knapp);
  }

  let planlagt = false;
  function pynt() {
    if (planlagt) return;
    planlagt = true;
    requestAnimationFrame(() => {
      planlagt = false;
      if (valg['tv.yt.aboLukket']) aboPil();
      popoutKnapp();
    });
  }

  chrome.storage.sync.get(Object.fromEntries(Object.keys(DELER).map((n) => [n, TV.STANDARD[n]])), (d) => {
    Object.assign(valg, d);
    bruk();
  });
  chrome.storage.onChanged.addListener((c, omraade) => {
    if (omraade !== 'sync') return;
    let endret = false;
    for (const n of Object.keys(DELER)) if (c[n]) { valg[n] = c[n].newValue ?? TV.STANDARD[n]; endret = true; }
    if (endret) bruk();
  });
  document.addEventListener('yt-navigate-finish', bruk);
  new MutationObserver(pynt).observe(document.documentElement, { childList: true, subtree: true });
})();
