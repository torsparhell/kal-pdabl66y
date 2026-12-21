// Hørselskurve for lydstyrken på YouTube (Tor 21.12.2026: «den blir ikke stille før nesten helt nede, og i midten
// skjer lite»). YouTubes linje er lineær i amplitude: 50 % er bare −6 dB. Øret hører omtrent halvparten så høyt ved
// −10 dB, så her blir den faktiske styrken linje^(5/3): 50 % ≈ −10 dB, 25 % ≈ −20 dB, 10 % ≈ −33 dB.
// Kjører i sidens verden (world MAIN, document_start) og bytter ut video.volume, så YouTube selv ser og husker
// sin egen verdi som før – bare lyden ut blir annerledes. Av/på: klassen tv-yt-kurve på <html> (youtube-rydding.js).
(() => {
  const K = 5 / 3;
  const ekte = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'volume');
  if (!ekte?.get || !ekte?.set) return;
  const raa = new WeakMap(); // element → verdien YouTube satte
  const paa = () => document.documentElement.classList.contains('tv-yt-kurve');
  const ut = (v) => (paa() ? Math.pow(v, K) : v);

  Object.defineProperty(HTMLMediaElement.prototype, 'volume', {
    configurable: true,
    enumerable: ekte.enumerable,
    get() { return raa.has(this) ? raa.get(this) : ekte.get.call(this); },
    set(v) {
      const n = +v;
      if (!(n >= 0 && n <= 1)) return ekte.set.call(this, v); // ugyldig: la nettleseren kaste som vanlig
      raa.set(this, n);
      ekte.set.call(this, ut(n));
    },
  });

  // Slås kurven av eller på, gjelder det med en gang for videoene som allerede spiller.
  let sist = paa();
  new MutationObserver(() => {
    if (paa() === sist) return;
    sist = paa();
    for (const m of document.querySelectorAll('video, audio')) if (raa.has(m)) ekte.set.call(m, ut(raa.get(m)));
  }).observe(document.documentElement, { attributes: true, attributeFilter: ['class'] });
})();
