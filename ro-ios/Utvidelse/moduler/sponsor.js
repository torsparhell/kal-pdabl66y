// Hopp over sponsorinnslag på YouTube i Safari (Tor 23.12.2026), og – om han slår det på – intro,
// avslutning, egenreklame og «lik og abonner». Listen er SponsorBlocks (CC BY-NC-SA 4.0,
// sponsor.ajay.app), hentet av bakgrunnsskriptet. Sender aldri inn noe. Boble med «Angre» etter hvert hopp.
(() => {
  let paa = false;
  let videoId = null;
  let deler = [];
  let valg = ['sponsor'];
  const NAVN = { sponsor: 'sponsor', intro: 'intro', outro: 'avslutning', selfpromo: 'egenreklame', interaction: '«lik og abonner»' };
  const latVaere = new Set();

  const id = () => {
    const u = new URL(location.href);
    if (u.pathname === '/watch') return u.searchParams.get('v');
    const m = /^\/(shorts|embed|live)\/([\w-]{11})/.exec(u.pathname);
    return m ? m[2] : null;
  };

  async function hent(v, forsok) {
    try {
      const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(v));
      const prefiks = [...new Uint8Array(buf)].slice(0, 2).map((b) => b.toString(16).padStart(2, '0')).join('');
      const svar = await RO.send({ ro: 'sponsor', prefiks, kategorier: valg });
      if (!Array.isArray(svar)) throw new Error('ikke noe svar');
      if (v !== videoId) return;
      const video = svar.find((x) => x.videoID === v);
      deler = ((video && video.segments) || [])
        .filter((s) => (s.actionType || 'skip') === 'skip' && Array.isArray(s.segment) && s.segment[1] - s.segment[0] >= 1)
        .map((s) => ({ fra: +s.segment[0], til: +s.segment[1], slag: s.category || 'sponsor' }));
    } catch (e) {
      if (v === videoId && forsok < 4) setTimeout(() => { if (v === videoId) hent(v, forsok + 1); }, 20000 * forsok);
    }
  }

  function nyVideo() {
    const v = paa ? id() : null;
    if (v === videoId) return;
    videoId = v;
    deler = [];
    latVaere.clear();
    if (v) hent(v, 1);
  }

  let boble = null;
  function visBoble(video, del) {
    if (boble) boble.remove();
    boble = document.createElement('div');
    boble.style.cssText = 'position:absolute;left:50%;transform:translateX(-50%);bottom:64px;z-index:2147483647;display:flex;gap:14px;'
      + 'align-items:center;white-space:nowrap;background:rgba(28,28,30,.95);color:#fff;border-radius:12px;padding:10px 16px;'
      + 'font:14px -apple-system,system-ui,sans-serif';
    boble.textContent = 'Hoppet over ' + (NAVN[del.slag] || 'en del');
    const k = document.createElement('button');
    k.textContent = 'Angre';
    k.style.cssText = 'all:unset;color:#4FC4AA;font-weight:600;cursor:pointer';
    const denne = boble;
    k.addEventListener('click', (e) => {
      e.stopPropagation();
      latVaere.add(del.fra);
      video.currentTime = del.fra;
      denne.remove();
    });
    boble.appendChild(k);
    (video.closest('#movie_player, #player-container-id') || video.parentElement).appendChild(boble);
    setTimeout(() => denne.remove(), 6000);
  }

  document.addEventListener('timeupdate', (e) => {
    const video = e.target;
    if (!paa || !deler.length || !(video instanceof HTMLVideoElement)) return;
    if (document.querySelector('.ad-showing')) return; // YouTubes egen reklame spiller
    const t = video.currentTime;
    for (const del of deler) {
      // Innslaget kan være oppgitt litt lenger enn videoen. Da regnes videoens slutt, ellers hoppes det i ring (25.12).
      const til = Math.min(del.til, video.duration || del.til);
      if (latVaere.has(del.fra) || t < del.fra || t >= til - 0.3) continue;
      if (t < 5 && del.slag !== 'intro') continue; // bare introen hoppes over de første sekundene
      video.currentTime = Math.min(del.til, (video.duration || del.til) - 0.1);
      visBoble(video, del);
      break;
    }
  }, true);

  const bruk = (innst) => {
    paa = innst.sponsor !== false && !RO.pauset(innst, RO.nettsted(location.hostname));
    const nye = [['sponsor', true], ['intro', innst.sponsorIntro], ['outro', innst.sponsorSlutt],
      ['selfpromo', innst.sponsorEgen], ['interaction', innst.sponsorMas]].filter(([, p]) => p).map(([k]) => k);
    if (nye.join() !== valg.join()) { valg = nye; videoId = null; deler = []; } // hent listen på nytt
    nyVideo();
  };
  RO.hent().then(bruk);
  RO.lytt(bruk);
  setInterval(nyVideo, 1500); // YouTube bytter video uten å laste siden på nytt
})();
