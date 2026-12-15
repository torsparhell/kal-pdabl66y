// Musebevegelser som i gamle Opera (Tor 15.12.2026). Hold høyre knapp og dra.
// Gjenkjenningen er tatt fra smartUp Gestures (zimocode/smartup, Apache-2.0, js/event.js lineDraw):
// hver gang musa har flyttet seg minst TERSKEL piksler siden forrige punkt, blir bevegelsen L, R, U eller D
// (den største av vannrett og loddrett), og retningen legges til når den er ulik den forrige.
// Endret fra smartUp: et kort sidesprang (under SPRANG px) teller ikke som ny retning, så skjelving ikke gir
// en annen bevegelse enn den du tegnet. Rocker som i Opera: hold høyre og klikk venstre = tilbake,
// hold venstre og klikk høyre = fram.
(() => {
  if (window.top !== window) return; // bare i selve fanen, ikke i innebygde rammer
  const TERSKEL = 10, SPRANG = 30;
  const HANDLINGER = {
    L: ['Tilbake', () => history.back()],
    R: ['Fram', () => history.forward()],
    UD: ['Last inn på nytt', () => location.reload()],
    DR: ['Lukk fanen', () => send({ tv: 'mus', gjor: 'lukk' })],
    D: ['Ny fane', (lenke) => send(lenke ? { tv: 'mus', gjor: 'lenke', url: lenke } : { tv: 'mus', gjor: 'nyFane' })],
    UL: ['Åpne lukket fane igjen', () => send({ tv: 'mus', gjor: 'gjenapne' })],
    U: ['Til toppen', () => window.scrollTo({ top: 0, behavior: 'smooth' })],
    DU: ['Dupliser fanen', () => send({ tv: 'mus', gjor: 'dupliser' })],
  };
  const send = (m) => (globalThis.TV_SEND || chrome.runtime.sendMessage.bind(chrome.runtime))(m).catch?.(() => {});

  let paa = true;
  chrome.storage.sync.get({ 'tv.mus.paa': true }, (d) => { paa = !!d['tv.mus.paa']; });
  chrome.storage.onChanged.addListener((c, o) => { if (o === 'sync' && c['tv.mus.paa']) paa = !!c['tv.mus.paa'].newValue; });

  let tegner = false, retninger = '', sistX = 0, sistY = 0, lenke = null, stoppMeny = false, kandidat = null;
  let lerret = null, ctx = null, merkelapp = null;

  function startSpor(x, y) {
    lerret = document.createElement('canvas');
    lerret.width = innerWidth * devicePixelRatio; lerret.height = innerHeight * devicePixelRatio;
    Object.assign(lerret.style, { position: 'fixed', inset: '0', width: '100vw', height: '100vh', zIndex: 2147483647, pointerEvents: 'none' });
    ctx = lerret.getContext('2d');
    ctx.scale(devicePixelRatio, devicePixelRatio);
    ctx.strokeStyle = '#3b82f6'; ctx.lineWidth = 3; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    ctx.beginPath(); ctx.moveTo(x, y);
    merkelapp = document.createElement('div');
    Object.assign(merkelapp.style, { position: 'fixed', left: '50%', bottom: '48px', transform: 'translateX(-50%)', zIndex: 2147483647,
      pointerEvents: 'none', padding: '8px 14px', borderRadius: '10px', background: 'rgba(20,20,20,.9)', color: '#fff',
      font: '14px system-ui, "Segoe UI", sans-serif', display: 'none' });
    (document.body || document.documentElement).append(lerret, merkelapp);
  }
  function rydd() {
    lerret?.remove(); merkelapp?.remove(); lerret = ctx = merkelapp = null;
    tegner = false; retninger = ''; kandidat = null;
  }
  function visNavn() {
    if (!merkelapp) return;
    const h = HANDLINGER[retninger];
    merkelapp.textContent = h ? (retninger === 'D' && lenke ? 'Åpne lenken i ny fane' : h[0]) : 'Ukjent bevegelse';
    merkelapp.style.display = 'block';
  }

  document.addEventListener('mousedown', (e) => {
    if (!paa) return;
    // Rocker: den andre knappen trykkes mens den ene holdes.
    if (e.button === 0 && (e.buttons & 2)) { e.preventDefault(); e.stopPropagation(); rydd(); stoppMeny = true; history.back(); return; }
    if (e.button === 2 && (e.buttons & 1)) { e.preventDefault(); e.stopPropagation(); rydd(); stoppMeny = true; history.forward(); return; }
    if (e.button !== 2) return;
    tegner = true; retninger = ''; kandidat = null; stoppMeny = false;
    sistX = e.clientX; sistY = e.clientY;
    lenke = e.target.closest?.('a[href]')?.href || null;
  }, true);

  document.addEventListener('mousemove', (e) => {
    if (!tegner) return;
    if (!(e.buttons & 2)) { rydd(); return; }
    const dx = Math.abs(e.clientX - sistX), dy = Math.abs(e.clientY - sistY);
    if (!lerret && (dx > 4 || dy > 4)) startSpor(sistX, sistY);
    if (ctx) { ctx.lineTo(e.clientX, e.clientY); ctx.stroke(); }
    if (dx < TERSKEL && dy < TERSKEL) return;
    const r = dx > dy ? (e.clientX < sistX ? 'L' : 'R') : (e.clientY < sistY ? 'U' : 'D');
    sistX = e.clientX; sistY = e.clientY;
    if (r === retninger.slice(-1)) { kandidat = null; return; }
    // Ny retning må holde seg en stund før den teller (smartUp tok den med en gang).
    if (!kandidat || kandidat.r !== r) kandidat = { r, lengde: 0 };
    kandidat.lengde += Math.max(dx, dy);
    if (kandidat.lengde >= SPRANG || !retninger) { retninger += r; kandidat = null; visNavn(); }
  }, true);

  document.addEventListener('mouseup', (e) => {
    if (e.button !== 2 || !tegner) return;
    const r = retninger, l = lenke;
    rydd();
    if (!r) return; // ingen bevegelse: vanlig høyreklikkmeny
    stoppMeny = true;
    e.preventDefault(); e.stopPropagation();
    HANDLINGER[r]?.[1](l);
  }, true);

  document.addEventListener('contextmenu', (e) => {
    if (tegner && retninger) { e.preventDefault(); return; } // Windows kan sende menyen før mouseup
    if (stoppMeny) { e.preventDefault(); e.stopPropagation(); stoppMeny = false; }
  }, true);
  // Klikket fra en rocker skal ikke også følge en lenke.
  document.addEventListener('click', (e) => { if (e.buttons & 2) { e.preventDefault(); e.stopPropagation(); } }, true);
  window.addEventListener('blur', rydd);
})();
