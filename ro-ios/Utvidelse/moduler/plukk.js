// «Fjern noe på siden» fra menyen i Safari. Tor trykker på det han vil ha bort; «Større» tar med det rundt, «Mindre» går tilbake mot det han trykket på.
// Velgeren lagres per nettsted (sider[side].fjernet) og kan angres under Nettsteder i appen.
(() => {
  if (window.top !== window) return;
  const side = RO.nettsted(location.hostname);
  let valgt = null, kjerne = null, vert = null, skygge = null, merke = null;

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

  function marker(el) {
    valgt = el;
    const r = el.getBoundingClientRect();
    Object.assign(merke.style, { display: 'block', left: r.left + 'px', top: r.top + 'px', width: r.width + 'px', height: r.height + 'px' });
    skygge.getElementById('tekst').textContent = 'Trykk «Fjern». «Større» og «Mindre» endrer hvor mye som er med';
    skygge.getElementById('fjern').disabled = false;
    skygge.getElementById('storre').disabled = !(el.parentElement && el.parentElement !== document.body);
    skygge.getElementById('mindre').disabled = el === kjerne;
  }

  function trykk(e) {
    if (e.composedPath().includes(vert)) return;
    e.preventDefault();
    e.stopPropagation();
    const el = document.elementFromPoint(e.clientX, e.clientY);
    if (el && el !== document.documentElement && el !== document.body) { kjerne = el; marker(el); }
  }

  function slutt() {
    removeEventListener('click', trykk, true);
    vert?.remove();
    vert = null; valgt = null; kjerne = null;
  }

  function start() {
    if (vert) return;
    vert = document.createElement('div');
    skygge = vert.attachShadow({ mode: 'closed' });
    skygge.innerHTML = `<style>
      :host{all:initial}
      .linje{position:fixed;left:10px;right:10px;top:calc(10px + env(safe-area-inset-top));z-index:2147483647;
        font:-apple-system-body;font-family:-apple-system,system-ui,sans-serif;background:#fff;color:#000;border-radius:16px;
        padding:12px;box-shadow:0 8px 30px rgba(0,0,0,.25);display:flex;flex-direction:column;gap:8px}
      @media (prefers-color-scheme:dark){.linje{background:#1c1c1e;color:#fff}}
      p{margin:0}.b{display:flex;gap:8px}
      button{flex:1;font:-apple-system-headline;min-height:44px;border-radius:12px;border:none;background:rgba(120,120,128,.16);color:inherit}
      button:disabled{opacity:.4}.h{background:#007aff;color:#fff}
      #merke{position:fixed;display:none;z-index:2147483646;pointer-events:none;border:2px solid #007aff;background:rgba(0,122,255,.15);border-radius:4px}</style>
      <div id="merke"></div>
      <div class="linje"><p id="tekst">Trykk på det du vil fjerne</p>
      <div class="b"><button class="h" id="fjern" disabled>Fjern</button><button id="mindre" disabled>Mindre</button><button id="storre" disabled>Større</button><button id="avbryt">Avbryt</button></div></div>`;
    merke = skygge.getElementById('merke');
    skygge.getElementById('avbryt').addEventListener('click', slutt);
    skygge.getElementById('storre').addEventListener('click', () => {
      if (valgt && valgt.parentElement && valgt.parentElement !== document.body) marker(valgt.parentElement);
    });
    skygge.getElementById('mindre').addEventListener('click', () => {
      // Ett steg ned: barnet av det valgte som inneholder det Tor trykket på.
      if (!valgt || !kjerne || valgt === kjerne) return;
      let e = kjerne;
      while (e.parentElement && e.parentElement !== valgt) e = e.parentElement;
      if (e.parentElement === valgt) marker(e);
    });
    skygge.getElementById('fjern').addEventListener('click', () => {
      if (!valgt) return;
      const v = velger(valgt);
      valgt.style.setProperty('display', 'none', 'important');
      RO.send({ ro: 'fjern', side, velger: v }).catch(() => {});
      slutt();
    });
    document.documentElement.appendChild(vert);
    addEventListener('click', trykk, true);
  }

  RO.api.runtime.onMessage.addListener((m) => { if (m && m.ro === 'plukk') start(); });
})();
