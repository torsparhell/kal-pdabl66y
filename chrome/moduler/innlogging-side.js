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
  // Googles skript lager google.accounts.id bit for bit og gjenbruker det som finnes. Vi lager stien først,
  // så havner deres prompt i setteren over. Finnes window.google fra før (Maps o.l.), bygger vi videre på den.
  const lagAccounts = (acc) => {
    let id = lagId(acc.id && typeof acc.id === 'object' ? acc.id : {});
    try {
      Object.defineProperty(acc, 'id', { configurable: true, enumerable: true, get: () => id,
        set: (v) => { if (v && typeof v === 'object' && v !== id) { if (typeof v.prompt === 'function') ekte = v.prompt; id = lagId(v); } } });
    } catch (e) { /* */ }
    return acc;
  };
  let g = window.google && typeof window.google === 'object' ? window.google : {};
  let acc = lagAccounts(g.accounts && typeof g.accounts === 'object' ? g.accounts : {});
  try {
    Object.defineProperty(g, 'accounts', { configurable: true, enumerable: true, get: () => acc,
      set: (v) => { if (v && typeof v === 'object' && v !== acc) acc = lagAccounts(v); } });
    Object.defineProperty(window, 'google', { configurable: true, enumerable: true, get: () => g,
      set: (v) => {
        if (!v || typeof v !== 'object' || v === g) return;
        if (v.accounts && v.accounts !== acc) acc = lagAccounts(v.accounts);
        g = v;
        try { Object.defineProperty(g, 'accounts', { configurable: true, enumerable: true, get: () => acc,
          set: (x) => { if (x && typeof x === 'object' && x !== acc) acc = lagAccounts(x); } }); } catch (e) { /* */ }
      } });
  } catch (e) { /* siden har låst window.google */ }
})();
