// Felles boble og feilbanner for alt Tors verktøy viser inne i nettsider (kodegjennomgang 21.12.2026: seks ulike
// bobler med ulikt utseende). Innholdsskript bruker disse; egne sider (meny, innstillinger) bruker TVS i skjema.js.
//
// TV_BOBLE(tekst, { knapp: 'Angre', vedKnapp, i: element, tid: 7000 })
//   Liten boble nederst som i Mail, med én knapp (vanligvis Angre). Glir inn og ut. Én om gangen.
//   spiller: true legger den i videospilleren (i), over kontrollene, som sponsorboblen alltid har stått.
// TV_FEILBANNER({ tjeneste, kode, provIgjen, i })
//   Banner øverst (Tors regel 13.12.2026): hvilken tjeneste som feilet, feilkoden og «Prøv igjen».
//   Står til du lukker det eller trykker Prøv igjen. Oransje, aldri rødt. Feilen skal også til app_feil (TV_FEIL).
(() => {
  if (globalThis.TV_BOBLE) return;
  const STIL = `:host{all:initial}
    .b{position:fixed;left:50%;z-index:2147483647;display:flex;align-items:center;gap:12px;box-sizing:border-box;
      max-width:calc(100vw - 24px);font:14px/1.3 -apple-system,system-ui,"Segoe UI",sans-serif;border-radius:12px;
      box-shadow:0 8px 30px rgba(0,0,0,.3);opacity:0;transition:opacity .2s ease,transform .25s ease}
    .b.inn{opacity:1;transform:translateX(-50%) translateY(0)!important}
    .nede{bottom:24px;transform:translateX(-50%) translateY(12px);background:#1c1c1e;color:#fff;padding:8px 8px 8px 16px}
    .spiller{position:absolute;bottom:76px;z-index:70;transform:translateX(-50%) translateY(8px);background:rgba(20,20,20,.92);color:#fff;
      padding:8px 8px 8px 14px;font-size:13px}
    .oppe{top:12px;transform:translateX(-50%) translateY(-12px);background:#fff;color:#000;padding:8px 8px 8px 14px;
      border-left:4px solid #ff9500}
    .t{white-space:normal}.t b{font-weight:600}
    button{font:600 14px -apple-system,system-ui,"Segoe UI",sans-serif;min-height:32px;padding:0 12px;border:none;border-radius:9px;
      background:transparent;color:#0a84ff;cursor:pointer;white-space:nowrap}
    .oppe button{color:#007aff}.oppe .x{color:rgba(60,60,67,.6);padding:0 8px}
    .spiller button{color:#fff;background:#3b82f6;min-height:28px;font-size:13px;border-radius:7px;padding:0 10px}
    @media (prefers-color-scheme:dark){.nede{background:#f2f2f7;color:#000}.nede button{color:#007aff}
      .oppe{background:#2c2c2e;color:#fff}.oppe button{color:#0a84ff}.oppe .x{color:rgba(235,235,245,.6)}}`;

  function lag(klasse, i) {
    const vert = document.createElement('div');
    vert.dataset.tvBoble = '1'; // så sidenes egne MutationObserver-e kan overse den
    const s = vert.attachShadow({ mode: 'closed' });
    s.innerHTML = '<style>' + STIL + '</style><div class="b ' + klasse + '" role="status"></div>';
    (i || document.documentElement).appendChild(vert);
    const b = s.querySelector('.b');
    requestAnimationFrame(() => requestAnimationFrame(() => b.classList.add('inn')));
    let borte = false;
    const fjern = () => {
      if (borte) return;
      borte = true;
      b.classList.remove('inn');
      setTimeout(() => vert.remove(), 250);
    };
    // Trykk i boblen skal ikke nå siden under (YouTube-spilleren pauser ellers).
    ['mousedown', 'pointerdown', 'click', 'dblclick', 'keydown'].forEach((t) => b.addEventListener(t, (e) => e.stopPropagation()));
    return { b, fjern };
  }

  let nede = null;
  globalThis.TV_BOBLE = (tekst, { knapp, vedKnapp, i, tid = 7000, spiller = false } = {}) => {
    nede?.fjern();
    const n = (nede = lag(spiller && i ? 'spiller' : 'nede', i));
    const t = document.createElement('span');
    t.className = 't';
    t.textContent = tekst;
    n.b.appendChild(t);
    if (knapp) {
      const k = document.createElement('button');
      k.textContent = knapp;
      k.addEventListener('click', () => { n.fjern(); vedKnapp && vedKnapp(); });
      n.b.appendChild(k);
    }
    setTimeout(n.fjern, tid);
    return n.fjern;
  };

  let oppe = null;
  globalThis.TV_FEILBANNER = ({ tjeneste, kode, provIgjen, i } = {}) => {
    oppe?.fjern();
    const n = (oppe = lag('oppe', i));
    n.b.setAttribute('role', 'alert');
    const t = document.createElement('span');
    t.className = 't';
    const f = document.createElement('b');
    f.textContent = tjeneste || 'Tors verktøy';
    t.append(f, document.createTextNode(': ' + (kode || 'ukjent feil')));
    n.b.appendChild(t);
    if (provIgjen) {
      const k = document.createElement('button');
      k.textContent = 'Prøv igjen';
      k.addEventListener('click', () => { n.fjern(); provIgjen(); });
      n.b.appendChild(k);
    }
    const x = document.createElement('button');
    x.className = 'x';
    x.textContent = '✕';
    x.title = 'Lukk';
    x.addEventListener('click', n.fjern);
    n.b.appendChild(x);
    return n.fjern;
  };

  // Chrome-synk og andre feil gir lange engelske meldinger. Banneret viser bare koden (det første ordet i store
  // bokstaver, f.eks. QUOTA_BYTES_PER_ITEM) eller en kort tekst; hele meldingen går til app_feil.
  globalThis.TV_FEILKODE = (e) => {
    const m = String((e && e.message) || e || '');
    const kode = m.match(/\b[A-Z][A-Z0-9_]{3,}\b/) || m.match(/\b(HTTP )?\d{3}\b/);
    return kode ? kode[0] : (m.length <= 60 ? m : 'ukjent feil');
  };
})();
