import { bonusFor, ordne } from '../fliser/utsatt-regn';
import type { Gjoremal, Hendelse, Penger, Post, Vaersted, Vaertime } from '../fliser/data';
import { type Kort, type Lenke, meldInn, type Situasjon } from './kort';
import { motivFor, NEDTELLING, nedtelling, vaermotiv } from './motiver/velg';

// Kortene fra flisene som har flere ting å vise. En flis kan melde inn egne og bedre kort: den siste gjelder.

const T = 3600000, to = (n: number) => String(n).padStart(2, '0'), kl = (t: number) => { const d = new Date(t); return `${to(d.getHours())}:${to(d.getMinutes())}`; };
const midt = (t: number) => new Date(t).setHours(12, 0, 0, 0), dager = (t: number, naa: number) => Math.round((midt(t) - midt(naa)) / 86400000);
const UKE = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'], MND = ['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'], stor = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const dag = (t: number, naa: number) => { const n = dager(t, naa); return n === 0 ? 'i dag' : n === 1 ? 'i morgen' : n < 7 ? UKE[new Date(t).getDay()] : `${new Date(t).getDate()}.${new Date(t).getMonth() + 1}.`; };
const varer = (t: number) => { const m = Math.max(1, Math.round(t * 60)); return m < 60 ? `${m} min` : m === 60 ? '1 time' : m < 600 && m % 60 ? `${Math.floor(m / 60)} t ${m % 60} min` : `${Math.round(m / 60)} timer`; };
const fraDag = (s: string) => new Date(`${s.slice(0, 10)}T12:00`).getTime();
const send = (emne: string, status: string) => ({ emne, status });
/** «fredag 8. januar» */
const langdag = (t: number) => { const d = new Date(t); return `${UKE[d.getDay()]} ${d.getDate()}. ${MND[d.getMonth()]}`; };
const app = (navn: string, maal?: Record<string, unknown>): Lenke => ({ navn: 'app.aapne', data: { app: navn, ...(maal ? { maal } : {}) } });
/** Gjøreliste fra før id-en ble støttet, åpner bare lista */
const oppgave = (g: Gjoremal) => app('gjoreliste', { sted: 'task', felt: { id: g.id } }), hendelse = (h: Hendelse): Lenke => ({ navn: 'kalender.aapne', data: { id: h.id } });
/** Dagen hans varer til klokka fem om natta: kl. 01 er «i dag» fortsatt dagen som var */
const dognet = (naa: number) => naa - 5 * T;
const sent = (naa: number) => { const t = new Date(naa).getHours(); return t >= 22 || t < 5; };
/** Vakta er bare noe å vise når den er under to døgn unna (Tor 29.12.2026) */
const FJERN = 48;

