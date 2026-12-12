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
  const skriv = (nokkel, verdi) => new Promise((ok) => chrome.storage.sync.set({ [nokkel]: verdi }, ok));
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

  let bobleTid = null;
  function boble(tekst, angre) {
    document.querySelectorAll('.boble').forEach((b) => b.remove());
    clearTimeout(bobleTid);
    const b = el('div', 'boble');
    b.setAttribute('role', 'status');
    b.appendChild(el('span', '', tekst));
    const k = el('button', '', 'Angre');
    k.addEventListener('click', () => { b.remove(); angre(); });
    b.appendChild(k);
    document.body.appendChild(b);
    bobleTid = setTimeout(() => b.remove(), 7000);
  }

  return { el, les, skriv, std, bryter, valg, boble };
})();
