// Høyreklikk og merking slås på igjen der siden har sperret dem på gammelmåten (oncontextmenu="return false",
// user-select: none på hele siden). Apper som lager egne menyer med addEventListener (Gmail, Docs) får være i fred.
// Kjører i sidens verden (world MAIN). Av/på: klassen tv-lim på <html> (smaafiks.js, bryteren «Liming og høyreklikk»).
(() => {
  const SPERRER = ['oncontextmenu', 'onselectstart', 'oncopy', 'oncut', 'onpaste', 'ondragstart', 'onmousedown'];
  function frigi() {
    if (!document.documentElement.classList.contains('tv-lim')) return;
    for (const el of [document, document.documentElement, document.body].filter(Boolean)) {
      for (const p of SPERRER) {
        const h = el[p];
        if (typeof h === 'function' && /return\s*false|preventDefault/.test(String(h)) && String(h).length < 400) el[p] = null;
      }
    }
    for (const el of [document.documentElement, document.body].filter(Boolean)) {
      if (getComputedStyle(el).userSelect === 'none') el.style.setProperty('user-select', 'text', 'important');
    }
  }
  frigi();
  setTimeout(frigi, 1500);
  new MutationObserver(frigi).observe(document.documentElement, { attributes: true, attributeFilter: ['class'] });
})();
