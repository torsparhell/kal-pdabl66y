// Lang lydstyrkelinje på Nebula (Tor 16.12.2026: «volumjusteringen på Nebula også»), samme bryter som på YouTube
// (tv.yt.volum). Nebulas linje er en vanlig <input type=range> som fyller boksen sin, så her holder det å gjøre
// boksen tre ganger så bred (nebula-volum.css) – Nebula styrer og husker lydstyrken selv som før.
// I tillegg: hjulet over linja, 5 % per hakk.
(() => {
  const N = 'tv.yt.volum';
  const sett = (paa) => document.documentElement.classList.toggle('tv-neb-volum', !!paa);
  chrome.storage.sync.get({ [N]: TV.STANDARD[N] }, (d) => sett(d[N]));
  chrome.storage.onChanged.addListener((c, omraade) => {
    if (omraade === 'sync' && c[N]) sett(c[N].newValue ?? TV.STANDARD[N]);
  });

  // Nebula er React: verdien settes med inputens egen setter og et input-event, ellers merker ikke React endringen.
  const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
  document.addEventListener('wheel', (e) => {
    if (!document.documentElement.classList.contains('tv-neb-volum')) return;
    const boks = e.target.closest?.('[data-volume-change-available="true"]');
    const glider = boks?.querySelector('.volume-slider-container input[type=range]');
    if (!glider) return;
    e.preventDefault(); e.stopPropagation();
    const v = Math.max(0, Math.min(100, Math.round(+glider.value / 5) * 5 + (e.deltaY < 0 ? 5 : -5)));
    setter.call(glider, String(v));
    glider.dispatchEvent(new Event('input', { bubbles: true }));
  }, { passive: false, capture: true });
})();
