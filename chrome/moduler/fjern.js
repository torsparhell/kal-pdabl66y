// «Fjern noe på siden» (Tor 18.12.2026: «lag det for tors verktøy og, og gjør det lett å bruke»).
// Samme verktøy og utseende som velgeren i Ro (ro-ios/Utvidelse/moduler/plukk.js), som Tor vil ha det (18.12.2026):
// klikk på noe for å velge det, «Større» tar med det rundt (som du kanskje ikke ser), «Fjern» fjerner. Før klikket
// viser en stiplet ramme hva musa er over. Taster: ↑ større, ↓ tilbake, Enter fjern, Esc avbryt. Angre i boblen nederst.
// Det som er fjernet lagres per nettsted i tv.fjern.sider ({ 'vg.no': [css-velgere] }) og skjules ved hver lasting.
// Vises igjen fra menyen på T-knappen («Vis igjen») eller under Innstillinger > Mas.
(() => {
  if (window.top !== window) return;
  const NOKKEL = 'tv.fjern.sider';
  const side = TV.nettsted(location.hostname);
  if (!side) return;

  // Først: skjul det Tor har fjernet før, så tidlig som mulig.
  let stil = null;
  function brukListe(liste) {
    const velgere = (liste || []).filter((v) => { try { document.createDocumentFragment().querySelector(v); return true; } catch (e) { return false; } });
    if (!velgere.length) { stil?.remove(); stil = null; return; }
    if (!stil) { stil = document.createElement('style'); stil.dataset.tv = 'fjern'; }
    stil.textContent = velgere.join(',\n') + ' { display: none !important; }';
    if (!stil.isConnected) (document.head || document.documentElement).appendChild(stil);
  }
  TV.hent(NOKKEL).then((kart) => brukListe((kart || {})[side])).catch((e) => TV_FEIL('fjern.les', e));
  TV.lytt((n, verdi) => { if (n === NOKKEL) brukListe((verdi || {})[side]); });

  // Så: velgeren.
  function velger(el) {
    const stabil = (s) => s && !/\d{3,}|[A-Z0-9]{6,}|^css-|^sc-|__/.test(s);
    if (el.id && stabil(el.id) && document.querySelectorAll('#' + CSS.escape(el.id)).length === 1) return '#' + CSS.escape(el.id);
    const deler = [];
    let e = el;
    while (e && e !== document.body && e !== document.documentElement && deler.length < 5) {
      let d = e.tagName.toLowerCase();
      if (e.id && stabil(e.id)) { deler.unshift('#' + CSS.escape(e.id) + ' ' + d); break; }
      const klasser = [...e.classList].filter(stabil).slice(0, 2);
      if (klasser.length) d += '.' + klasser.map((k) => CSS.escape(k)).join('.');
      const sosken = e.parentElement ? [...e.parentElement.children].filter((s) => s.tagName === e.tagName) : [];
      if (!klasser.length && sosken.length > 1) d += `:nth-of-type(${sosken.indexOf(e) + 1})`;
      deler.unshift(d);
      const v = deler.join(' > ');
      if (document.querySelectorAll(v).length === 1) return v;
      e = e.parentElement;
    }
    return deler.join(' > ');
  }

  async function endreListe(fn) {
    const kart = { ...((await TV.hent(NOKKEL)) || {}) };
    const ny = fn([...(kart[side] || [])]);
    if (ny.length) kart[side] = ny; else delete kart[side];
    await TV.sett(NOKKEL, kart);
  }

  let vert = null, skygge = null, merke = null, valgt = null, laast = false, stige = [];
  const brukbar = (el) => el && el !== document.documentElement && el !== document.body && !(vert && el === vert);

  function marker(el) {
    valgt = el;
    if (!el) { merke.style.display = 'none'; return; }
    const r = el.getBoundingClientRect();
    Object.assign(merke.style, { display: 'block', left: r.left + 'px', top: r.top + 'px', width: r.width + 'px', height: r.height + 'px' });
    merke.classList.toggle('laast', laast);
    skygge.getElementById('fjern').disabled = !laast;
    skygge.getElementById('storre').disabled = !laast || !(el.parentElement && el.parentElement !== document.body);
  }

  // Før klikket: markeringen følger musa, så du ser hva du er over. Klikket låser valget (som i Ro).
  function pek(e) {
    if (laast || e.composedPath().includes(vert)) return;
    const el = document.elementFromPoint(e.clientX, e.clientY);
    if (brukbar(el) && el !== valgt) marker(el);
  }

  function klikk(e) {
    if (e.composedPath().includes(vert)) return;
    e.preventDefault();
    e.stopPropagation();
    e.stopImmediatePropagation();
    const el = document.elementFromPoint(e.clientX, e.clientY);
    if (!brukbar(el)) return;
    laast = true; stige = [];
    marker(el);
    skygge.getElementById('tekst').textContent = 'Trykk «Fjern», eller «Større» for å ta med det rundt';
  }

  function storre() {
    if (laast && valgt && valgt.parentElement && valgt.parentElement !== document.body) { stige.push(valgt); marker(valgt.parentElement); }
  }
  function mindre() { if (laast && stige.length) marker(stige.pop()); }

  // Angre-boblen står igjen nederst etter at velgeren er lukket.
  function boble(v) {
    const b = document.createElement('div');
    const s = b.attachShadow({ mode: 'closed' });
    s.innerHTML = `<style>:host{all:initial}
      .boble{position:fixed;left:50%;transform:translateX(-50%);bottom:24px;z-index:2147483647;display:flex;align-items:center;gap:14px;
        font:14px -apple-system,system-ui,"Segoe UI",sans-serif;background:#1c1c1e;color:#fff;border-radius:12px;padding:8px 8px 8px 16px;
        box-shadow:0 8px 30px rgba(0,0,0,.3)}
      button{font:600 14px -apple-system,system-ui,"Segoe UI",sans-serif;min-height:34px;padding:0 12px;border:none;border-radius:9px;
        background:transparent;color:#0a84ff;cursor:pointer}
      @media (prefers-color-scheme:dark){.boble{background:#f2f2f7;color:#000}button{color:#007aff}}</style>
      <div class="boble" role="status"><span>Fjernet</span><button>Angre</button></div>`;
    s.querySelector('button').addEventListener('click', () => {
      b.remove();
      endreListe((l) => l.filter((x) => x !== v)).catch((e) => TV_FEIL('fjern.angre', e));
    });
    document.documentElement.appendChild(b);
    setTimeout(() => b.remove(), 7000);
  }

  function fjern() {
    if (!laast || !valgt) return;
    const v = velger(valgt);
    valgt.style.setProperty('display', 'none', 'important');
    endreListe((l) => (l.includes(v) ? l : [...l, v])).catch((e) => TV_FEIL('fjern.lagre', e));
    slutt();
    boble(v);
  }

  // Siden skal ikke reagere på trykk mens velgeren er åpen (lenker, menyer som åpner seg på mousedown).
  function stopp(e) { if (!e.composedPath().includes(vert)) { e.preventDefault(); e.stopPropagation(); } }

  function tast(e) {
    if (e.key === 'Escape') { e.preventDefault(); slutt(); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); storre(); }
    else if (e.key === 'ArrowDown') { e.preventDefault(); mindre(); }
    else if (e.key === 'Enter') { e.preventDefault(); fjern(); }
  }

  const flytt = () => { if (valgt) marker(valgt); };

  function slutt() {
    removeEventListener('mousemove', pek, true);
    removeEventListener('click', klikk, true);
    removeEventListener('mousedown', stopp, true);
    removeEventListener('pointerdown', stopp, true);
    removeEventListener('keydown', tast, true);
    removeEventListener('scroll', flytt, true);
    vert?.remove();
    vert = null; valgt = null; laast = false; stige = [];
  }

  function start() {
    if (vert) return;
    vert = document.createElement('div');
    skygge = vert.attachShadow({ mode: 'closed' });
    skygge.innerHTML = `<style>
      :host{all:initial}
      .linje{position:fixed;left:50%;transform:translateX(-50%);top:14px;z-index:2147483647;width:min(560px,calc(100vw - 28px));
        box-sizing:border-box;font:14px/1.35 -apple-system,system-ui,"Segoe UI",sans-serif;background:#fff;color:#000;border-radius:14px;
        padding:12px;box-shadow:0 8px 30px rgba(0,0,0,.25);display:flex;flex-direction:column;gap:8px}
      p{margin:0}.b{display:flex;gap:8px}
      button{flex:1;font:600 14px -apple-system,system-ui,"Segoe UI",sans-serif;min-height:36px;border-radius:10px;border:none;
        background:rgba(120,120,128,.16);color:inherit;cursor:pointer}
      button:disabled{opacity:.4;cursor:default}.h{background:#007aff;color:#fff}
      #merke{position:fixed;display:none;z-index:2147483646;pointer-events:none;border:2px dashed #007aff;border-radius:4px}
      #merke.laast{border-style:solid;background:rgba(0,122,255,.15)}
      @media (prefers-color-scheme:dark){.linje{background:#1c1c1e;color:#fff}}</style>
      <div id="merke"></div>
      <div class="linje"><p id="tekst">Klikk på det du vil fjerne</p>
      <div class="b"><button class="h" id="fjern" disabled>Fjern</button><button id="storre" disabled>Større</button><button id="avbryt">Avbryt</button></div></div>`;
    merke = skygge.getElementById('merke');
    skygge.getElementById('avbryt').addEventListener('click', slutt);
    skygge.getElementById('storre').addEventListener('click', storre);
    skygge.getElementById('fjern').addEventListener('click', fjern);
    document.documentElement.appendChild(vert);
    addEventListener('mousemove', pek, true);
    addEventListener('click', klikk, true);
    addEventListener('mousedown', stopp, true);
    addEventListener('pointerdown', stopp, true);
    addEventListener('keydown', tast, true);
    addEventListener('scroll', flytt, true);
  }

  chrome.runtime.onMessage.addListener((m) => { if (m && m.tv === 'fjern') start(); });
})();
