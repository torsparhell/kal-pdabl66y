// «Fjern noe på siden» fra menyen i Safari. Tor trykker på det han vil ha bort; «Større» tar med det rundt, «Mindre» går tilbake mot det han trykket på.
// Velgeren lagres per nettsted (sider[side].fjernet) og kan angres under Nettsteder i appen.
(() => {
  if (window.top !== window) return;
  const side = RO.nettsted(location.hostname);
  let valgt = null, kjerne = null, vert = null, skygge = null, merke = null;

  // Velgeren skal treffe akkurat det som ble fjernet, også etter omlasting: hvert forsøk sjekkes mot elementet selv.
  // Før ble «#id tag» brukt (= noe inni #id) og en usjekket velger var reserven (kodegjennomgang 21.12.2026).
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
    const sti = []; // reserve: hele stien fra <body> med plassnummer – alltid ett treff
    for (let x = el; x && x !== document.body && x !== document.documentElement; x = x.parentElement) {
      const n = x.parentElement ? [...x.parentElement.children].filter((s) => s.tagName === x.tagName).indexOf(x) + 1 : 1;
      sti.unshift(x.tagName.toLowerCase() + ':nth-of-type(' + n + ')');
    }
    return 'body > ' + sti.join(' > ');
  }

  // Lesbar beskrivelse til Nettsteder i appen (ro-5): hva slags ting og teksten i den, f.eks. «Boks: Abonner nå».
  // Kortes ved et ord, uten «…» (Tors regel).
  function navn(el) {
    const typer = { IMG: 'Bilde', PICTURE: 'Bilde', VIDEO: 'Video', IFRAME: 'Innebygd innhold', ASIDE: 'Sidefelt', NAV: 'Meny',
      HEADER: 'Toppfelt', FOOTER: 'Bunnfelt', FORM: 'Skjema', BUTTON: 'Knapp', A: 'Lenke', ARTICLE: 'Artikkel', UL: 'Liste' };
    const type = typer[el.tagName] || (el.querySelector('video') ? 'Video' : el.querySelector('img') && !(el.innerText || '').trim() ? 'Bilde' : 'Boks');
    let t = (el.getAttribute('aria-label') || el.getAttribute('alt') || el.innerText || el.getAttribute('title') || '').replace(/\s+/g, ' ').trim();
    if (t.length > 50) t = t.slice(0, 50).replace(/\s+\S*$/, '');
    return t ? type + ': ' + t : type;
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
      .linje{position:fixed;left:calc(10px + env(safe-area-inset-left));right:calc(10px + env(safe-area-inset-right));top:calc(10px + env(safe-area-inset-top));z-index:2147483647;
        font:-apple-system-body;font-family:-apple-system,system-ui,sans-serif;background:#fff;color:#000;border-radius:16px;
        padding:12px;box-shadow:0 8px 30px rgba(0,0,0,.25);display:flex;flex-direction:column;gap:8px}
      @media (prefers-color-scheme:dark){.linje{background:#1c1c1e;color:#fff}}
      p{margin:0}.b{display:flex;flex-wrap:wrap;gap:8px}
      button{flex:1 0 auto;padding:0 10px;font:-apple-system-headline;min-height:44px;border-radius:12px;border:none;background:rgba(120,120,128,.16);color:inherit}
      button:disabled{opacity:.4}.h{background:#2E8B7A;color:#fff}
      #merke{position:fixed;display:none;z-index:2147483646;pointer-events:none;border:2px solid #2E8B7A;background:rgba(46,139,122,.18);border-radius:4px}
      @media (prefers-color-scheme:dark){.h{background:#4FC4AA;color:#000}#merke{border-color:#4FC4AA;background:rgba(79,196,170,.18)}}</style>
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
    skygge.getElementById('fjern').addEventListener('click', async () => {
      if (!valgt) return;
      const el = valgt, v = velger(el);
      el.style.setProperty('display', 'none', 'important');
      slutt();
      // Angre i boblen der Tor står (ro-6). Lagres det ikke, kommer tingen tilbake og banneret sier fra (ro-1).
      RO.boble('Fjernet', 'Angre', () => {
        el.style.removeProperty('display');
        RO.send({ ro: 'angreFjern', side, velger: v }).catch((e) => ({ feil: String(e && e.message || e) })).then((s) => {
          if (s && s.feil) { el.style.setProperty('display', 'none', 'important'); RO.feilbanner('Ro', 'ikke angret (' + s.feil + ')'); }
          else if (s && s.venter) RO.feilbanner('Ro', 'ikke lagret i appen ennå (' + s.venter + ')');
        });
      });
      let svar = null;
      try { svar = await RO.send({ ro: 'fjern', side, velger: v, navn: navn(el) }); } catch (e) { svar = { feil: String(e && e.message || e) }; }
      if (svar && svar.feil) {
        el.style.removeProperty('display');
        RO.feilbanner('Ro', 'ikke lagret (' + svar.feil + ')');
      } else if (svar && svar.venter) RO.feilbanner('Ro', 'ikke lagret i appen ennå (' + svar.venter + ')');
    });
    document.documentElement.appendChild(vert);
    addEventListener('click', trykk, true);
  }

  RO.api.runtime.onMessage.addListener((m) => { if (m && m.ro === 'plukk') start(); });
})();