export function jobbkort(s: Situasjon): Kort[] {
  const v = s.vakter.find((x) => x.start > s.naa), ut: Kort[] = [];
  if (s.paaVakt) return ut;
  if (v && s.tilVakt <= FJERN) ut.push({ id: 'jobb:neste', flis: 'jobb', motiv: { id: 'togtur', n: s.tilVakt / 24 }, tittel: 'Neste vakt', vekt: s.tilVakt <= 3 ? 95 : s.tilVakt <= 14 ? 78 : s.tilVakt <= 36 ? 58 : 34, grunn: s.tilVakt <= 14 ? 'Du skal snart på vakt.' : 'Det er den neste vakta di.', send: send('Neste vakt', s.tilVakt <= 14 ? 'starter snart' : 'om en stund'),
    vis: { ikon: 'tram.fill', lenke: app('jobb'), stort: kl(v.start), under: `${stor(dag(v.start, s.naa))}, ${v.tittel.charAt(0).toLowerCase()}${v.tittel.slice(1)}`, punkter: [{ tekst: 'Starter om', hoyre: varer(s.tilVakt) }, { tekst: 'Slutter', hoyre: kl(v.slutt) }] } });
  if (v && s.tilVakt > 8 && s.tilVakt <= 16 && new Date(v.start).getHours() < 8) ut.push({ id: 'jobb:sov', flis: 'jobb', motiv: { id: 'sov' }, tittel: 'Tidlig i morgen', vekt: 84, passer: ['kveld'], grunn: 'Vakta starter tidlig, og du bør få nok søvn.', send: send('Når du bør legge deg', 'tidlig vakt neste dag'),
    vis: { ikon: 'moon.zzz.fill', stort: kl(v.start - 9.5 * T), enhet: 'legg deg', under: `Åtte timer søvn, og på jobb ${kl(v.start)}` } });
  if (s.sidenVakt <= 4) ut.push({ id: 'jobb:ferdig', flis: 'jobb', motiv: { id: 'hjem' }, tittel: 'Ferdig på jobb', vekt: 48, grunn: 'Vakta er over.', send: send('Ferdig på jobb', 'nettopp hjemme'),
    vis: v ? (s.tilVakt > FJERN ? { ikon: 'house.fill', stort: 'Ferdig', under: `Neste vakt er ${langdag(v.start)}` } : { ikon: 'house.fill', stort: varer(s.tilVakt), enhet: 'til neste vakt', under: `Neste er ${dag(v.start, s.naa)} ${kl(v.start)}` }) : { ikon: 'house.fill', stort: 'Fri', under: 'Ingen vakter lagt inn framover' } });
  // Hva han skal i fridagene, står på kalenderkortet (kalender:fri). Dette er bare for flisa som ikke har noe annet.
  if (v && s.tilVakt > FJERN) ut.push({ id: 'jobb:fri', lav: true, svak: true, flis: 'jobb', motiv: { id: 'togtur', n: dager(v.start, s.naa) }, tittel: 'Ingen vakt', vekt: 24, grunn: 'Det er lenge til neste vakt.', send: send('Fridager', 'fri en god stund'), vis: { ikon: 'sun.max.fill', lenke: app('jobb'), stort: 'Ingen vakt', under: `Før ${langdag(v.start)} ${kl(v.start)}` } });
  return ut;
}

