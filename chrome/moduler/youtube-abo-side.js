// Leser hvilke kanaler Tor abonnerer på ut av sidemenyen på YouTube (sidens verden – dataene finnes bare der).
// youtube-demp.js spør med hendelsen «tv-yt-abo-spor» og får «tv-yt-abo-svar» med nøklene som JSON-tekst.
(() => {
  document.addEventListener('tv-yt-abo-spor', () => {
    const ut = new Set();
    try {
      const gaa = (o) => {
        if (!o || typeof o !== 'object') return;
        const b = o.guideEntryRenderer?.navigationEndpoint?.browseEndpoint;
        if (b && /^UC/.test(b.browseId || '')) { ut.add(b.browseId); if (b.canonicalBaseUrl) ut.add(b.canonicalBaseUrl); }
        for (const v of Object.values(o)) gaa(v);
      };
      gaa(document.querySelector('ytd-guide-renderer')?.data?.items);
    } catch (e) { /* uten sidemeny brukes bare kanalsiden */ }
    document.dispatchEvent(new CustomEvent('tv-yt-abo-svar', { detail: JSON.stringify([...ut]) }));
  });
})();
