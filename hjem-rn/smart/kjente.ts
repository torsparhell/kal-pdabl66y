import type { Gjoremal, Hendelse, Penger, Post, Vaersted, Vaertime } from '../fliser/data';
import { type Kort, meldInn, type Situasjon } from './kort';
import { motivFor, NEDTELLING, nedtelling, vaermotiv } from './motiver/velg';

// Kortene fra flisene som har flere ting å vise. En flis kan melde inn egne og bedre kort: den siste gjelder.

const T = 3600000, to = (n: number) => String(n).padStart(2, '0'), kl = (t: number) => { const d = new Date(t); return `${to(d.getHours())}:${to(d.getMinutes())}`; };
const midt = (t: number) => new Date(t).setHours(12, 0, 0, 0), dager = (t: number, naa: number) => Math.round((midt(t) - midt(naa)) / 86400000);
const UKE = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'], MND = ['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'], stor = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const dag = (t: number, naa: number) => { const n = dager(t, naa); return n === 0 ? 'i dag' : n === 1 ? 'i morgen' : n < 7 ? UKE[new Date(t).getDay()] : `${new Date(t).getDate()}.${new Date(t).getMonth() + 1}.`; };
const varer = (t: number) => { const m = Math.max(1, Math.round(t * 60)); return m < 60 ? `${m} min` : m === 60 ? '1 time' : m < 600 && m % 60 ? `${Math.floor(m / 60)} t ${m % 60} min` : `${Math.round(m / 60)} timer`; };
const fraDag = (s: string) => new Date(`${s.slice(0, 10)}T12:00`).getTime();
const send = (emne: string, status: string) => ({ emne, status });

export function jobbkort(s: Situasjon): Kort[] {
  const v = s.vakter.find((x) => x.start > s.naa), ut: Kort[] = [];
  if (s.paaVakt) return ut;
  if (v && s.tilVakt <= 72) ut.push({ id: 'jobb:neste', flis: 'jobb', motiv: { id: 'togtur', n: s.tilVakt / 24 }, tittel: 'Neste vakt', vekt: s.tilVakt <= 3 ? 95 : s.tilVakt <= 14 ? 78 : s.tilVakt <= 36 ? 58 : 34, grunn: s.tilVakt <= 14 ? 'Du skal snart på vakt.' : 'Det er den neste vakta di.', send: send('Neste vakt', s.tilVakt <= 14 ? 'starter snart' : 'om en stund'),
    vis: { ikon: 'tram.fill', stort: kl(v.start), under: `${stor(dag(v.start, s.naa))}, ${v.tittel.charAt(0).toLowerCase()}${v.tittel.slice(1)}`, punkter: [{ tekst: 'Starter om', hoyre: varer(s.tilVakt) }, { tekst: 'Slutter', hoyre: kl(v.slutt) }] } });
  if (v && s.tilVakt > 8 && s.tilVakt <= 16 && new Date(v.start).getHours() < 8) ut.push({ id: 'jobb:sov', flis: 'jobb', motiv: { id: 'sov' }, tittel: 'Tidlig i morgen', vekt: 84, passer: ['kveld'], grunn: 'Vakta starter tidlig, og du bør få nok søvn.', send: send('Når du bør legge deg', 'tidlig vakt neste dag'),
    vis: { ikon: 'moon.zzz.fill', stort: kl(v.start - 9.5 * T), enhet: 'legg deg', under: `Åtte timer søvn, og på jobb ${kl(v.start)}` } });
  if (s.sidenVakt <= 4) ut.push({ id: 'jobb:ferdig', flis: 'jobb', motiv: { id: 'hjem' }, tittel: 'Ferdig på jobb', vekt: 48, grunn: 'Vakta er over.', send: send('Ferdig på jobb', 'nettopp hjemme'),
    vis: v ? { ikon: 'house.fill', stort: varer(s.tilVakt), enhet: 'til neste vakt', under: `Neste er ${dag(v.start, s.naa)} ${kl(v.start)}` } : { ikon: 'house.fill', stort: 'Fri', under: 'Ingen vakter lagt inn framover' } });
  if (v && s.tilVakt > 36) { const n = dager(v.start, s.naa); ut.push({ id: 'jobb:fri', lav: true, flis: 'jobb', motiv: { id: 'togtur', n }, tittel: 'Fri', vekt: 42, grunn: 'Du har fri en god stund.', send: send('Fridager', 'fri en god stund'), vis: { ikon: 'sun.max.fill', stort: String(n), enhet: n === 1 ? 'dag til vakt' : 'dager til vakt', under: `${stor(dag(v.start, s.naa))} ${kl(v.start)}` } }); }
  return ut;
}

