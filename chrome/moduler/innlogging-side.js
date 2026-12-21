// Stopper Googles «Logg inn med Google»-boble (One Tap) på nettsteder (Tor 17.12.2026: «verktøy må blokkere sånt drit»).
// Kjører i sidens egen verden før sidens skript. Nettstedet kaller google.accounts.id.prompt() for å vise boblen;
// den blir en tom funksjon. Knappene «Logg inn med Google» (renderButton) virker som før, så du kan fortsatt logge inn selv.
// innlogging.js setter data-tv-innlogging="av" på <html> når bryteren er av eller nettstedet får være i fred.
(() => {
  const av = () => document.documentElement && document.documentElement.dataset.tvInnlogging === 'av';
  let ekte = null;
  const prompt = function (...a) { if (av() && ekte) return ekte.apply(this, a); };
  const lagId = (id) => {
    try {
      Object.defineProperty(id, 'prompt', {
        configurable: true, enumerable: true,
        get: () => prompt,
        set: (f) => { if (typeof f === 'function' && f !== prompt) ekte = f; },
      });
    } catch (e) { /* allerede låst av siden */ }
    return id;
  };
  // Googles skript lager google.accounts.id bit for bit og gjenbruker det som finnes. Vi står klar i setterne, så
  // deres prompt havner hos oss – men vi viser ingenting før noen har satt det: window.google, google.accounts og
  // google.accounts.id er undefined til siden (eller Googles skript) lager dem. Før var de alltid tomme objekter,
  // og kode som sjekker «if (window.google)» før bruk, kunne krasje (kodegjennomgang 21.12.2026).
  const lagAccounts = (acc) => {
    let id = acc.id && typeof acc.id === 'object' ? lagId(acc.id) : undefined;
    try {
      Object.defineProperty(acc, 'id', { configurable: true, enumerable: true, get: () => id,
        set: (v) => { if (v && typeof v === 'object' && v !== id) { if (typeof v.prompt === 'function') ekte = v.prompt; id = lagId(v); } } });
    } catch (e) { /* */ }
    return acc;
  };
  const lagGoogle = (v) => {
    let acc = v.accounts && typeof v.accounts === 'object' ? lagAccounts(v.accounts) : undefined;
    try { Object.defineProperty(v, 'accounts', { configurable: true, enumerable: true, get: () => acc,
      set: (x) => { if (x && typeof x === 'object' && x !== acc) acc = lagAccounts(x); } }); } catch (e) { /* */ }
    return v;
  };
  let g = window.google && typeof window.google === 'object' ? lagGoogle(window.google) : undefined;
  try {
    Object.defineProperty(window, 'google', { configurable: true, enumerable: true, get: () => g,
      set: (v) => { if (v && typeof v === 'object' && v !== g) g = lagGoogle(v); } });
  } catch (e) { /* siden har låst window.google */ }
})();
