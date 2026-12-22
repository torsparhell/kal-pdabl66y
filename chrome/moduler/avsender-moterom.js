// Avsender og møterom – Chrome-utvidelse for calendar.google.com
// Viser hvem invitasjonen sendes fra, og booker møterommet som gjest i stedet for
// å lage møtet i Møterom-kalenderen (da blir avsenderen den rare group-adressen).
// Google endrer siden sin uten varsel, så alt leses med flere reserveveier.

(() => {
  const ROM_NOKKEL = 'rom';         // [{id, navn}]
  const SIST_NOKKEL = 'sistRom';    // id til rommet som ble brukt sist
  let rom = [];
  let sistRom = null;
  let jobber = false;

  chrome.storage.sync.get([ROM_NOKKEL, SIST_NOKKEL], (d) => {
    rom = d[ROM_NOKKEL] || [];
    sistRom = d[SIST_NOKKEL] || null;
    oppdater();
  });

  // ---------- hjelpere ----------
  const tekst = (el) => (el?.innerText || el?.textContent || '').trim();
  const vent = (ms) => new Promise((r) => setTimeout(r, ms));

  // Beskjeder i den felles boblen nederst (kjerne/sideboble.js), feil i banneret øverst (kodegjennomgang 21.12.2026).
  const toast = (melding) => TV_BOBLE(melding, { tid: 6000 });

  function lagreRom() {
    chrome.storage.sync.set({ [ROM_NOKKEL]: rom, [SIST_NOKKEL]: sistRom });
  }

  // Kontoen: Google skriver «Google-konto: Navn (adresse)» i aria-label på profilknappen.
  function konto() {
    for (const el of document.querySelectorAll('[aria-label*="@"]')) {
      const l = el.getAttribute('aria-label');
      const epost = l.match(/[\w.+-]+@[\w-]+(\.[\w-]+)+/);
      if (!epost || epost[0].includes('calendar.google.com')) continue;
      const navn = (l.split(':')[1] || '').split('(')[0].trim();
      // Uten navn kan vi ikke vite hvilken kalender som er din: alt «inneholder» en tom tekst, så brikken ble grønn
      // («Sendes fra …») uansett hvilken kalender som var valgt (ko-chrome-07).
      if (!navn) continue;
      return { epost: epost[0], navn };
    }
    return null;
  }

  // ---------- 1) Innstillingssiden: finn adressen til møterommet ----------
  function lesInnstillinger() {
    const m = location.pathname.match(/\/settings\/calendar\/([^/?#]+)/);
    if (!m) return;
    let id = null;
    try {
      const b = decodeURIComponent(m[1]).replace(/-/g, '+').replace(/_/g, '/');
      id = atob(b + '==='.slice((b.length + 3) % 4));
    } catch (e) { /* prøv teksten under */ }
    if (!id || !id.includes('@')) {
      const funn = document.body.innerText.match(/[\w.-]+@group\.calendar\.google\.com/);
      id = funn ? funn[0] : null;
    }
    if (!id || !id.endsWith('group.calendar.google.com')) return;
    // Navnet står i det første utfylte tekstfeltet på siden.
    const felt = [...document.querySelectorAll('input[type="text"], input:not([type])')]
      .find((i) => i.value && i.value.length < 80);
    const navn = felt ? felt.value.trim() : '';
    if (!/rom/i.test(navn)) return;
    if (rom.some((r) => r.id === id && r.navn === navn)) return;
    rom = rom.filter((r) => r.id !== id).concat([{ id, navn }]);
    if (!sistRom) sistRom = id;
    lagreRom();
    toast(`${navn} er lagret. Gå tilbake til møtet og trykk Book ${navn}.`);
  }

  // ---------- 2) Redigeringsvinduet ----------
  function valgtKalender() {
    const kandidater = document.querySelectorAll(
      '[role="combobox"], [role="listbox"], [aria-haspopup="listbox"]');
    for (const k of kandidater) {
      const valgt = k.querySelector('[aria-selected="true"]') || k;
      const t = tekst(valgt).split('\n')[0];
      if (t && t.length < 80) {
        // Kalendervelgeren er den som viser et kalendernavn vi kjenner.
        const kjent = rom.some((r) => t.includes(r.navn)) ||
          (konto() && t.includes(konto().navn)) || /møterom/i.test(t);
        if (kjent) return { el: k, navn: t };
      }
    }
    return null;
  }

  function gjestefelt() {
    return [...document.querySelectorAll('input')]
      .find((i) => /gjest|guest/i.test(i.getAttribute('aria-label') || i.placeholder || ''));
  }

  function lagreKnapp() {
    return [...document.querySelectorAll('button, [role="button"]')]
      .find((b) => /^(lagre|save)$/i.test(tekst(b)));
  }

  function romErGjest(r) {
    const alt = document.body.innerText;
    return alt.includes(r.id) ||
      [...document.querySelectorAll('[data-email], [data-hovercard-id]')]
        .some((e) => (e.getAttribute('data-email') || e.getAttribute('data-hovercard-id')) === r.id);
  }

  async function velgKalender(k, navn) {
    k.el.click();
    await vent(400);
    const valg = [...document.querySelectorAll('[role="option"]')]
      .find((o) => tekst(o).split('\n')[0] === navn) ||
      [...document.querySelectorAll('[role="option"]')].find((o) => tekst(o).includes(navn));
    if (!valg) { document.body.click(); return false; }
    valg.click();
    await vent(400);
    return true;
  }

  async function leggTilGjest(adresse) {
    const felt = gjestefelt();
    if (!felt) return false;
    felt.focus();
    const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
    setter.call(felt, adresse);
    felt.dispatchEvent(new Event('input', { bubbles: true }));
    await vent(300);
    for (const type of ['keydown', 'keypress', 'keyup']) {
      felt.dispatchEvent(new KeyboardEvent(type, { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true }));
    }
    await vent(500);
    return true;
  }

  async function book(r, knapp) {
    if (jobber) return;
    jobber = true;
    knapp.disabled = true;
    knapp.textContent = `Booker ${r.navn}`;
    try {
      const k = konto();
      const valgt = valgtKalender();
      if (valgt && k && !valgt.navn.includes(k.navn)) {
        const ok = await velgKalender(valgt, k.navn);
        if (!ok) throw new Error(`Fant ikke kalenderen «${k.navn}» i listen`);
      }
      if (!romErGjest(r)) {
        const ok = await leggTilGjest(r.id);
        if (!ok) throw new Error('Fant ikke feltet «Legg til gjester»');
        // Si «lagt til» bare når Google viser rommet i gjestelista (feiljakt 12.12.2026)
        let bekreftet = false;
        for (let i = 0; i < 10 && !bekreftet; i++) { bekreftet = romErGjest(r); if (!bekreftet) await vent(300); }
        if (!bekreftet) throw new Error(`Google la ikke ${r.navn} inn i gjestelista. Sjekk gjestene før du lagrer`);
      }
      sistRom = r.id;
      lagreRom();
      toast(`${r.navn} er lagt til som gjest. Trykk Lagre for å sende.`);
    } catch (e) {
      console.error('[Tors verktøy] Avsender og møterom: kunne ikke booke', e);
      TV_FEILBANNER({ tjeneste: 'Booking av ' + r.navn, kode: e.message, provIgjen: () => book(r, knapp) });
    } finally {
      jobber = false;
      oppdater();
    }
  }

  function lagChip(k, valgt) {
    const chip = document.createElement('span');
    chip.className = 'am-chip';
    chip.dataset.am = '1';
    // Grønt bare når kalendervelgeren faktisk kunne leses og viser kontoen (feiljakt 12.12.2026)
    if (!valgt) {
      chip.classList.add('am-feil');
      chip.textContent = '⚠ Fant ikke valgt kalender. Sjekk avsenderen selv';
      return chip;
    }
    const fraRom = !k || !valgt.navn.includes(k.navn);
    if (!fraRom) {
      chip.classList.add('am-ok');
      chip.textContent = `✉ Sendes fra ${k.epost}`;
    } else {
      chip.classList.add('am-feil');
      chip.append(`⚠ Sendes fra «${valgt.navn}»-adressen`);
      if (k) {
        const b = document.createElement('button');
        b.textContent = `Send fra ${k.epost}`;
        b.onclick = async (ev) => {
          ev.preventDefault();
          b.disabled = true;
          const ok = await velgKalender(valgt, k.navn);
          if (!ok) toast(`Fant ikke kalenderen «${k.navn}». Velg den selv i kalenderlisten.`);
          oppdater();
        };
        chip.append(b);
      }
    }
    return chip;
  }

  function lagRomboks() {
    const boks = document.createElement('div');
    boks.className = 'am-rom';
    boks.dataset.am = '1';
    if (!rom.length) {
      const b = document.createElement('button');
      b.textContent = 'Finn møterommet (åpner innstillingene i ny fane)';
      b.onclick = (ev) => {
        ev.preventDefault();
        const u = location.pathname.match(/\/calendar\/u\/\d+/);
        window.open(`https://calendar.google.com${u ? u[0] : '/calendar'}/r/settings`, '_blank');
        toast('Trykk på Møterom under «Innstillinger for mine kalendere». Da lagres adressen.');
      };
      boks.append(b);
      return boks;
    }
    const sortert = [...rom].sort((a, b) => (a.id === sistRom ? -1 : b.id === sistRom ? 1 : 0));
    for (const r of sortert) {
      if (romErGjest(r)) {
        const s = document.createElement('span');
        s.className = 'am-booket';
        s.textContent = `✓ ${r.navn} booket`;
        boks.append(s);
      } else {
        const b = document.createElement('button');
        b.textContent = `Book ${r.navn}`;
        b.onclick = (ev) => { ev.preventDefault(); book(r, b); };
        boks.append(b);
      }
    }
    return boks;
  }

  function fjernMine() {
    document.querySelectorAll('[data-am="1"], .am-flyt').forEach((e) => e.remove());
  }

  let forrige = '';
  function oppdater() {
    if (location.pathname.includes('/settings/calendar/')) { lesInnstillinger(); return; }
    if (!/eventedit/.test(location.pathname)) { fjernMine(); forrige = ''; return; }

    const k = konto();
    const valgt = valgtKalender();
    const nokkel = JSON.stringify([k?.epost, valgt?.navn, rom.map((r) => [r.id, romErGjest(r)]), jobber]);
    if (nokkel === forrige && document.querySelector('[data-am="1"]')) return;
    forrige = nokkel;
    if (jobber) return;
    fjernMine();

    const chip = lagChip(k, valgt);
    const romboks = lagRomboks();
    const lagre = lagreKnapp();
    const gjest = gjestefelt();

    if (lagre && lagre.parentElement) lagre.parentElement.insertBefore(chip, lagre);
    if (gjest) {
      const holder = gjest.closest('div[role="presentation"]') || gjest.parentElement?.parentElement || gjest.parentElement;
      holder.parentElement.insertBefore(romboks, holder);
    }
    // Finner vi ikke plassene i Googles side, flyter de øverst til høyre.
    if (!chip.isConnected || !romboks.isConnected) {
      const flyt = document.createElement('div');
      flyt.className = 'am-flyt';
      if (!chip.isConnected) flyt.append(chip);
      if (!romboks.isConnected) flyt.append(romboks);
      document.body.appendChild(flyt);
    }
  }

  let planlagt = null;
  new MutationObserver((muts) => {
    if (muts.every((m) => [...m.addedNodes, ...m.removedNodes]
      .every((n) => n.nodeType === 1 && (n.dataset?.am === '1' || n.classList?.contains('am-flyt') || n.dataset?.tvBoble === '1')))) return;
    clearTimeout(planlagt);
    planlagt = setTimeout(oppdater, 250);
  }).observe(document.body, { childList: true, subtree: true });

  chrome.storage.onChanged.addListener((c, omraade) => {
    // Bare rommene: tekst i felt o.l. lagres stadig i andre faner, og hver gang ble hele kalendersiden lest på nytt
    if (omraade !== 'sync' || !(c[ROM_NOKKEL] || c[SIST_NOKKEL])) return;
    if (c[ROM_NOKKEL]) rom = c[ROM_NOKKEL].newValue || [];
    if (c[SIST_NOKKEL]) sistRom = c[SIST_NOKKEL].newValue || null;
    forrige = '';
    oppdater();
  });
})();
