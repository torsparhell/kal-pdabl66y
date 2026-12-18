// Menyen på T-knappen (skisse 2, Tor 12.12.2026): bare det som gjelder nettstedet du står på,
// pluss veien til Innstillinger. Alt annet ligger på innstillingssiden.
(async () => {
  const { el, les, skriv, std, bryter, valg } = TVS;
  const rader = document.getElementById('rader');

  // Utviklerkopien (lastet inn upakket) får en egen rad for å hente ny versjon fra mappa (Tor 14.12.2026).
  chrome.management.getSelf((meg) => {
    if (!meg || meg.installType !== 'development') return;
    const b = el('button', 'rad lenke');
    b.innerHTML = '<span class="navn">' + tvIkon('last') + '</span>';
    b.querySelector('.navn').appendChild(el('span', '', 'Last inn ny versjon'));
    b.appendChild(el('span', 'merke', meg.versionName || meg.version));
    b.addEventListener('click', () => chrome.runtime.reload());
    document.body.appendChild(b);
    // Har utviklerkopien nettopp oppdatert seg selv: si det øverst, og ta bort «ny»-merket.
    chrome.storage.local.get('tv.utvikling.ny', (d) => {
      if (!d['tv.utvikling.ny']) return;
      const r = el('div', 'rad nyversjon');
      r.appendChild(el('span', '', 'Oppdatert til ' + (meg.versionName || meg.version)));
      document.querySelector('.topp').after(r);
      chrome.storage.local.remove('tv.utvikling.ny');
      chrome.action.setBadgeText({ text: '' });
    });
  });

  const lenke = document.getElementById('innstillinger');
  lenke.innerHTML = '<span class="navn">' + tvIkon('tannhjul') + 'Innstillinger</span>' + tvIkon('pil');
  lenke.addEventListener('click', () => chrome.runtime.openOptionsPage());

  const [fane] = await chrome.tabs.query({ active: true, currentWindow: true });
  let url = null;
  // ?adresse=… brukes bare av testen, som må åpne menyen som en vanlig fane.
  const prove = new URLSearchParams(location.search).get('adresse');
  try { url = new URL(prove || fane.url); } catch (e) { /* ingen adresse */ }
  const vanlig = url && (url.protocol === 'https:' || url.protocol === 'http:');
  const sted = vanlig ? TV.nettsted(url.hostname) : null;
  document.getElementById('sted').textContent = sted || 'Tors verktøy';

  // En nettside har prøvd å åpne en ny fane (moduler/faner.js): spørsmålet øverst i menyen.
  const { 'tv.faner.venter': venter } = await chrome.storage.session.get('tv.faner.venter');
  if (venter && fane && venter.fane === fane.id && Date.now() - venter.tid < 120000) {
    const k = el('div', 'faneboks');
    k.appendChild(el('div', 'tittel', 'Siden vil åpne en ny fane'));
    k.appendChild(el('div', 'adr', venter.url));
    const b = el('div', 'knapper');
    const ferdig = async () => { await chrome.storage.session.remove('tv.faner.venter'); window.close(); };
    const ny = el('button', 'hoved', 'Åpne i ny fane');
    ny.addEventListener('click', async () => {
      await chrome.tabs.create({ url: venter.url, index: fane.index + 1, openerTabId: fane.id });
      ferdig();
    });
    const her = el('button', '', 'Åpne her');
    her.addEventListener('click', async () => { await chrome.tabs.update(fane.id, { url: venter.url }); ferdig(); });
    const nei = el('button', '', 'Ikke åpne');
    nei.addEventListener('click', ferdig);
    b.append(ny, her, nei);
    k.appendChild(b);
    document.querySelector('.topp').after(k);
  } else if (venter) chrome.storage.session.remove('tv.faner.venter');

  if (!vanlig) {
    const r = el('div', 'rad');
    r.appendChild(el('span', 'hjelp', 'Chromes egne sider kan ikke endres av utvidelser.'));
    rader.appendChild(r);
    return;
  }

  // Valg som lagres per nettsted. Rader merket «sist» kommer etter «Fjern noe på siden» (skissen 18.12.2026).
  async function tegnSted(v) {
    const kart = (await les(v.nokkel, {})) || {};
    if (v.bryter) { // av/på for dette nettstedet: lagres som { 'nettsted.no': true }
      const r = el('div', 'rad');
      const navn = el('span', 'navn');
      navn.innerHTML = tvIkon(v.ikon);
      navn.appendChild(el('span', '', v.navn));
      r.appendChild(navn);
      r.appendChild(bryter(v.navn, !!kart[sted], async (paa) => {
        const naa = (await les(v.nokkel, {})) || {};
        if (paa) naa[sted] = true; else delete naa[sted];
        skriv(v.nokkel, naa);
      }));
      rader.appendChild(r);
      return;
    }
    const r = el('div', 'rad staa');
    const navn = el('div', 'navn');
    navn.innerHTML = tvIkon(v.ikon);
    navn.appendChild(el('span', '', v.navn));
    r.appendChild(navn);
    r.appendChild(valg(v.navn, v.alternativer, kart[sted] || null, async (verdi) => {
      const naa = (await les(v.nokkel, {})) || {};
      if (verdi) naa[sted] = verdi; else delete naa[sted];
      skriv(v.nokkel, naa);
    }));
    rader.appendChild(r);
  }

  for (const v of TV_STEDSVALG) if (!v.sist) await tegnSted(v);

  // «Fjern noe på siden»: menyen lukkes, og velgeren åpnes i selve siden (moduler/fjern.js).
  const fjernKnapp = el('button', 'rad lenke');
  fjernKnapp.style.color = 'inherit';
  fjernKnapp.innerHTML = '<span class="navn">' + tvIkon('saks') + '</span>';
  fjernKnapp.querySelector('.navn').appendChild(el('span', '', 'Fjern noe på siden'));
  fjernKnapp.addEventListener('click', async () => {
    try { await chrome.tabs.sendMessage(fane.id, { tv: 'fjern' }); window.close(); }
    catch (e) { TV_FEIL('meny.fjern', e); fjernKnapp.querySelector('.navn span').textContent = 'Last siden på nytt først'; }
  });
  rader.appendChild(fjernKnapp);
  const fjernet = ((await les('tv.fjern.sider', {})) || {})[sted] || [];
  if (fjernet.length) {
    const r = el('div', 'rad');
    const navn = el('span', 'navn');
    navn.innerHTML = tvIkon('oye');
    navn.appendChild(el('span', '', 'Fjernet her: ' + (fjernet.length === 1 ? '1 ting' : fjernet.length + ' ting')));
    r.appendChild(navn);
    const vis = el('button', 'knapp', 'Vis igjen');
    vis.addEventListener('click', async () => {
      const kart = (await les('tv.fjern.sider', {})) || {};
      const gammel = kart[sted];
      delete kart[sted];
      await skriv('tv.fjern.sider', kart);
      r.remove();
      TVS.boble('Viser alt igjen', async () => {
        const igjen = (await les('tv.fjern.sider', {})) || {};
        igjen[sted] = gammel;
        await skriv('tv.fjern.sider', igjen);
        rader.insertBefore(r, fjernKnapp.nextSibling);
      });
    });
    r.appendChild(vis);
    rader.appendChild(r);
  }

  for (const v of TV_STEDSVALG) if (v.sist) await tegnSted(v);

  // Brytere som bare gjelder bestemte nettsteder (for eksempel YouTube).
  for (const kat of TV_KATEGORIER) {
    for (const v of kat.valg) {
      if (!v.meny || !sted.startsWith(v.meny + '.')) continue;
      if (v.type === 'side') { // egen side som åpnes i menyen (Tekstretter)
        const b = el('button', 'rad lenke');
        b.style.color = 'inherit';
        b.innerHTML = '<span class="navn">' + tvIkon(kat.ikon) + '</span>' + tvIkon('frem');
        b.querySelector('.navn').appendChild(el('span', '', v.navn));
        b.addEventListener('click', () => { location.href = '../' + v.side; });
        rader.appendChild(b);
        continue;
      }
      if (v.type !== 'bryter') continue;
      const r = el('div', 'rad');
      const navn = el('span', 'navn');
      navn.innerHTML = tvIkon(kat.ikon);
      navn.appendChild(el('span', '', v.navn));
      r.appendChild(navn);
      r.appendChild(bryter(v.navn, !!(await les(v.nokkel, std(v))), (paa) => skriv(v.nokkel, paa)));
      rader.appendChild(r);
    }
  }
})();
