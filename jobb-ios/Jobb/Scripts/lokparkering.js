// ==UserScript==
// @name         Lokparkering mobil
// @description  Mobilvisning av lokparkeringen (alnabru.cnlok.org): lokene per spor som en ren liste
// @version      0.2.1
// @match        https://alnabru.cnlok.org/*
// @match        https://*.cnlok.org/*
// @run-at       document-idle
// @inject-into  content
// @noframes
// ==/UserScript==

// Leser bare det siden selv viser (kortene og sporene). Henter ingen data selv og endrer ingenting.
// For å flytte lok: trykk «Original» og bruk siden som vanlig.

(function () {
  'use strict';
  if (window.__lokMobil) return;
  window.__lokMobil = true;
  const OFF_KEY = 'lok-mobil-av';
  const NATIV = window.__jobbNativ === true;
  // Bryteren «Mobilvisning» i appen
  window.__jobbLokMobil = (on) => {
    try { on ? sessionStorage.removeItem(OFF_KEY) : sessionStorage.setItem(OFF_KEY, '1'); } catch (e) { /* ok */ }
    if (on) start(); else { skjul(); }
    return true;
  };
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

  const CSS = `
  :host { all: initial; }
  * { box-sizing: border-box; }
  .app { --bg:#f3f5f6; --surf:#fff; --surf2:#e7ebee; --line:#d5dbe0; --tx:#121a20; --mut:#4f5d68; --dim:#71808b;
    position: fixed; inset: 0; z-index: 2147483000; background: var(--bg); color: var(--tx); display: flex; flex-direction: column;
    font: 400 15px/1.3 -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif; padding-top: env(safe-area-inset-top); }
  @media (prefers-color-scheme: dark) { .app { --bg:#111417; --surf:#1b2025; --surf2:#232a30; --line:#2c343b; --tx:#e8edf1; --mut:#a5b1ba; --dim:#7c8994; } }
  button { font: inherit; color: inherit; background: none; border: 0; cursor: pointer; }
  .top { display: flex; align-items: center; gap: 8px; padding: 10px 12px 8px; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .top h1 { margin: 0; font-size: 19px; font-weight: 700; flex: 1; }
  .seg { display: flex; background: var(--surf2); border-radius: 10px; padding: 3px; gap: 3px; }
  .seg button { position: relative; height: 34px; padding: 0 12px; border-radius: 8px; font-size: 14px; color: var(--mut); }
  .seg button.on { background: var(--tx); color: var(--bg); font-weight: 700; }
  .btn { position: relative; height: 36px; padding: 0 12px; border-radius: 10px; background: var(--surf2); font-size: 14px; }
  .seg button::after { content: ''; position: absolute; inset: -5px 0; } .btn::after { content: ''; position: absolute; inset: -4px 0; } /* trykkflate 44 pt (feiljakt 12.12) */
  .info { font-size: 12px; color: var(--dim); padding: 6px 14px 0; }
  .main { flex: 1; overflow-y: auto; -webkit-overflow-scrolling: touch; padding: 6px 12px 24px; }
  .sec { display: flex; align-items: baseline; gap: 8px; margin: 14px 2px 6px; }
  .sec b { font-size: 17px; }
  .sec span { font-size: 12px; color: var(--dim); }
  /* 5–6 lok per spor: tre i bredden, nummer i rekkefølge fra venstre */
  .cards { display: grid; grid-template-columns: repeat(auto-fill, minmax(104px, 1fr)); gap: 5px; }
  .card { border-radius: 10px; padding: 6px 8px; color: #fff; min-height: 52px; position: relative; overflow: hidden; }
  .card .pos { position: absolute; top: 4px; right: 6px; font-size: 11px; font-weight: 800; opacity: .75; }
  .card .no { font-size: 18px; font-weight: 800; letter-spacing: .01em; white-space: normal; overflow-wrap: anywhere; padding-right: 14px; }
  .card .l { font-size: 13px; opacity: .92; }
  .card .flag { font-size: 11px; font-weight: 700; text-transform: uppercase; opacity: .85; }
  .card.ute { opacity: .72; outline: 2px dashed rgba(255,255,255,.55); outline-offset: -2px; }
  .card .avg { display: inline-block; margin-top: 2px; padding: 0 5px; border-radius: 5px; font-size: 11px; font-weight: 700; color: #111; }
  .card .avg.gul { background: #f5c518; }
  .card .avg.rod { background: #f2a65a; }
  .hjelp { margin: 18px 2px 0; padding: 10px 12px; border-radius: 10px; background: var(--surf); border: 1px solid var(--line); font-size: 14px; color: var(--tx); }
  .hjelp summary { cursor: pointer; color: var(--acc, var(--tx)); }
  .hjelp b { color: var(--tx); }
  .hjelp ul { margin: 6px 0 0; padding-left: 18px; }
  .hjelp li { margin: 3px 0; }
  .empty { color: var(--dim); font-size: 14px; padding: 4px 2px; }
  `;

  let host, root, mainEl, infoEl;

  // Slik leses lokparkeringen (vaktleder, 5.12.2026)
  // Lukket som standard, trykk for å lese – ingen grå tekstvegg under lista (kodegjennomgang 21.12.2026)
  const HJELP = `<details class="hjelp"><summary><b>Slik leser du lokparkeringen</b></summary><ul>
    <li><b>Ikke kommet</b> (stiplet kant, skrått kort på siden): loket har ikke kommet til gruppen ennå, men skal stå der.</li>
    <li><b>Lik farge:</b> lokene går i mult eller i samme tog.</li>
    <li><b>Syd</b> er først i lista (gul kant på siden). Tallet i hjørnet er plassen fra syd.</li>
    <li><b>Under 1 t:</b> gult tognummer, under én time til avgang fra gruppen. <b>Avgang passert:</b> oransje.</li>
    <li><b>Parkering ikke planlagt:</b> loket ankommer Alnabru uten planlagt plass. Ring vaktleder eller lokoppsetter før du parkerer på gruppe 5.</li>
    <li>Sjekk vendingslista før du parkerer, og hvilket lok du skal stå inntil. Stemmer det ikke: ring vaktleder eller lokoppsetter.</li>
    <li>Lodalen: gruppene viser når lokene er planlagt ferdige. Det er ikke alltid oppdatert.</li></ul></details>`;

  // Finn spor/grupper ut fra overskriftene siden viser (R52, R53 …, Tømmer, Sarpsborg, Fuel)
  // For appen Jobb: hvor står lokene? [{ spor, lok: ['16-2202', …] }] (venstre → høyre)
  // Hvert kort har også toget loket er satt opp til, f.eks. «1234-20:36» / «SØNDAG».
  window.__jobbLokBoard = async () => {
    // vent til siden har tegnet kortene (opptil 15 s)
    for (let i = 0; i < 30; i++) {
      const gs = readBoard();
      if (gs && gs.some((g) => g.cards.length)) {
        // ute: loket står ikke på sporet ennå. Skrått kort på et spor = planlagt der (planlagt: sporet).
        // uplanlagt: kort utenfor sporene = ankommer Alnabru, men parkeringen er ikke planlagt ennå.
        // avgang: 'gul' = under 1 t til avgang fra gruppen, 'rod' = avgangstiden er passert.
        return gs.map((g) => ({ spor: g.name, ute: g === gs.utenfor, uplanlagt: g === gs.utenfor, kort: g.cards.map((c) => ({ lok: c.no, info: c.rest || [], planlagt: c.skra && g.track ? g.name : '', ute: !!c.skra || g === gs.utenfor, uplanlagt: g === gs.utenfor, avgang: c.avg || '' })) }));
      }
      await new Promise((r) => setTimeout(r, 500));
    }
    return null;
  };

  // Forklaringen fra vaktleder (e-post 5.12.2026): skrått kort = loket har ikke kommet til gruppen ennå.
  function erSkra(c) {
    const w = c.getBoundingClientRect().width;
    for (const e of [c, ...c.querySelectorAll('*')].slice(0, 10)) {
      // bare kortet og store deler av det – ikke småikoner som kan være rotert
      if (e !== c && e.getBoundingClientRect().width < w * 0.6) continue;
      const cs = getComputedStyle(e);
      const m = cs.transform && cs.transform.match(/^matrix\(([^)]+)\)/);
      if (m && Math.abs(Number(m[1].split(',')[1])) > 0.02) return true;
      if (cs.rotate && cs.rotate !== 'none' && Math.abs(parseFloat(cs.rotate)) > 0.5) return true;
    }
    return false;
  }
  // Fargen på tognummeret: gult = under 1 t til avgang fra gruppen, rødt = avgangstiden er passert.
  let fargeCtx;
  function fargeType(css) {
    try {
      if (!fargeCtx) { const cv = document.createElement('canvas'); cv.width = cv.height = 1; fargeCtx = cv.getContext('2d', { willReadFrequently: true }); }
      fargeCtx.clearRect(0, 0, 1, 1); fargeCtx.fillStyle = '#000'; fargeCtx.fillStyle = css; fargeCtx.fillRect(0, 0, 1, 1);
      const [r, g, b, a] = fargeCtx.getImageData(0, 0, 1, 1).data;
      if (a < 128) return '';
      const mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn;
      if (mx < 120 || d / mx < 0.3) return '';   // hvitt, grått eller mørkt
      let h = mx === r ? ((g - b) / d) % 6 : mx === g ? (b - r) / d + 2 : (r - g) / d + 4;
      h = (h * 60 + 360) % 360;
      return h < 18 || h > 335 ? 'rod' : h < 70 ? 'gul' : '';
    } catch (e) { return ''; }
  }
  function avgangFarge(c) {
    for (const e of c.querySelectorAll('*')) {
      if (e.children.length || !/^\d{3,6}(\s*-\s*\d{1,2}:\d\d)?$/.test(e.textContent.trim())) continue;
      return fargeType(getComputedStyle(e).color);
    }
    return '';
  }

  // Siden plasserer kortene i faste piksler, men sporrammene krymper med skjermen. På den ytre skjermen ble rammene så smale at lok
  // midt på sporet lå «utenfor», og R53–R55 ble tomme (Tor 28.12.2026, 14-2181). Derfor måles siden alltid like bred som på den
  // indre skjermen. Bredden settes og fjernes i samme omgang, så ingenting tegnes om.
  const LESEBREDDE = 859;
  function readBoard() {
    const main = document.querySelector('main');
    if (!main || main.getBoundingClientRect().width >= LESEBREDDE) return lesBrett();
    const navn = ['width', 'min-width', 'max-width'], for_ = navn.map((n) => [main.style.getPropertyValue(n), main.style.getPropertyPriority(n)]);
    navn.forEach((n) => main.style.setProperty(n, LESEBREDDE + 'px', 'important'));
    try { return lesBrett(); } finally {
      navn.forEach((n, i) => { if (for_[i][0]) main.style.setProperty(n, for_[i][0], for_[i][1]); else main.style.removeProperty(n); });
    }
  }

  function lesBrett() {
    const labels = [...document.querySelectorAll('main span, main div, main p, main h2, main h3')]
      .filter((e) => e.children.length === 0 && /^(R\d{2,3}|[A-ZÆØÅ][a-zæøåA-ZÆØÅ0-9 :.]{2,28})$/.test(e.textContent.trim()))
      .filter((e) => !e.closest('button'));
    const cardsBox = document.querySelector('main div.absolute.inset-0');
    if (!cardsBox) return null;
    const groups = [];
    const realLabels = labels.filter((l) => !cardsBox.contains(l) && !l.closest('.sr-only'));
    for (const l of realLabels) {
      const name = l.textContent.trim();
      // største omsluttende blokk som ikke også inneholder et annet spor/gruppe
      let block = null;
      for (let e = l.parentElement, i = 0; e && i < 4; e = e.parentElement, i++) {
        if (e.contains(cardsBox)) break;
        if (realLabels.some((o) => o !== l && o.textContent.trim() !== name && e.contains(o))) break;
        block = e;
      }
      if (!block) continue;
      const r = block.getBoundingClientRect();
      if (r.width < 60 || r.height < 30) continue;
      if (groups.some((g) => g.name === name && Math.abs(g.r.top - r.top) < 4)) continue;
      groups.push({ name, r, cards: [], track: /^R\d/.test(name) });
    }
    // dobbeltoppføringer med samme navn (f.eks. «Fuel» to steder): behold den største
    const byName = {};
    groups.forEach((g) => { if (!byName[g.name] || g.r.width * g.r.height > byName[g.name].r.width * byName[g.name].r.height) byName[g.name] = g; });
    const gs = Object.values(byName).sort((a, b) => a.r.top - b.r.top || a.r.left - b.r.left);
    // Kort utenfor sporene (til høyre): loket ankommer Alnabru, men parkeringen er ikke planlagt ennå
    const outside = { name: 'Parkering ikke planlagt', r: null, cards: [], track: false };
    const spor = gs.filter((g) => g.track);
    const sporH = spor.length ? Math.max(...spor.map((g) => g.r.right)) : Infinity;
    const sporT = spor.length ? Math.min(...spor.map((g) => g.r.top)) - 60 : 0, sporB = spor.length ? Math.max(...spor.map((g) => g.r.bottom)) + 60 : 0;

    const legg = (g, card) => { if (card.skra) card.flag = 'ikke kommet'; g.cards.push(card); };
    const hoyre = [];   // kort med midten til høyre for sporene
    for (const c of cardsBox.children) {
      const r = c.getBoundingClientRect();
      if (!r.width) continue;
      const cx = r.left + r.width / 2, cy = r.top + r.height / 2;
      const lines = c.innerText.split('\n').map((s) => s.trim()).filter(Boolean);
      if (!lines.length) continue;
      // fargen kortet har på siden (status)
      let bg = '';
      for (const e of [c, ...c.querySelectorAll('*')]) { const b = getComputedStyle(e).backgroundColor; if (b && b !== 'rgba(0, 0, 0, 0)' && b !== 'transparent') { bg = b; break; } }
      const card = { no: lines[0], rest: lines.slice(1), bg, x: cx, h: r.right, skra: erSkra(c), avg: avgangFarge(c) };
      let g = gs.find((g) => cx >= g.r.left && cx <= g.r.right && cy >= g.r.top && cy <= g.r.bottom);
      if (!g) {
        // til høyre for sporet: enten et fullt spor der kortene stikker ut, eller ikke planlagt. Avgjøres samlet under.
        const rad = spor.find((s) => cx > s.r.right && cy >= s.r.top && cy <= s.r.bottom);
        if (rad || (cx > sporH && cy >= sporT && cy <= sporB)) { hoyre.push({ card, r, rad }); continue; }
        // ellers nærmeste gruppe
        g = gs.slice().sort((a, b) => Math.hypot(cx - (a.r.left + a.r.width / 2), cy - (a.r.top + a.r.height / 2)) - Math.hypot(cx - (b.r.left + b.r.width / 2), cy - (b.r.top + b.r.height / 2)))[0];
      }
      if (g) legg(g, card); else outside.cards.push(card);
    }
    // Fullt spor (Tor 24.12.2026: lok i R52 ble vist som «ikke planlagt»): siden legger kortene på rad, så de siste stikker ut til
    // høyre for rammen. Begynner kortet inne i rammen, eller ligger det tett inntil det siste kortet på sporet, hører det til sporet.
    // Ligger det for seg selv til høyre, er parkeringen ikke planlagt.
    hoyre.sort((a, b) => a.r.left - b.r.left);
    for (const { card, r, rad } of hoyre) {
      const siste = rad && rad.cards.length ? Math.max(...rad.cards.map((k) => k.h)) : -Infinity;
      if (rad && (r.left < rad.r.right || r.left <= siste + r.width * 0.25)) legg(rad, card);
      else { card.flag = 'ikke planlagt'; outside.cards.push(card); }
    }
    gs.forEach((g) => g.cards.sort((a, b) => a.x - b.x));
    if (outside.cards.length) { gs.splice(gs.filter((g) => g.track).length, 0, outside); gs.utenfor = outside; }
    return gs;
  }

  function pageButtons() {
    return [...document.querySelectorAll('main button')].map((b) => ({ el: b, t: b.innerText.trim().replace(/\s+/g, ' ') })).filter((b) => b.t);
  }

  function render() {
    if (!root) return;
    const btns = pageButtons();
    const places = btns.filter((b) => /^(Alnabru|Lodalen|[A-ZÆØÅ][a-zæøå]+)$/.test(b.t) && !/^Oppdater/i.test(b.t));
    const upd = btns.find((b) => /^Oppdatert/i.test(b.t));
    // valgt sted: knappen med sterkest skrift/understrek
    const active = places.find((b) => /border-b|text-primary|font-semibold|active/.test(b.el.className)) || places[0];
    root.querySelector('.seg').innerHTML = places.map((b, i) => `<button data-place="${i}" class="${b === active ? 'on' : ''}">${esc(b.t)}</button>`).join('');
    const h1 = root.querySelector('h1'); if (h1) h1.textContent = 'Lokparkering';
    infoEl.textContent = upd ? upd.t : '';
    const gs = readBoard();
    // Viser siden innloggingen (f.eks. utlogget): ta bort mobilvisningen så den ikke dekker feltene (feiljakt 2026-12-12-gk-jobb-15)
    if (!gs && loginSynlig()) { skjul(); vent(); return; }
    // Kommer sporene aldri, står det ikke «venter» for alltid: etter 20 s sier den fra, med «Prøv igjen» (21.12.2026)
    if (!gs) {
      sistHtml = '';
      if (!ventetFra) ventetFra = Date.now();
      mainEl.innerHTML = Date.now() - ventetFra > 20000
        ? '<div class="empty">Fant ingen spor på siden.<br><br><button class="btn" data-act="igjen">Prøv igjen</button></div>'
        : '<div class="empty">Venter på siden</div>';
      if (Date.now() - ventetFra <= 20000) setTimeout(() => { if (host) render(); }, 21000 - (Date.now() - ventetFra));
      return;
    }
    ventetFra = 0;
    // Tegn bare når noe er endret, og behold åpen forklaring og hvor langt du har rullet (feiljakt 22.12.2026):
    // før ble lista byttet hvert 15. sekund, så «Slik leser du lokparkeringen» klappet sammen mens du leste.
    const html = gs.map((g) => `<div class="sec"><b>${esc(g.name)}</b><span>${g.cards.length ? g.cards.length + ' lok' + (g.track ? ' · syd → nord' : g === gs.utenfor ? ' · ring vaktleder eller lokoppsetter før du parkerer' : '') : ''}</span></div>` +
      (g.cards.length ? `<div class="cards">${g.cards.map((c, i) => `<div class="card${c.skra ? ' ute' : ''}" style="background:${esc(c.bg || '#3a4148')}">${g.track && g.cards.length > 1 ? `<span class="pos">${i + 1}</span>` : ''}${c.flag ? `<div class="flag">${esc(c.flag)}</div>` : ''}<div class="no">${esc(c.no)}</div>${c.rest.map((l) => `<div class="l">${esc(l)}</div>`).join('')}${c.avg ? `<span class="avg ${c.avg}">${c.avg === 'rod' ? 'avgang passert' : 'under 1 t'}</span>` : ''}</div>`).join('')}</div>` : '<div class="empty">Tomt</div>')).join('') + HJELP;
    if (html === sistHtml) return;
    sistHtml = html;
    const apen = [...mainEl.querySelectorAll('details')].map((d) => d.open);
    const rullet = mainEl.scrollTop;
    mainEl.innerHTML = html;
    mainEl.querySelectorAll('details').forEach((d, i) => { if (apen[i]) d.open = true; });
    mainEl.scrollTop = rullet;
  }

  let ventetFra = 0, sistHtml = '';
  function mount() {
    host = document.createElement('div');
    root = host.attachShadow({ mode: 'open' });
    // iPhone-appen (window.__jobbNativ): tittelen står i navigasjonslinja, oppdatering er dra ned og
    // «Mobilvisning» står under «Flere valg» – ingen egen topplinje eller flytende knapp (kodegjennomgang 21.12.2026)
    root.innerHTML = NATIV
      ? `<style>${CSS}</style><div class="app"><div class="top"><div class="seg"></div></div><div class="info"></div><div class="main"></div></div>`
      : `<style>${CSS}</style><div class="app"><div class="top"><h1>Lokparkering</h1><div class="seg"></div><button class="btn" data-act="upd">Oppdater</button><button class="btn" data-act="orig">Original</button></div><div class="info"></div><div class="main"></div></div>`;
    document.documentElement.appendChild(host);
    mainEl = root.querySelector('.main');
    sistHtml = '';
    infoEl = root.querySelector('.info');
    root.addEventListener('click', (e) => {
      const p = e.target.closest('[data-place]');
      if (p) { const pl = pageButtons().filter((b) => /^(Alnabru|Lodalen|[A-ZÆØÅ][a-zæøå]+)$/.test(b.t) && !/^Oppdater/i.test(b.t))[Number(p.dataset.place)]; if (pl) pl.el.click(); setTimeout(render, 400); return; }
      const a = e.target.closest('[data-act]');
      if (!a) return;
      if (a.dataset.act === 'upd') { const u = pageButtons().find((b) => /^Oppdatert/i.test(b.t)); if (u) u.el.click(); else location.reload(); setTimeout(render, 800); }
      if (a.dataset.act === 'igjen') { ventetFra = 0; location.reload(); }
      if (a.dataset.act === 'orig') { sessionStorage.setItem(OFF_KEY, '1'); host.remove(); host = null; document.documentElement.style.overflow = ''; showPill(); }
    });
    document.documentElement.style.overflow = 'hidden';
  }

  function showPill() {
    if (NATIV || document.getElementById('lok-mobil-pill')) return;
    const b = document.createElement('button');
    b.id = 'lok-mobil-pill';
    b.type = 'button';
    b.textContent = 'Mobilvisning';
    b.style.cssText = 'position:fixed;right:12px;bottom:calc(16px + env(safe-area-inset-bottom));z-index:2147483000;height:44px;padding:0 16px;border-radius:22px;border:0;background:#2f6fd6;color:#fff;font:600 14px -apple-system,system-ui,sans-serif;box-shadow:0 2px 8px rgba(0,0,0,.35)';
    b.onclick = () => { sessionStorage.removeItem(OFF_KEY); b.remove(); start(); };
    document.body.appendChild(b);
  }

  let timer, queued = false, obs = null;
  function start() {
    if (host) return;
    mount();
    render();
    if (!host) return;   // innloggingen vises: render tok bort visningen igjen
    // siden oppdaterer seg selv: tegn på nytt når kortene endres
    if (obs) obs.disconnect();
    obs = new MutationObserver(() => { if (queued || !host) return; queued = true; setTimeout(() => { queued = false; render(); }, 300); });
    obs.observe(document.querySelector('main') || document.body, { childList: true, subtree: true, characterData: true });
    clearInterval(timer);
    timer = setInterval(() => { if (host && document.visibilityState === 'visible') render(); }, 15000);
  }

  // Et synlig passordfelt: siden ber om innlogging
  function loginSynlig() {
    return [...document.querySelectorAll('input[type=password]')].some((i) => i.offsetParent !== null);
  }
  function skjul() {
    if (host) host.remove();
    host = null;
    document.documentElement.style.overflow = '';
  }

  // Siden tegnes med JavaScript: vent til sporene finnes. Står innloggingen der, ventes det til du har logget inn.
  let wait = null;
  function vent() {
    if (wait) return;
    let tries = 0;
    wait = setInterval(() => {
      tries++;
      if (sessionStorage.getItem(OFF_KEY) === '1') { clearInterval(wait); wait = null; showPill(); return; }
      if (document.querySelector('main div.absolute.inset-0') || (tries > 40 && !loginSynlig())) { clearInterval(wait); wait = null; start(); }
    }, 250);
  }
  vent();
})();
