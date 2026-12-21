// Mørk modus, del 1 – kjører FØR Dark Reader lastes (document_start). Legger et mørkt teppe over siden med en
// gang når den skal bli mørk, så den ikke blinker hvitt mens den lastes. mork.js tar teppet bort igjen.
// Valget for nettstedet speiles i sidens localStorage (nøkkel ro-mork), fordi lagringen ikke rekker å svare
// før første bilde tegnes.
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement)) return;
  let valg = null;
  try { valg = localStorage.getItem('ro-mork'); } catch (e) { /* noen sider sperrer localStorage */ }
  const systemMork = matchMedia('(prefers-color-scheme: dark)').matches;
  if (valg === 'aldri' || valg === 'egen' || (valg !== 'alltid' && !systemMork)) return;
  const s = document.createElement('style');
  s.id = 'ro-mork-teppe';
  s.textContent = 'html,body{background:#181a1b!important;color:#e8e6e3!important}' +
    'body :not(iframe):not(img):not(video):not(canvas):not(svg){background-color:#181a1b!important;' +
    'border-color:#776e62!important;color:#e8e6e3!important}';
  document.documentElement.appendChild(s);
  // Nødutgang (kodegjennomgang 21.12.2026, ro-9): har ikke mork.js tatt teppet bort etter 4 s (lagringen svarte
  // ikke, Dark Reader mangler eller feilet), tas det bort her, så siden aldri blir stående grå uten farger.
  setTimeout(() => s.remove(), 4000);
})();
