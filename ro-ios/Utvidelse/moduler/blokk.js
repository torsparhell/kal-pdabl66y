// Fokus: blokkerte nettsteder. Kjører før siden tegnes (document_start). Siden holdes usynlig til vi vet
// om den er blokkert; da byttes den ut med blokkert/blokkert.html (samme plass i historikken).
(() => {
  if (window.top !== window || !/^https?:$/.test(location.protocol)) return;
  const { api } = RO;
  const skjul = document.createElement('style');
  skjul.textContent = 'html{visibility:hidden!important}';
  (document.head || document.documentElement).appendChild(skjul);
  const vis = () => skjul.remove();
  const nod = setTimeout(vis, 1500); // svarer ikke lagringen, vises siden likevel

  Promise.all([RO.hent(), api.storage.local.get('roTillatt')]).then(([innst, t]) => {
    clearTimeout(nod);
    const regel = innst.blokkert.find((b) => RO.passer(location.hostname, b.side));
    const tillatt = (t.roTillatt || {})[regel && regel.side] || 0;
    if (regel && RO.aktiv(regel) && tillatt < Date.now()) {
      const q = new URLSearchParams({ u: location.href, s: regel.side });
      location.replace(api.runtime.getURL('blokkert/blokkert.html') + '?' + q);
      return;
    }
    vis();
  }, () => { clearTimeout(nod); vis(); });

  RO.send({ ro: 'synk' }).catch(() => {});
})();
