// Hopp over sponsorer på YouTube (Tor 12.12.2026). Leser SponsorBlocks liste via bakgrunnsskriptet
// (CC BY-NC-SA 4.0, sponsor.ajay.app) og hopper forbi sponsorinnslag. Sender aldri inn noe.
// Har SponsorBlock ingen tider for videoen (helt nye videoer), brukes YouTube Premiums «Hopp fremover»
// i stedet: moduler/hopp-frem-side.js leser hoppene YouTube har regnet ut (Tor 14.12.2026).
// Etter et hopp vises en boble i spilleren med «Angre», som går tilbake og lar innslaget spille.
(() => {
  let paa = true;
  let videoId = null;
  let deler = [];             // [{ fra, til, id }]
  // Angre freder hele blokken, ikke bare ett innslag (Tor 29.12.2026: «jeg må angre minst tre ganger»). Samme blokk kan
  // ligge som flere innslag etter hverandre og fra begge kilder, og YouTubes knapp kan dukke opp midt i den.
  let fredet = [];            // [{ fra, til }] i sekunder
  let sisteHopp = null;       // { fra, til } – hopp som følger rett etter hverandre, slås sammen til ett
  const SKJOT = 3;            // så mange sekunder mellom to innslag regnes fortsatt som samme blokk
  const fredetVed = (t) => fredet.find((f) => t >= f.fra - 1 && t < f.til + SKJOT);
  const hentet = new Map();   // videoId → deler (så vi ikke spør to ganger)
  const hoppFrem = new Map(); // videoId → YouTubes egne hopp [{ fra, til, id, kilde }]
  const BOBLE = { sponsorblock: 'Hoppet over sponsor', youtube: 'Hoppet frem' };

  // SponsorBlock og YouTubes «Hopp fremover» brukes SAMMEN (Tor 15.12.2026: «autoskip av premium funker fortsatt
  // ikke» – før ble YouTubes hopp kastet når SponsorBlock hadde noe for videoen, og de gjelder ofte ulike steder).
  // Et YouTube-hopp som starter inne i et SponsorBlock-innslag, tas ikke (SponsorBlock er mer presis der).
  let sponsorDeler = [];
  function brukHoppFrem() {
    if (!videoId) return;
    const yt = (hoppFrem.get(videoId) || []).filter((y) => !sponsorDeler.some((s) => y.fra >= s.fra - 1 && y.fra < s.til));
    deler = sponsorDeler.concat(yt).sort((a, b) => a.fra - b.fra);
  }
  window.addEventListener('message', (e) => {
    const d = e.source === window && e.data && e.data['tv-hopp-frem'];
    if (!d || !d.videoId || !Array.isArray(d.deler)) return;
    const liste = hoppFrem.get(d.videoId) || [];
    for (const x of d.deler) {
      const fra = +x.fra, til = +x.til;
      if (!(til > fra) || liste.some((y) => Math.abs(y.fra - fra) < 1)) continue;
      liste.push({ fra, til, id: 'yt-' + Math.round(fra), kilde: 'youtube' });
    }
    hoppFrem.set(d.videoId, liste);
    brukHoppFrem();
  });

  const send = (m) => (globalThis.TV_SEND || chrome.runtime.sendMessage.bind(chrome.runtime))(m);

  function idFraAdresse() {
    const u = new URL(location.href);
    if (u.pathname === '/watch') return u.searchParams.get('v');
    const m = /^\/(shorts|embed|live)\/([\w-]{11})/.exec(u.pathname);
    return m ? m[2] : null;
  }

  async function hash4(tekst) {
    const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(tekst));
    return [...new Uint8Array(buf)].slice(0, 2).map((b) => b.toString(16).padStart(2, '0')).join('');
  }

  async function lastFor(id) {
    if (hentet.has(id)) return hentet.get(id);
    let funnet = [], svarte = false;
    try {
      const svar = await send({ tv: 'sponsor', prefiks: await hash4(id) });
      if (Array.isArray(svar)) {
        const video = svar.find((v) => v.videoID === id);
        svarte = true;
        funnet = ((video && video.segments) || [])
          .filter((s) => s.category === 'sponsor' && (s.actionType || 'skip') === 'skip' && Array.isArray(s.segment))
          .map((s) => ({ fra: +s.segment[0], til: +s.segment[1], id: s.UUID || s.segment.join('-'), kilde: 'sponsorblock' }))
          .filter((s) => s.til - s.fra >= 1);
      }
    } catch (e) { /* uten nett eller tjeneren nede: prøves igjen under */ }
    // Bare et ekte svar huskes. Før ble også feil husket som «ingen sponsorer», så videoen ble uten hopping (ko-chrome-05).
    if (!svarte) return null;
    hentet.set(id, funnet);
    return funnet;
  }

  async function hentSponsor(id, forsok) {
    const d = await lastFor(id);
    if (videoId !== id || !paa) return;
    if (d) { sponsorDeler = d; brukHoppFrem(); }
    else if (forsok < 4) setTimeout(() => { if (videoId === id && paa) hentSponsor(id, forsok + 1); }, 20000 * forsok);
  }

  async function nyVideo() {
    const id = idFraAdresse();
    if (id === videoId) return;
    videoId = id;
    deler = [];
    sponsorDeler = [];
    fredet = [];
    sisteHopp = null;
    if (!id || !paa) return;
    await hentSponsor(id, 1);
    if (videoId !== id) return;
    brukHoppFrem(); // YouTubes egne hopp gjelder også når SponsorBlock ikke svarer
    window.postMessage({ 'tv-hopp-frem-spor': true }, location.origin);
  }

  // Felles boble (kjerne/sideboble.js), lagt i spilleren så den også synes i fullskjerm.
  // fra = der Tor var før hoppet. Kommer hoppet rett etter et annet, går Angre helt tilbake til det første.
  function boble(video, fra, til, kilde) {
    const forrige = sisteHopp;
    const samme = forrige && fra >= forrige.til - 1 && fra <= forrige.til + SKJOT;
    const hopp = (sisteHopp = samme ? { fra: forrige.fra, til, kilde: forrige.kilde } : { fra, til, kilde });
    TV_BOBLE((BOBLE[hopp.kilde] || BOBLE.sponsorblock) + ' (' + Math.round(hopp.til - hopp.fra) + ' s)', {
      knapp: 'Angre',
      spiller: true,
      i: document.querySelector('#movie_player') || undefined,
      vedKnapp: () => {
        fredet.push({ fra: hopp.fra, til: hopp.til });
        sisteHopp = null;
        sistTrykk = Date.now() + 60000; // ikke trykk YouTubes knapp igjen på et minutt etter Angre
        video.currentTime = hopp.fra;
      },
    });
  }

  // Velger Tor selv et punkt på tidslinja (YouTubes eller vår finere, scrubbing.js), og punktet ligger inne i et innslag,
  // skal han få se innslaget (Tor 29.12.2026). Bare tidslinja: spoling med piltaster hoppes som før.
  const TIDSLINJE = '.ytp-progress-bar-container, .ytp-progress-bar, [data-tv-scrubbing]';
  let drar = false, valgtTid = -Infinity;
  document.addEventListener('pointerdown', (e) => {
    if (e.button || !e.target.closest?.(TIDSLINJE)) return;
    drar = true;
    valgtTid = Date.now();
  }, true);
  // Ved dra-ing teller bare der han slipper, ikke innslagene han drar forbi.
  function fredValgt(video) {
    if (!video || document.querySelector('#movie_player.ad-showing')) return;
    const t = video.currentTime;
    sisteHopp = null;
    for (const del of deler) if (t >= del.fra && t < del.til && !fredetVed(t)) fredet.push({ fra: del.fra, til: del.til });
  }
  const slipp = () => {
    if (!drar) return;
    drar = false;
    valgtTid = Date.now();
    fredValgt(document.querySelector('#movie_player video'));
  };
  for (const n of ['pointerup', 'pointercancel']) document.addEventListener(n, slipp, true);
  addEventListener('blur', slipp);
  document.addEventListener('seeking', (e) => {
    if (e.target instanceof HTMLVideoElement && !drar && Date.now() - valgtTid < 1000) fredValgt(e.target);
  }, true);

  // timeupdate bobler ikke, så vi lytter i fangstfasen for alle videoer på siden.
  document.addEventListener('timeupdate', (e) => {
    const video = e.target;
    if (!paa || drar || !deler.length || !(video instanceof HTMLVideoElement)) return;
    if (document.querySelector('#movie_player.ad-showing')) return; // YouTubes egen reklame spiller
    const t = video.currentTime;
    if (t < 5) return; // aldri hopp de første sekundene – også når en lenke starter midt i
    for (const del of deler) {
      // Innslaget kan være oppgitt litt lenger enn videoen. Da regnes videoens slutt, ellers hoppes det i ring (25.12).
      const til = Math.min(del.til, video.duration || del.til);
      if (t < del.fra || t >= til - 0.3) continue;
      const fred = fredetVed(t);
      if (fred) { fred.til = Math.max(fred.til, til); continue; } // neste bit av en blokk Tor vil se: fred den også
      video.currentTime = Math.min(del.til, (video.duration || del.til) - 0.1);
      boble(video, t, til, del.kilde);
      break;
    }
  }, true);

  // Reserve: finner vi ikke hoppene i YouTubes data, trykker vi på YouTubes egen «Hopp fremover»-knapp når den
  // dukker opp i spilleren (Tor 14.12.2026: «jump ahead automatisk funket ikke»).
  let sistTrykk = 0;
  let avvistKnapp = null; // knappen som sto framme i en blokk Tor vil se – trykkes ikke når blokken er over heller
  function trykkHoppFrem() {
    if (!paa || Date.now() - sistTrykk < 3000) return;
    const video = document.querySelector('#movie_player video') || document.querySelector('video');
    if (!video || video.paused || video.currentTime < 5) return;
    const spiller = document.querySelector('#movie_player');
    if (!spiller || spiller.classList.contains('ad-showing')) return;
    let knapp = spiller.querySelector('.ytp-jump-ahead-button, [class*="jump-ahead"] button, button[class*="jump-ahead"]');
    if (!knapp) {
      for (const k of spiller.querySelectorAll('button, [role="button"]')) {
        const tekst = ((k.getAttribute('aria-label') || '') + ' ' + (k.textContent || '')).toLowerCase();
        if (/jump ahead|hopp fremover|hopp framover|hopp frem/.test(tekst)) { knapp = k; break; }
      }
    }
    if (!knapp || !knapp.getClientRects().length) { avvistKnapp = null; return; } // borte, eller ligger skjult i siden
    // YouTube viser knappen gjerne rett etter at du har valgt et punkt. Da skal den ikke flytte deg videre.
    if (drar || Date.now() - valgtTid < 10000 || fredetVed(video.currentTime)) { avvistKnapp = knapp; return; }
    if (knapp === avvistKnapp) return;
    sistTrykk = Date.now();
    const fra = video.currentTime;
    knapp.click();
    setTimeout(() => {
      // Vanlig avspilling flytter tiden ca. 0,7 s × fart; et ekte hopp er mye lenger.
      if (video.currentTime - fra < 0.7 * (video.playbackRate || 1) + 2) return; // knappen gjorde ingenting
      boble(video, fra, video.currentTime, 'youtube');
    }, 700);
  }
  // Høyst fire sjekker i sekundet: YouTube endrer siden hundrevis av ganger i sekundet, og hver sjekk leter
  // gjennom knappene i spilleren (kodegjennomgang 21.12.2026: hakking og batteri).
  let planlagt = false;
  const planlegg = () => {
    if (planlagt || !paa) return;
    planlagt = true;
    setTimeout(() => { planlagt = false; trykkHoppFrem(); }, 250);
  };
  new MutationObserver(planlegg).observe(document.documentElement, { childList: true, subtree: true });
  setInterval(planlegg, 1000);

  chrome.storage.sync.get({ 'tv.sponsor.paa': true }, (d) => {
    paa = !!d['tv.sponsor.paa'];
    nyVideo();
  });
  chrome.storage.onChanged.addListener((c, omraade) => {
    if (omraade !== 'sync' || !c['tv.sponsor.paa']) return;
    paa = !!c['tv.sponsor.paa'].newValue;
    videoId = null;
    nyVideo();
  });
  // YouTube bytter video uten å laste siden på nytt.
  document.addEventListener('yt-navigate-finish', nyVideo);
  setInterval(nyVideo, 1500);
})();
