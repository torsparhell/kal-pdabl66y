// Registeret over alt som kan stilles inn. Innstillingssiden og menyen tegnes ut fra denne lista,
// så et nytt verktøy = en ny oppføring her (og standardverdien i innstillinger.js). Se DESIGN.md punkt 3.
//
// type: 'bryter' (av/på) · 'valg' (to–fire knapper) · 'steder' (liste over nettsteder med egne valg)
//       'side' (åpner en egen side som alt finnes, f.eks. Tekstretter)
// meny: 'sted'    = vises i menyen på T-knappen for nettstedet du står på
//       'youtube' = vises i menyen bare på YouTube
const TV_KATEGORIER = [
  {
    id: 'utseende', navn: 'Utseende', ikon: 'maane',
    valg: [
      { nokkel: 'tv.mork.modus', type: 'valg', navn: 'Mørk modus på nettsider',
        hjelp: 'Som systemet følger lys og mørk på maskinen. Sider som alt er mørke, får være i fred.',
        alternativer: [['system', 'Som systemet'], ['alltid', 'Alltid mørk'], ['aldri', 'Av']] },
      { nokkel: 'tv.mork.sider', type: 'steder', navn: 'Nettsteder med eget valg',
        tom: 'Ingen ennå. Velg Mørk eller Lys i menyen på T-knappen mens du står på et nettsted.',
        merkelapper: { alltid: 'Alltid mørk', aldri: 'Alltid lys' } },
      { nokkel: 'tv.nyfane.svart', type: 'bryter', navn: 'Helt svart ny fane',
        hjelp: 'Av gir Chromes vanlige ny fane-side.' },
    ],
  },
  {
    id: 'mas', navn: 'Mas', ikon: 'haand',
    valg: [
      { nokkel: 'tv.mas.klikk', type: 'bryter', navn: 'Klikk bort kapselspørsmål',
        hjelp: 'Svarer nei for deg når et nettsted spør om kapsler (cookies). Bygger på DuckDuckGo autoconsent.' },
      { nokkel: 'tv.mas.popups', type: 'bryter', navn: 'Skjul nyhetsbrev-bokser og annet mas',
        hjelp: 'Skjuler bokser om nyhetsbrev, varsler og lignende. Bygger på filterlistene til uBlock Origin.' },
      { nokkel: 'tv.mas.innlogging', type: 'bryter', navn: 'Skjul mas om å logge inn',
        hjelp: 'Stopper «Fortsett som …»-boblen fra Google og innloggingsbokser (Reddit). Logg inn-knappene virker.' },
      { nokkel: 'tv.fiken.oslo', type: 'bryter', navn: 'Varsle når Fiken ikke er Oslo',
        hjelp: 'Stor oransje advarsel hele tiden mens Fiken er åpen på en annen bedrift enn Lokomotivpersonalets Forening Oslo.' },
      { nokkel: 'tv.mas.unntak', type: 'steder', navn: 'Nettsteder som får være i fred',
        tom: 'Ingen ennå. Slå på «La popups være her» i menyen på T-knappen hvis et nettsted oppfører seg rart.' },
      { nokkel: 'tv.faner.spor', type: 'bryter', navn: 'Spør før nye faner',
        hjelp: 'Lenker og nettsider får ikke åpne nye faner før du sier ja i menyen på T-ikonet. Ctrl-klikk og midtklikk virker som før.' },
      { nokkel: 'tv.faner.sider', type: 'steder', navn: 'Nettsteder som får åpne nye faner',
        tom: 'Ingen ennå. Velg «Tillat» ved «Nye faner her» i menyen på T-knappen.', merkelapper: { tillat: 'Tillatt' } },
      { nokkel: 'tv.fjern.sider', type: 'steder', navn: 'Ting du har fjernet selv', antall: true,
        tom: 'Ingen ennå. Velg «Fjern noe på siden» i menyen på T-knappen, pek og klikk.' },
    ],
  },
  {
    id: 'mus', navn: 'Mus', ikon: 'mus',
    valg: [
      { nokkel: 'tv.mus.paa', type: 'bryter', navn: 'Musebevegelser',
        hjelp: ['Hold høyre knapp og dra:', '← tilbake · → fram', '↑ til toppen · ↑↓ last på nytt',
          '↓ ny fane (på en lenke: lenken i ny fane)', '↓→ lukk fanen · ↑← åpne lukket fane igjen', '↓↑ dupliser fanen',
          'Hold høyre og klikk venstre: tilbake. Omvendt: fram.'] },
    ],
  },
  {
    id: 'youtube', navn: 'YouTube', ikon: 'spill',
    valg: [
      { type: 'side', navn: 'Rett teksting', side: 'tekstretter/popup.html', meny: 'youtube', knapp: 'Åpne',
        hjelp: 'Tekstretter retter feilhørte ord i YouTubes automatiske teksting. Oppsett av lokal KI og Claude ligger der.' },
      { nokkel: 'tv.sponsor.paa', type: 'bryter', navn: 'Hopp over sponsorer', meny: 'youtube',
        hjelp: 'Tidene kommer fra SponsorBlocks liste. Har den ingen for videoen, brukes YouTube Premiums «Hopp fremover».' },
      { nokkel: 'lydPaa', type: 'bryter', navn: 'Jevn lyd', meny: 'youtube', std: false,
        hjelp: 'Løfter lav tale og demper smell. Styrken stiller du i spilleren, ved lydstyrken.' },
      { nokkel: 'tv.yt.kurve', type: 'bryter', navn: 'Lydstyrke etter hørselen', meny: 'youtube',
        hjelp: 'YouTubes linje er lineær, så den blir først stille helt nederst. Nå gir like lange trekk like stor forskjell du hører. Står også i lydpanelet i spilleren.' },
      { nokkel: 'tv.scrubbing.paa', type: 'bryter', navn: 'Finere spoling i lange videoer', meny: 'youtube',
        hjelp: 'Videoer på 3 timer eller mer deles i tre. Klikk på en del over tidslinja for en egen tidslinje som er tre ganger finere. Gjelder alle nettsider.' },
      { nokkel: 'tv.yt.volum', type: 'bryter', navn: 'Lang lydstyrkelinje',
        hjelp: 'Tre ganger så lang, så det er lettere å treffe riktig lydstyrke. Hjulet virker også. Gjelder YouTube og Nebula.' },
      { nokkel: 'tv.yt.popout', type: 'bryter', navn: 'Popout-knapp i spilleren',
        hjelp: 'Videoen i eget lite vindu som ligger over alt annet.' },
      { nokkel: 'tv.yt.utenTv', type: 'bryter', navn: 'Skjul «Spill på TV»' },
      { nokkel: 'tv.yt.utenAutoplay', type: 'bryter', navn: 'Skjul bryteren for autoavspilling' },
      { nokkel: 'tv.yt.utenAnbefalt', type: 'bryter', navn: 'Skjul anbefalte videoer til høyre',
        hjelp: 'Spillelister og livechat vises fortsatt.' },
      { nokkel: 'tv.yt.utenShorts', type: 'bryter', navn: 'Fjern Shorts',
        hjelp: 'Overalt på YouTube. En lenke til en Short åpnes som vanlig video.' },
      { nokkel: 'tv.yt.utenFeedrad', type: 'bryter', navn: 'Skjul raden øverst på forsiden',
        hjelp: 'Custom feed, All, Gaming og de andre.' },
      { nokkel: 'tv.yt.aboLukket', type: 'bryter', navn: 'Abonnementer lukket i sidemenyen',
        hjelp: 'Pila ved Subscriptions åpner dem.' },
    ],
  },
  {
    id: 'reddit', navn: 'Reddit', ikon: 'oye',
    valg: [
      { nokkel: 'tv.reddit.sett', type: 'bryter', navn: 'Det du har sett, blir borte',
        hjelp: ['Skjules neste gang lista lastes', 'Også med Reddits Hide, så appen følger med', 'Gjelder gamle Reddit'] },
      { nokkel: 'tv.reddit.settSek', type: 'valg', navn: 'Regnes som sett etter',
        alternativer: [['2', '2 s'], ['5', '5 s'], ['10', '10 s']] },
      { nokkel: 'tv.reddit.duplikater', type: 'bryter', navn: 'Ta bort reposts',
        hjelp: 'Samme bilde eller lenke som noe du har sett, også med nytt navn eller i en annen subreddit. Sammenlignes i nettleseren, uten KI.' },
      { nokkel: 'tv.reddit.bland', type: 'bryter', navn: 'Bland Top inn i forsiden',
        hjelp: '40 % av innleggene kommer fra Top i dag (så denne uka) – bare det du ikke har sett.' },
      { nokkel: 'tv.reddit.morkeBilder', type: 'bryter', navn: 'Mørkere bilder',
        hjelp: 'Når siden er mørk: hvite skjermbilder og tweets snus mørke, lyse foto dempes. Klikk på bildet viser det som det var.' },
      { nokkel: 'tv.reddit.kolonner', type: 'valg', navn: 'Innlegg i',
        alternativer: [['1', '1 kolonne'], ['2', '2 kolonner']] },
      { nokkel: 'tv.reddit.sammendrag', type: 'bryter', navn: 'Oppsummer artikler',
        hjelp: 'Lenker til nyhetssaker og artikler får beskrivelse og hovedpunkter under innlegget. Lages på maskinen av Chromes innebygde KI, uten kostnad.' },
      { nokkel: 'tv.reddit.videoAuto', type: 'bryter', navn: 'Vis video og tekst med en gang',
        hjelp: ['Videoer og tekstinnlegg utvides av seg selv, som bilder', 'Bilder og video tar høyst halve skjermen',
          'Lyd bare når du slår den på'] },
      { nokkel: 'tv.reddit.utenFlair', type: 'bryter', navn: 'Skjul flair i lister' },
      { nokkel: 'tv.reddit.utenSidefelt', type: 'bryter', navn: 'Skjul sidefeltet til høyre',
        hjelp: 'Søk, «Submit a new link», regler og reklame. Innleggene får bredden.' },
    ],
  },
];

