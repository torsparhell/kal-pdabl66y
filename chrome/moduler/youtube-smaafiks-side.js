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
  // oEmbed gir alltid opplasterens egen tittel. Hentes én gang per video, høyst fire om gangen.
  const titler = new Map(); // id → tittel | Promise
  let aktive = 0; const ko = [];
  function hentTittel(id) {
    if (titler.has(id)) return titler.get(id);
    const p = new Promise((ok) => {
      const kjor = () => {
        aktive++;
        fetch('/oembed?format=json&url=' + encodeURIComponent('https:/' + '/www.youtube.com/watch?v=' + id))
          .then((r) => (r.ok ? r.json() : null)).then((d) => ok(d?.title || null)).catch(() => ok(null))
          .finally(() => { aktive--; ko.shift()?.(); });
      };
      if (aktive < 4) kjor(); else ko.push(kjor);
    });
    titler.set(id, p);
    p.then((t) => titler.set(id, t));
    return p;
  }
  const idFra = (href) => /[?&]v=([\w-]{11})/.exec(href || '')?.[1] || /\/shorts\/([\w-]{11})/.exec(href || '')?.[1];

  function skrivTittel(el, t) {
    const tekst = el.querySelector('span') || el;
    if (tekst.textContent.trim() !== t) { tekst.textContent = t; el.title = t; }
  }
  async function rettTittel(el, id) {
    if (!id) return;
    if (el.dataset.tvOrig === id) { // allerede hentet – YouTube kan ha skrevet sin tittel tilbake
      const t = titler.get(id);
      if (typeof t === 'string') skrivTittel(el, t);
      return;
    }
    el.dataset.tvOrig = id;
    const t = await hentTittel(id);
    if (t && el.isConnected && el.dataset.tvOrig === id) skrivTittel(el, t);
  }

  function originalTitler() {
    // Videosiden
    const h1 = document.querySelector('ytd-watch-metadata #title h1 yt-formatted-string, ytd-watch-metadata h1');
    const id = new URLSearchParams(location.search).get('v');
    if (h1 && id && location.pathname === '/watch') {
      rettTittel(h1, id).then(() => { const t = titler.get(id); if (typeof t === 'string') document.title = t + ' - YouTube'; });
    }
    // Lister og anbefalinger (gammel og ny utforming)
    for (const a of document.querySelectorAll('a#video-title, a#video-title-link, a.yt-lockup-metadata-view-model__title, a.yt-lockup-metadata-view-model-wiz__title')) {
      rettTittel(a, idFra(a.getAttribute('href')));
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
  function settFart(s) {
    const k = kanal(s); if (!k) return;
    const f = farter()[k];
    if (f && s.getPlaybackRate?.() !== f) s.setPlaybackRate(f);
  }
  document.addEventListener('ratechange', (e) => {
    if (!paa('tv-yt-fart') || Date.now() < stilleTil || !(e.target instanceof HTMLVideoElement)) return;
    const s = spiller(); if (!s || !s.contains(e.target)) return;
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
