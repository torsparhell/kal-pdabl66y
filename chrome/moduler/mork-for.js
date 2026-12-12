// Mørk modus, del 1 – kjører FØR Dark Reader lastes (document_start). // balanse-ok (parenteser i CSS-tekst)
// 1) Tar vare på Chromes egen sendMessage. Dark Reader bytter den ut med sin egen, som ikke gir svar tilbake.
// 2) Legger et mørkt teppe over siden med en gang når systemet er mørkt, så siden ikke blinker hvitt
//    mens den lastes. mork.js tar teppet bort igjen. Valget for nettstedet speiles i sidens localStorage
//    (nøkkel tv-mork), fordi chrome.storage ikke rekker å svare før første bilde tegnes.
globalThis.TV_SEND = chrome.runtime.sendMessage.bind(chrome.runtime);
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement)) return;
  let valg = null;
  try { valg = localStorage.getItem('tv-mork'); } catch (e) { /* noen sider sperrer localStorage */ }
  const systemMork = matchMedia('(prefers-color-scheme: dark)').matches;
  if (valg === 'aldri' || valg === 'egen' || (valg !== 'alltid' && !systemMork)) return;
  const s = document.createElement('style');
  s.id = 'tv-mork-teppe';
  s.textContent = 'html,body{background:#181a1b!important;color:#e8e6e3!important}' +
    'body :not(iframe):not(img):not(video):not(canvas):not(svg){background-color:#181a1b!important;' +
    'border-color:#776e62!important;color:#e8e6e3!important}';
  document.documentElement.appendChild(s);
})();
