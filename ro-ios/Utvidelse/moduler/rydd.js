// Rydder siden etter bryterne i appen: nyhetsbrev og mas, innloggingsbokser, plagsom reklame og animasjoner,
// Shorts og Reels, ting Tor har fjernet selv («Fjern noe på siden») og endeløs rulling.
// Alt skjules med ett stilark (ro-rydd) som skrives på nytt når innstillingene endres. Pauset nettsted = ingenting.
(() => {
  if (window.top !== window || !(document.documentElement instanceof HTMLHtmlElement)) return;
  const side = RO.nettsted(location.hostname);
  const vert = location.hostname.replace(/^www\./, '');
  const SKJUL = '{display:none!important}\n';
  let innst = RO.STANDARD;
  let masVelgere = null;
  let stil = null;

  // ---------- faste velgere ----------
  const REKLAME = [
    'ins.adsbygoogle', 'iframe[id^="google_ads_iframe"]', '[id^="div-gpt-ad"]', '[id^="google_ads_"]',
    'iframe[src*="doubleclick.net"]', 'iframe[src*="googlesyndication.com"]', '[data-google-query-id]',
    '.adsbygoogle', '.ad-slot', '.ad-container', '.ad-wrapper', '.advertisement', '.advert', '.ad-banner',
    '[data-ad-slot]', '[data-adunit]', '[data-ad-unit]', '[aria-label="Annonse"]', '[aria-label="Advertisement"]',
    '.taboola', '[id^="taboola-"]', '.OUTBRAIN', '[data-widget-id^="AR_"]', '#taboola-below-article-thumbnails',
    'amp-ad', 'amp-embed[type="taboola"]', '.teads-inread', '[id^="adnami"]', '.adnami-container',
    '[id^="ad-takeover"]', '[class^="ad-takeover"]', '.sticky-ad', '.ad-sticky', '[class*="StickyAd"]',
  ];
  const INNLOGGING = [
    '#credential_picker_container', '#credential_picker_iframe', 'iframe[src*="accounts.google.com/gsi/"]',
    '#g_id_onload', '.g_id_signin', '[data-testid="sheetDialog"]:has(a[href*="/login"])',
  ];
  // Shorts og Reels per nettsted (mobil- og vanlig utgave).
  const KORTVIDEO = {
    'youtube.com': [
      'ytm-reel-shelf-renderer', 'ytm-shorts-lockup-view-model', 'ytm-shorts-lockup-view-model-v2',
      'ytd-reel-shelf-renderer', 'ytd-rich-shelf-renderer[is-shorts]', 'ytm-rich-section-renderer:has(ytm-shorts-lockup-view-model)',
      'ytm-rich-section-renderer:has(ytm-reel-shelf-renderer)', 'grid-shelf-view-model:has(ytm-shorts-lockup-view-model)',
      'ytm-pivot-bar-item-renderer:has(.pivot-shorts)', 'ytd-guide-entry-renderer:has(a[title="Shorts"])',
      'ytd-mini-guide-entry-renderer[aria-label="Shorts"]', 'ytm-video-with-context-renderer:has(a[href^="/shorts/"])',
      'ytm-rich-item-renderer:has(a[href^="/shorts/"])', 'ytd-rich-item-renderer:has(a[href^="/shorts/"])',
      'ytd-video-renderer:has(a[href^="/shorts/"])', 'yt-chip-cloud-chip-renderer:has([title="Shorts"])',
    ],
    'instagram.com': ['a[href="/reels/"]', 'a[href^="/reels/"]', 'div:has(> a[href^="/reel/"])'],
    'facebook.com': ['a[href*="/reel/"]', '[aria-label="Reels"]', 'div[data-pagelet*="Reels"]'],
  };
  const kortvideoSted = Object.keys(KORTVIDEO).find((s) => vert === s || vert.endsWith('.' + s));

  function lagStil() {
    const pauset = RO.pauset(innst, side);
    const deler = [];
    if (!pauset) {
      if (innst.mas && masVelgere) deler.push(...masVelgere);
      if (innst.innlogging) deler.push(...INNLOGGING);
      if (innst.reklame) deler.push(...REKLAME, 'marquee');
      if (innst.kortvideo && kortvideoSted) deler.push(...KORTVIDEO[kortvideoSted]);
    }
    deler.push(...(RO.juster(innst, side).fjernet || [])); // det Tor har fjernet selv, også når siden er pauset
    // Én ugyldig velger ville tatt med seg hele regelen – derfor én regel per velger.
    const css = deler.map((v) => v + SKJUL).join('') + (aktivInnlogging ? '[data-ro-skjult]' + SKJUL : '');
    if (!stil) { stil = document.createElement('style'); stil.id = 'ro-rydd'; }
    stil.textContent = css;
    if (!stil.isConnected) (document.head || document.documentElement).appendChild(stil);
  }

  // ---------- bokser som dekker siden: «Logg inn for å fortsette» og «Meld deg på nyhetsbrevet» ----------
  // Listene fra uBlock kjenner ikke alle norske sider (frifagbevegelse.no, Tor 15.12.2026), så vi leter også
  // etter faste bokser over siden med tekst om innlogging eller nyhetsbrev, og skjuler dem med bakteppet.
  const LOGGINN = /(logg (inn|på)|sign (in|up)|log ?in|registrer deg|opprett (en )?konto|create (an )?account|continue with (google|apple|facebook)|fortsett med (google|apple|facebook)|join (now|today)|see more on|se mer på)/i;
  const NYHETSBREV = /(nyhetsbrev|newsletter|meld deg på|abonner på|subscribe|sign up for|få (de )?siste nyhet|motta (våre|vårt))/i;
  let aktivInnlogging = true;
  function dekker(el, andel) {
    const r = el.getBoundingClientRect();
    return r.width >= innerWidth * andel && r.height >= innerHeight * andel;
  }
  function finnInnlogging() {
    if (RO.pauset(innst, side) || !document.body || (!innst.innlogging && !innst.mas)) return;
    // Er dette selve innloggingssiden (adressen sier login), lar vi innloggingsbokser være.
    const loginSide = /\/(login|signin|sign-in|logg-inn|auth|account)/i.test(location.pathname);
    const sjekkLogg = innst.innlogging && !loginSide;
    const sjekkBrev = innst.mas;
    if (!sjekkLogg && !sjekkBrev) return;
    let fant = false;
    for (const el of document.body.querySelectorAll('div, section, aside, dialog, form, [role="dialog"]')) {
      if (el.hasAttribute('data-ro-skjult') || el.closest('[data-ro-skjult]')) continue;
      const cs = getComputedStyle(el);
      const modal = el.tagName === 'DIALOG' || el.getAttribute('aria-modal') === 'true';
      if (cs.position !== 'fixed' && cs.position !== 'sticky' && !modal) continue;
      if (cs.display === 'none' || cs.visibility === 'hidden') continue;
      const tekst = el.innerText || '';
      if (tekst.length > 1500) continue; // for mye tekst: dette er innholdet, ikke en boks
      if (dekker(el, 0.9) && tekst.trim().length < 20) { el.dataset.roBakteppe = '1'; continue; }
      if (!dekker(el, 0.35) && !(cs.position === 'fixed' && el.getBoundingClientRect().height >= innerHeight * 0.25)) continue;
      if (!el.querySelector('button, a, input')) continue;
      const erLogg = sjekkLogg && LOGGINN.test(tekst);
      const erBrev = sjekkBrev && NYHETSBREV.test(tekst);
      if (!erLogg && !erBrev) continue;
      el.setAttribute('data-ro-skjult', '');
      fant = true;
    }
    if (!fant) return;
    for (const b of document.querySelectorAll('[data-ro-bakteppe]')) b.setAttribute('data-ro-skjult', '');
    // Sidene låser ofte rullingen bak boksen.
    for (const e of [document.documentElement, document.body]) {
      if (getComputedStyle(e).overflow === 'hidden') e.style.setProperty('overflow', 'auto', 'important');
      if (getComputedStyle(e).position === 'fixed') e.style.setProperty('position', 'static', 'important');
    }
    lagStil();
  }

  // ---------- animasjoner: videoer som spiller av seg selv i løkke (ikke det du har startet) ----------
  const startetAvMeg = new WeakSet();
  document.addEventListener('play', (e) => { if (e.isTrusted && navigator.userActivation?.isActive) startetAvMeg.add(e.target); }, true);
  function stoppLokker() {
    if (!innst.reklame || RO.pauset(innst, side)) return;
    for (const v of document.querySelectorAll('video[loop], video[autoplay][muted]')) {
      if (startetAvMeg.has(v) || !v.loop && !v.muted) continue;
      v.autoplay = false;
      if (!v.paused) v.pause();
    }
  }

  // ---------- Shorts og Reels: adressene sendes til vanlig visning ----------
  function kortvideoAdresse() {
    if (!innst.kortvideo || RO.pauset(innst, side) || !kortvideoSted) return;
    const sti = location.pathname;
    let ny = null;
    if (kortvideoSted === 'youtube.com') {
      const m = /^\/shorts\/([\w-]{6,})/.exec(sti);
      if (m) ny = '/watch?v=' + m[1];
    } else if (kortvideoSted === 'instagram.com' && /^\/reels\/?$/.test(sti)) ny = '/';
    else if (kortvideoSted === 'facebook.com' && /^\/reel\/?$/.test(sti)) ny = '/';
    if (ny) location.replace(ny);
  }

  // ---------- endeløs rulling: en stopp etter tre nye lastinger ----------
  let hoyde = 0, lastinger = 0, kort = null;
  function rulling() {
    if (!innst.rulling || RO.pauset(innst, side) || !document.body) return;
    const se = document.scrollingElement || document.documentElement;
    const h = se.scrollHeight;
    if (!hoyde) { hoyde = h; return; }
    const nesteBunn = se.scrollTop + innerHeight > hoyde - innerHeight * 1.5;
    if (h > hoyde + innerHeight * 0.5 && nesteBunn) lastinger += 1;
    if (h > hoyde) hoyde = h;
    if (lastinger >= 3 && !kort) visStopp();
  }
  function visStopp() {
    kort = document.createElement('div');
    kort.id = 'ro-stopp';
    const skygge = kort.attachShadow({ mode: 'closed' });
    skygge.innerHTML = `<style>
      :host{all:initial;position:fixed;left:12px;right:12px;bottom:calc(12px + env(safe-area-inset-bottom));z-index:2147483647}
      div{font:-apple-system-body;font-family:-apple-system,system-ui,sans-serif;background:#fff;color:#000;border-radius:18px;
        padding:16px;box-shadow:0 8px 30px rgba(0,0,0,.25);display:flex;flex-direction:column;gap:10px;text-align:center}
      @media (prefers-color-scheme:dark){div{background:#1c1c1e;color:#fff}}
      p{margin:0}.b{display:flex;gap:8px}
      button{flex:1;font:-apple-system-headline;min-height:44px;border-radius:12px;border:none;background:rgba(120,120,128,.16);color:inherit}
      .h{background:#007aff;color:#fff}</style>
      <div><p>Du har rullet gjennom mye nå.</p><div class="b"><button class="h" id="topp">Til toppen</button><button id="videre">Fortsett</button></div></div>`;
    skygge.getElementById('topp').addEventListener('click', () => { scrollTo({ top: 0, behavior: 'smooth' }); lukkStopp(); });
    skygge.getElementById('videre').addEventListener('click', lukkStopp);
    document.documentElement.appendChild(kort);
  }
  function lukkStopp() { kort?.remove(); kort = null; lastinger = 0; }

  // ---------- app-reklame øverst i Safari («CNN: Live & Breaking … Vis», Tor 15.12.2026) ----------
  // Banneret er Safaris eget og tegnes ut fra <meta name="apple-itunes-app">. Fjernes taggen før siden er
  // ferdig lastet, viser ikke Safari banneret. Vi fjerner den med en gang (innstillingene er ikke lest ennå)
  // og legger den tilbake hvis «Plagsom reklame» er av eller nettstedet er satt på pause.
  const fjernetBanner = [];
  const APPBANNER = 'meta[name="apple-itunes-app" i], meta[name="google-play-app" i]';
  function fjernAppBanner(rot) {
    for (const m of (rot.querySelectorAll ? rot.querySelectorAll(APPBANNER) : [])) { fjernetBanner.push(m); m.remove(); }
  }
  const bannerVakt = new MutationObserver((endringer) => {
    for (const e of endringer) for (const n of e.addedNodes) {
      if (n.nodeType !== 1) continue;
      if (n.matches(APPBANNER)) { fjernetBanner.push(n); n.remove(); } else fjernAppBanner(n);
    }
  });
  fjernAppBanner(document);
  bannerVakt.observe(document.documentElement, { childList: true, subtree: true });
  function appBannerValg() {
    if (innst.reklame && !RO.pauset(innst, side)) return;
    bannerVakt.disconnect();
    for (const m of fjernetBanner.splice(0)) (document.head || document.documentElement).appendChild(m);
  }
  addEventListener('load', () => bannerVakt.disconnect(), { once: true });

  // ---------- oppstart ----------
  // Høyst én runde i sekundet, så store sider ikke hakker (å lete etter bokser er tungt).
  let venter = false;
  const observator = new MutationObserver(() => {
    if (venter) return;
    venter = true;
    setTimeout(() => { venter = false; finnInnlogging(); stoppLokker(); }, 1000);
  });

  async function start(ny) {
    innst = ny;
    aktivInnlogging = (innst.innlogging || innst.mas) && !RO.pauset(innst, side);
    if (innst.mas && !masVelgere) {
      try { const s = await RO.send({ ro: 'mas' }); masVelgere = (s && s.velgere) || []; } catch (e) { masVelgere = []; }
    }
    lagStil();
    kortvideoAdresse();
    appBannerValg();
  }
  RO.hent().then(start);
  RO.lytt(start);

  const iGang = () => {
    observator.observe(document.documentElement, { childList: true, subtree: true });
    finnInnlogging();
    stoppLokker();
  };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', iGang, { once: true }); else iGang();
  addEventListener('scroll', () => requestAnimationFrame(rulling), { passive: true });
  // Nettsider som bytter side uten å laste på nytt (YouTube, Instagram): sjekk adressen når den endres.
  let sist = location.href;
  setInterval(() => { if (location.href !== sist) { sist = location.href; hoyde = 0; lastinger = 0; kortvideoAdresse(); } }, 700);
})();
