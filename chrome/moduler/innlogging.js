// Skjuler mas om å logge inn (Tor 17.12.2026, skjermbilde fra Reddit: «verktøy må blokkere sånt drit»). // balanse-ok (punktlistene 1) og 2) i kommentaren)
// 1) Googles «Logg inn med Google»-boble (One Tap): innlogging-side.js stopper den, CSS under tar restene.
// 2) Nettsteders egne innloggingsbokser for den som ikke er logget inn (Reddit: «Choose a Reddit account to continue»,
//    «Join the most real place on the internet»). De ligger ofte i skyggetrær, så vi finner dem på teksten.
// Lenkene «Log In»/«Sign Up» øverst får være, så du kan logge inn når du vil.
// Bryteren tv.mas.innlogging og «La popups være her» (tv.mas.unntak) skrur det av.
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement) || !globalThis.TV) return;
  const vert = TV.nettsted(location.hostname);
  const TEKSTER = {
    'reddit.com': ['Choose a Reddit account to continue', 'Join the most real place on the internet',
      'Log in to Reddit', 'Log In to Reddit'],
  };
  const tekster = TEKSTER[vert] || [];
  const CSS = '#credential_picker_container, #credential_picker_iframe, iframe[src*="accounts.google.com/gsi/iframe"]' +
    ' { display: none !important; }';
  let paa = false, stil = null, obs = null, venter = false;
  const skjult = new WeakSet();

  // Opp gjennom treet, også ut av skyggetrær, så lenge det vi har funnet er lite (bare boksen, ikke siden rundt).
  function forelder(el) { return el.parentElement || (el.parentNode instanceof ShadowRoot ? el.parentNode.host : null); }
  function boksen(el) {
    let b = el;
    for (let p = forelder(b); p && p !== document.body && p !== document.documentElement; p = forelder(p)) {
      if ((p.innerText || p.textContent || '').length > 700) break;
      b = p;
    }
    return b;
  }
  function skjul(el) {
    const b = boksen(el);
    if (skjult.has(b)) return;
    skjult.add(b);
    for (let p = el; p; p = forelder(p)) if (p instanceof HTMLDialogElement && p.open) { try { p.close(); } catch (e) { /* */ } }
    b.style.setProperty('display', 'none', 'important');
    for (const r of [document.documentElement, document.body]) {
      if (r && getComputedStyle(r).overflow === 'hidden') r.style.setProperty('overflow', 'auto', 'important');
    }
  }
  function let_i(rot, dybde) {
    if (dybde > 6) return;
    const gaa = document.createTreeWalker(rot, NodeFilter.SHOW_ELEMENT);
    for (let n = rot instanceof Element ? rot : gaa.nextNode(); n; n = gaa.nextNode()) {
      if (n.shadowRoot) let_i(n.shadowRoot, dybde + 1);
      if (n.childElementCount > 3) continue;
      const t = (n.textContent || '').trim();
      if (t.length < 200 && tekster.some((x) => t.startsWith(x))) skjul(n);
    }
  }
  // Bare det som er lagt til siden sist leses; hele siden bare ved oppstart og de faste sjekkene for skyggetrær
  // (kodegjennomgang 21.12.2026: textContent på alle elementer ved hver endring).
  let nye = new Set(), foreldre = new Set(), alt = true;
  // Foreldrene sjekkes bare selv (ikke alt inni), i tilfelle teksten ble satt sammen av det som kom til.
  const enkelt = (n) => { if (n.childElementCount <= 3) { const t = (n.textContent || '').trim(); if (t.length < 200 && tekster.some((x) => t.startsWith(x))) skjul(n); } };
  function sjekk() {
    venter = false;
    const liste = nye; nye = new Set();
    const opp = foreldre; foreldre = new Set();
    const helt = alt; alt = false;
    if (!paa || !tekster.length || !document.body) return;
    if (helt || liste.size > 200) { let_i(document.body, 0); return; }
    for (const n of liste) if (n.isConnected) let_i(n, 0);
    for (const n of opp) if (n.isConnected && n !== document.body && n !== document.documentElement) enkelt(n);
  }
  function snart(muts) {
    if (Array.isArray(muts)) {
      for (const m of muts) for (const n of m.addedNodes) if (n.nodeType === 1) { nye.add(n); if (n.parentElement) foreldre.add(n.parentElement); }
      if (!nye.size) return;
    } else alt = true;
    if (!venter) { venter = true; setTimeout(sjekk, 150); }
  }

  async function oppdater() {
    const d = await TV.hent(['tv.mas.innlogging', 'tv.mas.unntak']);
    paa = !!d['tv.mas.innlogging'] && !(d['tv.mas.unntak'] || {})[vert];
    document.documentElement.dataset.tvInnlogging = paa ? 'paa' : 'av';
    if (paa) {
      if (!stil) { stil = document.createElement('style'); stil.className = 'tv-innlogging'; stil.textContent = CSS; }
      if (!stil.isConnected) (document.head || document.documentElement).appendChild(stil);
      if (tekster.length && !obs) {
        obs = new MutationObserver(snart);
        obs.observe(document.documentElement, { childList: true, subtree: true });
        snart();
        // Bokser i skyggetrær gir ingen endring i hoveddokumentet; se etter noen ganger de første sekundene.
        for (const ms of [1000, 3000, 6000, 12000]) setTimeout(snart, ms);
      }
    } else {
      if (stil) stil.remove();
      if (obs) { obs.disconnect(); obs = null; }
    }
  }
  oppdater();
  TV.lytt((n) => { if (n === 'tv.mas.innlogging' || n === 'tv.mas.unntak') oppdater(); });
})();
