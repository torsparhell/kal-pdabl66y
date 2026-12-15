// Lang lydstyrkelinje på YouTube (Tor 15.12.2026: «tre ganger så lang så det er lettere å velge riktig volum»).
// YouTubes egen linje har bredden skrevet fast i koden (40 px for håndtaket), så den kan ikke bare strekkes med CSS.
// Derfor skjules den (youtube-rydding.css) og erstattes av en egen glider som bruker spillerens egne
// setVolume/unMute, slik at YouTube husker lydstyrken som før. Kjører i sidens egen verden (world MAIN)
// fordi spillerens funksjoner bare finnes der. Gjelder bare når <html> har klassen tv-yt-volum.
(() => {
  function settInn() {
    const spiller = document.querySelector('#movie_player');
    const omraade = spiller?.querySelector('.ytp-volume-area');
    if (!spiller || !omraade || omraade.querySelector('.tv-volum') || typeof spiller.setVolume !== 'function') return;
    const boks = document.createElement('span');
    boks.className = 'tv-volum';
    const glider = document.createElement('input');
    glider.type = 'range'; glider.min = '0'; glider.max = '100'; glider.step = '1';
    glider.setAttribute('aria-label', 'Lydstyrke');
    boks.appendChild(glider);
    (omraade.querySelector('.ytp-volume-panel') || omraade.lastChild).after(boks);

    const vis = () => {
      const v = spiller.isMuted() ? 0 : Math.round(spiller.getVolume());
      glider.value = v;
      glider.style.setProperty('--fyll', v + '%');
    };
    glider.addEventListener('input', () => {
      const v = +glider.value;
      spiller.setVolume(v);
      if (v > 0 && spiller.isMuted()) spiller.unMute();
      if (v === 0) spiller.mute();
      glider.style.setProperty('--fyll', v + '%');
    });
    // Hjulet over linja: 5 % per hakk.
    boks.addEventListener('wheel', (e) => {
      e.preventDefault(); e.stopPropagation();
      glider.value = Math.max(0, Math.min(100, +glider.value + (e.deltaY < 0 ? 5 : -5)));
      glider.dispatchEvent(new Event('input'));
    }, { passive: false });
    // Piltaster i glideren skal ikke også spole videoen.
    glider.addEventListener('keydown', (e) => e.stopPropagation());
    ['click', 'mousedown'].forEach((t) => boks.addEventListener(t, (e) => e.stopPropagation()));
    spiller.addEventListener('onVolumeChange', vis);
    vis();
  }

  let planlagt = false;
  new MutationObserver(() => {
    if (planlagt || !document.documentElement.classList.contains('tv-yt-volum')) return;
    planlagt = true;
    requestAnimationFrame(() => { planlagt = false; settInn(); });
  }).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['class'] });
})();
