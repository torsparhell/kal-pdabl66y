// Finere spoling i lange videoer (Tor 18.12.2026, skisse A). Gjelder alle HTML5-spillere (<video>), YouTube viktigst.
// Når musa er over en video på 3 timer eller mer, vises tre merkelapper rett over tidslinja: «Del 1 · 0:00–1:05» osv.
// (tredjedeler av lengden), med små markører der delene møtes. Klikk på en del bretter ut en egen tidslinje for
// bare den delen (tre ganger finere): dra eller klikk setter video.currentTime innenfor delen. Klikk på samme del
// igjen eller Esc lukker. Spillerens egen tidslinje er urørt – alt vårt ligger i et eget lag over videoen.
// Laget ligger inni spillerens beholder (så det virker i fullskjerm) og i en lukket shadow root (så sidens stiler og
// mørk modus ikke rører det). Ingenting her ligger i veien for avspillingen: vi bare lytter og setter currentTime.
(() => {
  const NOKKEL = 'tv.scrubbing.paa';
  const LANG = 3 * 3600;   // sekunder – kortere videoer får ingenting
  const SKJUL_ETTER = 2500; // ms uten musebevegelse før merkelappene går bort (som spillerens egne knapper)
  let paa = true;
  const tilstander = new Map(); // video → tilstand

  const CSS = `
    :host { all: initial; }
    * { box-sizing: border-box; }
    .stabel { position: absolute; display: flex; flex-direction: column; gap: 6px; pointer-events: none;
      font: 12px/1.3 system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; color: #fff;
      opacity: 0; transition: opacity .15s; }
    .stabel.synlig { opacity: 1; }
    .stabel.synlig .del, .stabel.synlig .panel { pointer-events: auto; }
    .rad { position: relative; display: flex; }
    .celle { flex: 1 1 0; display: flex; justify-content: center; min-width: 0; padding: 0 4px; }
    .del { font: inherit; font-weight: 600; color: #fff; background: rgba(28,28,30,.88); border: 1px solid rgba(255,255,255,.18);
      border-radius: 6px; padding: 3px 8px; cursor: pointer; white-space: normal; text-align: center; overflow-wrap: anywhere; }
    .del:hover { background: rgba(58,58,60,.95); }
    .del.valgt { background: #0a84ff; border-color: #0a84ff; }
    .merke { position: absolute; bottom: 0; width: 2px; margin-left: -1px; background: rgba(255,255,255,.9); border-radius: 1px; }
    .panel { display: none; background: #1c1c1e; border: 1px solid #0a84ff; border-radius: 10px; padding: 26px 16px 8px;
      box-shadow: 0 4px 18px rgba(0,0,0,.45); }
    .panel.aapen { display: block; }
    .spor { position: relative; height: 22px; cursor: pointer; touch-action: none; }
    .linje { position: absolute; left: 0; right: 0; top: 9px; height: 4px; border-radius: 2px; background: rgba(255,255,255,.25); }
    .fylt { position: absolute; left: 0; top: 9px; height: 4px; border-radius: 2px; background: #0a84ff; }
    .knott { position: absolute; top: 4px; width: 14px; height: 14px; margin-left: -7px; border-radius: 50%; background: #fff;
      box-shadow: 0 1px 4px rgba(0,0,0,.5); }
    .naa { position: absolute; bottom: 22px; transform: translateX(-50%); font-weight: 600; font-variant-numeric: tabular-nums;
      white-space: nowrap; background: rgba(0,0,0,.55); padding: 1px 6px; border-radius: 4px; pointer-events: none; }
    .bunn { display: grid; grid-template-columns: auto 1fr auto; gap: 8px; align-items: start; margin-top: 4px; }
    .bunn span { font-variant-numeric: tabular-nums; color: rgba(255,255,255,.75); }
    .hjelp { text-align: center; color: rgba(255,255,255,.75); white-space: normal; }
  `;

  // 3:17:00 → «3:17» (merkelapper) eller «3:17:00» (fin tidslinje). Under én time: «5:07».
  function tid(s, sekunder) {
    s = Math.max(0, Math.floor(s));
    const t = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sek = s % 60;
    if (!sekunder) return t + ':' + String(m).padStart(2, '0');
    return t ? t + ':' + String(m).padStart(2, '0') + ':' + String(sek).padStart(2, '0') : m + ':' + String(sek).padStart(2, '0');
  }

  const erLang = (v) => v.isConnected && isFinite(v.duration) && v.duration >= LANG;

  // Spillerens beholder: kjente spillere først, ellers forelderen til videoen.
  const SPILLERE = '.html5-video-player, .video-js, .jwplayer, .plyr, .shaka-video-container';
  const beholder = (v) => v.closest(SPILLERE) || v.parentElement;

  // Hvor den vanlige tidslinja er (sideflate-koordinater): YouTube har sin egen, ellers et anslag nederst i videoen.
  function tidslinje(st) {
    const yt = st.beholder.querySelector('.ytp-progress-bar-container, .ytp-progress-bar');
    if (yt) {
      const r = yt.getBoundingClientRect();
      if (r.width > 50) return { venstre: r.left, bredde: r.width, topp: r.top, bunn: r.bottom };
    }
    // Ukjent spiller: over knapperaden (Chromes egne kontroller er ca. 60 px høye), markørene bare ved merkelappene.
    const r = st.video.getBoundingClientRect();
    return { venstre: r.left + 12, bredde: r.width - 24, topp: r.bottom - 64, bunn: r.bottom - 64 };
  }

  function lag(video) {
    const st = { video, beholder: beholder(video), valgt: -1, drar: null, skjulTimer: 0, hover: false, ramme: 0 };
    const vert = document.createElement('div');
    vert.setAttribute('data-tv-scrubbing', '');
    vert.style.cssText = 'all:initial;position:absolute;left:0;top:0;width:0;height:0;pointer-events:none;z-index:2147483000;';
    const rot = vert.attachShadow({ mode: 'closed' });
    rot.innerHTML = `<style>${CSS}</style>
      <div class="stabel">
        <div class="panel"><div class="spor"><div class="linje"></div><div class="fylt"></div>
          <div class="knott"><span class="naa"></span></div></div>
          <div class="bunn"><span class="start"></span><div class="hjelp"></div><span class="slutt"></span></div></div>
        <div class="rad"></div>
      </div>`;
    Object.assign(st, { vert, rot, stabel: rot.querySelector('.stabel'), rad: rot.querySelector('.rad'), panel: rot.querySelector('.panel'),
      spor: rot.querySelector('.spor'), fylt: rot.querySelector('.fylt'), knott: rot.querySelector('.knott'),
      naa: rot.querySelector('.naa'), start: rot.querySelector('.start'), slutt: rot.querySelector('.slutt'), hjelp: rot.querySelector('.hjelp') });

    // Ingenting vi trykker på skal nå spilleren (YouTube pauser ved klikk i spilleren og bruker tastene).
    for (const t of ['pointerdown', 'pointerup', 'mousedown', 'mouseup', 'click', 'dblclick', 'wheel', 'contextmenu', 'keydown'])
      vert.addEventListener(t, (e) => e.stopPropagation());
    st.stabel.addEventListener('pointerenter', () => { st.hover = true; vis(st); });
    st.stabel.addEventListener('pointerleave', () => { st.hover = false; vis(st); });

    st.rad.addEventListener('mousedown', (e) => e.preventDefault()); // fokus blir i spilleren, så tastene virker som før
    st.rad.addEventListener('click', (e) => {
      const knapp = e.target.closest && e.target.closest('.del');
      if (!knapp) return;
      velg(st, +knapp.dataset.i === st.valgt ? -1 : +knapp.dataset.i);
    });

    st.spor.addEventListener('pointerdown', (e) => {
      if (e.button !== 0) return;
      e.preventDefault();
      st.spor.setPointerCapture(e.pointerId);
      st.drar = e.pointerId;
      spol(st, e.clientX);
    });
    st.spor.addEventListener('pointermove', (e) => { if (st.drar === e.pointerId) spol(st, e.clientX); });
    const slipp = (e) => { if (st.drar === e.pointerId) { st.drar = null; tegnFremdrift(st); } };
    st.spor.addEventListener('pointerup', slipp);
    st.spor.addEventListener('pointercancel', slipp);

    st.beholder.appendChild(vert);
    tegnDeler(st);
    return st;
  }

  function deler(st) {
    const d = st.video.duration, tredjedel = d / 3;
    return [0, 1, 2].map((i) => ({ fra: i * tredjedel, til: i === 2 ? d : (i + 1) * tredjedel }));
  }

  function tegnDeler(st) {
    st.lengde = st.video.duration;
    st.rad.replaceChildren();
    deler(st).forEach((del, i) => {
      const celle = document.createElement('div');
      celle.className = 'celle';
      const b = document.createElement('button');
      b.className = 'del' + (i === st.valgt ? ' valgt' : '');
      b.dataset.i = i;
      b.tabIndex = -1;
      b.textContent = 'Del ' + (i + 1) + ' · ' + tid(del.fra) + '–' + tid(del.til);
      celle.appendChild(b);
      st.rad.appendChild(celle);
    });
    for (const p of [1, 2]) {
      const m = document.createElement('span');
      m.className = 'merke';
      m.style.left = (p * 100 / 3) + '%';
      st.rad.appendChild(m);
    }
    plasser(st);
  }

  // Legger laget over videoen/spilleren og stabelen rett over den vanlige tidslinja.
  function plasser(st) {
    // Laget står i (0,0) av sin forelder med null størrelse, så dets plass på skjermen er nullpunktet.
    const o = st.vert.getBoundingClientRect(), ox = o.left, oy = o.top;
    const tl = tidslinje(st);
    const radH = st.rad.offsetHeight || 22;
    st.stabel.style.left = (tl.venstre - ox) + 'px';
    st.stabel.style.width = Math.max(0, tl.bredde) + 'px';
    // Bunnen av stabelen (merkelappene) står 6 px over tidslinja; markørene går ned til den.
    const bunnAvRad = tl.topp - 6 - oy;
    st.stabel.style.top = (bunnAvRad - st.stabel.offsetHeight) + 'px';
    for (const m of st.rad.querySelectorAll('.merke')) {
      m.style.bottom = -(tl.bunn - tl.topp + 6) + 'px';
      m.style.height = (tl.bunn - tl.topp + 6 + Math.min(8, radH / 2)) + 'px';
    }
  }

  function vis(st, bevegelse) {
    clearTimeout(st.skjulTimer);
    const synlig = bevegelse || st.hover || st.valgt >= 0 || st.drar !== null;
    if (synlig && !st.stabel.classList.contains('synlig')) plasser(st);
    st.stabel.classList.toggle('synlig', synlig);
    if (synlig && st.valgt < 0 && !st.hover) st.skjulTimer = setTimeout(() => vis(st, false), SKJUL_ETTER);
  }

  function velg(st, i) {
    st.valgt = i;
    st.rad.querySelectorAll('.del').forEach((b) => b.classList.toggle('valgt', +b.dataset.i === i));
    st.panel.classList.toggle('aapen', i >= 0);
    cancelAnimationFrame(st.ramme);
    if (i >= 0) {
      const del = deler(st)[i];
      st.start.textContent = tid(del.fra, true);
      st.slutt.textContent = tid(del.til, true);
      st.hjelp.textContent = 'Del ' + (i + 1) + ' · dra for å spole · Esc lukker';
      for (const [, annen] of tilstander) if (annen !== st && annen.valgt >= 0) velg(annen, -1);
      const lop = () => { tegnFremdrift(st); st.ramme = requestAnimationFrame(lop); };
      lop();
    }
    plasser(st);
    vis(st, true);
  }

  function tegnFremdrift(st, t) {
    if (st.valgt < 0) return;
    const del = deler(st)[st.valgt];
    if (t === undefined) t = st.drar !== null && st.dragTid !== undefined ? st.dragTid : st.video.currentTime;
    const andel = Math.min(1, Math.max(0, (t - del.fra) / (del.til - del.fra)));
    const p = (andel * 100) + '%';
    st.fylt.style.width = p;
    st.knott.style.left = p;
    st.naa.textContent = tid(Math.min(Math.max(t, del.fra), del.til), true);
    // Tiden over knotten holdes inne i panelet ved endene.
    const w = st.spor.clientWidth, x = andel * w, halv = (st.naa.offsetWidth || 50) / 2;
    st.naa.style.left = (7 + Math.min(Math.max(x, halv - 14) , w - halv + 14) - x) + 'px';
  }

  function spol(st, klientX) {
    const del = deler(st)[st.valgt];
    if (!del) return;
    const r = st.spor.getBoundingClientRect();
    const andel = Math.min(1, Math.max(0, (klientX - r.left) / r.width));
    const t = Math.min(del.fra + andel * (del.til - del.fra), st.video.duration - 0.5);
    st.dragTid = t;
    tegnFremdrift(st, t);
    st.video.currentTime = t;
  }

  function fjern(st) {
    cancelAnimationFrame(st.ramme);
    clearTimeout(st.skjulTimer);
    st.vert.remove();
    tilstander.delete(st.video);
  }

  // Ny video, ny lengde (YouTube bytter video i samme element) eller ikke lenger lang: tegn på nytt eller fjern.
  function sjekk(video) {
    let st = tilstander.get(video);
    if (!paa || !erLang(video)) { if (st) fjern(st); return; }
    if (st && (beholder(video) !== st.beholder || !st.vert.isConnected)) { fjern(st); st = null; }
    if (!st) { st = lag(video); tilstander.set(video, st); return; }
    const endring = Math.abs(st.lengde - video.duration);
    // Direktesendinger vokser hele tiden: den åpne tidslinja skal ikke lukkes for det (ko-chrome-08)
    if (st.valgt >= 0 && endring < 60) return;
    if (endring > 0.5) { if (st.valgt >= 0) velg(st, -1); tegnDeler(st); }
  }

  const sjekkAlle = () => {
    for (const v of document.querySelectorAll('video')) sjekk(v);
    for (const [v, st] of tilstander) if (!v.isConnected) fjern(st);
  };

  // Medie-hendelser bobler ikke, så vi lytter i fangstfasen for alle videoer på siden.
  for (const t of ['loadedmetadata', 'durationchange', 'emptied'])
    document.addEventListener(t, (e) => { if (e.target instanceof HTMLVideoElement) sjekk(e.target); }, true);
  document.addEventListener('yt-navigate-finish', () => { sjekkAlle(); setTimeout(sjekkAlle, 800); });
  document.addEventListener('fullscreenchange', () => setTimeout(() => { for (const [, st] of tilstander) plasser(st); }, 50));
  window.addEventListener('resize', () => { for (const [, st] of tilstander) plasser(st); });

  // Musa over en lang video viser merkelappene. Sjekkes høyst én gang per bilde.
  let venter = false, sistX = 0, sistY = 0;
  document.addEventListener('pointermove', (e) => {
    if (!tilstander.size) return;
    sistX = e.clientX; sistY = e.clientY;
    if (venter) return;
    venter = true;
    requestAnimationFrame(() => {
      venter = false;
      for (const [v, st] of tilstander) {
        // Kjent spiller: hele spilleren (knappene kan ligge utenfor bildet i fullskjerm). Ellers selve videoen.
        const r = (st.beholder.matches(SPILLERE) ? st.beholder : v).getBoundingClientRect();
        if (sistX >= r.left && sistX <= r.right && sistY >= r.top && sistY <= r.bottom) { plasser(st); vis(st, true); }
      }
    });
  }, { capture: true, passive: true });

  // Esc lukker den fine tidslinja.
  window.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    for (const [, st] of tilstander) if (st.valgt >= 0) { velg(st, -1); e.stopPropagation(); }
  }, true);

  chrome.storage.sync.get({ [NOKKEL]: true }, (d) => { paa = !!d[NOKKEL]; sjekkAlle(); });
  chrome.storage.onChanged.addListener((c, o) => {
    if (o !== 'sync' || !c[NOKKEL]) return;
    paa = c[NOKKEL].newValue !== false;
    sjekkAlle();
  });
  setInterval(() => { if (paa) sjekkAlle(); }, 2000);
})();