/** Minutter til noe han må rekke, og om noe pågår nå */
export function opptatt(kal: Hendelse[] | undefined, s: Situasjon): { naa: boolean; om: number } {
  const l = Array.isArray(kal) ? kal.filter((h) => !h.heldag && h.slutt > s.naa) : [];
  return { naa: l.some((h) => h.start <= s.naa), om: Math.min(s.tilVakt * 60, ...l.filter((h) => h.start > s.naa).map((h) => (h.start - s.naa) / 60000)) };
}
/** Det toppen av Gjøreliste viser (kilden «poeng»): samme tall, regnet ut av appen */
export type Dagen = { idag?: number; gjort?: number; andre?: number; nadd?: boolean; maal?: { verdi: number; maal: number; enhet: string }; hjemmeGjort?: number; hjemmeMaal?: number; ajour?: { tekst: string; linje?: string } };
const naadd = (d?: Dagen) => d?.nadd ?? (!!d?.maal && d.maal.maal > 0 && d.maal.verdi >= d.maal.maal);
export function gjoremalkort(l: Gjoremal[] | undefined, s: Situasjon, kal?: Hendelse[], d?: Dagen): Kort[] {
  if (!Array.isArray(l)) return [];
  const igjen = l.filter((g) => !g.gjort), idag = l.filter((g) => g.gjort && dager(g.gjort, s.naa) === 0), ut: Kort[] = [], poeng = idag.reduce((a, g) => a + (g.poeng ?? 0), 0);
  // Ikke mas: midt i en avtale, når han snart skal ut, eller en kveld han alt har gjort mye
  const o = opptatt(kal, s), ned = (s.paaVakt || o.naa || o.om < 45 ? 30 : 0) + (naadd(d) || (s.del === 'kveld' && idag.length >= 5) ? 20 : 0);
  const rad = (g: Gjoremal) => ({ tekst: g.tekst, lenke: oppgave(g), hoyre: g.minutter ? `${g.minutter} min` : g.poeng ? `${g.poeng} poeng` : undefined }), kryss = (g: Gjoremal) => ({ tekst: 'Gjort', ikon: 'checkmark', navn: 'gjoremal.kryss', data: { id: g.id } });
  const frist = igjen.filter((g) => g.frist && dager(fraDag(g.frist), s.naa) <= 1).sort((a, b) => a.frist!.localeCompare(b.frist!))[0];
  if (frist) ut.push({ id: 'gjoremal:frist', flis: 'gjoremal', motiv: { tittel: frist.tekst }, tittel: 'Har en frist', vekt: 72, passer: ['morgen', 'dag', 'kveld'], grunn: 'Fristen er nær.', send: send('Et gjøremål med frist', 'fristen er nær'), vis: { ikon: 'calendar', lenke: oppgave(frist), stort: frist.tekst, under: dager(fraDag(frist.frist!), s.naa) < 0 ? 'Kan tas når det passer' : stor(dag(fraDag(frist.frist!), s.naa)), handling: kryss(frist) } });
  const liten = igjen.filter((g) => g.minutter && g.minutter <= 10 && g.minutter <= o.om && g !== frist).sort((a, b) => Number(a.husarbeid) - Number(b.husarbeid) || a.minutter! - b.minutter!);
  if (liten.length) ut.push({ id: 'gjoremal:liten', flis: 'gjoremal', gjelder: ['gm:' + liten[0].id], motiv: { tittel: liten[0].tekst }, tittel: 'Fort gjort', vekt: (s.sidenVakt <= 3 ? 46 : 56) - ned, passer: ['morgen', 'dag', 'kveld'], grunn: 'Den tar bare et par minutter.', send: send('Et lite gjøremål', 'går fort å gjøre'), vis: { ikon: 'bolt.fill', lenke: oppgave(liten[0]), stort: liten[0].tekst, under: `${liten[0].minutter} minutter`, punkter: liten.slice(1, 4).map(rad), handling: kryss(liten[0]) } });
  // Husarbeidet har sitt eget kort, så det andre står først her
  const valg = igjen.filter((g) => g !== frist).sort((a, b) => Number(a.husarbeid) - Number(b.husarbeid)).slice(0, 3);
  if (valg.length > 1) ut.push({ id: 'gjoremal:valg', flis: 'gjoremal', tittel: 'Velg den du vil', vekt: 50 - ned, passer: ['morgen', 'dag', 'kveld'], grunn: 'Du kan ta den du har mest lyst på.', send: send('Noen gjøremål å velge i', 'ingen av dem haster'), vis: { ikon: 'checklist', lenke: app('gjoreliste'), stort: String(igjen.length), enhet: 'igjen', punkter: valg.map(rad) } });
  // Aldri en liste over det han har gjort (Tor 29.12.2026 kl. 23.39). Er dagsmålet nådd: det grønne kortet fra Gjøreliste. Ellers bare hvor langt han er kommet.
  const antall = d?.gjort ?? idag.length, sen = s.del === 'kveld' || sent(s.naa);
  if (naadd(d) && antall) {
    // «Ajour 21. jan. Gjør 3 oppgaver til i dag for å bli ajour 20. jan i stedet.»
    const linje = d?.ajour?.linje ?? d?.ajour?.tekst ?? '', m = /^(Ajour \d+\. \p{L}+)\.\s*(.*)$/u.exec(linje);
    ut.push({ id: 'gjoremal:maal', flis: 'gjoremal', tittel: 'Dagsmålet er nådd', vekt: sen ? 64 : 58, grunn: 'Du har gjort det du skulle i dag.', send: send('Dagsmålet er nådd', 'alt etter dette er bonus'),
      vis: { ikon: 'checkmark.seal.fill', lenke: app('gjoreliste'), stort: String(antall), enhet: `gjort i dag${d?.andre ? `, og ${d.andre} andre ting` : ''}`, maal: { ...(m ? { ajour: m[1] } : linje ? { ajour: linje } : {}), ...(m?.[2] ? { til: m[2] } : {}) } } });
  } else if (antall) ut.push({ id: 'gjoremal:gjort', lav: true, flis: 'gjoremal', motiv: { id: 'gjort' }, tittel: 'Gjort i dag', vekt: sen ? 46 : 36, grunn: 'Du har fått gjort noe i dag.', send: send('Det du har gjort i dag', 'du har fått gjort noe'),
    vis: { ikon: 'star.fill', lenke: app('gjoreliste'), stort: d?.maal?.enhet === 'oppgaver' ? `${d.maal.verdi} av ${d.maal.maal}` : String(antall), enhet: 'gjort i dag', ...(poeng ? { under: `${d?.idag ?? poeng} poeng` } : {}) } });
  return ut;
}

