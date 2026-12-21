// Felles byggeklosser for menyen og innstillingssiden: bryter, valgknapper og angre-boble.
// Alt lagres i samme øyeblikk det endres (ingen Lagre-knapp).
const TVS = (() => {
  const el = (tag, klasse, tekst) => {
    const e = document.createElement(tag);
    if (klasse) e.className = klasse;
    if (tekst != null) e.textContent = tekst;
    return e;
  };

  const les = (nokkel, std) =>
    new Promise((ok) => chrome.storage.sync.get({ [nokkel]: std }, (d) => ok(d[nokkel])));
  // Det vi selv nettopp har skrevet, så innstillingssiden ikke tegner seg på nytt for egne endringer (bryteren
  // hoppet midt i animasjonen, kodegjennomgang 21.12.2026). Feiler lagringen (Chrome-synk full), sier et banner
  // øverst fra med Prøv igjen, og feilen går til app_feil. Gir true når det ble lagret.
  const egne = new Map();
  const skriv = (nokkel, verdi) => new Promise((ok) => {
    egne.set(nokkel, JSON.stringify(verdi));
    chrome.storage.sync.set({ [nokkel]: verdi }, () => {
      const f = chrome.runtime.lastError;
      if (!f) return ok(true);
      egne.delete(nokkel);
      if (globalThis.TV_FEIL) TV_FEIL('innstillinger.lagre ' + nokkel, f.message);
      feil('Chrome-synk', (f.message.match(/\b[A-Z][A-Z0-9_]{3,}\b/) || ['lagret ikke'])[0], () => skriv(nokkel, verdi));
      ok(false);
    });
  });
  // Sann når endringen kom fra denne siden selv (sammenlignet med det vi skrev).
  const egenEndring = (endringer) => Object.entries(endringer).every(([n, e]) => {
    const v = egne.get(n);
    if (v === undefined || v !== JSON.stringify(e.newValue)) return false;
    egne.delete(n);
    return true;
  });
  const std = (v) => (v.std !== undefined ? v.std : TV.STANDARD[v.nokkel]);

  function bryter(navn, paa, vedEndring) {
    const b = el('button', 'bryter');
    b.setAttribute('role', 'switch');
    b.setAttribute('aria-label', navn);
    b.setAttribute('aria-checked', paa ? 'true' : 'false');
    b.addEventListener('click', () => {
      const ny = b.getAttribute('aria-checked') !== 'true';
      b.setAttribute('aria-checked', ny ? 'true' : 'false');
      vedEndring(ny);
    });
    return b;
  }

  function valg(navn, alternativer, valgt, vedEndring) {
    const g = el('div', 'valg');
    g.setAttribute('role', 'group');
    g.setAttribute('aria-label', navn);
    for (const [verdi, tekst] of alternativer) {
      const k = el('button', '', tekst);
      k.setAttribute('aria-pressed', verdi === valgt ? 'true' : 'false');
      k.addEventListener('click', () => {
        g.querySelectorAll('button').forEach((x) => x.setAttribute('aria-pressed', x === k ? 'true' : 'false'));
        vedEndring(verdi);
      });
      g.appendChild(k);
    }
    return g;
  }

  // Glir inn og ut (stil.css: .boble og .boble.inn).
  let bobleTid = null;
  const ut = (b) => { b.classList.remove('inn'); setTimeout(() => b.remove(), 250); };
  function boble(tekst, angre) {
    document.querySelectorAll('.boble').forEach((b) => b.remove());
    clearTimeout(bobleTid);
    const b = el('div', 'boble');
    b.setAttribute('role', 'status');
    b.appendChild(el('span', '', tekst));
    const k = el('button', '', 'Angre');
    k.addEventListener('click', () => { ut(b); angre(); });
    b.appendChild(k);
    document.body.appendChild(b);
    requestAnimationFrame(() => requestAnimationFrame(() => b.classList.add('inn')));
    bobleTid = setTimeout(() => ut(b), 7000);
  }

  // Feilbanner øverst (Tors regel 13.12.2026): tjenesten, feilkoden og «Prøv igjen». Står til det lukkes.
  function feil(tjeneste, kode, provIgjen) {
    document.querySelectorAll('.feilbanner').forEach((b) => b.remove());
    const b = el('div', 'feilbanner');
    b.setAttribute('role', 'alert');
    const t = el('span');
    t.append(el('b', '', tjeneste), document.createTextNode(': ' + kode));
    b.appendChild(t);
    if (provIgjen) {
      const k = el('button', 'igjen', 'Prøv igjen');
      k.addEventListener('click', () => { b.remove(); provIgjen(); });
      b.appendChild(k);
    }
    const x = el('button', 'lukk', '✕');
    x.title = 'Lukk';
    x.addEventListener('click', () => b.remove());
    b.appendChild(x);
    document.body.prepend(b);
  }

  return { el, les, skriv, egenEndring, std, bryter, valg, boble, feil };
})();
