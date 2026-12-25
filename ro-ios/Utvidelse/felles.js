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
    sponsor: true,        // hopp over sponsorinnslag på YouTube (Tor 23.12.2026)
    sponsorIntro: false,  // … også intro
    sponsorSlutt: false,  // … også avslutning
    sponsorEgen: false,   // … også egenreklame
    sponsorMas: false,    // … også «lik og abonner»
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
  // «blåbær.no» → «xn--blbr-roah.no»: slik gir Safari adressen, mens appen lagrer det Tor skrev (etter-ro-06).
  const ascii = (side) => {
    if (!/[^\x00-\x7f]/.test(side)) return side;
    try { return new URL('http://' + side).hostname; } catch (e) { return side; }
  };
  const passer = (vert, side) => { const v = ascii(vert).replace(/^www\./, ''), s = ascii(side); return v === s || v.endsWith('.' + s); };

  const juster = (innst, side) => innst.sider[side] || {};
  const pauset = (innst, side) => !!juster(innst, side).pauset;

  // Har blokkeringen pusterom? Eldre data: modusen «pusterom» og det globale «Etter 10 s» blir pusterom per nettsted.
  const harPusterom = (b, innst) => b.modus === 'pusterom' || (b.pusterom ?? innst.aapneLikevel !== 'aldri');
  // Blokkeringen som stopper verten nå, eller undefined. `tillatt` = det som er åpnet i pusterommet: { nøkkel: til når }.
  // Dekker flere blokkeringer samme vert (google.com og news.google.com), er ett pusterom nok: verten han åpnet, er åpen
  // for alle blokkeringer med pusterom. En uten pusterom stopper alltid, og vises først, så han aldri venter for ingenting
  // (kontroll 2026-12-22-ko-ro-5).
  const vertNokkel = (vert) => '@' + vert.replace(/^www\./, '');
  const stopper = (innst, tillatt, vert, naa = Date.now()) => {
    const gjelder = innst.blokkert.filter((b) => passer(vert, b.side) && aktiv(b, new Date(naa)));
    const aapen = (n) => ((tillatt || {})[n] || 0) > naa;
    return gjelder.find((b) => !harPusterom(b, innst))
      || gjelder.find((b) => !aapen(b.side) && !aapen(vertNokkel(vert)));
  };

  // Er en blokkering aktiv nå? Dager 1 = mandag … 7 = søndag, fra/til i minutter etter midnatt.
  const aktiv = (b, naa = new Date()) => {
    if (b.modus !== 'tider') return true;
    const dag = ((naa.getDay() + 6) % 7) + 1;
    const min = naa.getHours() * 60 + naa.getMinutes();
    const fra = b.fra ?? 480, til = b.til ?? 960;
    const dager = b.dager || [1, 2, 3, 4, 5];
    if (fra === til) return dager.includes(dag); // samme klokkeslett = hele døgnet
    if (fra < til) return dager.includes(dag) && min >= fra && min < til;
    // Over midnatt (fre 22–06): før midnatt gjelder dagen i dag, etter midnatt gjelder dagen før
    // (kodegjennomgang 21.12.2026, ro-10: lørdag 02:00 ble sjekket mot lørdag og sluppet gjennom).
    const igaar = dag === 1 ? 7 : dag - 1;
    return (min >= fra && dager.includes(dag)) || (min < til && dager.includes(igaar));
  };
  const klokke = (m) => String(Math.floor(m / 60)).padStart(2, '0') + ':' + String(m % 60).padStart(2, '0');
  const DAGER = ['man', 'tir', 'ons', 'tor', 'fre', 'lør', 'søn'];
  // Samme tekst som Blokkering.beskrivelse i Swift: grunnen, og « · pusterom» når nettstedet kan åpnes likevel.
  const beskriv = (b) => grunn(b) + (b.pusterom === true || b.modus === 'pusterom' ? ' · pusterom' : '');
  const grunn = (b) => {
    if (b.modus !== 'tider') return 'Alltid';
    if (b.dager && !b.dager.length) return 'Ingen dager valgt';
    const d = (b.dager || []).slice().sort();
    const dager = d.join() === '1,2,3,4,5' ? 'Hverdager' : d.join() === '6,7' ? 'Helg' : d.length === 7 ? 'Hver dag'
      : d.map((x) => DAGER[x - 1]).join(', ');
    const fra = b.fra ?? 480, til = b.til ?? 960;
    return `${dager} ${fra === til ? 'hele døgnet' : klokke(fra) + '–' + klokke(til)}`;
  };

  // Felles boble nederst (med én knapp, vanligvis Angre) og feilbanner øverst for det Ro viser i nettsider.
  // Appens farge (grønnblå), glir inn og ut, én om gangen. Feilbanneret står til det lukkes (Tors regel 13.12.2026).
  const STIL = `:host{all:initial}.b{position:fixed;left:calc(12px + env(safe-area-inset-left));right:calc(12px + env(safe-area-inset-right));z-index:2147483647;display:flex;flex-wrap:wrap;align-items:center;gap:4px 12px;
    font:-apple-system-body;font-family:-apple-system,system-ui,sans-serif;border-radius:16px;padding:10px 10px 10px 16px;
    box-shadow:0 8px 30px rgba(0,0,0,.3);opacity:0;transition:opacity .2s ease,transform .25s ease}
    .b.inn{opacity:1;transform:none!important}.t{flex:1 1 6em;min-width:0;overflow-wrap:break-word}.k{display:flex;flex-wrap:wrap;justify-content:flex-end;gap:4px 12px;margin-left:auto;max-width:100%}.t b{font-weight:600}
    .nede{bottom:calc(16px + env(safe-area-inset-bottom));transform:translateY(12px);background:#1c1c1e;color:#fff}
    .oppe{top:calc(10px + env(safe-area-inset-top));transform:translateY(-12px);background:#fff;color:#000;border-left:4px solid #ff9500}
    button{font:-apple-system-headline;min-height:44px;padding:0 12px;border:none;border-radius:12px;background:transparent;color:#4FC4AA}
    .oppe button{color:#2E8B7A}.x{color:rgba(60,60,67,.6)!important}
    @media (prefers-color-scheme:dark){.nede{background:#f2f2f7;color:#000}.nede button{color:#2E8B7A}
      .oppe{background:#2c2c2e;color:#fff}.oppe button{color:#4FC4AA}.x{color:rgba(235,235,245,.6)!important}}`;
  const lag = (klasse) => {
    const vert = document.createElement('div');
    vert.dataset.roBoble = '1';
    const sk = vert.attachShadow({ mode: 'closed' });
    sk.innerHTML = '<style>' + STIL + '</style><div class="b ' + klasse + '" role="status"></div>';
    document.documentElement.appendChild(vert);
    const b = sk.querySelector('.b');
    requestAnimationFrame(() => requestAnimationFrame(() => b.classList.add('inn')));
    let borte = false;
    const fjern = () => { if (borte) return; borte = true; b.classList.remove('inn'); setTimeout(() => vert.remove(), 250); };
    ['click', 'touchstart', 'pointerdown'].forEach((t) => b.addEventListener(t, (e) => e.stopPropagation()));
    return { b, fjern };
  };
  const knapp = (tekst, fn, klasse) => {
    const k = document.createElement('button');
    k.textContent = tekst;
    if (klasse) k.className = klasse;
    k.addEventListener('click', fn);
    return k;
  };
  let nede = null, oppe = null;
  const boble = (tekst, knappTekst, vedKnapp, tid = 7000) => {
    nede?.fjern();
    const n = (nede = lag('nede'));
    const t = document.createElement('span');
    t.className = 't';
    t.textContent = tekst;
    n.b.appendChild(t);
    // Én knapp (tekst + vedKnapp) eller flere: [['Last mer', fn], ['Til toppen', fn]]. tid = Infinity: står til trykk.
    const knapper = Array.isArray(knappTekst) ? knappTekst : knappTekst ? [[knappTekst, vedKnapp]] : [];
    // Knappene står samlet: får de ikke plass ved siden av teksten (stor skrift), går de under den
    if (knapper.length) {
      const k = document.createElement('span');
      k.className = 'k';
      for (const [kt, fn] of knapper) k.appendChild(knapp(kt, () => { n.fjern(); fn && fn(); }));
      n.b.appendChild(k);
    }
    if (Number.isFinite(tid)) setTimeout(n.fjern, tid);
    n.fjern.boks = n.b; // så den blokkerte siden kan gi boblen plass
    return n.fjern;
  };
  // Det Ro viser av feil, lagres også i app_feil (via appen), så Claude finner det igjen. Aldri nettsted eller adresse.
  const loggFeil = (melding) => { try { Promise.resolve(send({ ro: 'feil', melding })).catch(() => {}); } catch (e) { /* uten utvidelsen */ } };
  const feilbanner = (tjeneste, kode, provIgjen) => {
    loggFeil(tjeneste + ': ' + kode);
    oppe?.fjern();
    const n = (oppe = lag('oppe'));
    n.b.setAttribute('role', 'alert');
    const t = document.createElement('span');
    t.className = 't';
    const f = document.createElement('b');
    f.textContent = tjeneste;
    t.append(f, document.createTextNode(': ' + kode));
    n.b.appendChild(t);
    const k = document.createElement('span');
    k.className = 'k';
    if (provIgjen) k.appendChild(knapp('Prøv igjen', () => { n.fjern(); provIgjen(); }));
    k.appendChild(knapp('✕', n.fjern, 'x'));
    n.b.appendChild(k);
    return n.fjern;
  };

  return { api, send, STANDARD, fyll, hent, lytt, nettsted, renSide, ascii, passer, harPusterom, vertNokkel, stopper, juster, pauset, aktiv, beskriv, boble, loggFeil, feilbanner };
})();
