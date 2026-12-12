// Kjører inne i selve YouTube-siden («MAIN world»).
// Fanger opp tekstingen som spilleren selv laster ned, og leser videoinfo (tittel, kanal, beskrivelse).
(() => {
  if (window.__tekstretterInjected) return;
  window.__tekstretterInjected = true;

  const SRC = 'tekstretter-main';
  const post = (type, data) => window.postMessage({ source: SRC, type, ...data }, location.origin);
  const isTimedText = (u) => typeof u === 'string' && u.includes('/api/timedtext');

  // --- fetch ---
  const origFetch = window.fetch;
  window.fetch = function (input, init) {
    let url = '';
    try {
      url = typeof input === 'string' ? input : (input && input.url) || String(input);
    } catch {}
    const p = origFetch.apply(this, arguments);
    if (isTimedText(url)) {
      p.then((r) => r.clone().text())
        .then((text) => post('captions', { url, text }))
        .catch(() => {});
    }
    return p;
  };

  // --- XMLHttpRequest ---
  const origOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (method, url) {
    try {
      this.__tekstretterUrl = String(url);
    } catch {}
    return origOpen.apply(this, arguments);
  };
  const origSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.send = function () {
    if (isTimedText(this.__tekstretterUrl)) {
      this.addEventListener('load', () => {
        try {
          let text;
          if (this.responseType === '' || this.responseType === 'text') text = this.responseText;
          else if (typeof this.response === 'string') text = this.response;
          else text = JSON.stringify(this.response);
          post('captions', { url: this.responseURL || this.__tekstretterUrl, text });
        } catch {}
      });
    }
    return origSend.apply(this, arguments);
  };

  // --- Videoinfo ---
  function currentVideoId() {
    try {
      return new URL(location.href).searchParams.get('v');
    } catch {
      return null;
    }
  }

  function readMeta() {
    const want = currentVideoId();
    if (!want) return false;
    let pr = null;
    try {
      const player = document.getElementById('movie_player');
      if (player && typeof player.getPlayerResponse === 'function') pr = player.getPlayerResponse();
    } catch {}
    if (!pr || pr.videoDetails?.videoId !== want) pr = window.ytInitialPlayerResponse;
    if (!pr || !pr.videoDetails || pr.videoDetails.videoId !== want) return false;
    const vd = pr.videoDetails;
    const list = pr.captions?.playerCaptionsTracklistRenderer?.captionTracks || [];
    const tracks = list.map((t) => ({
      baseUrl: t.baseUrl,
      lang: t.languageCode,
      kind: t.kind || '',
      name: t.name?.simpleText || (t.name?.runs || []).map((r) => r.text).join('') || '',
    }));
    post('meta', {
      videoId: vd.videoId,
      title: vd.title || '',
      author: vd.author || '',
      description: vd.shortDescription || '',
      keywords: vd.keywords || [],
      tracks,
    });
    return true;
  }

  let tries = 0;
  let timer = null;
  function scheduleMeta() {
    tries = 0;
    clearInterval(timer);
    timer = setInterval(() => {
      if (readMeta() || ++tries > 40) clearInterval(timer);
    }, 250);
  }

  document.addEventListener('yt-navigate-finish', scheduleMeta);
  document.addEventListener('yt-player-updated', scheduleMeta);
  window.addEventListener('message', (e) => {
    if (e.source === window && e.data?.source === 'tekstretter-content' && e.data.type === 'getMeta') scheduleMeta();
  });
  scheduleMeta();
})();
