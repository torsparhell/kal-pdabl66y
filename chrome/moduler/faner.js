// «Spør før nye faner» (Tor 18.12.2026: «en hard blokkering mot at nettsider og linker kan åpne nye faner, da må
// jeg først bekrefte det via en popup fra verktøy», og popupen skal springe ut fra T-ikonet).
// Lenker med target=_blank og window.open (moduler/faner-side.js) stoppes. Bakgrunnen åpner menyen på T-ikonet
// med valgene Åpne i ny fane / Åpne her / Ikke åpne. Godtar ikke Chrome det, vises samme boks øverst i siden.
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

  let sist = 0;
  async function spør(url) {
    if (Date.now() - sist < 1500) return; // reklame som prøver mange ganger på rad: ett spørsmål holder
    sist = Date.now();
    // Svaret kommer ikke tilbake når menyen åpner seg; bakgrunnen ber om boksen selv hvis Chrome sier nei.
    chrome.runtime.sendMessage({ tv: 'nyFane', url }).catch(() => {});
  }

  addEventListener('click', (e) => {
    if (!spor || e.button !== 0 || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
    const a = e.composedPath().find((n) => n && (n.tagName === 'A' || n.tagName === 'AREA'));
    if (!a || !a.href || !/^https?:/i.test(a.href)) return;
    const mål = (a.getAttribute('target') || document.querySelector('base[target]')?.getAttribute('target') || '').toLowerCase();
    if (!mål || mål === '_self' || mål === '_top' || mål === '_parent') return;
    e.preventDefault();
    e.stopImmediatePropagation();
    spør(a.href);
  }, true);

  addEventListener('message', (e) => {
    if (e.source !== window || !e.data || typeof e.data.__tvFaner !== 'string') return;
    if (spor) spør(e.data.__tvFaner);
  });

  // Reserve når Chrome ikke lar menyen åpne seg: samme valg i en boks øverst i siden (bare i toppvinduet).
  let vert = null;
  function boks(url) {
    if (window.top !== window) { try { window.top.postMessage({ __tvFaner: url }, '*'); } catch (e) { /* */ } return; }
    vert?.remove();
    vert = document.createElement('div');
    const s = vert.attachShadow({ mode: 'closed' });
    s.innerHTML = `<style>:host{all:initial}
      .k{position:fixed;left:50%;transform:translateX(-50%);top:14px;z-index:2147483647;width:min(560px,calc(100vw - 28px));box-sizing:border-box;
        font:14px/1.35 -apple-system,system-ui,"Segoe UI",sans-serif;background:#fff;color:#000;border-radius:14px;padding:12px;
        box-shadow:0 8px 30px rgba(0,0,0,.25);display:flex;flex-direction:column;gap:4px}
      .t{font-weight:600}.u{color:rgba(60,60,67,.6);font-size:12px;overflow-wrap:anywhere}.b{display:flex;gap:8px;margin-top:6px}
      button{flex:1;font:600 14px -apple-system,system-ui,"Segoe UI",sans-serif;min-height:36px;border-radius:10px;border:none;
        background:rgba(120,120,128,.16);color:inherit;cursor:pointer}.h{background:#007aff;color:#fff}
      @media (prefers-color-scheme:dark){.k{background:#1c1c1e;color:#fff}.u{color:rgba(235,235,245,.6)}}</style>
      <div class="k" role="dialog"><div class="t">Siden vil åpne en ny fane</div><div class="u"></div>
      <div class="b"><button class="h" id="ny">Åpne i ny fane</button><button id="her">Åpne her</button><button id="nei">Ikke åpne</button></div></div>`;
    s.querySelector('.u').textContent = url;
    const lukk = () => { vert?.remove(); vert = null; };
    s.getElementById('ny').addEventListener('click', () => { chrome.runtime.sendMessage({ tv: 'faneValg', valg: 'ny', url }).catch(() => {}); lukk(); });
    s.getElementById('her').addEventListener('click', () => { lukk(); location.href = url; });
    s.getElementById('nei').addEventListener('click', lukk);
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
