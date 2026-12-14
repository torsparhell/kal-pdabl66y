// Hopp over sponsorer på YouTube (Tor 12.12.2026). Leser SponsorBlocks liste via bakgrunnsskriptet
// (CC BY-NC-SA 4.0, sponsor.ajay.app) og hopper forbi sponsorinnslag. Sender aldri inn noe.
// Har SponsorBlock ingen tider for videoen (helt nye videoer), brukes YouTube Premiums «Hopp fremover»
// i stedet: moduler/hopp-frem-side.js leser hoppene YouTube har regnet ut (Tor 14.12.2026).
// Etter et hopp vises en boble i spilleren med «Angre», som går tilbake og lar innslaget spille.
(() => {
  let paa = true;
  let videoId = null;
  let deler = [];             // [{ fra, til, id }]
  const latVaere = new Set(); // innslag Tor har angret – hoppes ikke over igjen
  const hentet = new Map();   // videoId → deler (så vi ikke spør to ganger)
  const hoppFrem = new Map(); // videoId → YouTubes egne hopp [{ fra, til, id, kilde }]
  const BOBLE = { sponsorblock: 'Hoppet over sponsor', youtube: 'Hoppet frem' };

  function brukHoppFrem() {
    // SponsorBlock er mer presis. YouTubes hopp brukes bare når SponsorBlock ikke har noe.
    if (!videoId || (deler.length && deler[0].kilde === 'sponsorblock')) return;
    deler = hoppFrem.get(videoId) || [];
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
    let funnet = [];
    try {
      const svar = await send({ tv: 'sponsor', prefiks: await hash4(id) });
      if (Array.isArray(svar)) {
        const video = svar.find((v) => v.videoID === id);
        funnet = ((video && video.segments) || [])
          .filter((s) => s.category === 'sponsor' && (s.actionType || 'skip') === 'skip' && Array.isArray(s.segment))
          .map((s) => ({ fra: +s.segment[0], til: +s.segment[1], id: s.UUID || s.segment.join('-'), kilde: 'sponsorblock' }))
          .filter((s) => s.til - s.fra >= 1);
      }
    } catch (e) { /* uten nett eller tjeneren nede: ingen hopping for denne videoen */ }
    hentet.set(id, funnet);
    return funnet;
  }

  async function nyVideo() {
    const id = idFraAdresse();
    if (id === videoId) return;
    videoId = id;
    deler = [];
    latVaere.clear();
    if (!id || !paa) return;
    const d = await lastFor(id);
    if (videoId !== id) return;
    deler = d;
    brukHoppFrem();
    window.postMessage({ 'tv-hopp-frem-spor': true }, location.origin);
  }

  function boble(video, del) {
    document.querySelectorAll('.tv-sponsor-boble').forEach((b) => b.remove());
    const spiller = document.querySelector('#movie_player') || document.body;
    const b = document.createElement('div');
    b.className = 'tv-sponsor-boble';
    b.setAttribute('role', 'status');
    const tekst = document.createElement('span');
    tekst.textContent = (BOBLE[del.kilde] || BOBLE.sponsorblock) + ' (' + Math.round(del.til - del.fra) + ' s)';
    const angre = document.createElement('button');
    angre.textContent = 'Angre';
    angre.addEventListener('click', (e) => {
      e.stopPropagation();
      latVaere.add(del.id);
      video.currentTime = del.fra;
      b.remove();
    });
    b.append(tekst, angre);
    ['mousedown', 'keydown', 'dblclick'].forEach((t) => b.addEventListener(t, (e) => e.stopPropagation()));
    spiller.appendChild(b);
    setTimeout(() => b.remove(), 7000);
  }

  // timeupdate bobler ikke, så vi lytter i fangstfasen for alle videoer på siden.
  document.addEventListener('timeupdate', (e) => {
    const video = e.target;
    if (!paa || !deler.length || !(video instanceof HTMLVideoElement)) return;
    if (document.querySelector('#movie_player.ad-showing')) return; // YouTubes egen reklame spiller
    const t = video.currentTime;
    if (t < 5) return; // aldri hopp de første sekundene – også når en lenke starter midt i
    for (const del of deler) {
      if (latVaere.has(del.id) || t < del.fra || t >= del.til - 0.3) continue;
      video.currentTime = Math.min(del.til, (video.duration || del.til) - 0.1);
      boble(video, del);
      break;
    }
  }, true);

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
