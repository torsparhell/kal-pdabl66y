// Lydutjevning – jevner ut lyden på YouTube (Tor 11.12.2026, skisse B).
// Knapp i spilleren ved siden av lydstyrken. Trykk åpner et lite panel med på/av og styrke.
// Lyden sendes gjennom lydutjevning-prosessor.js. Null forsinkelse: ingen framsyn.

(() => {
  const NOKLER = { paa: 'lydPaa', styrke: 'lydStyrke', bass: 'lydBass', kurve: 'tv.yt.kurve' };
  let kurve = true; // «Lydstyrke etter hørselen» (Tor 21.12.2026) – selve kurven: youtube-kurve-side.js
  let paa = false;
  let styrke = 70;
  let bass = 0; // «Mindre bass» 0–100 % (Tor 12.12.2026: utjevningen sendte mye til subwooferen)
  const BASS_MAKS_DB = -18; // 100 % = 18 dB mindre bass
  const BASS_HZ = 160;      // alt under ca. 160 Hz dempes
  let ctx = null;
  let laster = null;
  const noder = new WeakMap(); // video → AudioWorkletNode
  const bassFilter = new WeakMap(); // video → BiquadFilterNode (lowshelf, ingen forsinkelse)
  const VENTER = new Error('venter på trykk');
  let venter = false;

  const hint = (v) => {
    if (!paa || v == 0) return 'Av, lyden er urørt';
    if (v < 35) return 'Litt jevnere, høres helt naturlig ut';
    if (v < 65) return 'Merkbart jevnere, fortsatt naturlig';
    if (v < 90) return 'Jevn lyd, smell dempes kraftig';
    return 'Maks jevnhet, stillhet forblir stille';
  };

  // ---------- lyd ----------
  async function lydKlar() {
    if (!ctx) {
      ctx = new AudioContext({ latencyHint: 'interactive' });
      laster = ctx.audioWorklet.addModule(chrome.runtime.getURL('moduler/lydutjevning-prosessor.js'));
    }
    await laster;
    if (ctx.state === 'suspended') await Promise.race([ctx.resume(), new Promise((r) => setTimeout(r, 300))]);
    // Chrome lar ikke lyd starte før brukeren har trykket på siden. Kobles videoen til før det,
    // blir den stum. Da venter vi til første trykk eller tast.
    if (ctx.state !== 'running') {
      if (!venter) {
        venter = true;
        const igjen = () => { venter = false; oppdaterLyd(); };
        document.addEventListener('pointerdown', igjen, { once: true, capture: true });
        document.addEventListener('keydown', igjen, { once: true, capture: true });
      }
      throw VENTER;
    }
  }

  // Én tilkobling per video, også når mange kall kommer samtidig (Tor 15.12.2026: «hele YT hang seg opp» da
  // Jevn lyd ble slått på). Før kunne to kall koble samme video to ganger; det andre feilet, feilen la en
  // boble i siden, boblen utløste MutationObserver, som prøvde igjen – i en evig løkke.
  const kobler = new WeakMap(); // video → Promise<node>
  const feilet = new WeakSet(); // videoer som ikke lot seg koble – prøves ikke igjen
  function kobleTil(video) {
    if (noder.has(video)) return Promise.resolve(noder.get(video));
    if (!kobler.has(video)) {
      const p = (async () => {
        await lydKlar();
        const kilde = ctx.createMediaElementSource(video);
        const node = new AudioWorkletNode(ctx, 'lydutjevning', {
          numberOfInputs: 1, numberOfOutputs: 1, outputChannelCount: [2],
        });
        // Bassdempingen ligger FØR utjevningen, så utjevningen ikke løfter bassen igjen.
        // Et lowshelf-filter regner bare på prøver som alt er spilt – ingen forsinkelse.
        const filter = ctx.createBiquadFilter();
        filter.type = 'lowshelf';
        filter.frequency.value = BASS_HZ;
        kilde.connect(filter).connect(node).connect(ctx.destination);
        bassFilter.set(video, filter);
        noder.set(video, node);
        return node;
      })();
      kobler.set(video, p);
      p.catch(() => kobler.delete(video));
    }
    return kobler.get(video);
  }

  function settParametre(node, video) {
    node.parameters.get('paa').value = paa ? 1 : 0;
    node.parameters.get('styrke').value = styrke / 100;
    const filter = bassFilter.get(video);
    if (filter) filter.gain.setTargetAtTime((BASS_MAKS_DB * bass) / 100, ctx.currentTime, 0.05);
  }

  async function oppdaterLyd() {
    // Kobler bare til når effekten er på. Er videoen koblet til fra før, settes den bare av (rett gjennom).
    for (const video of document.querySelectorAll('video')) {
      if (feilet.has(video)) continue;
      try {
        if (!paa && !bass && !noder.has(video)) continue;
        const node = await kobleTil(video);
        settParametre(node, video);
      } catch (e) {
        if (e === VENTER) return;
        feilet.add(video);
        console.error('[Tors verktøy] Lydutjevning:', e);
        // Kort kode i banneret, hele feilen i app_feil (console.error over). Prøv igjen slipper videoen løs igjen.
        TV_FEILBANNER({ tjeneste: 'Jevn lyd', kode: TV_FEILKODE(e), provIgjen: () => { feilet.delete(video); oppdaterLyd(); } });
      }
    }
  }

  // ---------- lagring ----------
  chrome.storage.sync.get([NOKLER.paa, NOKLER.styrke, NOKLER.bass, NOKLER.kurve], (d) => {
    if (typeof d[NOKLER.kurve] === 'boolean') kurve = d[NOKLER.kurve];
    paa = !!d[NOKLER.paa];
    if (typeof d[NOKLER.styrke] === 'number') styrke = d[NOKLER.styrke];
    if (typeof d[NOKLER.bass] === 'number') bass = d[NOKLER.bass];
    oppdaterPanel();
    if (paa || bass) oppdaterLyd();
  });
  // Bare det som ble endret, lagres. Før skrev hver fane alle tre, så en gammel fane satte styrken tilbake (ko-chrome-06).
  const lagre = (...navn) => {
    const alt = { paa, styrke, bass };
    chrome.storage.sync.set(Object.fromEntries(navn.map((n) => [NOKLER[n], alt[n]])));
  };
  // Følg med når noe endres i menyen på T-knappen eller i en annen YouTube-fane.
  chrome.storage.onChanged.addListener((c, omraade) => {
    if (omraade !== 'sync') return;
    if (c[NOKLER.kurve]) kurve = c[NOKLER.kurve].newValue ?? true;
    const for0 = [paa, styrke, bass].join();
    if (c[NOKLER.paa]) paa = !!c[NOKLER.paa].newValue;
    if (typeof c[NOKLER.styrke]?.newValue === 'number') styrke = c[NOKLER.styrke].newValue;
    if (typeof c[NOKLER.bass]?.newValue === 'number') bass = c[NOKLER.bass].newValue;
    const endret = for0 !== [paa, styrke, bass].join();
    if (endret || c[NOKLER.kurve]) oppdaterPanel();
    if (endret) oppdaterLyd();
  });

  // ---------- knapp og panel ----------
  const IKON = '<svg viewBox="0 0 36 36" width="100%" height="100%" aria-hidden="true">' +
    '<path d="M7 18h3l2-6 3 12 3-14 3 16 3-11 2 3h3" fill="none" stroke="#fff" stroke-width="2.2" ' +
    'stroke-linecap="round" stroke-linejoin="round"/></svg>';

  let panel = null;

  function lagPanel(spiller) {
    panel = document.createElement('div');
    panel.className = 'lu-panel';
    panel.hidden = true;
    panel.innerHTML =
      '<div class="lu-rad"><span>Jevn lyd</span>' +
      '<button class="lu-bryter" role="switch" aria-label="Jevn lyd på eller av"></button></div>' +
      '<div class="lu-rad"><input class="lu-styrke" type="range" min="0" max="100" step="5" ' +
      'aria-label="Hvor kraftig utjevningen er"><span class="lu-prosent"></span></div>' +
      '<div class="lu-hint"></div>' +
      '<div class="lu-rad lu-skille"><span>Mindre bass</span><span class="lu-bass-verdi"></span></div>' +
      '<div class="lu-rad"><input class="lu-bass" type="range" min="0" max="100" step="5" ' +
      'aria-label="Hvor mye bassen dempes"></div>' +
      '<div class="lu-rad lu-skille"><span>Lydstyrke etter hørselen</span>' +
      '<button class="lu-bryter lu-kurve" role="switch" aria-label="Lydstyrke etter hørselen på eller av"></button></div>' +
      '<div class="lu-hint">Like lange trekk på lydstyrken gir like stor forskjell.</div>';
    spiller.appendChild(panel);

    panel.querySelector('.lu-bryter').addEventListener('click', (e) => {
      e.stopPropagation();
      paa = !paa;
      lagre('paa'); oppdaterPanel(); oppdaterLyd();
    });
    const glider = panel.querySelector('.lu-styrke');
    glider.addEventListener('input', () => {
      styrke = +glider.value;
      if (!paa && styrke > 0) paa = true;
      oppdaterPanel(); oppdaterLyd();
    });
    glider.addEventListener('change', () => lagre('styrke', 'paa'));
    const bassGlider = panel.querySelector('.lu-bass');
    bassGlider.addEventListener('input', () => { bass = +bassGlider.value; oppdaterPanel(); oppdaterLyd(); });
    bassGlider.addEventListener('change', () => lagre('bass'));
    panel.querySelector('.lu-kurve').addEventListener('click', (e) => {
      e.stopPropagation();
      kurve = !kurve;
      chrome.storage.sync.set({ [NOKLER.kurve]: kurve });
      oppdaterPanel();
    });
    // YouTube skal ikke tolke klikk og taster i panelet som spillerkommandoer.
    ['click', 'mousedown', 'keydown', 'wheel'].forEach((t) =>
      panel.addEventListener(t, (e) => e.stopPropagation()));
  }

  function oppdaterPanel() {
    document.querySelectorAll('.lu-knapp').forEach((k) => {
      k.classList.toggle('lu-aktiv', paa || bass > 0);
      k.setAttribute('aria-pressed', paa ? 'true' : 'false');
    });
    if (!panel) return;
    panel.querySelector('.lu-bryter').classList.toggle('lu-paa', paa);
    panel.querySelector('.lu-bryter').setAttribute('aria-checked', paa ? 'true' : 'false');
    panel.querySelector('.lu-styrke').value = styrke;
    panel.querySelector('.lu-prosent').textContent = styrke + ' %';
    panel.querySelector('.lu-hint').textContent = hint(styrke);
    panel.querySelector('.lu-kurve').classList.toggle('lu-paa', kurve);
    panel.querySelector('.lu-kurve').setAttribute('aria-checked', kurve ? 'true' : 'false');
    panel.querySelector('.lu-bass').value = bass;
    panel.querySelector('.lu-bass-verdi').textContent = bass ? '−' + Math.round((-BASS_MAKS_DB * bass) / 100) + ' dB' : 'Av';
  }

  function settInnKnapp() {
    const spiller = document.querySelector('#movie_player');
    const lyd = spiller?.querySelector('.ytp-left-controls .ytp-volume-area');
    if (!spiller || !lyd || spiller.querySelector('.lu-knapp')) return;

    const knapp = document.createElement('button');
    knapp.className = 'ytp-button lu-knapp';
    knapp.setAttribute('aria-label', 'Jevn lyd');
    knapp.title = 'Jevn lyd';
    knapp.innerHTML = IKON;
    lyd.after(knapp);
    if (!panel || !spiller.contains(panel)) lagPanel(spiller);

    knapp.addEventListener('click', (e) => {
      e.stopPropagation();
      panel.hidden = !panel.hidden;
      if (!panel.hidden) {
        const s = spiller.getBoundingClientRect(), k = knapp.getBoundingClientRect();
        panel.style.left = Math.max(8, k.left - s.left - 12) + 'px';
        spiller.classList.add('lu-holder');
      } else spiller.classList.remove('lu-holder');
    });
    oppdaterPanel();
  }

  document.addEventListener('click', (e) => {
    if (panel && !panel.hidden && !panel.contains(e.target) && !e.target.closest?.('.lu-knapp')) {
      panel.hidden = true;
      document.querySelector('#movie_player')?.classList.remove('lu-holder');
    }
  });

  // YouTube bytter innhold uten å laste siden på nytt, og kan lage nye video-elementer.
  let planlagt = false;
  new MutationObserver(() => {
    if (planlagt) return; // YouTube endrer siden hele tiden – sjekk høyst én gang per bilde
    planlagt = true;
    requestAnimationFrame(() => {
      planlagt = false;
      settInnKnapp();
      if ((paa || bass) && !venter) for (const v of document.querySelectorAll('video')) if (!noder.has(v) && !kobler.has(v) && !feilet.has(v)) { oppdaterLyd(); break; }
    });
  }).observe(document.documentElement, { childList: true, subtree: true });
  document.addEventListener('play', () => { if (paa || bass) oppdaterLyd(); }, true);
  settInnKnapp();
})();
