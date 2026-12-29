// Felles innstillinger for alle modulene i Tors verktøy (DESIGN.md punkt 3).
// Alt ligger i chrome.storage.sync under nøkler som starter med «tv.», så de følger Chrome-kontoen.
// Lastes både i innholdsskript, i menyen, på innstillingssiden og i bakgrunnsskriptet.

const TV = (() => {
  // Standardverdier. Ny modul = nye linjer her + en oppføring i kjerne/moduler.js.
  const STANDARD = {
    'tv.mork.modus': 'system',        // system | alltid | aldri
    'tv.mork.sider': {},              // { 'reddit.com': 'alltid' | 'aldri' } – overstyrer modus for ett nettsted
    'tv.nyfane.svart': true,
    'tv.sok.oversatt': true,          // fjern maskinoversatte søketreff
    'tv.kapsler.blokker': true,       // blokker sporingskapsler (tredjepart)
    'tv.kapsler.slett': true,         // slett kapsler når nettstedet lukkes
    'tv.kapsler.godta': {},           // { 'nrk.no': true } – «godta kapsler fra dette nettstedet likevel»
    'tv.mas.klikk': true,             // klikk bort kapselspørsmål
    'tv.mas.popups': true,            // skjul nyhetsbrev-bokser og annet mas
    'tv.mas.innlogging': true,        // stopp «Logg inn med Google»-boblen og innloggingsbokser
    'tv.mas.alder': true,             // svar ja på «er du over 18?»
    'tv.mas.unntak': {},              // { 'side.no': true } – la siden være i fred
    'tv.fiken.oslo': true,            // store bokstaver hele tiden når Fiken er åpen på en annen bedrift enn Oslo
    'tv.faner.spor': true,            // spør før nettsider og lenker åpner nye faner
    'tv.faner.sider': {},             // { 'side.no': 'tillat' } – får åpne nye faner uten å spørre
    'tv.fjern.sider': {},             // { 'vg.no': [css-velgere] } – ting Tor har fjernet selv («Fjern noe på siden»)
    'tv.sponsor.paa': true,
    'tv.mus.paa': true,               // musebevegelser som i gamle Opera
    'tv.yt.volum': true,              // lang lydstyrkelinje i spilleren (YouTube og Nebula)
    'tv.yt.kurve': true,              // lydstyrken følger hørselen (linje^(5/3)) på YouTube
    'tv.yt.original': true,           // originalt lydspor og originale titler (ikke KI-dubbing/oversatt)
    'tv.yt.kvalitet': true,           // høyeste kvalitet i stedet for Auto
    'tv.yt.fart': true,               // avspillingsfarten huskes per kanal
    'tv.nett.datoer': true,           // ekte datoer i stedet for «for 3 uker siden»
    'tv.nett.rulling': true,          // Tilbake havner der du var i lange lister
    'tv.nett.autoplay': true,         // videoer starter ikke av seg selv (unntatt videotjenester)
    'tv.nett.renLenker': true,        // fjern sporing og omveier fra lenker og adresser
    'tv.nett.lim': true,              // liming, høyreklikk og merking virker der siden sperrer dem
    'tv.nett.varsler': true,          // «Vil du ha varsler?» avvises når siden spør av seg selv
    'tv.nett.felt': true,             // tekst du skriver i felt tas vare på lokalt og kan hentes tilbake
    'tv.yt.utenTv': true,             // skjul «Spill på TV»
    'tv.yt.utenAutoplay': true,       // skjul bryteren for autoavspilling
    'tv.yt.utenAnbefalt': true,       // skjul anbefalte videoer til høyre
    'tv.yt.utenShorts': true,         // fjern Shorts overalt
    'tv.yt.utenFeedrad': true,        // skjul raden med Custom feed øverst på forsiden
    'tv.yt.aboLukket': true,          // abonnementene lukket i sidemenyen
    'tv.yt.popout': true,             // popout-knapp (bilde-i-bilde) i spilleren
    'tv.yt.minVisninger': '50000',    // forsiden: minste antall visninger for kanaler du ikke abonnerer på ('0' = av)
    'tv.yt.dempDager': '30',          // knappen på miniatyrene skjuler videoen så mange dager ('0' = ingen knapp)
    'tv.scrubbing.paa': true,         // finere spoling i videoer på 3 timer eller mer (alle nettsider)
    'tv.reddit.sett': true,           // innlegg du har sett, blir borte (og skjules med Reddits Hide)
    'tv.reddit.settSek': '2',         // sekunder på skjermen før et innlegg regnes som sett
    'tv.reddit.duplikater': true,     // ta bort reposts av det du har sett (samme bilde eller lenke)
    'tv.reddit.bland': true,          // bland Top (i dag) og Best inn i Hot på forsiden
    'tv.reddit.utenFlair': true,      // uten flair i lister
    'tv.reddit.utenSidefelt': true,   // uten sidefeltet til høyre
    'tv.reddit.morkeBilder': true,    // lyse bilder av tekst (tweets, skjermbilder) snus mørke når mørk modus er på
    'tv.reddit.sammendrag': true,     // oppsummering av artikkellenker (Chromes innebygde Summarizer)
    'tv.reddit.kolonner': '2',        // innlegg i 1 eller 2 kolonner (valget står også oppe til høyre på Reddit)
    'tv.reddit.videoAuto': true,      // videoer utvides av seg selv i lister, som bilder (alltid uten lyd)
  };

  const hent = (nokler) =>
    new Promise((ok) => {
      const liste = Array.isArray(nokler) ? nokler : [nokler];
      const std = Object.fromEntries(liste.map((n) => [n, STANDARD[n]]));
      chrome.storage.sync.get(std, (d) => ok(Array.isArray(nokler) ? d : d[nokler]));
    });

  // Avviser når Chrome ikke lagret (synk full: 8 KB per nøkkel, 100 KB i alt, 120 skrivinger i minuttet), så den
  // som kaller kan si fra – før gikk det tapt uten et ord (kodegjennomgang 21.12.2026).
  const sett = (nokkel, verdi) => new Promise((ok, nei) => chrome.storage.sync.set({ [nokkel]: verdi }, () => {
    const f = chrome.runtime.lastError;
    if (f) nei(new Error('Chrome-synk: ' + f.message)); else ok();
  }));

  // Kaller fn(nokkel, nyVerdi) hver gang en tv.-innstilling endres, i hvilken som helst fane.
  const lytt = (fn) =>
    chrome.storage.onChanged.addListener((endringer, omraade) => {
      if (omraade !== 'sync') return;
      for (const [n, e] of Object.entries(endringer)) if (n.startsWith('tv.')) fn(n, e.newValue ?? STANDARD[n]);
    });

  // «www.reddit.com» og «old.reddit.com» → «reddit.com». Enkelt: de to siste leddene,
  // tre når nest siste er et kort landsledd som co.uk.
  const nettsted = (vert) => {
    const v = String(vert || '').toLowerCase().replace(/^www\./, '');
    if (/^[\d.]+$/.test(v) || v.includes(':')) return v; // IP-adresse
    const d = v.split('.');
    if (d.length <= 2) return d.join('.');
    const kort = ['co', 'com', 'org', 'net', 'gov', 'ac', 'edu'];
    return d.slice(kort.includes(d[d.length - 2]) && d[d.length - 1].length === 2 ? -3 : -2).join('.');
  };

  return { STANDARD, hent, sett, lytt, nettsted };
})();

if (typeof globalThis !== 'undefined') globalThis.TV = TV;
