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
  RO.send({ ro: 'synk', tving: true }).catch(() => {});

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
      RO.send({ ro: 'mork', side, valg: b.dataset.valg });
    });
  }
  indre.addEventListener('change', () => RO.send({ ro: 'indre', side, valg: indre.value }));
  pause.addEventListener('change', async () => {
    await RO.send({ ro: 'pause', side, paa: pause.checked });
    api.tabs.reload(fane.id);
  });
  document.getElementById('fjern').addEventListener('click', async () => {
    await api.tabs.sendMessage(fane.id, { ro: 'plukk' }).catch(() => {});
    window.close();
  });
  document.getElementById('blokker').addEventListener('click', async () => {
    await RO.send({ ro: 'blokker', side });
    api.tabs.reload(fane.id);
    window.close();
  });
  document.getElementById('app').addEventListener('click', () => {
    api.tabs.create({ url: 'ro://verktoy' });
    window.close();
  });
})();