export function gjoremalkort(l: Gjoremal[] | undefined, s: Situasjon): Kort[] {
  if (!Array.isArray(l)) return [];
  const igjen = l.filter((g) => !g.gjort), idag = l.filter((g) => g.gjort && dager(g.gjort, s.naa) === 0).sort((a, b) => b.gjort! - a.gjort!), ut: Kort[] = [], poeng = idag.reduce((a, g) => a + (g.poeng ?? 0), 0);
  const rad = (g: Gjoremal) => ({ tekst: g.tekst, hoyre: g.minutter ? `${g.minutter} min` : g.poeng ? `${g.poeng} poeng` : undefined }), kryss = (g: Gjoremal) => ({ tekst: 'Gjort', ikon: 'checkmark', navn: 'gjoremal.kryss', data: { id: g.id } });
  const frist = igjen.filter((g) => g.frist && dager(fraDag(g.frist), s.naa) <= 1).sort((a, b) => a.frist!.localeCompare(b.frist!))[0];
  if (frist) ut.push({ id: 'gjoremal:frist', flis: 'gjoremal', motiv: { tittel: frist.tekst }, tittel: 'Har en frist', vekt: 72, passer: ['morgen', 'dag', 'kveld'], grunn: 'Fristen er nær.', send: send('Et gjøremål med frist', 'fristen er nær'), vis: { ikon: 'calendar', stort: frist.tekst, under: dager(fraDag(frist.frist!), s.naa) < 0 ? 'Kan tas når det passer' : stor(dag(fraDag(frist.frist!), s.naa)), handling: kryss(frist) } });
  const liten = igjen.filter((g) => g.minutter && g.minutter <= 10 && g !== frist).sort((a, b) => a.minutter! - b.minutter!);
  if (liten.length) ut.push({ id: 'gjoremal:liten', flis: 'gjoremal', motiv: { tittel: liten[0].tekst }, tittel: 'Fort gjort', vekt: s.sidenVakt <= 3 ? 46 : 56, passer: ['morgen', 'dag', 'kveld'], grunn: 'Den tar bare et par minutter.', send: send('Et lite gjøremål', 'går fort å gjøre'), vis: { ikon: 'bolt.fill', stort: liten[0].tekst, under: `${liten[0].minutter} minutter`, punkter: liten.slice(1, 4).map(rad), handling: kryss(liten[0]) } });
  const valg = igjen.filter((g) => g !== frist).slice(0, 3);
  if (valg.length > 1) ut.push({ id: 'gjoremal:valg', flis: 'gjoremal', tittel: 'Velg den du vil', vekt: 50, passer: ['morgen', 'dag', 'kveld'], grunn: 'Du kan ta den du har mest lyst på.', send: send('Noen gjøremål å velge i', 'ingen av dem haster'), vis: { ikon: 'checklist', stort: String(igjen.length), enhet: 'igjen', punkter: valg.map(rad) } });
  if (idag.length) ut.push({ id: 'gjoremal:gjort', lav: true, flis: 'gjoremal', motiv: { id: 'gjort' }, tittel: 'Gjort i dag', vekt: s.del === 'kveld' ? 60 : 38, grunn: 'Du har fått gjort noe i dag.', send: send('Det du har gjort i dag', 'du har fått gjort noe'), vis: { ikon: 'star.fill', stort: String(poeng || idag.length), enhet: poeng ? 'poeng i dag' : 'gjort i dag', under: 'Dette har du gjort', punkter: idag.slice(0, 4).map((g) => ({ tekst: g.tekst, ferdig: true })) } });
  return ut;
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
export function kalenderkort(raa: Hendelse[] | undefined, s: Situasjon): Kort[] {
  if (!Array.isArray(raa)) return [];
  const l = raa.filter((h) => h.slutt > s.naa).sort((a, b) => a.start - b.start), n = l.find((h) => !h.heldag && h.start > s.naa), ut: Kort[] = [], rad = (h: Hendelse) => ({ tekst: h.tittel, hoyre: h.heldag ? 'hele dagen' : kl(h.start) });
  if (n && n.start - s.naa < 48 * T) { const om = (n.start - s.naa) / T; ut.push({ id: 'kalender:neste', flis: 'kalender', motiv: { tittel: n.tittel }, tittel: 'Neste avtale', vekt: om <= 1.5 ? 92 : om <= 6 ? 70 : 44, grunn: om <= 1.5 ? 'Avtalen starter snart.' : 'Det er den neste avtalen.', vis: { ikon: 'calendar', stort: n.tittel, ...(NEDTELLING.has(motivFor(n.tittel) ?? '') ? { enhet: `${nedtelling(om)} igjen`, under: `${stor(dag(n.start, s.naa))} ${kl(n.start)}${n.sted ? `, ${n.sted}` : ''}` } : { enhet: `${stor(dag(n.start, s.naa))} ${kl(n.start)}`, under: `Om ${varer(om)}${n.sted ? `, ${n.sted}` : ''}` }) } }); }
  // Det som er igjen av dagen når vakta er over (skissen Tor valgte 28.12.2026)
  const v = s.vakter.filter((x) => x.slutt > s.naa).sort((a, b) => a.start - b.start)[0], etter = v && v.start - s.naa < 36 * T ? l.filter((h) => !h.heldag && h.start >= v.slutt && h.start < v.slutt + 14 * T && dager(h.start, v.slutt) === 0) : [];
  if (etter.length) ut.push({ id: 'kalender:ettervakt', flis: 'kalender', motiv: { tittel: etter[0].tittel }, tittel: 'Etter vakta', vekt: 74, grunn: 'Det er det du har når vakta er over.', vis: { ikon: 'calendar', stort: kl(etter[0].start), under: etter[0].tittel, punkter: etter.slice(1, 5).map(rad) } });
  const im = l.filter((h) => dager(h.start, s.naa) === 1);
  if (im.length) ut.push({ id: 'kalender:imorgen', flis: 'kalender', motiv: { tittel: im[0].tittel }, tittel: 'I morgen', vekt: 57, passer: ['kveld'], grunn: 'Greit å vite i kveld.', vis: { ikon: 'sunrise.fill', stort: String(im.length), enhet: im.length === 1 ? 'avtale' : 'avtaler', punkter: im.slice(0, 5).map(rad) } });
  const uka = l.filter((h) => { const d = dager(h.start, s.naa); return d >= 0 && d < 7; });
  if (uka.length > 2) ut.push({ id: 'kalender:uka', flis: 'kalender', tittel: 'De neste dagene', vekt: 35, passer: ['morgen', 'dag'], grunn: 'En oversikt over dagene som kommer.', vis: { ikon: 'calendar.day.timeline.left', stort: String(uka.length), enhet: 'avtaler', punkter: uka.slice(0, 6).map((h) => ({ tekst: h.tittel, hoyre: stor(dag(h.start, s.naa)) })) } });
  return ut;
}

/** Dagen og det som kommer. Brukes når kalenderen er alene i Smartflisa, som på den låste veggen. */
export function dagskort(raa: Hendelse[] | undefined, s: Situasjon): Kort[] {
  if (!Array.isArray(raa)) return [];
  const l = raa.filter((h) => h.slutt > s.naa && dager(h.start, s.naa) < 14).sort((a, b) => a.start - b.start).slice(0, 8), d = new Date(s.naa);
  const naar = (h: Hendelse) => { const t = Math.max(h.start, s.naa), n = dager(t, s.naa), k = h.heldag ? '' : kl(h.start); return n === 0 ? k || 'i dag' : `${stor(n === 1 ? 'i morgen' : dag(t, s.naa))}${k ? ' ' + k : ''}`; };
  return [{ id: 'kalender:dagene', flis: 'kalender', motiv: l[0] && dager(l[0].start, s.naa) < 3 ? { tittel: l[0].tittel } : undefined, tittel: 'Dagene som kommer', vekt: 50, grunn: 'Kalenderen er det eneste du har valgt her.', vis: { ikon: 'calendar', stort: `${stor(UKE[d.getDay()])} ${d.getDate()}. ${MND[d.getMonth()]}`, ...(l.length ? { punkter: l.map((h) => ({ tekst: h.tittel, hoyre: naar(h) })) } : { under: 'Ingen avtaler de neste dagene' }) } }];
}

/** Full tekst bare når veggen er åpen. Er den låst, vises bare antallet. */
export function brevkort(raa: Post[] | undefined, antall: number | undefined): Kort[] {
  const l = Array.isArray(raa) ? [...raa].sort((a, b) => b.tid - a.tid) : [], n = antall ?? l.length, ut: Kort[] = [];
  if (!n) return ut;
  const hvor = `${n} ${n === 1 ? 'nytt' : 'nye'} brev`;
  if (l.length) ut.push({ id: 'brev:nye', flis: 'brev', motiv: { id: 'brevkort' }, tittel: 'Nye brev', vekt: 54, naer: true, grunn: 'Du har uleste e-poster.', vis: { ikon: 'envelope.fill', stort: hvor, punkter: l.slice(0, 3).map((b) => ({ tekst: b.emne ? `${b.fra}: ${b.emne}` : b.fra })) } });
  ut.push({ id: 'brev:antall', flis: 'brev', tittel: 'Nye brev', vekt: 30, grunn: 'Du har uleste e-poster.', vis: { ikon: 'envelope.fill', stort: hvor } });
  return ut;
}
const POSTER = ['Dagligvarer', 'Diverse', 'Strøm'];
/** Beløp bare når veggen er åpen. Er den låst, vises bare hvor stor del som er igjen. */
export function budsjettkort(raa: Penger[] | undefined, framdrift: Penger[] | undefined): Kort[] {
  const velg = (x: Penger[] | undefined) => { const l = Array.isArray(x) ? x.filter((m) => m.slag === 'budsjett') : [], t = POSTER.flatMap((n) => l.filter((m) => m.navn === n)); return (t.length ? t : l).slice(0, 3); };
  const kr = (n: number) => `${n < 0 ? '−' : ''}${String(Math.abs(Math.round(n))).replace(/\B(?=(\d{3})+$)/g, '\u00a0')} kr`, tekst = (m: Penger) => (m.naa < -0.5 ? `${kr(-m.naa)} over` : kr(m.naa));
  const l = velg(raa), a = velg(framdrift).flatMap((m) => { const x = (m as Penger & { andel?: number }).andel ?? (m.mal ? m.naa / m.mal : undefined); return typeof x === 'number' && Number.isFinite(x) ? [{ navn: m.navn, t: `${Math.max(0, Math.round(x * 100))} %` }] : []; }), ut: Kort[] = [];
  if (l.length) ut.push({ id: 'budsjett:igjen', flis: 'budsjett', motiv: { id: 'penger' }, tittel: 'Igjen denne måneden', vekt: 46, naer: true, grunn: 'Det er det du har igjen denne måneden.', vis: { ikon: 'creditcard.fill', stort: tekst(l[0]), under: l[0].naa < -0.5 ? l[0].navn : `Igjen til ${l[0].navn.toLowerCase()}`, punkter: l.slice(1).map((m) => ({ tekst: m.navn, hoyre: tekst(m) })) } });
  if (a.length) ut.push({ id: 'budsjett:andel', flis: 'budsjett', tittel: 'Igjen denne måneden', vekt: 28, grunn: 'Det er det du har igjen denne måneden.', vis: { ikon: 'creditcard.fill', stort: a[0].t, under: `Igjen til ${a[0].navn.toLowerCase()}`, punkter: a.slice(1).map((m) => ({ tekst: m.navn, hoyre: m.t })) } });
  return ut;
}

meldInn({ flis: 'brev', navn: 'Brev', farge: '#1F87D1', ikon: 'envelope.fill', kilder: ['post', 'postantall'], kunTor: true, kort: (d) => brevkort(d.post, d.postantall?.antall) });
meldInn({ flis: 'budsjett', navn: 'Budsjett', farge: '#7554CC', ikon: 'creditcard.fill', kilder: ['penger', 'pengeframdrift'], kunTor: true, kort: (d) => budsjettkort(d.penger, d.pengeframdrift) });
meldInn({ flis: 'jobb', navn: 'Jobb', farge: '#5B3FA8', ikon: 'tram.fill', kilder: ['vakter'], smart: true, kunTor: true, kort: (d, s) => (d.vakter ? jobbkort(s) : []) });
meldInn({ flis: 'gjoremal', navn: 'Gjøreliste', farge: '#1F7A4D', ikon: 'checklist', kilder: ['gjoremal'], smart: true, kunTor: true, kort: (d, s) => gjoremalkort(d.gjoremal, s) });
meldInn({ flis: 'vaer', navn: 'Vær', farge: '#2F6FA8', ikon: 'cloud.sun.fill', kilder: ['vaer'], smart: true, kort: (d, s) => vaerkort(d.vaer, s) });
meldInn({ flis: 'kalender', navn: 'Almanakk', farge: '#C2410C', ikon: 'calendar', kilder: ['kalender'], smart: true, kunTor: true, kort: (d, s) => kalenderkort(d.kalender, s) });