/** Husarbeid han kan ta i dag (Tor 29.12.2026: «sikkert noe husarbeid som kunne stått der»). Rekkefølgen er Gjørelistes. */
export function husarbeidkort(l: Gjoremal[] | undefined, s: Situasjon, kal?: Hendelse[], d?: Dagen): Kort[] {
  if (!Array.isArray(l) || s.paaVakt) return [];
  const o = opptatt(kal, s), t = new Date(s.naa).getHours(), sen = sent(s.naa);
  if (o.naa || o.om < 30 || (t >= 2 && t < 6)) return [];
  // Sent på kvelden bare det som er raskt og stille
  const igjen = l.filter((g) => g.husarbeid && !g.gjort && (g.minutter ?? 0) <= o.om && (!sen || ((g.minutter ?? 99) <= 10 && !/støvsug|bank|bor /i.test(g.tekst)))), liste = ordne(igjen, s.naa), g = liste[0], ferdig = !!d?.hjemmeMaal && (d.hjemmeGjort ?? 0) >= d.hjemmeMaal;
  if (!g) return [];
  const om = (x: Gjoremal) => (x.minutter ? `${x.minutter} min` : x.poeng ? `${x.poeng} poeng` : undefined);
  return [{ id: 'husarbeid:neste', flis: 'husarbeid', gjelder: ['gm:' + g.id], motiv: { tittel: g.tekst }, tittel: 'Husarbeid', vekt: sen ? 42 : ferdig ? 34 : 53, grunn: ferdig ? 'Du er i mål hjemme i dag, så dette er bare hvis du vil.' : 'Det er husarbeid du kan ta i dag.', send: send('Husarbeid', ferdig ? 'målet er nådd' : 'noe kan tas i dag'),
    vis: { ikon: 'house.fill', lenke: oppgave(g), stort: g.tekst, under: [g.rom, om(g)].filter(Boolean).join(', ') || undefined, punkter: liste.slice(1, 4).map((x) => ({ tekst: x.rom ? `${x.tekst}, ${x.rom.toLowerCase()}` : x.tekst, lenke: oppgave(x), hoyre: om(x) })), handling: { tekst: 'Gjort', ikon: 'checkmark', navn: 'gjoremal.kryss', data: { id: g.id } }, annet: { id: g.id, ...bonusFor(g.id, s.naa) } } }];
}

