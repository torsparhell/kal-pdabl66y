// Felles for Ro: innstillingene og små hjelpere. Lastes i innholdsskriptene, menyen, den blokkerte siden og
// bakgrunnsskriptet. Innstillingene ligger samlet under nøkkelen «ro» i storage.local. Appen er fasit:
// bakgrunnsskriptet henter dem fra appen (nøkkelringen) og sender endringer fra menyen tilbake (se DESIGN.md).
globalThis.RO = globalThis.RO || (() => {
  const api = globalThis.browser || globalThis.chrome;
  // Tas vare på med en gang: Dark Reader bytter ut runtime.sendMessage med sin egen.
  const send = api.runtime.sendMessage.bind(api.runtime);

  const STANDARD = {
    endret: 0,            // sekunder siden 1970, siste endring (appen eller menyen) – nyeste vinner
    morkPaa: true,        // mørk modus som følger systemet
    kapsler: true,        // avvis kapselspørsmål
    mas: true,            // nyhetsbrev-bokser og annet mas
    innlogging: true,     // innloggingsbokser og «logg inn for å fortsette»
    reklame: true,        // plagsom reklame og animasjoner
    kortvideo: true,      // Shorts og Reels
    rulling: false,       // stopp endeløs rulling
    aapneLikevel: '10s',  // 'aldri' | '10s' – kan et blokkert nettsted åpnes likevel
    indre: 'pc',          // 'safari' | 'zoom' | 'pc' – visning på den indre skjermen (Tor 17.12.2026)
    indreZoom: 75,        // prosent når Ro zoomer ut
    indreOverskrifter: true, // mindre overskrifter på den indre skjermen
    blokkert: [],         // [{ side, modus: 'alltid'|'tider', pusterom: bool, dager: [1..7], fra, til (minutter) }]
    sider: {},            // { 'vg.no': { mork: 'mork'|'lys', fjernet: [velgere], pauset: true, indre: 'safari'|'zoom'|'pc' } }
  };
  const fyll = (d) => ({ ...STANDARD, ...(d || {}) });
  const hent = async () => fyll((await api.storage.local.get('ro')).ro);
  const lytt = (fn) => api.storage.onChanged.addListener((c, omraade) => {
    if (omraade === 'local' && c.ro) fn(fyll(c.ro.newValue));
  });

  // «www.vg.no» og «m.vg.no» → «vg.no». Tre ledd når nest siste er et kort landsledd som co.uk.
  const nettsted = (vert) => {
    const v = String(vert || '').toLowerCase().replace(/^www\./, '');
    if (/^[\d.]+$/.test(v) || v.includes(':')) return v;
    const d = v.split('.');
    if (d.length <= 2) return d.join('.');
    const kort = ['co', 'com', 'org', 'net', 'gov', 'ac', 'edu'];
    return d.slice(kort.includes(d[d.length - 2]) && d[d.length - 1].length === 2 ? -3 : -2).join('.');
  };
  // Det Tor skriver inn («https://www.TikTok.com/foo») → «tiktok.com».
  const renSide = (tekst) => String(tekst || '').trim().toLowerCase()
    .replace(/^[a-z]+:\/\//, '').split(/[/?#]/)[0].replace(/^www\./, '');
  const passer = (vert, side) => { const v = vert.replace(/^www\./, ''); return v === side || v.endsWith('.' + side); };

  const juster = (innst, side) => innst.sider[side] || {};
  const pauset = (innst, side) => !!juster(innst, side).pauset;

  // Er en blokkering aktiv nå? Dager 1 = mandag … 7 = søndag, fra/til i minutter etter midnatt.
  const aktiv = (b, naa = new Date()) => {
    if (b.modus !== 'tider') return true;
    const dag = ((naa.getDay() + 6) % 7) + 1;
    const min = naa.getHours() * 60 + naa.getMinutes();
    const fra = b.fra ?? 480, til = b.til ?? 960;
    const iTid = fra <= til ? (min >= fra && min < til) : (min >= fra || min < til);
    return (b.dager || [1, 2, 3, 4, 5]).includes(dag) && iTid;
  };
  const klokke = (m) => String(Math.floor(m / 60)).padStart(2, '0') + ':' + String(m % 60).padStart(2, '0');
  const DAGER = ['man', 'tir', 'ons', 'tor', 'fre', 'lør', 'søn'];
  // Samme tekst som Blokkering.beskrivelse i Swift: grunnen, og « · pusterom» når nettstedet kan åpnes likevel.
  const beskriv = (b) => grunn(b) + (b.pusterom === true || b.modus === 'pusterom' ? ' · pusterom' : '');
  const grunn = (b) => {
    if (b.modus !== 'tider') return 'Alltid';
    const d = (b.dager || []).slice().sort();
    const dager = d.join() === '1,2,3,4,5' ? 'Hverdager' : d.join() === '6,7' ? 'Helg' : d.length === 7 ? 'Hver dag'
      : d.map((x) => DAGER[x - 1]).join(', ');
    return `${dager} ${klokke(b.fra ?? 480)}–${klokke(b.til ?? 960)}`;
  };

  return { api, send, STANDARD, fyll, hent, lytt, nettsted, renSide, passer, juster, pauset, aktiv, beskriv };
})();
