// Kjører på youtube.com: tar imot tekstingen, får den rettet og viser den over videoen.
(() => {
  const { buildCues, findCue, analyzeFix } = globalThis.TekstCore;
  // Tors verktøy: Dark Reader bytter ut chrome.runtime.sendMessage med en som ikke gir svar. Bruk den ekte.
  const sendMelding = globalThis.TV_SEND || chrome.runtime.sendMessage.bind(chrome.runtime);

  const DEFAULTS = {
    enabled: true,
    engine: 'local',
    markFixes: true,
    showOriginal: false,
    autoFallback: true,
  };
  // Claude-nøkkelen leses aldri her på nettsiden – bare i bakgrunnsskriptet, som gjør kallet til Claude.
  // Siden spør bare om det finnes en nøkkel (feilregisteret 21.12.2026). Får vi ikke svar, prøver vi likevel:
  // bakgrunnsskriptet gir da den riktige feilmeldingen.
  const harClaudeNokkel = async () => {
    try { const r = await sendMelding({ type: 'harClaudeNokkel' }); return r ? !!r.har : true; } catch { return true; }
  };
  const CHUNK = { local: 15, nano: 30, claude: 150 };
  const ENGINE_NAME = { local: 'lokal KI', nano: 'Chromes innebygde KI', claude: 'Claude' };

  const S = {
    settings: { ...DEFAULTS },
    videoId: null,
    meta: null,
    track: null, // {lang, kind}
    cues: [],
    fixes: new Map(), // linjenr -> {text, marked, changes}
    terms: [],
    gen: 0,
    engineOverride: null,
    status: { state: 'idle', message: '' },
    lastRendered: null,
    pendingCaptions: null,
    nativeTried: false,
  };

  // ---------- Innstillinger ----------
  const settingsReady = chrome.storage.local.get(Object.keys(DEFAULTS)).then((s) => {
    S.settings = { ...DEFAULTS, ...s };
  });
  chrome.storage.onChanged.addListener((changes, area) => {
    if (area !== 'local') return;
    let rerun = false;
    for (const [k, v] of Object.entries(changes)) {
      if (k in DEFAULTS) {
        S.settings[k] = v.newValue;
        if (k === 'engine' || (k === 'enabled' && v.newValue)) rerun = true;
        // Av: stopp rettingen som går, og slipp den lokale modellen (25.12.2026: den fortsatte i bakgrunnen).
        if (k === 'enabled' && !v.newValue) {
          S.gen++;
          if (engineNow() === 'local') sendMelding({ type: 'unloadLocal' }).catch(() => {});
          setStatus('idle', '');
        }
      }
    }
    S.lastRendered = null;
    if (rerun && S.cues.length) startCorrection();
  });

  // ---------- Hjelpere ----------
  const urlVideoId = () => {
    if (location.pathname !== '/watch') return null;
    return new URLSearchParams(location.search).get('v');
  };
  const player = () => document.getElementById('movie_player');
  const video = () => player()?.querySelector('video.html5-main-video') || document.querySelector('video');
  const ccOn = () => document.querySelector('.ytp-subtitles-button')?.getAttribute('aria-pressed') === 'true';
  const engineNow = () => S.engineOverride || S.settings.engine;

  // Rettingene lagres per video. Bare de 300 nyeste beholdes; bakgrunnsskriptet rydder (bakgrunn.js, ryddLokalt).

  function logError(message) {
    sendMelding({ type: 'logError', where: 'YouTube-side', message, videoId: S.videoId }).catch(() => {});
  }

  function setStatus(state, message, progress) {
    S.status = { state, message, progress };
    showPill();
  }

  function resetForVideo(id) {
    S.gen++;
    S.videoId = id;
    S.meta = null;
    S.track = null;
    S.cues = [];
    S.fixes = new Map();
    S.terms = [];
    S.engineOverride = null;
    S.fallbackReason = null;
    S.lastRendered = null;
    S.nativeTried = false;
    setStatus('idle', '');
  }

  // ---------- Meldinger fra siden (inject.js) ----------
  window.addEventListener('message', (e) => {
    if (e.source !== window || e.data?.source !== 'tekstretter-main') return;
    const d = e.data;
    if (d.type === 'meta') onMeta(d);
    if (d.type === 'captions') onCaptions(d.url, d.text);
  });

  function onMeta(d) {
    const id = urlVideoId();
    if (!id || d.videoId !== id) return;
    if (S.videoId !== id) resetForVideo(id);
    S.meta = d;
    if (S.pendingCaptions) {
      const p = S.pendingCaptions;
      S.pendingCaptions = null;
      onCaptions(p.url, p.text);
    }
  }

  function onCaptions(rawUrl, text) {
    let u;
    try {
      u = new URL(rawUrl, location.href);
    } catch {
      return;
    }
    const v = u.searchParams.get('v');
    const id = urlVideoId();
    if (!id || v !== id) return;
    if (S.videoId !== id) resetForVideo(id);
    if (!S.meta) {
      S.pendingCaptions = { url: rawUrl, text };
      window.postMessage({ source: 'tekstretter-content', type: 'getMeta' }, location.origin);
      return;
    }
    const lang = u.searchParams.get('lang') || '';
    const tlang = u.searchParams.get('tlang');
    if (tlang) {
      // Oversatte undertekster: la YouTube vise dem som vanlig.
      S.track = { lang, kind: 'translated' };
      S.cues = [];
      setStatus('manual', 'Oversatte undertekster rettes ikke – velg originalspråket.');
      return;
    }
    // Automatisk teksting? Sjekk både adressen og listen over spor i videoen.
    const sameLang = (S.meta.tracks || []).filter((t) => t.lang === lang);
    const isAsr = u.searchParams.get('kind') === 'asr' || (sameLang.length > 0 && sameLang.every((t) => t.kind === 'asr'));
    const kind = isAsr ? 'asr' : 'manual';
    if (S.track && S.track.lang === lang && S.track.kind === kind && S.cues.length) return; // samme spor lastet på nytt
    const cues = buildCues(text, !isAsr);
    if (!cues.length) return;
    S.track = { lang, kind };
    S.cues = cues;
    S.fixes = new Map();
    S.terms = [];
    S.lastRendered = null;
    startCorrection();
  }

  // Reserve: hvis spilleren ikke har hentet teksting ennå, prøv å hente det automatiske sporet selv.
  async function tryDirectFetch() {
    if (S.nativeTried || !S.meta || S.cues.length) return;
    S.nativeTried = true;
    const asr = (S.meta.tracks || []).find((t) => t.kind === 'asr');
    if (!asr || !asr.baseUrl) return;
    try {
      const url = asr.baseUrl + (asr.baseUrl.includes('fmt=') ? '' : '&fmt=json3');
      const r = await fetch(url, { credentials: 'include' });
      const text = await r.text();
      if (text.trim()) onCaptions(url, text);
    } catch {}
  }

  // ---------- Retting ----------
  async function startCorrection() {
    const gen = ++S.gen;
    await settingsReady;
    if (gen !== S.gen) return;
    S.fixes = new Map();
    S.terms = [];
    S.lastRendered = null;
    if (!S.settings.enabled || !S.cues.length) return;
    const engine = engineNow();
    if (engine === 'claude' && !(await harClaudeNokkel())) {
      if (gen !== S.gen) return;
      setStatus('error', 'Mangler Claude API-nøkkel – legg den inn i Tekstretter.');
      logError('Mangler Claude API-nøkkel');
      return;
    }
    const n = S.cues.length;
    const key = `fix:${S.videoId}:${S.track.lang}:${S.track.kind}:${engine}`;
    const stored = (await chrome.storage.local.get(key))[key];
    if (gen !== S.gen) return;
    const done = new Set();
    if (stored && stored.n === n) {
      for (const [i, text] of Object.entries(stored.fixes || {})) applyFix(Number(i), text);
      S.terms = stored.terms || [];
      (stored.doneChunks || []).forEach((c) => done.add(c));
    }

    const size = CHUNK[engine] || 60;
    const chunks = [];
    for (let a = 0; a < n; a += size) chunks.push([a, Math.min(n, a + size)]);
    const v = video();
    const cur = Math.max(0, findCue(S.cues, (v?.currentTime || 0) * 1000));
    const first = Math.floor(cur / size);
    const order = chunks.slice(first).concat(chunks.slice(0, first));

    const save = () => {
      const fixes = {};
      for (const [i, f] of S.fixes) fixes[i] = f.text;
      chrome.storage.local.set({
        [key]: { n, fixes, terms: S.terms, doneChunks: [...done], done: done.size === chunks.length, savedAt: Date.now() },
      }).catch((e) => logError('Lagring av rettinger: ' + (e?.message || e)));
    };

    let k = done.size;
    for (const [a, b] of order) {
      if (gen !== S.gen) return;
      if (done.has(a)) continue;
      setStatus('working', `Retter med ${ENGINE_NAME[engine]}`, Math.round((k / chunks.length) * 100));
      const lines = S.cues.slice(a, b).map((c, idx) => ({ i: a + idx, text: c.text }));
      let res;
      try {
        res = await sendMelding({
          type: 'correct',
          engine,
          lang: S.track.lang,
          meta: { videoId: S.videoId, title: S.meta.title, author: S.meta.author, description: S.meta.description, keywords: S.meta.keywords },
          lines,
          terms: S.terms,
        });
      } catch (e) {
        res = { error: 'Utvidelsen ble lastet på nytt – last inn siden igjen.' };
        logError(res.error + ' (' + (e?.message || e) + ')');
      }
      if (gen !== S.gen) return;
      if (!res || res.error) {
        // Lokal KI for treg eller borte: bytt til Claude for resten av videoen.
        if (engine === 'local') sendMelding({ type: 'unloadLocal' }).catch(() => {});
        if (engine === 'local' && (res?.code === 'slow' || res?.code === 'down') && S.settings.autoFallback) {
          const harNokkel = await harClaudeNokkel();
          if (gen !== S.gen) return;
          if (harNokkel) {
            S.engineOverride = 'claude';
            S.fallbackReason = res.code;
            setStatus('working', res.code === 'slow' ? 'Lokal KI er for treg – bytter til Claude' : 'Finner ikke lokal KI – bytter til Claude', 0);
            setTimeout(() => startCorrection(), 1500);
            return;
          }
          setStatus('error', res.error.replace(/\.$/, '') + ' – legg inn en Claude-nøkkel i Tekstretter');
          return;
        }
        setStatus('error', (res?.error || 'Ukjent feil').replace(/\.$/, ''));
        return;
      }
      for (const f of res.fixes || []) if (f.i >= a && f.i < b) applyFix(f.i, f.text);
      for (const t of res.terms || []) if (!S.terms.includes(t)) S.terms.push(t);
      S.terms = S.terms.slice(-80);
      done.add(a);
      k++;
      S.lastRendered = null;
      save();
    }
    if (engine === 'local') sendMelding({ type: 'unloadLocal' }).catch(() => {});
    const count = S.fixes.size;
    const via = S.engineOverride === 'claude' && S.fallbackReason ? ' (med Claude, lokal KI var opptatt)' : '';
    setStatus('done', (count ? `Ferdig – ${count} ${count === 1 ? 'linje' : 'linjer'} rettet` : 'Ferdig – fant ingenting å rette') + via, 100);
  }

  function applyFix(i, text) {
    const cue = S.cues[i];
    if (!cue) return;
    const r = analyzeFix(cue.text, text);
    if (!r) return;
    S.fixes.set(i, { text, marked: r.marked, changes: r.changes });
  }

  // ---------- Visning ----------
  let overlay = null;
  let pill = null;
  let pillTimer = null;

  function ensureEls() {
    const p = player();
    if (!p) return false;
    if (!overlay || !p.contains(overlay)) {
      overlay = document.createElement('div');
      overlay.className = 'tekstretter-overlay';
      p.appendChild(overlay);
      S.lastRendered = null;
    }
    if (!pill || !p.contains(pill)) {
      pill = document.createElement('div');
      pill.className = 'tekstretter-pill';
      p.appendChild(pill);
    }
    return true;
  }

  // Feil vises oransje (aldri rødt, Tors regel) med «Prøv igjen», og står til du trykker eller lukker.
  function showPill() {
    if (!ensureEls()) return;
    const { state, message, progress } = S.status;
    if (!message || state === 'idle' || state === 'manual' || !S.settings.enabled) {
      pill.classList.remove('vis');
      return;
    }
    pill.textContent = state === 'working' && progress != null ? `${message} ${progress} %` : message;
    pill.classList.toggle('feil', state === 'error');
    if (state === 'error') {
      const igjen = document.createElement('button');
      igjen.textContent = 'Prøv igjen';
      igjen.addEventListener('click', (e) => { e.stopPropagation(); S.engineOverride = null; startCorrection(); });
      const lukk = document.createElement('button');
      lukk.textContent = '✕';
      lukk.title = 'Lukk';
      lukk.className = 'x';
      lukk.addEventListener('click', (e) => { e.stopPropagation(); pill.classList.remove('vis'); });
      pill.append(igjen, lukk);
    }
    pill.classList.add('vis');
    clearTimeout(pillTimer);
    if (state === 'done') pillTimer = setTimeout(() => pill.classList.remove('vis'), 4000);
  }

  function render(i) {
    const keyR = `${i}|${S.fixes.has(i)}|${S.settings.markFixes}`;
    if (S.lastRendered === keyR) return;
    S.lastRendered = keyR;
    overlay.textContent = '';
    if (i < 0) {
      overlay.classList.remove('vis');
      return;
    }
    const line = document.createElement('span');
    line.className = 'tekstretter-line';
    const fix = S.fixes.get(i);
    if (fix && S.settings.markFixes) {
      fix.marked.forEach((m, k) => {
        if (k) line.appendChild(document.createTextNode(' '));
        if (m.changed) {
          const mk = document.createElement('mark');
          mk.textContent = m.w;
          line.appendChild(mk);
        } else line.appendChild(document.createTextNode(m.w));
      });
    } else {
      line.textContent = fix ? fix.text : S.cues[i].text;
    }
    overlay.appendChild(line);
    overlay.classList.add('vis');
  }

  // Tegner hvert bilde bare mens tekstingen vises og videoen spiller. Ellers holder en sjekk tre ganger i
  // sekundet (ny video, CC slått på), og ingenting når fanen er skjult (kodegjennomgang 21.12.2026: 60 ganger i
  // sekundet på alle YouTube-faner, også når Tekstretter var av).
  let sistHoyde = 0;
  function steg() {
    const id = urlVideoId();
    if (id !== S.videoId && id) {
      resetForVideo(id);
      window.postMessage({ source: 'tekstretter-content', type: 'getMeta' }, location.origin);
    }
    const p = player();
    if (!p) return false;
    const active = S.settings.enabled && !S.settings.showOriginal && S.cues.length && ccOn() && id;
    if (!active) {
      p.classList.remove('tekstretter-on');
      if (overlay) {
        overlay.classList.remove('vis');
        S.lastRendered = null;
      }
      if (id && S.meta && ccOn() && !S.cues.length && S.settings.enabled) tryDirectFetch();
      return false;
    }
    if (!ensureEls()) return false;
    p.classList.add('tekstretter-on');
    const h = p.clientHeight || 360;
    if (h !== sistHoyde) { sistHoyde = h; overlay.style.fontSize = Math.max(14, Math.round(h * 0.042)) + 'px'; }
    const v = video();
    const ms = (v?.currentTime || 0) * 1000;
    let i = findCue(S.cues, ms);
    if (i >= 0 && ms > S.cues[i].end) i = -1;
    render(i);
    return !!v && !v.paused;
  }
  function tick() {
    let fort = false;
    if (!document.hidden) fort = steg();
    if (fort) requestAnimationFrame(tick);
    else setTimeout(tick, 330);
  }
  tick();

  // ---------- Popup ----------
  chrome.runtime.onMessage.addListener((msg, sender, sendResponse) => {
    if (msg?.type === 'getStatus') {
      const id = urlVideoId();
      let hint = '';
      if (!id) hint = 'Åpne en YouTube-video.';
      else if (S.meta && !(S.meta.tracks || []).some((t) => t.kind === 'asr')) hint = 'Denne videoen har ingen automatisk teksting.';
      else if (!S.cues.length && S.status.state !== 'manual') hint = 'Slå på teksting (CC) i videoen.';
      const changes = [];
      for (const [i, f] of [...S.fixes.entries()].sort((x, y) => x[0] - y[0])) {
        for (const c of f.changes) changes.push({ i, time: S.cues[i]?.start || 0, from: c.from, to: c.to });
      }
      sendResponse({
        videoId: id,
        title: S.meta?.title || '',
        status: S.status,
        hint,
        engine: engineNow(),
        changes,
        hasCues: S.cues.length > 0,
      });
      return false;
    }
    if (msg?.type === 'rerun') {
      (async () => {
        S.engineOverride = msg.engine || null;
        const engine = engineNow();
        if (msg.clearCache && S.videoId && S.track) {
          await chrome.storage.local.remove(`fix:${S.videoId}:${S.track.lang}:${S.track.kind}:${engine}`);
        }
        startCorrection();
      })();
      sendResponse({ ok: true });
      return false;
    }
    if (msg?.type === 'seek') {
      const v = video();
      if (v) v.currentTime = Math.max(0, msg.ms / 1000 - 0.3);
      sendResponse({ ok: true });
      return false;
    }
    return false;
  });
})();