export function vaerkort(raa: Vaersted[] | undefined, s: Situasjon): Kort[] {
  const v = Array.isArray(raa) ? raa[0] : undefined;
  if (!v?.naa) return [];
  const gr = (x: number) => { const n = Math.round(x); return `${n < 0 ? '−' : ''}${Math.abs(n)}°`; }, fram = (t: number) => (v.timer ?? []).filter((x) => x.tid > s.naa && x.tid <= s.naa + t * T);
  const rad = (x: Vaertime) => ({ tekst: kl(x.tid), hoyre: `${gr(x.temp)}${x.nedbor > 0.1 ? `, ${String(Math.round(x.nedbor * 10) / 10).replace('.', ',')} mm` : ''}` }), tolv = fram(12), seksten = fram(16);
  const ut: Kort[] = [{ id: 'vaer:na', lav: true, flis: 'vaer', motiv: { id: vaermotiv(v.naa.symbol, s.naa) }, tittel: 'Ute nå', vekt: s.del === 'morgen' ? 58 : 40, grunn: 'Slik er det ute akkurat nå.', send: send('Været ute nå', 'som vanlig'), vis: { ikon: 'thermometer.medium', stort: gr(v.naa.temp), under: v.sted, serie: [v.naa, ...tolv].map((x) => x.temp), punkter: tolv.filter((_, i) => i % 3 === 2).map(rad) } }];
  const vaat = fram(6).find((x) => x.nedbor > 0.2);
  if (vaat && v.naa.nedbor <= 0.2) { const sno = vaat.temp <= 0.5; ut.push({ id: 'vaer:snart', flis: 'vaer', motiv: { id: sno ? 'sno' : 'regn' }, tittel: sno ? 'Snø på vei' : 'Regn på vei', vekt: 66, passer: ['morgen', 'dag', 'kveld'], grunn: 'Det er tørt nå, men ikke lenge.', send: send(sno ? 'Snø på vei' : 'Regn på vei', 'tørt nå, men ikke lenge'), vis: { ikon: sno ? 'snowflake' : 'cloud.rain.fill', stort: kl(vaat.tid), under: sno ? 'Da begynner det å snø' : 'Da begynner det å regne', punkter: fram(6).map(rad) } }); }
  const kaldest = seksten.length ? seksten.reduce((a, b) => (b.temp < a.temp ? b : a)) : null;
  if (kaldest && kaldest.temp <= 0 && v.naa.temp > 0.5) ut.push({ id: 'vaer:glatt', flis: 'vaer', motiv: { id: 'frost' }, tittel: 'Det kan bli glatt', vekt: 70, passer: ['kveld', 'natt', 'morgen'], grunn: 'Det er mildt nå, men går under null.', send: send('Fare for glatt føre', 'mildt nå, kaldere siden'), vis: { ikon: 'snowflake', stort: 'Det kan bli glatt', under: `${gr(kaldest.temp)} ${dag(kaldest.tid, s.naa)} ${kl(kaldest.tid)}`, serie: seksten.map((x) => x.temp) } });
  const best = (v.dager ?? []).filter((d) => { const n = dager(fraDag(d.dato), s.naa); return n > 0 && n < 6 && d.nedbor < 0.5; }).sort((a, b) => b.maks - a.maks)[0];
  if (best) ut.push({ id: 'vaer:best', lav: true, flis: 'vaer', motiv: { id: 'sol' }, tittel: 'Fineste dagen', vekt: 36, passer: ['dag', 'kveld'], grunn: 'Den mildeste av de tørre dagene som kommer.', send: send('Fineste dagen framover', 'tørr og mild'), vis: { ikon: 'sun.max.fill', stort: stor(dag(fraDag(best.dato), s.naa)), under: `Opp til ${gr(best.maks)}, tørt`, punkter: v.dager.filter((d) => dager(fraDag(d.dato), s.naa) > 0).slice(0, 5).map((d) => ({ tekst: stor(dag(fraDag(d.dato), s.naa)), hoyre: gr(d.maks) })) } });
  return ut;
}

