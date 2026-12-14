// YouTube Premiums «Hopp fremover» (Jump ahead) – leser hoppene YouTube selv har regnet ut (Tor 14.12.2026).
// Kjører i sidens egen verden (world MAIN), fordi dataene ligger i YouTubes egne variabler og svar.
// Sender { videoId, deler: [{ fra, til }] } i sekunder til moduler/sponsor.js med window.postMessage.
// Formen på dataene (timelyActions → timelyActionViewModel → startTimeMilliseconds og en
// seekToVideoTimestampCommand med offsetFromVideoStartMilliseconds) er YouTubes og kan endre seg.
(() => {
  const MERKE = 'tv-hopp-frem';

  function finnAlle(obj, nokkel, ut, dybde, sett) {
    if (!obj || typeof obj !== 'object' || dybde > 40 || sett.has(obj)) return;
    sett.add(obj);
    if (Array.isArray(obj)) { for (const x of obj) finnAlle(x, nokkel, ut, dybde + 1, sett); return; }
    for (const [k, v] of Object.entries(obj)) {
      if (k === nokkel) ut.push(v);
      else if (v && typeof v === 'object') finnAlle(v, nokkel, ut, dybde + 1, sett);
    }
  }

  // Hvor hoppet lander. onTap kan ha flere kommandoer; vi tar den første som er et hopp i videoen.
  function maal(onTap) {
    if (!onTap) return null;
    const lister = [onTap.serialCommand?.commands, onTap.commandExecutorCommand?.commands];
    for (const liste of lister) {
      for (const k of liste || []) {
        const s = k?.innertubeCommand?.seekToVideoTimestampCommand || k?.seekToVideoTimestampCommand;
        const ms = parseInt(s?.offsetFromVideoStartMilliseconds, 10);
        if (ms > 0) return ms;
      }
    }
    const s = onTap.innertubeCommand?.seekToVideoTimestampCommand || onTap.seekToVideoTimestampCommand;
    const ms = parseInt(s?.offsetFromVideoStartMilliseconds, 10);
    return ms > 0 ? ms : null;
  }

  function hopp(data) {
    const lister = [];
    finnAlle(data, 'timelyActions', lister, 0, new WeakSet());
    const deler = [];
    for (const liste of lister) {
      for (const a of Array.isArray(liste) ? liste : []) {
        const vm = a?.timelyActionViewModel;
        const fra = parseInt(vm?.startTimeMilliseconds ?? vm?.startTimeMs, 10);
        const til = maal(vm?.rendererContext?.commandContext?.onTap);
        if (!(fra >= 0) || !til || til - fra < 1000 || til - fra > 900000) continue;
        deler.push({ fra: fra / 1000, til: til / 1000 });
      }
    }
    return deler;
  }

  const videoIdFra = (d) =>
    d?.videoDetails?.videoId || d?.currentVideoEndpoint?.watchEndpoint?.videoId ||
    d?.playerResponse?.videoDetails?.videoId || null;

  function send(data) {
    const videoId = videoIdFra(data);
    if (!videoId) return;
    const deler = hopp(data);
    if (deler.length) window.postMessage({ [MERKE]: { videoId, deler } }, location.origin);
  }

  function lesGlobale() {
    try { send(window.ytInitialPlayerResponse); } catch (e) { /* ikke lastet ennå */ }
    try { send(window.ytInitialData); } catch (e) { /* ikke lastet ennå */ }
    try { send(document.querySelector('#movie_player')?.getPlayerResponse?.()); } catch (e) { /* ingen spiller */ }
  }

  // YouTube henter data for neste video med fetch når du bytter video uten å laste siden på nytt.
  const ekteFetch = window.fetch;
  window.fetch = async function (...arg) {
    const svar = await ekteFetch.apply(this, arg);
    try {
      const url = String(arg[0]?.url || arg[0] || '');
      if (/\/youtubei\/v1\/(next|player)\b/.test(url)) svar.clone().json().then(send, () => {});
    } catch (e) { /* aldri stopp YouTube */ }
    return svar;
  };

  document.addEventListener('yt-page-data-fetched', (e) => {
    try { send(e.detail?.pageData?.response); send(e.detail?.pageData?.playerResponse); } catch (er) { /* annen form */ }
  });
  document.addEventListener('yt-navigate-finish', () => setTimeout(lesGlobale, 500));
  // Sponsor.js spør når den er klar (den lastes etter denne).
  window.addEventListener('message', (e) => {
    if (e.source === window && e.data && e.data['tv-hopp-frem-spor']) lesGlobale();
  });
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', lesGlobale, { once: true });
  else lesGlobale();
})();
