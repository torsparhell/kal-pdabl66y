// «Fjern noe på siden» (Tor 18.12.2026: «lag det for tors verktøy og, og gjør det lett å bruke»).
// Samme verktøy og utseende som velgeren i Ro (ro-ios/Utvidelse/moduler/plukk.js), som Tor vil ha det (18.12.2026):
// klikk på noe for å velge det, «Større» tar med det rundt (som du kanskje ikke ser), «Fjern» fjerner, og linja blir stående til neste ting. Før klikket
// viser en stiplet ramme hva musa er over. Taster: ↑ større, ↓ tilbake, Enter fjern, Esc lukker. Angre i boblen nederst.
// Det som er fjernet lagres per nettsted i tv.fjern.sider ({ 'vg.no': [css-velgere] }) og skjules ved hver lasting.
// Vises igjen fra menyen på T-knappen («Vis igjen») eller under Innstillinger > Mas.
(() => {
  if (window.top !== window) return;
  const NOKKEL = 'tv.fjern.sider';
  const side = TV.nettsted(location.hostname);
  if (!side) return;

  // Først: skjul det Tor har fjernet før, så tidlig som mulig.
  let stil = null;
  let forrige = [];
  const skjulte = new Map(); // det som ble skjult rett på elementet → velgeren det ble lagret med
  function brukListe(liste) {
    const velgere = (liste || []).filter((v) => { try { document.createDocumentFragment().querySelector(v); return true; } catch (e) { return false; } });
    // Tatt ut av lista («Vis igjen»): stilarket alene viser ikke det som ble skjult i dette besøket (25.12.2026).
    for (const [el, v] of skjulte) {
      if (forrige.includes(v) && !velgere.includes(v)) { el.style.removeProperty('display'); skjulte.delete(el); }
    }
    forrige = velgere;
    if (!velgere.length) { stil?.remove(); stil = null; return; }
    if (!stil) { stil = document.createElement('style'); stil.dataset.tv = 'fjern'; }
    stil.textContent = velgere.join(',\n') + ' { display: none !important; }';
    if (!stil.isConnected) (document.head || document.documentElement).appendChild(stil);
  }
  TV.hent(NOKKEL).then((kart) => brukListe((kart || {})[side])).catch((e) => TV_FEIL('fjern.les', e));
  TV.lytt((n, verdi) => { if (n === NOKKEL) brukListe((verdi || {})[side]); });

  // Så: velgeren.
  // Velgeren skal treffe akkurat det som ble fjernet, også etter omlasting. Hvert forsøk sjekkes: én treff, og det
  // er elementet selv. Før ble «#id tag» brukt (= noe inni #id, ikke #id) og en usjekket velger var reserven
  // (kodegjennomgang 21.12.2026).
  function velger(el) {
    const stabil = (s) => s && !/\d{3,}|[A-Z0-9]{6,}|^css-|^sc-|__/.test(s);
    const treffer = (v) => { try { const l = document.querySelectorAll(v); return l.length === 1 && l[0] === el; } catch (e) { return false; } };
    if (el.id && stabil(el.id) && treffer('#' + CSS.escape(el.id))) return '#' + CSS.escape(el.id);
    const deler = [];
    let e = el;
    while (e && e !== document.body && e !== document.documentElement && deler.length < 5) {
      let d = e.tagName.toLowerCase();
      if (e.id && stabil(e.id)) {
        deler.unshift(d + '#' + CSS.escape(e.id));
        if (treffer(deler.join(' > '))) return deler.join(' > ');
        break;
      }
      const klasser = [...e.classList].filter(stabil).slice(0, 2);
      if (klasser.length) d += '.' + klasser.map((k) => CSS.escape(k)).join('.');
      const sosken = e.parentElement ? [...e.parentElement.children].filter((s) => s.tagName === e.tagName) : [];
      if (!klasser.length && sosken.length > 1) d += `:nth-of-type(${sosken.indexOf(e) + 1})`;
      deler.unshift(d);
      if (treffer(deler.join(' > '))) return deler.join(' > ');
      e = e.parentElement;
    }
    // Reserve: hele stien fra <body> med plassnummer på hvert ledd – alltid ett treff.
    const sti = [];
    for (let x = el; x && x !== document.body && x !== document.documentElement; x = x.parentElement) {
      const t = x.tagName.toLowerCase();
      const n = x.parentElement ? [...x.parentElement.children].filter((s) => s.tagName === x.tagName).indexOf(x) + 1 : 1;
      sti.unshift(t + ':nth-of-type(' + n + ')');
    }
    return 'body > ' + sti.join(' > ');
  }

  async function endreListe(fn) {
    const kart = { ...((await TV.hent(NOKKEL)) || {}) };
    const ny = fn([...(kart[side] || [])]);
    if (ny.length) kart[side] = ny; else delete kart[side];
    await TV.sett(NOKKEL, kart);
  }

  let vert = null, skygge = null, merke = null, valgt = null, laast = false, stige = [];
  let skjold = [], tidsur = 0;
  const brukbar = (el) => el && el !== document.documentElement && el !== document.body && !(vert && el === vert) && !el.dataset?.tvBoble;
  // Det musa er over, sett forbi velgerens egne lag.
  const under = (x, y) => document.elementsFromPoint(x, y).find((el) => el !== vert && !el.dataset?.tvSkjold);

  // Klikk inni en ramme (reklame, innebygd video) går til rammen, ikke hit, og kan åpne en ny fane.
  // Mens velgeren er åpen ligger det derfor et usynlig skjold over hver ramme.
  function skjerm() {
    const rammer = [...document.querySelectorAll('iframe, embed, object')]
      .map((r) => r.getBoundingClientRect()).filter((r) => r.width && r.height);
    while (skjold.length > rammer.length) skjold.pop().remove();
    rammer.forEach((r, i) => {
      if (!skjold[i]) {
        skjold[i] = document.createElement('div');
        skjold[i].dataset.tvSkjold = '1';
        document.documentElement.appendChild(skjold[i]);
      }
      skjold[i].style.cssText = 'all:initial;position:fixed;z-index:2147483645;left:' + r.left + 'px;top:' + r.top +
        'px;width:' + r.width + 'px;height:' + r.height + 'px';
    });
  }
  // Trykk i velgeren selv og i Angre-boblen skal slippe gjennom.
  const egen = (e) => e.composedPath().some((n) => (vert && n === vert) || n.dataset?.tvBoble);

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
    skjerm(); // siden kan ha flyttet seg siden sist
    if (laast || egen(e)) return;
    const el = under(e.clientX, e.clientY);
    if (brukbar(el) && el !== valgt) marker(el);
  }

  function klikk(e) {
    const el = under(e.clientX, e.clientY);
    if (!brukbar(el)) return;
    laast = true; stige = [];
    marker(el);
    skygge.getElementById('tekst').textContent = 'Trykk «Fjern», eller «Større» for å ta med det rundt';
  }

  function storre() {
    if (laast && valgt && valgt.parentElement && valgt.parentElement !== document.body) { stige.push(valgt); marker(valgt.parentElement); }
  }
  function mindre() { if (laast && stige.length) marker(stige.pop()); }

  // Angre-boblen (felles, kjerne/sideboble.js) står igjen nederst etter at velgeren er lukket.
  // Lagres det ikke (Chrome-synken er full), sier et banner øverst fra, med Prøv igjen.
  function lagreFeil(e, igjen) {
    TV_FEIL('fjern.lagre', e);
    TV_FEILBANNER({ tjeneste: 'Chrome-synk', kode: TV_FEILKODE(e) + ' – det du fjernet, er ikke husket', provIgjen: igjen });
  }
  function lagre(v) {
    endreListe((l) => (l.includes(v) ? l : [...l, v])).catch((e) => lagreFeil(e, () => lagre(v)));
  }
  function boble(v, el) {
    TV_BOBLE('Fjernet', { knapp: 'Angre', vedKnapp: () => {
      el.style.removeProperty('display'); // vises med en gang (stilarket slipper den når lista er lagret)
      endreListe((l) => l.filter((x) => x !== v)).catch((e) => TV_FEIL('fjern.angre', e));
    } });
  }

  function fjern() {
    if (!laast || !valgt) return;
    const v = velger(valgt);
    const el = valgt;
    el.style.setProperty('display', 'none', 'important');
    skjulte.set(el, v);
    lagre(v);
    skjerm(); // rammene kan ha flyttet seg da dette ble borte
    // Linja blir stående til han trykker «Ferdig» eller Esc – som regel er det mer å fjerne (Tor 23.12.2026)
    laast = false; stige = [];
    marker(null);
    skygge.getElementById('fjern').disabled = true;
    skygge.getElementById('storre').disabled = true;
    skygge.getElementById('tekst').textContent = 'Klikk på neste ting, eller trykk «Ferdig»';
    skygge.getElementById('avbryt').textContent = 'Ferdig';
    boble(v, el);
  }

  // Siden skal ikke reagere på trykk mens velgeren er åpen (lenker, nye faner, menyer som åpner seg på mousedown).
  // Lytterne settes når skriptet lastes, før moduler/faner.js og sidens egne: den som lytter først, får klikket
  // først. Satt i start() kom de for sent, og «Spør før nye faner» tok klikket på lenker (Tor 25.12.2026).
  function stopp(e) {
    if (!vert || egen(e)) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    if (e.type === 'click') klikk(e);
  }
  for (const type of ['click', 'auxclick', 'dblclick', 'mousedown', 'mouseup', 'pointerdown', 'pointerup']) {
    addEventListener(type, stopp, true);
  }

  function tast(e) {
    if (e.key === 'Escape') { e.preventDefault(); slutt(); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); storre(); }
    else if (e.key === 'ArrowDown') { e.preventDefault(); mindre(); }
    else if (e.key === 'Enter') { e.preventDefault(); fjern(); }
  }

  const flytt = () => { skjerm(); if (valgt) marker(valgt); };

  function slutt() {
    removeEventListener('mousemove', pek, true);
    removeEventListener('keydown', tast, true);
    removeEventListener('scroll', flytt, true);
    clearInterval(tidsur);
    skjold.forEach((d) => d.remove()); skjold = [];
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
    addEventListener('keydown', tast, true);
    addEventListener('scroll', flytt, true);
    skjerm();
    tidsur = setInterval(skjerm, 500); // reklamerammer kommer ofte sent
  }

  chrome.runtime.onMessage.addListener((m) => { if (m && m.tv === 'fjern') start(); });
})();