/** Avtalene sendes aldri til regissøren: titlene er hans */
export function kalenderkort(raa: Hendelse[] | undefined, s: Situasjon, sted?: Vaersted): Kort[] {
  if (!Array.isArray(raa)) return [];
  const l = raa.filter((h) => h.slutt > s.naa).sort((a, b) => a.start - b.start), n = l.find((h) => !h.heldag && h.start > s.naa), ut: Kort[] = [];
  const rad = (h: Hendelse) => ({ tekst: h.tittel, lenke: hendelse(h), hoyre: h.heldag ? 'hele dagen' : kl(h.start) });
  /** Med dagen foran, når radene er fra ulike dager */
  const dagrad = (h: Hendelse) => { const d = dag(Math.max(h.start, s.naa), s.naa); return { tekst: h.tittel, lenke: hendelse(h), hoyre: h.heldag ? stor(d) : `${stor(d)} ${kl(h.start)}` }; };
  if (n && n.start - s.naa < 7 * 24 * T) {
    const om = (n.start - s.naa) / T, ned = NEDTELLING.has(motivFor(n.tittel) ?? ''), v = vaeretDa(sted, n), sted_ = n.sted ? `, ${n.sted}` : '', naar = `${stor(dag(n.start, s.naa))} ${kl(n.start)}`;
    const mer = l.filter((h) => h !== n && h.start > s.naa && h.start - s.naa < 14 * 24 * T).slice(0, 3);
    ut.push({ id: 'kalender:neste', flis: 'kalender', gjelder: [n.id], motiv: { tittel: n.tittel }, tittel: 'Neste avtale', vekt: om <= 1.5 ? 92 : om <= 6 ? 70 : om <= 48 ? 44 : ned ? 43 : 37, grunn: om <= 1.5 ? 'Avtalen starter snart.' : 'Det er den neste avtalen.',
      vis: { ikon: 'calendar', lenke: hendelse(n), stort: n.tittel, ...(ned ? { enhet: `${nedtelling(om)} igjen`, under: `${naar}${sted_}` } : om <= 48 ? { enhet: naar, under: `Om ${varer(om)}${sted_}` } : { enhet: naar, ...(n.sted ? { under: n.sted } : {}) }), ...(v || mer.length ? { punkter: [...(v ? [v] : []), ...mer.map(dagrad)] } : {}) } });
  }
  // Det som er igjen av dagen når vakta er over (skissen Tor valgte 28.12.2026)
  const v = s.vakter.filter((x) => x.slutt > s.naa).sort((a, b) => a.start - b.start)[0], etter = v && v.start - s.naa < 36 * T ? l.filter((h) => !h.heldag && h.start >= v.slutt && h.start < v.slutt + 14 * T && dager(h.start, v.slutt) === 0) : [];
  if (etter.length) ut.push({ id: 'kalender:ettervakt', flis: 'kalender', gjelder: [etter[0].id], motiv: { tittel: etter[0].tittel }, tittel: 'Etter vakta', vekt: 74, grunn: 'Det er det du har når vakta er over.', vis: { ikon: 'calendar', lenke: hendelse(etter[0]), stort: kl(etter[0].start), under: etter[0].tittel, punkter: etter.slice(1, 5).map(rad) } });
  // Fri lenge: det han skal i fridagene, ikke dagene til jobb (Tor 29.12.2026). Har han frikjøp der, er det ikke fri.
  if (v && !s.paaVakt && s.tilVakt > FJERN) {
    const i = l.filter((h) => h.start < v.start && !/jobb/i.test(h.kalender)), frikjop = i.some((h) => /frikjøp|\b930\b|orgperm/i.test(h.tittel));
    if (i.length) ut.push({ id: 'kalender:fri', flis: 'kalender', gjelder: [i[0].id], motiv: { tittel: i[0].tittel }, tittel: 'Dagene du har fri', vekt: 52, grunn: 'Du har fri en god stund, og dette skal du.', vis: { ikon: 'sun.max.fill', lenke: hendelse(i[0]), stort: `${frikjop ? 'Ingen vakt før' : 'Fri til'} ${dag(v.start, s.naa).includes('.') ? `${new Date(v.start).getDate()}. ${MND[new Date(v.start).getMonth()]}` : dag(v.start, s.naa)}`, under: `Først: ${i[0].tittel}, ${dag(Math.max(i[0].start, s.naa), s.naa)}${i[0].heldag ? '' : ` ${kl(i[0].start)}`}`, punkter: i.slice(1, 6).map(dagrad) } });
  }
  // Sent på kvelden: det første han skal når han har sovet, også når det ikke er i morgen
  const morgen = dager(s.naa, dognet(s.naa)) ? 0 : 1, im = l.filter((h) => dager(h.start, s.naa) === morgen && h.start > s.naa), sen = sent(s.naa);
  if (im.length) ut.push({ id: 'kalender:imorgen', flis: 'kalender', gjelder: [im[0].id], motiv: { tittel: im[0].tittel }, tittel: 'I morgen', vekt: sen ? 62 : 57, passer: ['kveld', 'natt'], grunn: 'Greit å vite før du legger deg.', vis: im.length === 1 ? { ikon: 'sunrise.fill', lenke: hendelse(im[0]), stort: im[0].tittel, enhet: im[0].heldag ? 'I morgen, hele dagen' : `I morgen ${kl(im[0].start)}` } : { ikon: 'sunrise.fill', stort: String(im.length), enhet: 'avtaler i morgen', punkter: im.slice(0, 5).map(rad) } });
  // Søndag kveld er det uka som kommer. Ellers de neste sju dagene.
  const d = new Date(s.naa), sondag = d.getDay() === 0 && d.getHours() >= 16, uka = l.filter((h) => { const x = dager(h.start, s.naa); return x >= (sondag ? 1 : 0) && x < (sondag ? 8 : 7); });
  if (uka.length > 2) ut.push({ id: 'kalender:uka', flis: 'kalender', gjelder: [uka[0].id], tittel: sondag ? 'Uka som kommer' : 'De neste dagene', vekt: sondag ? 63 : 35, passer: ['morgen', 'dag', 'kveld'], grunn: sondag ? 'Det er søndag, og dette er uka som kommer.' : 'En oversikt over dagene som kommer.', vis: { ikon: 'calendar.day.timeline.left', stort: String(uka.length), enhet: sondag ? 'avtaler i uka som kommer' : 'avtaler de neste dagene', punkter: uka.slice(0, 6).map(dagrad) } });
  return ut;
}
/** Været når avtalen starter, bare når det er verdt å vite: nedbør eller kulde. Digitale møter trenger det ikke. */
function vaeretDa(v: Vaersted | undefined, h: Hendelse) {
  const x = motivFor(h.tittel) === 'skjerm' ? undefined : v?.timer?.find((t) => t.tid <= h.start && h.start < t.tid + T);
  if (!x || (x.nedbor <= 0.2 && x.temp > 0)) return null;
  const n = Math.round(x.temp), gr = `${n < 0 ? '−' : ''}${Math.abs(n)}°`;
  return { tekst: x.nedbor > 0.2 ? (x.temp <= 0.5 ? 'Snø når det starter' : 'Regn når det starter') : 'Kaldt når det starter', hoyre: gr };
}

