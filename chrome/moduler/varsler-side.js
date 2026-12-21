// «Vil du ha varsler?» avvises av seg selv (Tor 21.12.2026, irritasjon 11). Kjører i sidens verden ved
// document_start og svarer «nei» på Notification.requestPermission – uten at Chrome spør deg – når siden spør av
// seg selv. Trykker du selv på en «Slå på varsler»-knapp (brukeraktivering), spør Chrome som før. Har du allerede
// sagt ja til et nettsted, endres ingenting. Av/på: klassen tv-varsler på <html> (smaafiks.js).
(() => {
  const N = window.Notification;
  if (!N || typeof N.requestPermission !== 'function') return;
  const ekte = N.requestPermission.bind(N);
  const avvis = () => document.documentElement.classList.contains('tv-varsler') && N.permission === 'default' &&
    !navigator.userActivation?.isActive;
  N.requestPermission = function (cb) {
    if (!avvis()) return ekte(cb);
    console.info('[Tors verktøy] Avviste varselspørsmål fra', location.hostname);
    if (typeof cb === 'function') setTimeout(() => cb('denied'), 0);
    return Promise.resolve('denied');
  };
  const pm = window.PushManager?.prototype;
  if (pm?.subscribe) {
    const sub = pm.subscribe;
    pm.subscribe = function (...a) {
      if (avvis()) return Promise.reject(new DOMException('Avvist av Tors verktøy', 'NotAllowedError'));
      return sub.apply(this, a);
    };
  }
})();