// Radene i menyen for nettstedet du står på. Egen liste fordi de lagres per nettsted.
const TV_STEDSVALG = [
  { nokkel: 'tv.mork.sider', navn: 'Utseende her', ikon: 'maane',
    alternativer: [[null, 'Som systemet'], ['alltid', 'Mørk'], ['aldri', 'Lys']] },
  { nokkel: 'tv.mas.unntak', navn: 'La popups være her', ikon: 'haand', bryter: true },
  { nokkel: 'tv.faner.sider', navn: 'Nye faner her', ikon: 'vindu', sist: true,
    alternativer: [[null, 'Spør'], ['tillat', 'Tillat']] },
];

const TV_IKONER = {
  maane: 'M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z',
  spill: 'M4 6h16v12H4z M10 9.5v5l4.5-2.5z',
  tannhjul: 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z M19 12l2-1.5-2-3.5-2.4.9a7 7 0 0 0-1.6-.9L14.5 4h-5L9 7a7 7 0 0 0-1.6.9L5 7 3 10.500l2 1.5-2 1.5 2 3.500 2.400-.9a7 7 0 0 0 1.600.9l.5 3h5l.5-3a7 7 0 0 0 1.600-.9l2.400.9 2-3.500z',
  haand: 'M8 13V5.5a1.500 1.500 0 0 1 3 0V11 M11 10.500v-6a1.500 1.500 0 0 1 3 0V11 M14 11V6.500a1.500 1.500 0 0 1 3 0V14 M17 9.500a1.500 1.500 0 0 1 3 0V15a6 6 0 0 1-6 6h-2a6 6 0 0 1-5-2.700L4.200 14a1.500 1.500 0 0 1 2.500-1.600L8 14',
  kryss: 'M6 6l12 12 M18 6L6 18',
  mus: 'M12 3a6 6 0 0 1 6 6v6a6 6 0 0 1-12 0V9a6 6 0 0 1 6-6z M12 3v6 M6 9h12',
  pil: 'M8 16L16 8 M9 8h7v7',
  frem: 'M9 6l6 6-6 6',
  vindu: 'M4 5h16v14H4z M4 9h16 M7 7h.01',
  saks: 'M6 9a3 3 0 1 0 0-6 3 3 0 0 0 0 6z M6 21a3 3 0 1 0 0-6 3 3 0 0 0 0 6z M8.100 7.900L20 18 M8.100 16.100L20 6',
  oye: 'M2 12s3.500-7 10-7 10 7 10 7-3.500 7-10 7S2 12 2 12z M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z',
  last: 'M20 11a8 8 0 1 0-2.300 5.700 M20 4v7h-7',
};
const tvIkon = (navn) =>
  '<svg class="ikon" viewBox="0 0 24 24" aria-hidden="true"><path d="' + TV_IKONER[navn] + '"/></svg>';