/** Dagen og det som kommer. Brukes når kalenderen er alene i Smartflisa, som på den låste veggen. */
export function dagskort(raa: Hendelse[] | undefined, s: Situasjon): Kort[] {
  if (!Array.isArray(raa)) return [];
  const l = raa.filter((h) => h.slutt > s.naa && dager(h.start, s.naa) < 14).sort((a, b) => a.start - b.start).slice(0, 8), d = new Date(s.naa);
  const naar = (h: Hendelse) => { const t = Math.max(h.start, s.naa), n = dager(t, s.naa), k = h.heldag ? '' : kl(h.start); return n === 0 ? k || 'i dag' : `${stor(n === 1 ? 'i morgen' : dag(t, s.naa))}${k ? ' ' + k : ''}`; };
  return [{ id: 'kalender:dagene', flis: 'kalender', motiv: l[0] && dager(l[0].start, s.naa) < 3 ? { tittel: l[0].tittel } : undefined, tittel: 'Dagene som kommer', vekt: 50, grunn: 'Kalenderen er det eneste du har valgt her.', vis: { ikon: 'calendar', stort: `${stor(UKE[d.getDay()])} ${d.getDate()}. ${MND[d.getMonth()]}`, ...(l.length ? { punkter: l.map((h) => ({ tekst: h.tittel, lenke: hendelse(h), hoyre: naar(h) })) } : { under: 'Ingen avtaler de neste dagene' }) } }];
}

