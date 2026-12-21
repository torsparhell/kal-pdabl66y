// Innstillingssiden (skisse 2, Tor 12.12.2026): kategorier til venstre, radene til høyre.
// Tegnes ut fra kjerne/moduler.js. Alt lagres med en gang, og fjerning kan angres i boblen nederst.
(() => {
  const { el, les, skriv, std, bryter, valg, boble } = TVS;
  const nav = document.getElementById('kategorier');
  const rader = document.getElementById('rader');
  let aktiv = location.hash.slice(1) || TV_KATEGORIER[0].id;

  document.getElementById('versjon').textContent = 'Versjon ' + chrome.runtime.getManifest().version;

  function tegnNav() {
    nav.textContent = '';
    for (const k of TV_KATEGORIER) {
      const b = el('button');
      b.innerHTML = tvIkon(k.ikon);
      b.appendChild(el('span', '', k.navn));
      if (k.id === aktiv) b.setAttribute('aria-current', 'page');
      b.addEventListener('click', () => { aktiv = k.id; history.replaceState(null, '', '#' + k.id); tegn(); });
      nav.appendChild(b);
    }
  }

  function tekstdel(v) {
    const t = el('div', 'tekst');
    t.appendChild(el('div', 'navn', v.navn));
    if (Array.isArray(v.hjelp)) { // lang hjelp som korte linjer, ikke en grå tekstvegg (Tor 21.12.2026)
      const h = el('div', 'hjelp');
      const ul = el('ul');
      for (const linje of v.hjelp) ul.appendChild(el('li', '', linje));
      h.appendChild(ul);
      t.appendChild(h);
    } else if (v.hjelp) t.appendChild(el('div', 'hjelp', v.hjelp));
    return t;
  }

  async function tegnSteder(v) {
    const kart = (await les(v.nokkel, {})) || {};
    const boks = el('div');
    boks.appendChild(el('div', 'underoverskrift', v.navn));
    const steder = Object.keys(kart).sort();
    if (!steder.length) {
      const r = el('div', 'rad');
      r.appendChild(el('span', 'hjelp', v.tom));
      boks.appendChild(r);
    }
    for (const s of steder) {
      const r = el('div', 'rad');
      r.appendChild(el('span', 'navn', s));
      r.appendChild(el('span', 'merke', v.antall ? (kart[s].length === 1 ? '1 ting' : kart[s].length + ' ting') : ((v.merkelapper || {})[kart[s]] || '')));
      const x = el('button', 'fjern');
      x.innerHTML = tvIkon('kryss');
      x.setAttribute('aria-label', 'Fjern ' + s);
      x.title = 'Fjern';
      x.addEventListener('click', async () => {
        const naa = (await les(v.nokkel, {})) || {};
        const gammel = naa[s];
        delete naa[s];
        await skriv(v.nokkel, naa);
        tegn();
        boble('Fjernet ' + s, async () => {
          const igjen = (await les(v.nokkel, {})) || {};
          igjen[s] = gammel;
          await skriv(v.nokkel, igjen);
          tegn();
        });
      });
      r.appendChild(x);
      boks.appendChild(r);
    }
    return boks;
  }

  async function tegn() {
    tegnNav();
    const kat = TV_KATEGORIER.find((k) => k.id === aktiv) || TV_KATEGORIER[0];
    document.getElementById('tittel').textContent = kat.navn;
    const nytt = document.createDocumentFragment();
    for (const v of kat.valg) {
      if (v.type === 'steder') { nytt.appendChild(await tegnSteder(v)); continue; }
      if (v.type === 'side') {
        const r = el('div', 'rad');
        r.appendChild(tekstdel(v));
        const k = el('button', 'knapp', v.knapp);
        k.addEventListener('click', () => chrome.tabs.create({ url: chrome.runtime.getURL(v.side) }));
        r.appendChild(k);
        nytt.appendChild(r);
        continue;
      }
      const verdi = await les(v.nokkel, std(v));
      if (v.type === 'bryter') {
        const r = el('div', 'rad');
        r.appendChild(tekstdel(v));
        r.appendChild(bryter(v.navn, !!verdi, (paa) => skriv(v.nokkel, paa)));
        nytt.appendChild(r);
      } else if (v.type === 'valg') {
        const r = el('div', 'rad staa');
        r.appendChild(tekstdel(v));
        r.appendChild(valg(v.navn, v.alternativer, verdi, (ny) => skriv(v.nokkel, ny)));
        nytt.appendChild(r);
      }
    }
    rader.replaceChildren(nytt);
  }

  // Endres noe i menyen eller i en annen fane mens siden står åpen, tegnes den på nytt.
  // Egne endringer (bryteren du nettopp trykket) tegnes ikke på nytt, så animasjonen får gå ferdig.
  chrome.storage.onChanged.addListener((c, omraade) => { if (omraade === 'sync' && !TVS.egenEndring(c)) tegn(); });
  tegn();
})();
