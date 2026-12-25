// «Spør før nye faner» (Tor 18.12.2026: «en hard blokkering mot at nettsider og linker kan åpne nye faner, da må
// jeg først bekrefte det via en popup fra verktøy», og popupen skal springe ut fra T-ikonet).
// Lenker med target=_blank og window.open (moduler/faner-side.js) stoppes, og en liten linje øverst i siden spør:
// «Ny fane: nettsted  Åpne · Åpne her · Alltid åpne · ✕» (Tor 20.12.2026: ikke stor popup/T-menyen lenger;
// «Alltid åpne» 21.12.2026: gjelder nettstedet du står på, med alle subdomener).
// Det Tor selv gjør med vilje – Ctrl-, Cmd- eller Shift-klikk og midtklikk – går rett gjennom.
// Av/på: tv.faner.spor (Innstillinger > Mas). Unntak per nettsted: tv.faner.sider ({ 'side.no': 'tillat' }).
(() => {
  let side = location.hostname;
  try { // i en ramme gjelder valget for nettstedet i adresselinja
    const a = location.ancestorOrigins;
    if (a && a.length) side = new URL(a[a.length - 1]).hostname;
  } catch (e) { /* bruk egen adresse */ }
  side = TV.nettsted(side);
  let spor = true;
  const merk = () => { if (document.documentElement) document.documentElement.dataset.tvFaner = spor ? 'spor' : 'tillat'; };
  merk();
  function les() {
    TV.hent(['tv.faner.spor', 'tv.faner.sider']).then((d) => {
      spor = !!d['tv.faner.spor'] && (d['tv.faner.sider'] || {})[side] !== 'tillat';
      merk();
    }).catch((e) => TV_FEIL('faner.les', e));
  }
  les();
  TV.lytt((n) => { if (n === 'tv.faner.spor' || n === 'tv.faner.sider') les(); });

  // sendMessage kan kaste eller gi undefined i stedet for et løfte (utvidelsen lastet på nytt e.l.) – tål begge.
  const send = (m) => {
    try { const p = chrome.runtime.sendMessage(m); if (p && p.catch) p.catch(() => {}); } catch (e) { /* utvidelsen er borte */ }
  };

  let sist = 0;
  function spør(url) {
    if (Date.now() - sist < 1500) return; // reklame som prøver mange ganger på rad: ett spørsmål holder
    sist = Date.now();
    send({ tv: 'nyFane', url });
  }

  // Målet er en ramme på samme side (eldre sider med meny til venstre): det er ingen ny fane (25.12.2026).
  function harRamme(navn) {
    const velger = `iframe[name="${CSS.escape(navn)}"], frame[name="${CSS.escape(navn)}"]`;
    for (let w = window, i = 0; w && i < 8; w = w.parent, i++) {
      try { if (w.document.querySelector(velger)) return true; } catch (e) { /* annet nettsted: kan ikke leses */ }
      if (w === w.parent) break;
    }
    return false;
  }

  addEventListener('click', (e) => {
    // Utvidelsen er oppdatert og dette er det gamle skriptet: linja kan ikke vises lenger, så alt slippes gjennom
    // (25.12.2026: lenkene var døde til siden ble lastet på nytt).
    if (!chrome.runtime?.id) { spor = false; merk(); return; }
    if (!spor || e.button !== 0 || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
    const a = e.composedPath().find((n) => n && (n.tagName === 'A' || n.tagName === 'AREA'));
    if (!a || !a.href || !/^https?:/i.test(a.href)) return;
    const navn = a.getAttribute('target') || document.querySelector('base[target]')?.getAttribute('target') || '';
    const mål = navn.toLowerCase();
    if (!mål || mål === '_self' || mål === '_top' || mål === '_parent') return;
    if (mål !== '_blank' && harRamme(navn)) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    spør(a.href);
  }, true);

  addEventListener('message', (e) => {
    if (e.source !== window || !e.data || typeof e.data.__tvFaner !== 'string') return;
    if (spor) spør(e.data.__tvFaner);
  });

  // Én liten linje øverst i siden (Tor 20.12.2026: menyen/boksen var «alt alt alt for stor popup. La det være en liten linje»).
  // Viser nettstedet fanen vil til, ikke hele adressen. Forsvinner selv etter 20 s eller med Esc (= ikke åpne).
  let vert = null, tidsur = 0;
  function boks(url) {
    if (window.top !== window) { try { window.top.postMessage({ __tvFaner: url }, '*'); } catch (e) { /* */ } return; }
    vert?.remove(); clearTimeout(tidsur);
    vert = document.createElement('div');
    const s = vert.attachShadow({ mode: 'closed' });
    s.innerHTML = `<style>:host{all:initial}
      .k{position:fixed;left:50%;transform:translateX(-50%);top:8px;z-index:2147483647;max-width:calc(100vw - 16px);box-sizing:border-box;
        display:flex;align-items:center;gap:2px;height:28px;padding:0 4px 0 12px;border-radius:14px;
        font:12px/1 -apple-system,system-ui,"Segoe UI",sans-serif;background:rgba(255,255,255,.96);color:#000;
        box-shadow:0 2px 10px rgba(0,0,0,.18);white-space:nowrap}
      .u{color:rgba(60,60,67,.6);margin-right:6px}
      button{font:600 12px -apple-system,system-ui,"Segoe UI",sans-serif;height:22px;padding:0 9px;border-radius:11px;border:none;
        background:none;color:#007aff;cursor:pointer}button:hover{background:rgba(120,120,128,.16)}
      #nei{color:rgba(60,60,67,.6);padding:0 7px}
      @media (prefers-color-scheme:dark){.k{background:rgba(44,44,46,.96);color:#fff}.u,#nei{color:rgba(235,235,245,.6)}button{color:#0a84ff}}</style>
      <div class="k" role="status">Ny fane<span class="u"></span><button id="ny">Åpne</button><button id="her">Åpne her</button><button id="alltid">Alltid åpne</button><button id="nei" title="Ikke åpne">✕</button></div>`;
    let navn = url;
    try { navn = new URL(url).hostname.replace(/^www\./, ''); } catch (e) { /* vis adressen */ }
    s.querySelector('.u').textContent = ': ' + navn;
    s.querySelector('.k').title = url;
    const lukk = () => { clearTimeout(tidsur); removeEventListener('keydown', esc, true); vert?.remove(); vert = null; };
    const esc = (e) => { if (e.key === 'Escape') lukk(); };
    addEventListener('keydown', esc, true);
    tidsur = setTimeout(lukk, 20000);
    s.getElementById('ny').addEventListener('click', () => { send({ tv: 'faneValg', valg: 'ny', url }); lukk(); });
    s.getElementById('her').addEventListener('click', () => { lukk(); location.href = url; });
    s.getElementById('nei').addEventListener('click', lukk);
    // «Alltid åpne» (Tor 21.12.2026): nettstedet du står på får åpne nye faner fra nå av, med alle subdomener
    // (side er alt gjort om med TV.nettsted). Samme nøkkel som «Nye faner her: Tillat» i T-menyen; angres der
    // eller i Innstillinger > Mas. Fanen åpnes med en gang.
    const alltid = s.getElementById('alltid');
    alltid.title = 'Nye faner fra ' + side + ' åpnes uten å spørre';
    alltid.addEventListener('click', () => {
      send({ tv: 'faneValg', valg: 'ny', url });
      lukk();
      TV.hent('tv.faner.sider').then((d) => TV.sett('tv.faner.sider', { ...(d || {}), [side]: 'tillat' }))
        .catch((e) => TV_FEIL('faner.alltid', e));
    });
    document.documentElement.appendChild(vert);
  }
  chrome.runtime.onMessage.addListener((m) => { if (m && m.tv === 'faneBoks' && window.top === window) boks(m.url); });
  if (window.top === window) {
    addEventListener('message', (e) => {
      if (e.source === window || !e.data || typeof e.data.__tvFaner !== 'string') return;
      if (spor && /^https?:/i.test(e.data.__tvFaner)) spør(e.data.__tvFaner);
    });
  }
})();