/** Full tekst bare når veggen er åpen. Er den låst, vises bare antallet. */
export function brevkort(raa: Post[] | undefined, antall: number | undefined): Kort[] {
  const l = Array.isArray(raa) ? [...raa].sort((a, b) => b.tid - a.tid) : [], n = antall ?? l.length, ut: Kort[] = [];
  if (!n) return ut;
  const hvor = `${n} ${n === 1 ? 'nytt' : 'nye'} brev`;
  if (l.length) ut.push({ id: 'brev:nye', flis: 'brev', motiv: { id: 'brevkort' }, tittel: 'Nye brev', vekt: 54, naer: true, grunn: 'Du har uleste e-poster.', vis: { ikon: 'envelope.fill', lenke: app('brev'), stort: hvor, punkter: l.slice(0, 3).map((b) => ({ tekst: b.emne ? `${b.fra}: ${b.emne}` : b.fra, lenke: { navn: 'post.aapne', data: { id: b.id } } })) } });
  ut.push({ id: 'brev:antall', flis: 'brev', tittel: 'Nye brev', vekt: 30, grunn: 'Du har uleste e-poster.', vis: { ikon: 'envelope.fill', lenke: app('brev'), stort: hvor } });
  return ut;
}
const POSTER = ['Dagligvarer', 'Diverse', 'Strøm'];
/** Beløp bare når veggen er åpen. Er den låst, vises bare hvor stor del som er igjen. */
export function budsjettkort(raa: Penger[] | undefined, framdrift: Penger[] | undefined): Kort[] {
  const velg = (x: Penger[] | undefined) => { const l = Array.isArray(x) ? x.filter((m) => m.slag === 'budsjett') : [], t = POSTER.flatMap((n) => l.filter((m) => m.navn === n)); return (t.length ? t : l).slice(0, 3); };
  const kr = (n: number) => `${n < 0 ? '−' : ''}${String(Math.abs(Math.round(n))).replace(/\B(?=(\d{3})+$)/g, '\u00a0')} kr`, tekst = (m: Penger) => (m.naa < -0.5 ? `${kr(-m.naa)} over` : kr(m.naa));
  const l = velg(raa), a = velg(framdrift).flatMap((m) => { const x = (m as Penger & { andel?: number }).andel ?? (m.mal ? m.naa / m.mal : undefined); return typeof x === 'number' && Number.isFinite(x) ? [{ navn: m.navn, t: `${Math.max(0, Math.round(x * 100))} %` }] : []; }), ut: Kort[] = [];
  if (l.length) ut.push({ id: 'budsjett:igjen', flis: 'budsjett', motiv: { id: 'penger' }, tittel: 'Igjen denne måneden', vekt: 46, naer: true, grunn: 'Det er det du har igjen denne måneden.', vis: { ikon: 'creditcard.fill', lenke: app('budsjett'), stort: tekst(l[0]), under: l[0].naa < -0.5 ? l[0].navn : `Igjen til ${l[0].navn.toLowerCase()}`, punkter: l.slice(1).map((m) => ({ tekst: m.navn, hoyre: tekst(m) })) } });
  if (a.length) ut.push({ id: 'budsjett:andel', flis: 'budsjett', tittel: 'Igjen denne måneden', vekt: 28, grunn: 'Det er det du har igjen denne måneden.', vis: { ikon: 'creditcard.fill', lenke: app('budsjett'), stort: a[0].t, under: `Igjen til ${a[0].navn.toLowerCase()}`, punkter: a.slice(1).map((m) => ({ tekst: m.navn, hoyre: m.t })) } });
  return ut;
}

meldInn({ flis: 'brev', navn: 'Brev', farge: '#1F87D1', ikon: 'envelope.fill', kilder: ['post', 'postantall'], kunTor: true, kort: (d) => brevkort(d.post, d.postantall?.antall) });
meldInn({ flis: 'budsjett', navn: 'Budsjett', farge: '#7554CC', ikon: 'creditcard.fill', kilder: ['penger', 'pengeframdrift'], kunTor: true, kort: (d) => budsjettkort(d.penger, d.pengeframdrift) });
meldInn({ flis: 'jobb', navn: 'Jobb', farge: '#5B3FA8', ikon: 'tram.fill', kilder: ['vakter'], smart: true, kunTor: true, kort: (d, s) => (d.vakter ? jobbkort(s) : []) });
meldInn({ flis: 'gjoremal', navn: 'Gjøreliste', farge: '#1F7A4D', ikon: 'checklist', kilder: ['gjoremal', 'poeng'], smart: true, kunTor: true, kort: (d, s) => gjoremalkort(d.gjoremal, s, d.kalender, d.poeng) });
meldInn({ flis: 'husarbeid', navn: 'Husarbeid', farge: '#299466', ikon: 'house.fill', kilder: ['gjoremal', 'poeng'], kunTor: true, kort: (d, s) => husarbeidkort(d.gjoremal, s, d.kalender, d.poeng) });
meldInn({ flis: 'vaer', navn: 'Vær', farge: '#2F6FA8', ikon: 'cloud.sun.fill', kilder: ['vaer'], smart: true, kort: (d, s) => vaerkort(d.vaer, s) });
meldInn({ flis: 'kalender', navn: 'Almanakk', farge: '#C2410C', ikon: 'calendar', kilder: ['kalender'], smart: true, kunTor: true, kort: (d, s) => kalenderkort(d.kalender, s, Array.isArray(d.vaer) ? d.vaer[0] : undefined) });
