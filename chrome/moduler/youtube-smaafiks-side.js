// Tre små YouTube-fikser (Tor 21.12.2026, «kjente irritasjoner» 1–3). Kjører i sidens verden (world MAIN),
// fordi spillerens funksjoner bare finnes der. Av/på: klasser på <html> fra youtube-rydding.js.
//  tv-yt-original – originalt lydspor (ikke KI-dubbing) og originale titler (ikke maskinoversatte)
//  tv-yt-kvalitet – høyeste kvalitet i stedet for «Auto»
//  tv-yt-fart     – avspillingsfarten huskes per kanal
(() => {
  const paa = (k) => document.documentElement.classList.contains(k);
  const spiller = () => document.querySelector('#movie_player');
  const videoId = () => { try { return spiller()?.getVideoData?.()?.video_id || ''; } catch { return ''; } };

  // ---------- 1a. Originalt lydspor ----------
  function originalLyd(s) {
    const spor = s.getAvailableAudioTracks?.() || [];
    if (spor.length < 2) return;
    const navn = (t) => {
      try { return String(t.getLanguageInfo?.()?.getName?.() || t.displayName || t.name || t.toString?.() || ''); }
      catch { return ''; }
    };
    const orig = spor.find((t) => /original|opprinnelig/i.test(navn(t)));
    if (!orig) return;
    const naa = s.getAudioTrack?.();
    if (naa && navn(naa) === navn(orig)) return;
    s.setAudioTrack(orig);
  }

  // ---------- 1b. Originale titler ----------
  // oEmbed gir alltid opplasterens egen tittel. Ett nettkall per video, så det spares på dem (feilregisteret
  // 21.12.2026: før ble det hentet for hver video i alle lister mens Tor rullet):
  //  - bare for videoer som faktisk synes på skjermen (IntersectionObserver), ikke hele lista
  //  - høyst fire om gangen; har videoen rullet ut av syne før det ble dens tur, hentes den ikke
  //  - titlene huskes per video-id i YouTubes localStorage (de 400 sist hentede), så samme video ikke hentes igjen
  const TITTELNOKKEL = 'tv-yt-titler';
  const TITTELTAK = 400;
  const titler = new Map(); // id → tittel | null (fantes ikke) | Promise (hentes nå)
  try {
    for (const [id, t] of Object.entries(JSON.parse(localStorage.getItem(TITTELNOKKEL) || '{}'))) {
      if (typeof t === 'string') titler.set(id, t);
    }
  } catch {}
  let lagreTimer = 0;
  function lagreTitler() {
    clearTimeout(lagreTimer);
    lagreTimer = setTimeout(() => {
      // Map husker rekkefølgen: de eldste først. Hold lista kort, også i minnet.
      for (const id of [...titler.keys()].slice(0, Math.max(0, titler.size - TITTELTAK))) {
        if (!(titler.get(id) instanceof Promise)) titler.delete(id);
      }
      const ut = {};
      for (const [id, t] of titler) if (typeof t === 'string') ut[id] = t;
      try { localStorage.setItem(TITTELNOKKEL, JSON.stringify(ut)); } catch {}
    }, 2000);
  }
  const HOPPET_OVER = Symbol('hoppet over');
  let pauseTil = 0; // YouTube svarte ikke: vent et minutt før neste forsøk
  let aktive = 0; const ko = [];
  // aktuell() spørres når det blir videoens tur: er den ikke lenger på skjermen, brukes ikke nettkallet.
  function hentTittel(id, aktuell) {
    if (titler.has(id)) return Promise.resolve(titler.get(id));
    if (Date.now() < pauseTil) return Promise.resolve(HOPPET_OVER);
    const p = new Promise((ok) => {
      const kjor = () => {
        if ((aktuell && !aktuell()) || Date.now() < pauseTil) { ok(HOPPET_OVER); ko.shift()?.(); return; }
        aktive++;
        fetch('/oembed?format=json&url=' + encodeURIComponent('https:/' + '/www.youtube.com/watch?v=' + id))
          .then((r) => {
            // Uten nett, for mange kall eller feil hos YouTube: prøv igjen senere. Før ble svaret husket som «finnes
            // ikke», og tittelen forble oversatt til fanen ble lastet på nytt (ko-chrome-02).
            if (r.status === 429 || r.status >= 500) throw new Error('HTTP ' + r.status);
            return r.ok ? r.json() : null;
          }).then((d) => ok(d?.title || null)).catch(() => { pauseTil = Date.now() + 60e3; ok(HOPPET_OVER); })
          .finally(() => { aktive--; ko.shift()?.(); });
      };
      if (aktive < 4) kjor(); else ko.push(kjor);
    });
    titler.set(id, p);
    p.then((t) => {
      if (t === HOPPET_OVER) { titler.delete(id); return; } // prøves igjen når videoen synes på nytt
      titler.set(id, t);
      if (t) lagreTitler();
    });
    return p;
  }
  const idFra = (href) => /[?&]v=([\w-]{11})/.exec(href || '')?.[1] || /\/shorts\/([\w-]{11})/.exec(href || '')?.[1];

  function skrivTittel(el, t) {
    const tekst = el.querySelector('span') || el;
    if (tekst.textContent.trim() !== t) { tekst.textContent = t; el.title = t; }
  }
  async function rettTittel(el, id, aktuell) {
    if (!id) return;
    if (el.dataset.tvOrig === id) { // allerede hentet – YouTube kan ha skrevet sin tittel tilbake
      const t = titler.get(id);
      if (typeof t === 'string') skrivTittel(el, t);
      return;
    }
    el.dataset.tvOrig = id;
    const t = await hentTittel(id, aktuell);
    if (t === HOPPET_OVER) { if (el.dataset.tvOrig === id) delete el.dataset.tvOrig; return; }
    if (t && el.isConnected && el.dataset.tvOrig === id) skrivTittel(el, t);
  }

  // Lenkene i lister: hentes først når de synes (med litt margin, så tittelen er på plass når du ruller dit).
  const synlige = new WeakSet();
  const fulgt = new WeakSet();
  const lenkeId = (a) => idFra(a.getAttribute('href'));
  const rettLenke = (a) => rettTittel(a, lenkeId(a), () => a.isConnected && synlige.has(a) && paa('tv-yt-original'));
  const ser = typeof IntersectionObserver === 'function' ? new IntersectionObserver((rader) => {
    for (const r of rader) {
      if (r.isIntersecting) { synlige.add(r.target); if (paa('tv-yt-original')) rettLenke(r.target); }
      else synlige.delete(r.target);
    }
  }, { rootMargin: '300px 0px' }) : null;

  // Skrives bare når den er en annen: å sette samme tittel på nytt regnes også som en endring i siden, og da kjørte
  // alt her om igjen for hvert bilde (60 ganger i sekundet) så lenge en video var åpen (ko-chrome-01).
  function fanetittel(t) {
    const antall = /^\(\d+\) /.exec(document.title)?.[0] || ''; // «(3) » = varsler, det skal YouTube få vise
    const ny = antall + t + ' - YouTube';
    if (document.title !== ny) document.title = ny;
  }

  function originalTitler() {
    // Videosiden
    const h1 = document.querySelector('ytd-watch-metadata #title h1 yt-formatted-string, ytd-watch-metadata h1');
    const id = new URLSearchParams(location.search).get('v');
    if (h1 && id && location.pathname === '/watch') {
      rettTittel(h1, id).then(() => { const t = titler.get(id); if (typeof t === 'string') fanetittel(t); });
    }
    // Lister og anbefalinger (gammel og ny utforming)
    for (const a of document.querySelectorAll('a#video-title, a#video-title-link, a.yt-lockup-metadata-view-model__title, a.yt-lockup-metadata-view-model-wiz__title')) {
      const vid = lenkeId(a);
      if (!vid) continue;
      if (typeof titler.get(vid) === 'string') { a.dataset.tvOrig = vid; skrivTittel(a, titler.get(vid)); continue; } // kjent: ingen nettkall
      if (!ser) { rettTittel(a, vid); continue; }
      if (!fulgt.has(a)) { fulgt.add(a); ser.observe(a); }
      else if (synlige.has(a)) rettLenke(a); // YouTube gjenbruker rader: samme lenke, ny video
    }
  }

  // ---------- 2. Høyeste kvalitet ----------
  function besteKvalitet(s) {
    const niv = (s.getAvailableQualityLevels?.() || []).filter((q) => q !== 'auto');
    if (!niv.length) return;
    if (s.getPlaybackQuality?.() === niv[0] && s.getPreferredQuality?.() !== 'auto') return;
    s.setPlaybackQualityRange?.(niv[0], niv[0]);
    s.setPlaybackQuality?.(niv[0]);
  }

  // ---------- 3. Fart per kanal ----------
  const FARTNOKKEL = 'tv-yt-fart-per-kanal';
  const farter = () => { try { return JSON.parse(localStorage.getItem(FARTNOKKEL) || '{}'); } catch { return {}; } };
  const kanal = (s) => {
    try { return s.getPlayerResponse?.()?.videoDetails?.channelId || s.getVideoData?.()?.author || ''; } catch { return ''; }
  };
  let stilleTil = 0; // ignorer fartsendringer mens YouTube laster ny video
  // En kanal uten lagret fart skal gå i vanlig fart (1×). YouTube beholder selv farten fra forrige video,
  // så uten dette arvet neste kanal farten til den forrige (feilregisteret 21.12.2026).
  function settFart(s) {
    const k = kanal(s); if (!k) return;
    const f = farter()[k] || 1;
    if (s.getPlaybackRate?.() !== f) s.setPlaybackRate(f);
  }
  document.addEventListener('ratechange', (e) => {
    if (!paa('tv-yt-fart') || Date.now() < stilleTil || !(e.target instanceof HTMLVideoElement)) return;
    const s = spiller(); if (!s || !s.contains(e.target)) return;
    if (s.classList.contains('ad-showing')) return; // reklame går alltid i 1×: ikke glem kanalens fart
    const k = kanal(s); if (!k) return;
    const alle = farter();
    if (e.target.playbackRate === 1) delete alle[k]; else alle[k] = e.target.playbackRate;
    try { localStorage.setItem(FARTNOKKEL, JSON.stringify(alle)); } catch {}
  }, true);

  // ---------- felles: ny video ----------
  let sistId = '';
  function nyVideo() {
    const s = spiller(); const id = videoId();
    if (!s || !id || id === sistId) return;
    sistId = id;
    stilleTil = Date.now() + 2500;
    // Spilleren trenger et øyeblikk før spor og kvaliteter er klare.
    for (const ms of [300, 1200, 2500]) setTimeout(() => {
      try {
        if (paa('tv-yt-original')) originalLyd(s);
        if (paa('tv-yt-kvalitet')) besteKvalitet(s);
        if (paa('tv-yt-fart')) settFart(s);
      } catch (e) { console.error('[Tors verktøy] YouTube-fiks:', e); }
    }, ms);
  }

  let planlagt = false;
  new MutationObserver(() => {
    if (planlagt) return; planlagt = true;
    requestAnimationFrame(() => {
      planlagt = false;
      nyVideo();
      if (paa('tv-yt-original')) originalTitler();
    });
  }).observe(document.documentElement, { childList: true, subtree: true });
  document.addEventListener('yt-navigate-finish', () => { sistId = ''; setTimeout(nyVideo, 100); });
})();
