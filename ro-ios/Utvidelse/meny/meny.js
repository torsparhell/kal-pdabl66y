// Menyen fra puslebiten i Safari (skisse 4): bare det som gjelder nettstedet du står på.
// Alt lagres med en gang du trykker; bakgrunnsskriptet sender det videre til appen.
(async () => {
  const { api } = RO;
  const [fane] = await api.tabs.query({ active: true, currentWindow: true });
  let url = null;
  try { url = new URL(fane && fane.url); } catch (e) { /* ingen adresse */ }
  if (!url || !/^https?:$/.test(url.protocol)) {
    document.getElementById('ingen').hidden = false;
    document.getElementById('merknad').hidden = true;
    return;
  }
  const side = RO.nettsted(url.hostname);
  document.getElementById('side').textContent = side;
  document.getElementById('blokkerTekst').textContent = `Blokker ${side}`;
  document.getElementById('pauseTekst').textContent = `Pause verktøyene på ${side}`;
  document.getElementById('liste').hidden = false;
  if (!navigator.maxTouchPoints) document.getElementById('indreRad').style.display = 'none'; // Mac har ingen indre skjerm
  // Det appen har endret, hentes før menyen viser valgene (ro-1). Svarer ikke appen, vises det vi har.
  await Promise.race([RO.send({ ro: 'synk', tving: true }).catch(() => {}), new Promise((r) => setTimeout(r, 800))]);

  // Alt lagres med en gang. Sa noe nei, står det i en linje nederst i menyen (oransje kant), og valget
  // vises som det faktisk er lagret.
  const status = document.getElementById('status');
  async function send(m) {
    let svar;
    try { svar = await RO.send(m); } catch (e) { svar = { feil: String((e && e.message) || e) }; }
    if (svar && svar.feil) {
      status.textContent = 'Ikke lagret: ' + svar.feil;
      RO.loggFeil(status.textContent);
      status.hidden = false;
      vis(await RO.hent());
      return false;
    }
    // Virker i Safari, men appen har den ikke ennå: sendes ved neste synk (etter-ro-05)
    status.hidden = !(svar && svar.venter);
    if (svar && svar.venter) {
      status.textContent = 'Ikke lagret i appen ennå: ' + svar.venter;
      RO.loggFeil(status.textContent);
    }
    return svar || true;
  }

  const segment = [...document.querySelectorAll('.segment button')];
  const pause = document.getElementById('pause');
  const indre = document.getElementById('indre');
  const vis = (innst) => {
    const j = RO.juster(innst, side);
    const valg = j.mork || 'folg';
    for (const b of segment) b.setAttribute('aria-checked', String(b.dataset.valg === valg));
    pause.checked = !!j.pauset;
    indre.value = j.indre || 'folg';
  };
  vis(await RO.hent());
  RO.lytt(vis);

  for (const b of segment) {
    b.addEventListener('click', () => {
      for (const x of segment) x.setAttribute('aria-checked', String(x === b));
      send({ ro: 'mork', side, valg: b.dataset.valg });
    });
  }
  indre.addEventListener('change', () => send({ ro: 'indre', side, valg: indre.value }));
  pause.addEventListener('change', async () => {
    if (await send({ ro: 'pause', side, paa: pause.checked })) api.tabs.reload(fane.id);
  });
  document.getElementById('fjern').addEventListener('click', async () => {
    await api.tabs.sendMessage(fane.id, { ro: 'plukk' }).catch(() => {});
    window.close();
  });
  // Blokkert-siden viser «Angre» i boblen nederst de første sekundene (ro-6), så Tor ikke låses ute ved et feiltrykk.
  document.getElementById('blokker').addEventListener('click', async () => {
    const svar = await send({ ro: 'blokker', side });
    if (!svar) return;
    await api.storage.local.set({ roNyBlokk: { side, tid: Date.now(), venter: svar.venter } });
    api.tabs.reload(fane.id);
    window.close();
  });
  document.getElementById('app').addEventListener('click', () => {
    api.tabs.create({ url: 'ro://verktoy' });
    window.close();
  });
})();
