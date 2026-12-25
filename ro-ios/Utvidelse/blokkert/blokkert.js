// Siden du ser når du åpner et blokkert nettsted (skisse 5). «Åpne likevel» kommer etter 10 sekunder
// når nettstedet har pusterom (ett valg per nettsted). Da er nettstedet åpent i 10 minutter.
(async () => {
  const { api } = RO;
  const q = new URLSearchParams(location.search);
  const adresse = q.get('u') || '';
  const side = q.get('s') || '';
  const innst = await RO.hent();
  const regel = innst.blokkert.find((b) => b.side === side) || { modus: 'alltid' };
  const pusterom = RO.harPusterom(regel, innst);

  document.getElementById('tittel').textContent = `Du ville holde deg unna ${side}`;
  document.getElementById('regel').textContent = 'Blokkert ' + RO.beskriv(regel).replace(/ · pusterom$/, '').replace(/^Alltid$/, 'alltid').replace(/^Hverdager/, 'hverdager')
      .replace(/^Helg/, 'i helgene').replace(/^Hver dag/, 'hver dag')
    + (pusterom ? '. Pusterom: vent litt, så er det åpent i 10 minutter' : '');

  // Nettopp blokkert fra menyen: Angre i boblen nederst (ro-6) – tar bort blokkeringen og åpner siden igjen.
  const ny = (await api.storage.local.get('roNyBlokk')).roNyBlokk;
  if (ny && ny.side === side && Date.now() - ny.tid < 15000) {
    await api.storage.local.remove('roNyBlokk');
    if (ny.venter) RO.feilbanner('Ro', 'ikke lagret i appen ennå (' + ny.venter + ')');
    const boble = RO.boble('Blokkert', 'Angre', async () => {
      const svar = await RO.send({ ro: 'avblokker', side }).catch((e) => ({ feil: String(e && e.message || e) }));
      if (svar && svar.feil) { RO.feilbanner('Ro', 'ikke angret (' + svar.feil + ')'); return; }
      if (svar && svar.venter) RO.loggFeil('Ro: ikke angret i appen ennå (' + svar.venter + ')');
      if (/^https?:/.test(adresse)) location.replace(adresse);
    });
    // Boblen skal ikke dekke knappene: siden får plass til den nederst, og ved stor skrift rulles knappene fri
    // (regnes ut på nytt når størrelsen på siden eller boblen endrer seg, til han ruller selv eller boblen er borte)
    let rullet = false;
    const plass = () => {
      document.body.style.paddingBottom = `calc(${boble.boks.offsetHeight + 28}px + env(safe-area-inset-bottom))`;
      rullet = document.documentElement.scrollHeight > innerHeight;
      if (rullet) scrollTo(0, document.documentElement.scrollHeight);
    };
    const vakt = new ResizeObserver(plass);
    vakt.observe(boble.boks);
    vakt.observe(document.querySelector('main'));
    addEventListener('resize', plass);
    const slutt = () => { vakt.disconnect(); removeEventListener('resize', plass); };
    addEventListener('touchstart', slutt, { once: true, passive: true });
    addEventListener('wheel', slutt, { once: true, passive: true });
    setTimeout(() => { slutt(); if (!rullet) document.body.style.paddingBottom = ''; }, 7000); // rullet: ikke hopp under fingeren
  }

  const tilbake = document.getElementById('tilbake');
  if (history.length <= 1) tilbake.textContent = 'Lukk fanen';
  tilbake.addEventListener('click', () => {
    if (history.length > 1) history.back();
    else window.close();
  });

  if (!pusterom) return;
  const knapp = document.getElementById('likevel');
  knapp.hidden = false;
  let igjen = 10;
  const tikk = setInterval(() => {
    igjen -= 1;
    if (igjen > 0) { knapp.textContent = `Åpne likevel om ${igjen}\u00a0s`; return; }
    clearInterval(tikk);
    knapp.disabled = false;
    knapp.textContent = 'Åpne i 10 minutter';
  }, 1000);
  knapp.addEventListener('click', async () => {
    const t = (await api.storage.local.get('roTillatt')).roTillatt || {};
    for (const n in t) if (t[n] < Date.now()) delete t[n];
    t[side] = Date.now() + 10 * 60 * 1000;
    if (/^https?:/.test(adresse)) t[RO.vertNokkel(new URL(adresse).hostname)] = t[side];
    await api.storage.local.set({ roTillatt: t });
    if (/^https?:/.test(adresse)) location.replace(adresse);
  });
})();
