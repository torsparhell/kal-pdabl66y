import type { Gjoremal, Hendelse, Vakt } from '../../fliser/data';
import { motivFor, nedtelling, vaermotiv } from '../motiver/velg';
import { gjoremalkort, husarbeidkort, jobbkort, kalenderkort, vaerkort } from '../kjente';
import { alleGivere, delAv, erHelseflis, type Kort, meldInn, samle, situasjonen } from '../kort';
import { loftkort } from '../loft';
import { bareMine } from '../../fliser/mine';
import { billettkort, bursdagskort, maskinkort, sesongkort, stromkort, togkort, ukekort } from '../nye';
import { billetter, billigst, bursdager, maskiner, sesongen, toget, uka } from '../../fliser/nyregn';
import { dekning, egner, hentet, samle as samleBilder, samlet, skalHente, uvist, velg } from '../../fliser/kjente2/bildevalg';
import { bonusFor, lest, ordne } from '../../fliser/utsatt-regn';
import { utsnitt } from '../../fliser/kjente2/utsnitt';
import { fordel, type Maal } from '../blanding';
import { BYTTETID, type Inn, laertPoeng, lesLaert, type Minne, rekkefolge, sjeldnere, steg, stegFlere, tilRegi, TOMT, trykket } from '../motor';
import { dagstak, KI_STANDARD, kostnad, lesKiValg, lesPlan, lesRegi, lesVegg, melding, mellom, perMaaned, type Regi, SENDES, SYSTEM, utenTall, vask, VERKTOY } from '../regi/regi';
import { lesOppsett, passer, regeltekst, STANDARD } from '../regler';
declare const require: any, process: any;
const G = globalThis as any;
let feil = 0, ok = 0;
const lik = (n: string, a: unknown, b: unknown) => { if (JSON.stringify(a) === JSON.stringify(b)) ok++; else { feil++; console.log(`FEIL ${n}: fikk ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); } };
const T = 3600000, D = 24 * T, kl = (d: number, t: number, m = 0) => new Date(2026, 11, 28 + d, t, m).getTime(); // 28.12.2026 er en mandag
const vakt = (start: number, timer = 8, tittel = 'Tidligvakt'): Vakt => ({ id: String(start), start, slutt: start + timer * T, tittel, slag: 'tidlig' });

// ---- Reglene, likt med tester/Tester/Hjem i Swift ----
const tilst = (naa: number, mer = {}) => ({ naa, vakter: [], spiller: false, antall: {}, ...mer });
const jobb = STANDARD.regler[0];
lik('vakt: innen 48 timer', [kl(0, 12), kl(-2, 3)].map((n) => passer(jobb, tilst(n, { vakter: [vakt(kl(1, 4))] }))), [true, false]);
lik('vakt: ikke mens han er på jobb', passer(jobb, tilst(kl(0, 6), { vakter: [vakt(kl(0, 4)), vakt(kl(1, 4))] })), false);
lik('vakt: ingen vakter', passer(jobb, tilst(kl(0, 6))), false);
const tid = (fra: string, til: string, t: number, m = 0) => passer({ id: 'x', flis: 'vaer', naar: 'tid', fra, til }, tilst(kl(0, t, m)));
lik('tid', [tid('06:00', '09:00', 6), tid('06:00', '09:00', 9), tid('22:00', '06:00', 23, 30), tid('22:00', '06:00', 5, 59), tid('22:00', '06:00', 6), tid('07:00', '07:00', 7), tid('tull', '09:00', 7)], [true, false, true, true, false, false, false]);
lik('spiller og liste', [passer(STANDARD.regler[1], tilst(0, { spiller: true })), passer(STANDARD.regler[2], tilst(0, { antall: { handle: 2 } })), passer(STANDARD.regler[2], tilst(0))], [true, true, false]);
lik('oppsett: tull gir standarden, ukjent regel faller bort', [lesOppsett('x'), lesOppsett({ regler: [{ id: 'a', flis: 'vaer', naar: 'magi' }, jobb], ellers: 'klokke' }).regler.length], [STANDARD, 1]);
lik('teksten er som i Swift', STANDARD.regler.map(regeltekst), ['Fra 48 timer før vakt, til den starter', 'Når noe spilles', 'Når det står noe på den']);

// ---- Utsnittet av bilder, likt med Bildeutsnitt i Swift (Tor 29.12.2026) ----
const hoy = { b: 3024, h: 4032 }, bredt = { b: 4032, h: 3024 };
for (const hode of [[0.4, 0.02, 0.2, 0.18], [0.05, 0.75, 0.15, 0.15], [0.8, 0.3, 0.18, 0.2]] as [number, number, number, number][]) for (const bilde of [hoy, bredt]) for (const [w, h] of [[350, 350], [350, 170], [350, 540], [710, 350], [710, 720], [1060, 720]]) {
  const u = utsnitt({ ruter: [hode], ansikter: true, viktig: true }, bilde, w, h);
  if (u.vb >= hode[2] && u.vh >= hode[3]) lik('hodet er helt med', [u.alle, hode[0] >= u.x - 0.001 && hode[0] + hode[2] <= u.x + u.vb + 0.001, hode[1] >= u.y - 0.001 && hode[1] + hode[3] <= u.y + u.vh + 0.001], [true, true, true]);
}
const spredt = utsnitt({ ruter: [[0.05, 0.3, 0.15, 0.2], [0.3, 0.3, 0.15, 0.2], [0.84, 0.3, 0.15, 0.2]], ansikter: true, viktig: true }, bredt, 350, 540);
lik('tre spredte hoder i en smal flis: de to som står sammen er med, og det sies fra', [spredt.alle, spredt.x <= 0.05, spredt.x + spredt.vb >= 0.45], [false, true, true]);
lik('landskap gir aldri uskarpe kanter', utsnitt({ ruter: [[0, 0, 1, 1]] }, hoy, 710, 170).alle, true);
lik('uten motiv midtstilles det', [utsnitt({ ruter: [] }, hoy, 300, 300).left, utsnitt({ ruter: [] }, hoy, 300, 300).top], [50, 50]);

// ---- Hvilke bilder som egner seg, og rotasjonen (Tor 29.12.2026 kl. 17.36) ----
const bredF = { b: 710, h: 350 }, hoyF = { b: 350, h: 720 }, storF = { b: 710, h: 720 }, lavF = { b: 1060, h: 350 };
lik('liggende og stående i hver flis', [bredF, hoyF, storF, lavF].map((r) => [egner({ maal: bredt }, r), egner({ maal: hoy }, r)]), [[true, false], [false, true], [true, true], [true, false]]);
lik('panorama bare der det er bredt', [bredF, storF, lavF, hoyF].map((r) => egner({ maal: { b: 8000, h: 2000 } }, r)), [true, false, true, false]);
const familie = { maal: { b: 889, h: 1162 }, motiv: { ansikter: true, viktig: true, ruter: [[0.17, 0.17, 0.12, 0.13], [0.32, 0.05, 0.15, 0.17], [0.4, 0.18, 0.1, 0.09], [0.61, 0.34, 0.12, 0.11], [0.75, 0.22, 0.18, 0.15]] as [number, number, number, number][] } };
lik('gruppebildet hans: stor og høy flis (der ett hode mangler), ikke bred og lav', [storF, hoyF, bredF, lavF].map((r) => egner(familie, r)), [true, true, false, false]);
const hoder = (...x: number[]) => ({ maal: bredt, motiv: { ansikter: true, viktig: true, ruter: x.map((v) => [v, 0.3, 0.14, 0.2] as [number, number, number, number]) } });
lik('ett av fire borte er greit, ett av to er ikke', [egner(hoder(0.02, 0.2, 0.36, 0.84), storF), egner(hoder(0.02, 0.84), storF)], [true, false]);
lik('ett ansikt som er større enn flisa, egner seg ikke', egner({ maal: hoy, motiv: { ansikter: true, viktig: true, ruter: [[0.1, 0.1, 0.8, 0.85]] } }, { b: 500, h: 400 }), false);
lik('ukjent bilde vises', [egner({}, bredF), dekning(bredt, { b: 4, h: 3 })], [true, 1]);
const foto = (i: number, maal = bredt) => ({ id: 'f' + i, adresse: 'x', maal }), P = Array.from({ length: 8 }, (_, i) => foto(i, i % 2 ? hoy : bredt)), pass = (x: any) => egner(x, bredF);
const vist = [0, 1, 2, 3, 4].map((x) => velg('a', x, P, pass)!.id);
lik('bare de som egner seg, alle før noen kommer igjen', vist, ['f0', 'f2', 'f4', 'f6', 'f0']);
lik('et valgt bilde står når nye kommer til', velg('a', 4, [foto(9), ...P], pass)!.id, 'f0');
lik('nye kommer før de som er vist', [uvist('a', [foto(9), ...P], pass), velg('a', 5, [...P, foto(9)], pass)!.id], [1, 'f9']);
lik('egner ingen seg, er flisa likevel ikke tom', velg('b', 0, [foto(1, hoy)], pass)!.id, 'f1');
lik('et nødvalg byttes når et som egner seg kommer', velg('b', 0, [foto(1, hoy), foto(2)], pass)!.id, 'f2');
lik('unntatt', velg('c', 0, P, () => true, ['f0'])!.id, 'f1');
lik('lageret tar 30, de nyeste', [samleBilder('k', Array.from({ length: 35 }, (_, i) => foto(i))), samlet('k').length, samlet('k')[0].id, samleBilder('k', [foto(34)])], [35, 30, 'f5', 0]);
const MIN = 60000; lik('ber sjeldnere når det ikke kommer noe', [skalHente('q', 0), skalHente('q', MIN - 1), (hentet('q', 0), skalHente('q', MIN + 1)), skalHente('q', 2 * MIN), (hentet('q', 5), skalHente('q', 3 * MIN)), skalHente('q', 5 * MIN, 3 * MIN), skalHente('q', 6 * MIN, 3 * MIN)], [true, false, false, true, true, false, true]);

// ---- Kortene ----
const s = (naa: number, v: Vakt[] = []) => situasjonen(naa, v), ider = (k: Kort[]) => k.map((x) => x.id);
// Motivene: vanlige ord treffer, ord som bare ligner gjør det ikke, og alvor får aldri en tegning
for (const [t, m] of [['Nyttårsfest', 'nyttaar'], ['Olas bursdag', 'bursdag'], ['Bedriften 25år feiring', 'bursdag'], ['Styremøte (digitalt)', 'skjerm'], ['Styremøte', 'mote'], ['Medlemsmøte med middag', 'middag'], ['Trene', 'trening'], ['Turnus', null], ['Flytoget', null], ['Skift', null], ['Juli', null], ['Pappa', null], ['Trenger svar', 'brevkort'], ['Begravelse og middag', null], ['Sykehus', null], ['Støvsug gangen', 'stovsug'], ['Selg den gamle iPhonen på FINN', 'selg'], ['Tur i skogen', 'tur'], ['Datenight', 'date'], ['Kontordag', 'kontor']] as [string, string | null][]) lik(`motiv: ${t}`, motivFor(t), m);
lik('private ord går foran, men ikke foran alvor', [motivFor('Møte Lillevik', { lillevik: 'hytte' }), motivFor('Begravelse Lillevik', { lillevik: 'hytte' }), motivFor('Lillevik', { lillevik: '' })], ['hytte', null, null]);
{
  const G = [1, 2, 3].map((n) => ({ id: `g${n}`, tekst: `g${n}`, gjort: kl(0, n + 6), husarbeid: false })) as any, D = { gjort: 18, andre: 4, nadd: true, ajour: { tekst: 'Ajour 21. jan', linje: 'Ajour 21. jan. Gjør 3 oppgaver til i dag for å bli ajour 20. jan i stedet.' } };
  const naadd = gjoremalkort(G, s(kl(0, 12)), undefined, D)[0], paa = gjoremalkort(G, s(kl(0, 12)), undefined, { gjort: 3, maal: { verdi: 3, maal: 14, enhet: 'oppgaver' } })[0];
  lik('dagsmålet er nådd: antallet, datoen og hva som skal til', [naadd.id, naadd.vis!.stort, naadd.vis!.enhet, naadd.vis!.maal], ['gjoremal:maal', '18', 'gjort i dag, og 4 andre ting', { ajour: 'Ajour 21. jan', til: 'Gjør 3 oppgaver til i dag for å bli ajour 20. jan i stedet.' }]);
  lik('bunken vokser: hele linja', gjoremalkort(G, s(kl(0, 12)), undefined, { ...D, ajour: { tekst: 'Ajour: 4 til om dagen', linje: 'Du må gjøre 4 til om dagen for å komme ajour.' } })[0].vis!.maal, { ajour: 'Du må gjøre 4 til om dagen for å komme ajour.' });
  lik('aldri en liste over det som er gjort', [naadd, paa].map((k) => k.vis!.punkter), [undefined, undefined].map((x) => x));
  lik('ikke nådd: hvor langt han er kommet', [paa.id, paa.vis!.stort], ['gjoremal:gjort', '3 av 14']);
  const H = [{ id: 'a', tekst: 'Støvsuge', rom: 'Stue', minutter: 25, husarbeid: true }, { id: 'b', tekst: 'Tørke benken', rom: 'Kjøkken', minutter: 5, husarbeid: true }, { id: 'c', tekst: 'Ringe', husarbeid: false }] as any;
  lik('husarbeid: det første i lista, sent bare det stille og raske, og ikke midt i en avtale', [husarbeidkort(H, s(kl(0, 12)))[0].vis!.stort, husarbeidkort(H, s(kl(0, 23)))[0].vis!.stort, husarbeidkort(H, s(kl(0, 3))).length, husarbeidkort(H, s(kl(0, 12)), [{ start: kl(0, 11), slutt: kl(0, 13), heldag: false } as any]).length], ['Støvsuge', 'Tørke benken', 0, 0]);
}
lik('nedtelling', [43, 5.5, 0.25].map(nedtelling), ['1 d 19 t', '5 t 30 min', '15 min']);
lik('været', [vaermotiv('clearsky_night', 0), vaermotiv('lightrainshowers_day', 0), vaermotiv('heavysnow', 0), vaermotiv('cloudy', 0)], ['maane', 'regn', 'sno', 'skyer']);
lik('delene av døgnet', [4, 5, 9, 10, 16, 17, 22, 23].map((t) => delAv(kl(0, t))), ['natt', 'morgen', 'morgen', 'dag', 'dag', 'kveld', 'kveld', 'natt']);
lik('kvelden før tidligvakt', ider(jobbkort(s(kl(0, 19), [vakt(kl(1, 4, 10))]))), ['jobb:neste', 'jobb:sov']);
lik('leggetid', jobbkort(s(kl(0, 17), [vakt(kl(1, 5))])).find((k) => k.id === 'jobb:sov')!.vis!.stort, '19:30');
lik('på vakt: ikke noe om vakt', jobbkort(s(kl(0, 8), [vakt(kl(0, 6)), vakt(kl(1, 6))])), []);
lik('to timer før: haster', jobbkort(s(kl(0, 4), [vakt(kl(0, 6))]))[0].vekt, 95);
lik('nettopp ferdig, og fri lenge: ikke en nedtelling til vakta', [ider(jobbkort(s(kl(0, 15), [vakt(kl(0, 6)), vakt(kl(3, 6))]))), jobbkort(s(kl(0, 15), [vakt(kl(0, 6)), vakt(kl(3, 6))]))[0].vis!.stort], [['jobb:ferdig', 'jobb:fri'], 'Ferdig']);
const gj: Gjoremal[] = [{ id: '1', tekst: 'Vanne plantene', minutter: 5, husarbeid: true }, { id: '2', tekst: 'Levere boka', frist: '2026-12-29', husarbeid: false }, { id: '3', tekst: 'Støvsuge', minutter: 25, husarbeid: true, poeng: 20 }, { id: '4', tekst: 'Vaske badet', husarbeid: true, poeng: 30, gjort: kl(0, 8) }];
lik('gjøremål', ider(gjoremalkort(gj, s(kl(0, 12)))), ['gjoremal:frist', 'gjoremal:liten', 'gjoremal:valg', 'gjoremal:gjort']);
lik('aldri mas om en frist som er over', gjoremalkort([{ ...gj[1], frist: '2026-12-01' }], s(kl(0, 12)))[0].vis!.under, 'Kan tas når det passer');
const vaer = (naa: number, temp: (i: number) => number, regn: (i: number) => number = () => 0) => [{ sted: 'Hjemme', naa: { tid: naa, temp: temp(0), nedbor: regn(0), symbol: '' }, timer: Array.from({ length: 24 }, (_, i) => ({ tid: naa + (i + 1) * T, temp: temp(i + 1), nedbor: regn(i + 1), symbol: '' })), dager: [] }];
lik('vær: regn på vei, ikke når det alt regner', [vaerkort(vaer(kl(0, 12), () => 5, (i) => (i > 2 ? 1 : 0)), s(kl(0, 12))), vaerkort(vaer(kl(0, 12), () => 5, () => 1), s(kl(0, 12)))].map(ider), [['vaer:na', 'vaer:snart'], ['vaer:na']]);
lik('vær: glatt bare når det er mildt først', [vaerkort(vaer(kl(0, 19), (i) => 3 - i), s(kl(0, 19))), vaerkort(vaer(kl(0, 19), () => -5), s(kl(0, 19)))].map((k) => ider(k).includes('vaer:glatt')), [true, false]);
lik('minusgrader', vaerkort(vaer(kl(0, 19), () => -5.4), s(kl(0, 19)))[0].vis!.stort, '−5°');
const kal: Hendelse[] = [{ id: 'a', tittel: 'Hemmelig navn', start: kl(0, 13), slutt: kl(0, 14), heldag: false, kalender: '', kalenderId: '', farge: '' }];
lik('avtalen haster når den er nær', [kl(0, 12), kl(0, 8)].map((n) => kalenderkort(kal, s(n))[0].vekt), [92, 70]);
lik('avtaler sendes aldri', kalenderkort(kal, s(kl(0, 12))).some((k) => k.send), false);
// Løft, med kort på samme form som fliser/loft-kort.tsx
const LK = [{ id: 'framgang', navn: 'Øvelse med framgang', ikon: 'x', passer: (l: any) => (l.o ? { poeng: 70, hvorfor: 'Du har økt 5 kg i knebøy siste måned', nokkel: 'framgang:Knebøy:100', data: { navn: 'Knebøy' } } : null), Kort: () => null },
  { id: 'forslag', navn: 'Forslag til økt', ikon: 'x', passer: () => ({ poeng: 78, hvorfor: 'Det er 3 dager siden sist', nokkel: 'n', data: {} }), Kort: () => null }, { id: 'rar', navn: 'Rar', ikon: 'x', passer: () => { throw new Error('x'); }, Kort: () => null }];
lik('Løft: id, grunn, og et kort som feiler tar ikke med seg de andre', loftkort({ o: 1 }, LK, s(kl(0, 12))).map((k) => [k.id, k.vekt, k.grunn]), [['loft:framgang:knebøy', 70, 'Du har økt 5 kg i knebøy siste måned.'], ['loft:forslag:forslag-til-økt', 78, 'Det er 3 dager siden sist.']]);
lik('Løft: ikke mas før vakt', loftkort({ o: 1 }, LK, s(kl(0, 20), [vakt(kl(1, 4))])).map((k) => k.vekt), [70, 48]);
lik('Løft: uten data', loftkort(undefined, LK, s(kl(0, 12))), []);

// ---- Motoren ----
const kort = (id: string, vekt: number, mer: Partial<Kort> = {}): Kort => ({ id, flis: 'vaer', tittel: id, vekt, grunn: 'Regel.', ...mer });
const inn = (naa: number, k: Kort[], mer: Partial<Inn> = {}): Inn => ({ kort: k, s: s(naa), laert: {}, minne: TOMT, regi: null, aapen: true, ...mer });
const foerst = (i: Inn) => rekkefolge(i)[0]?.kort.id;
lik('viktigst først', foerst(inn(kl(0, 12), [kort('a', 40), kort('b', 60)])), 'b');
lik('passer ikke nå', foerst(inn(kl(0, 12), [kort('a', 40), kort('b', 60, { passer: ['kveld'] })])), 'a');
lik('post og penger når den er låst', foerst(inn(kl(0, 12), [kort('a', 40), kort('b', 60, { naer: true })], { aapen: false })), 'a');
lik('festet vinner, også utenom tiden', foerst(inn(kl(0, 12), [kort('a', 95), kort('b', 10, { passer: ['natt'] })], { fest: 'b' })), 'b');
lik('trykk løfter, og glemmes', [laertPoeng({ trykk: 3, sist: 0 }, 0), laertPoeng({ trykk: 3, sist: 0 }, 14 * D), laertPoeng(undefined, 0)], [12, 6, 0]);
lik('vis sjeldnere', foerst(inn(kl(0, 12), [kort('a', 40), kort('b', 60)], { laert: sjeldnere({}, 'b', kl(0, 11)) })), 'a');
lik('og så: men det som haster, kommer', foerst(inn(kl(0, 12), [kort('a', 40), kort('b', 95)], { laert: sjeldnere({}, 'b', kl(0, 11)) })), 'b');
lik('ødelagt læring', lesLaert({ a: 1, b: { trykk: 'x' }, c: { trykk: 1, sist: 2 } }), { c: { trykk: 1, sist: 2 } });
// Et helt døgn, minutt for minutt: aldri to bytter på under 20 minutter, og mer enn ett kort får vises
{
  const l = ['a', 'b', 'c', 'd'].map((x, i) => kort(x, 60 - i * 6)); let m: Minne = TOMT, sist = -Infinity, for_tett = 0; const sett = new Set<string>(), minutt: Record<string, number> = {};
  for (let i = 0; i < 1440; i++) { const naa = kl(0, 0) + i * 60000, r = steg(inn(naa, l, { minne: m }), { roligSiden: 0 }); if (r.byttet && i) { if (naa - sist < BYTTETID) for_tett++; sist = naa; } m = r.minne; sett.add(r.valgt!.kort.id); minutt[r.valgt!.kort.id] = (minutt[r.valgt!.kort.id] ?? 0) + 1; }
  lik('et døgn: aldri for tett, og alle slipper til', [for_tett, sett.size], [0, 4]); lik('og så: men det viktigste mest', minutt.a > minutt.d, true);
}
// 14 dager med turnus: alltid noe å vise, og det som haster kommer fram i tide
{
  const v = [0, 1, 3, 4, 8, 9, 12].map((d, i) => vakt(kl(d, [4, 5, 14, 21, 6, 6, 22][i]), 8)); let m: Minne = TOMT, tomt = 0, bom = 0;
  for (let i = 0; i < 14 * 48; i++) { const naa = kl(0, 0) + i * 30 * 60000, sit = s(naa, v), k = [...jobbkort(sit), ...vaerkort(vaer(naa, () => 4), sit), ...gjoremalkort(gj, sit), kort('flis:bilder', 20)], r = steg({ ...inn(naa, k, { minne: m }), s: sit }, { roligSiden: 0 }); m = r.minne; if (!r.valgt) tomt++; if (sit.tilVakt <= 2.5 && !sit.paaVakt && r.valgt?.kort.id !== 'jobb:neste') bom++; }
  lik('to uker med vakter: aldri tom, og vakta står der før den starter', [tomt, bom], [0, 0]);
}
const m1: Minne = { viser: 'a', siden: kl(0, 10), stod: {} }, to = [kort('a', 40), kort('b', 80)];
lik('ikke før det er gått 20 minutter', [19, 20].map((x) => steg(inn(kl(0, 10, x), to, { minne: m1 }), { roligSiden: 0 }).valgt!.kort.id), ['a', 'b']);
lik('bildene er bare fyll, og viker straks noe annet kommer', steg(inn(kl(0, 10, 1), [kort('a', 20), kort('b', 40)], { minne: m1 }), { roligSiden: 0 }).valgt!.kort.id, 'b');
lik('ikke mens noen rører skjermen', steg(inn(kl(0, 12), to, { minne: m1 }), { roligSiden: kl(0, 12) - 10000 }).valgt!.kort.id, 'a');
lik('ikke mens flisa er stor', steg(inn(kl(0, 12), to, { minne: m1 }), { roligSiden: 0, stor: true }).valgt!.kort.id, 'a');
lik('låses veggen, forsvinner det med en gang', steg(inn(kl(0, 10, 1), [kort('a', 90, { naer: true }), kort('b', 10)], { minne: m1, aapen: false }), { roligSiden: kl(0, 10, 1), stor: true }).valgt!.kort.id, 'b');
lik('kortet som er borte, byttes', steg(inn(kl(0, 10, 1), [kort('b', 10)], { minne: m1 }), { roligSiden: 0 }).valgt!.kort.id, 'b');
lik('kvelden er over: står til det er lov å bytte', steg(inn(kl(0, 10, 5), [kort('a', 40, { passer: ['kveld'] }), kort('b', 80)], { minne: m1 }), { roligSiden: 0 }).valgt!.kort.id, 'a');
lik('ingen kort', steg(inn(kl(0, 10), []), { roligSiden: 0 }).valgt, null);
meldInn({ flis: 'krasj', navn: '', farge: '', ikon: '', kilder: [], kort: () => { throw new Error('x'); } });
lik('en flis som feiler, tar ikke med seg de andre', samle(['krasj', 'vaer'], { vaer: { status: 'klar', data: vaer(kl(0, 12), () => 3) } }, s(kl(0, 12))).length > 0, true);
lik('kilden mangler: ingen kort, ingen gjetting', samle(alleGivere().map((g) => g.flis), { vaer: { status: 'mangler' }, vakter: { status: 'laast', data: [vakt(kl(1, 4))] } }, s(kl(0, 12))), []);

// ---- Flere kort i samme flis (Tor 28.12.2026, skisse C) ----
const M: Record<string, Maal> = { jobb: { min: 150, ideell: 240, maks: 310 }, rad: { min: 92, ideell: 92, maks: 116 }, kal: { min: 150, ideell: 210, maks: 280 }, bilde: { min: 170, ideell: 350, maks: Infinity } };
const del = (l: string[], plass: number, fast = false) => fordel(l, plass, (k) => M[k], fast).map((b) => [b.kort, b.hoyde]), sum = (l: unknown[][]) => l.reduce((a, b) => a + (b[1] as number), 0) + (l.length - 1) * 10;
lik('Jobb, værrad og kalender i tre ruter', del(['jobb', 'rad', 'kal'], 530), [['jobb', 240], ['rad', 92], ['kal', 178]]);
lik('det som ikke får plass, hoppes over', del(['jobb', 'bilde', 'rad'], 350).map((x) => x[0]), ['jobb', 'rad']);
lik('uten noe mer å vise: bare så høy som den trenger', del(['jobb'], 710), [['jobb', 310]]);
lik('fast størrelse: fyller alltid ramma', [sum(del(['jobb'], 710, true)), sum(del(['jobb', 'rad'], 710, true)) >= 708], [710, true]);
lik('aldri høyere enn ramma', [100, 170, 350, 530, 710].every((h) => [false, true].every((f) => sum(del(['jobb', 'rad', 'kal', 'bilde'], h, f)) <= h)), true);
{
  const l = [kort('j', 78, { flis: 'jobb' }), kort('v', 40, { flis: 'vaer' }), kort('v2', 39, { flis: 'vaer' }), kort('k', 44, { flis: 'kalender' }), kort('g', 50, { flis: 'gjoremal' }), kort('b', 20, { flis: 'bilder', heleFlisa: true })];
  const o = { roligSiden: 0, plass: (x: { kort: Kort }[]) => x.slice(0, 3).map((y) => y.kort.id) }; let m: Minne = TOMT; const sett = new Set<string>(); let topp = 0, like = 0, tett = 0, sist = '', tid = -Infinity;
  for (let i = 0; i < 720; i++) { const naa = kl(0, 8) + i * 60000, r = stegFlere(inn(naa, l, { minne: m }), o); m = r.minne; const v = [m.viser!, ...m.ogsaa!]; v.forEach((x) => sett.add(x)); if (m.viser !== 'j') topp++; if (v.includes('v') && v.includes('v2')) like++; if (v.join() !== sist) { if (i && naa - tid < BYTTETID) tett++; sist = v.join(); tid = naa; } }
  lik('flere: det viktigste står øverst hele dagen, aldri to fra samme flis, aldri for tett', [topp, like, tett], [0, 0, 0]);
  lik('og så: resten slipper til etter tur', sett.size >= 5, true);
  const r = stegFlere(inn(kl(0, 8), l), { ...o, paaVeggen: new Set(['gjoremal', 'bilder']), plass: (x) => x.map((y) => y.kort.id) });
  lik('står flisa på veggen fra før, er den sist i køen, og hele flisa vises ikke to ganger', r.minne.ogsaa, ['k', 'v', 'g']);
  const laast = stegFlere(inn(kl(0, 8, 1), [...l.slice(0, 2), kort('p', 60, { flis: 'brev', naer: true })], { minne: { viser: 'j', siden: kl(0, 8), stod: {}, ogsaa: ['p', 'v'], ogsaaSiden: kl(0, 8) }, aapen: false }), o);
  lik('låses veggen, er posten borte med en gang', laast.minne.ogsaa, ['v']);
}
const vkt = vakt(kl(1, 6)), etter: Hendelse[] = [{ ...kal[0], id: 'e', tittel: 'Trening', start: kl(1, 16), slutt: kl(1, 17) }, { ...kal[0], id: 'f', tittel: 'Før vakta', start: kl(1, 5), slutt: kl(1, 5, 30) }];
lik('«Etter vakta» viser bare det som kommer når vakta er over', kalenderkort(etter, s(kl(0, 20), [vkt])).find((k) => k.id === 'kalender:ettervakt')?.vis?.under, 'Trening');

// ---- Reglene som gjør den klokere (Tor 29.12.2026) ----
{
  // Kvelden Tor spurte: ti dager til vakt, nyttårsfest om to dager, og mye gjort (29.12.2026 kl. 23.33)
  const h = (id: string, tittel: string, start: number, timer = 1): Hendelse => ({ id, tittel, start, slutt: start + timer * T, heldag: false, kalender: 'Privat', kalenderId: '', farge: '' });
  const K = [h('n', 'Nyttårsfest', kl(3, 15), 9), h('t', 'Trene', kl(6, 13, 30)), h('m', 'Styremøte', kl(7, 9)), h('i', 'Intromøte', kl(9, 11))], V = [vakt(kl(11, 6))], naa = kl(1, 23, 33), S = s(naa, V);
  const G = Array.from({ length: 6 }, (_, i) => ({ id: 'g' + i, tekst: 'g' + i, gjort: kl(1, 10 + i), husarbeid: false })) as Gjoremal[];
  const alle = [...jobbkort(S), ...kalenderkort(K, S), ...gjoremalkort([...G, ...gj], S, K, { gjort: 7, nadd: true }), ...vaerkort(vaer(naa, () => 4), S)], r = stegFlere({ ...inn(naa, alle), s: S }, { roligSiden: 0, plass: (x) => x.map((y) => y.kort.id) });
  lik('sent på kvelden: det gjorte og fridagene, aldri dager til vakt', [r.minne.viser!, ...r.minne.ogsaa!].filter((x) => !x.startsWith('vaer')), ['gjoremal:maal', 'kalender:fri']);
  const fri = alle.find((k) => k.id === 'kalender:fri')!.vis!;
  lik('fri til, og det første han skal', [fri.stort, fri.under, fri.punkter![0], fri.lenke], ['Fri til 8. januar', 'Først: Nyttårsfest, torsdag 15:00', { tekst: 'Trene', lenke: { navn: 'kalender.aapne', data: { id: 't' } }, hoyre: 'Søndag 13:30' }, { navn: 'kalender.aapne', data: { id: 'n' } }]);
  lik('frikjøp er ikke fri', kalenderkort([h('f', 'Frikjøp', kl(4, 9)), ...K], S).find((k) => k.id === 'kalender:fri')!.vis!.stort, 'Ingen vakt før 8. januar');
  lik('etter midnatt er i morgen dagen som kommer', [kalenderkort([h('x', 'Frisør', kl(2, 10))], s(kl(2, 1))).find((k) => k.id === 'kalender:imorgen')?.vis?.enhet], ['I morgen 10:00']);
  lik('søndag kveld: uka som kommer', kalenderkort([1, 2, 3].map((d) => h('u' + d, 'Avtale', kl(6 + d, 10))), s(kl(6, 18))).find((k) => k.id === 'kalender:uka')?.vis?.enhet, 'avtaler i uka som kommer');
  const vekt = (l: Kort[], id: string) => l.find((k) => k.id === id)?.vekt;
  lik('ikke mas: midt i en avtale, rett før, og en kveld med mye gjort', [gjoremalkort(gj, s(kl(0, 12))), gjoremalkort(gj, s(kl(0, 12)), [h('a', 'Møte', kl(0, 11), 2)]), gjoremalkort(gj, s(kl(0, 12)), [h('a', 'Møte', kl(0, 12, 30))]), gjoremalkort([...G.map((g) => ({ ...g, gjort: kl(0, 9) })), ...gj], s(kl(0, 19)))].map((l) => vekt(l, 'gjoremal:valg')), [50, 20, 20, 30]);
  lik('bare det han rekker før avtalen', gjoremalkort(gj, s(kl(0, 12)), [h('a', 'Møte', kl(0, 12, 3))]).some((k) => k.id === 'gjoremal:liten'), false);
  lik('været når avtalen starter, ikke for digitale møter', ['Tur', 'Styremøte (digitalt)'].map((t) => kalenderkort([h('a', t, kl(0, 15))], s(kl(0, 12)), vaer(kl(0, 12), () => -3, () => 1)[0] as any)[0].vis!.punkter?.[0]), [{ tekst: 'Snø når det starter', hoyre: '−3°' }, null].map((x) => x ?? undefined));
  const to = stegFlere(inn(naa, [kort('a', 60, { flis: 'kalender', gjelder: ['n'] }), kort('b', 50, { flis: 'mote', gjelder: ['n'] }), kort('c', 40, { flis: 'vaer' }), kort('d', 80, { flis: 'jobb', svak: true })]), { roligSiden: 0, plass: (x) => x.map((y) => y.kort.id) });
  lik('aldri to kort om det samme, og svake kort bare når det ikke er noe annet', [to.minne.viser, to.minne.ogsaa, foerst(inn(naa, [kort('d', 24, { svak: true })]))], ['a', ['c'], 'd']);
}

// ---- Flisene fra 29.12.2026 kl. 23.52 ----
{
  const M = 60000, av = (t: number, mer = {}) => ({ avgang: t, planlagt: t, framme: t + 40 * M, ...mer }), R = { dag: { dato: '2026-12-29', hvem: 'Tor', hva: 'Møte', start: kl(1, 9) }, gaa: 10, fra: 'A', til: 'B', avganger: [av(kl(1, 6, 26)), av(kl(1, 6, 56))], anbefalt: av(kl(1, 7, 56)) };
  lik('tog: det som er framme i tide, og hvor lenge til han må gå', [toget(R, kl(1, 7, 16))?.om, toget(R, kl(1, 7, 16))?.plan], [30, true]);
  lik('tog: innstilt og for sent hoppes over', toget({ ...R, anbefalt: undefined, avganger: [av(kl(1, 6, 5)), av(kl(1, 6, 26), { innstilt: true }), av(kl(1, 6, 56))] }, kl(1, 6))?.tog.avgang, kl(1, 6, 56));
  lik('togkort: bare på togdager, og kvelden før', [togkort(R, s(kl(1, 7, 16)))[0]?.vekt, togkort(R, s(kl(0, 21)))[0]?.vis?.enhet, togkort(R, s(kl(0, 12))).length, togkort({ ...R, dag: null }, s(kl(1, 7))).length], [94, 'I morgen, gå 07:46', 0, 0]);
  lik('billigste tre timer', billigst([0, 1, 2, 3, 4, 5].map((i) => ({ tid: kl(0, i), ore: [90, 50, 20, 30, 25, 99][i] })), kl(0, 0)), { fra: kl(0, 2), til: kl(0, 5), ore: 25 });
  const B = [{ tittel: 'Karis bursdag', start_tekst: '2028-01-03' }, { tittel: 'Karis bursdag', start_tekst: '2027-01-03' }, { tittel: 'Ola bursdagsfeiring', start_tekst: '2027-01-02' }, { tittel: 'Berg, Per sin bursdag', start_tekst: '2020-12-27' }];
  lik('bursdager: hver person én gang, ikke festen, og neste år når dagen er over', bursdager(B, kl(0, 12)).map((x) => [x.navn, x.om]), [['Karis bursdag', 6], ['Berg, Per bursdag', 364]]);
  lik('bursdagskort', [bursdagskort(B, s(kl(0, 12)))[0].vis!.enhet, bursdagskort(B, s(kl(6, 9)))[0].vekt], ['Om 6 dager', 88]);
  const Bi = [{ tittel: 'Ordrebekreftelse - Konserthuset', start_tekst: '2027-01-10T19:00:00+01:00' }, { tittel: 'Gammel konsert', start_tekst: '2026-12-01T19:00:00+01:00' }];
  lik('billetter', [billetter(Bi, kl(0, 12)).map((x) => [x.navn, x.om]), billettkort(Bi, s(kl(0, 12)))[0].vis!.under], [[['Konserthuset', 13]], 'Søndag 10. januar 19:00']);
  const e = (id: string, tilstand: string, attr = {}) => ({ id, navn: id, tilstand, attr }), H = [e('sensor.washing_machine_status', 'in_use'), e('sensor.washing_machine_remaining_time', '34', { unit_of_measurement: 'min' }), e('sensor.dishwasher_status', 'program_ended'), e('sensor.x_print_status', 'running')];
  lik('maskiner: ferdig først, og ikke 3D-printeren', maskiner(H as any).map((x) => [x.navn, x.tilstand, x.igjen ?? null]), [['Oppvask', 'ferdig', null], ['Klesvask', 'gaar', 34]]);
  lik('maskinkort: ingenting når alt er av', [maskinkort(H)[0].vekt, maskinkort([e('sensor.dishwasher_status', 'off')])], [66, []]);
  const gjort = [[0, 'Tor'], [0, null], [-1, 'claude'], [-1, 'Tor'], [-9, 'Tor'], [0, 'Elisabeth']].map(([d, a]) => ({ done_at: new Date(kl(6 + (d as number), 10)).toISOString(), gjort_av: a as string | null }));
  lik('uka: bare det han selv gjorde', [uka(gjort, [{ start: kl(5, 10) }], kl(6, 18)).sum, uka(gjort, [{ start: kl(5, 10) }], kl(6, 18)).okter], [3, 1]);
  lik('ukekort bare søndag kveld og mandag morgen', [kl(6, 18), kl(7, 7), kl(3, 18)].map((t) => ukekort(gjort as any, [], s(t)).length), [1, 1, 0]);
  const V = (min: number, maks: number) => ({ sted: '', naa: { tid: 0, temp: 0, nedbor: 0, symbol: '' }, timer: [], dager: Array.from({ length: 7 }, (_, i) => ({ dato: `2027-04-${20 + i}`, min, maks, nedbor: 0, symbol: '' })) }), apr = new Date(2027, 3, 20, 12).getTime();
  lik('sesongen: dekk når nettene er milde', [sesongen(V(4, 12), [], apr).find((x) => x.id === 'sommerdekk')?.naa, sesongen(V(-3, 9), [], apr).find((x) => x.id === 'sommerdekk')?.naa, sesongen(V(4, 12), [], kl(3, 12)).some((x) => x.id === 'sommerdekk')], [true, false, false]);
  lik('sesongkort: bare det som passer nå, og gjøremålet følger med', [sesongkort([V(4, 12)], [{ id: 'd', tekst: 'Skifte dekk', husarbeid: false }], s(apr))[0].gjelder, sesongkort([V(-3, 9)], [], s(apr)).some((k) => k.id === 'sesong:sommerdekk')], [['gm:d'], false]);
  lik('strøm nå, uten kroner', [stromkort([{ id: 'sensor.power_production_hus', tilstand: '0' }, { id: 'sensor.power_hus', tilstand: '2857' }], [{ id: 'huset', idag: 144.3, naa: 1 }])[0].vis, stromkort([], undefined)], [{ ikon: 'bolt.fill', stort: '2,9 kW', under: '144 kWh i dag' }, []]);
}

lik('samme kalendere som settet i Almanakk, og ingen andres uten lista', [bareMine('kalender', [{ kalenderId: 'A1|min@x', kalender: 'Min' }, { kalenderId: 'A1|andres@x', kalender: 'Andres' }], ['min@x']).length, bareMine('kalender', [{ kalenderId: 'A|a', kalender: 'Min' }, { kalenderId: 'A|b', kalender: 'noen@et.sted' }], undefined).length, bareMine('kalendere', [{ id: 'A|m', navn: 'M' }, { id: 'A|n', navn: 'N' }], ['m']).length], [1, 1, 1]);

// ---- Regissøren ----
const raa = [{ id: 'loft:stille:markløft', flis: 'loft', emne: 'Markløft', status: 'har stått stille på 140 kg lenge', viktig: 'mye', passer: ['kveld'] }, { id: 'vaer:na', flis: 'vaer', emne: 'Været ute nå', status: '', viktig: 'rart', passer: [] }];
lik('tallene er borte', [utenTall('140 kg i 3 uker', 50), vask(raa)[0].status, vask(raa)[1].viktig], ['kg i uker', 'har stått stille på kg lenge', 'middels']);
lik('sendes aldri', vask(['brev', 'epost', 'budsjett', 'formue', 'sparemal', 'kasserer', 'beskjed', 'kalender', 'e-vaner', 'gjory-neste', 'elisabeth', 'mote'].map((f) => ({ ...raa[0], id: f, flis: f }))), []);
lik('helse sendes aldri: navnet på flisa', vask(['helse', 'vekt', 'skritt', 'hvilepuls', 'puls', 'sovn', 'søvn', 'helse-uka'].map((f) => ({ ...raa[0], id: f, flis: f }))), []);
lik('og så: og ikke om id-en røper det', vask([{ ...raa[0], id: 'annet:hvilepuls', flis: 'annet' }]), []);
meldInn({ flis: 'formen', navn: '', farge: '', ikon: '', kilder: ['helse.puls'], kort: () => [kort('formen:nå', 60, { send: { emne: 'Formen', status: '' } })] });
lik('og så: og ikke når bare kilden er helse, men reglene kan vise kortet', [erHelseflis('formen'), samle(['formen'], {}, s(0)).map((k) => k.id), tilRegi(samle(['formen'], {}, s(0)), {}, 0)], [true, ['formen:nå'], []]);
lik('ikke for mye: disse er ikke helse', ['sover', 'loft', 'jobb', 'vaer', 'trening'].some((f) => erHelseflis(f)), false);
lik('ingen adresser', utenTall('se https://x.no og a@b.no', 50), 'se og');
const alt = tilRegi([kort('p', 90, { naer: true, send: { emne: 'Penger', status: '' } }), kort('u', 80), kort('v', 50, { send: { emne: 'V', status: '' } })], trykket(trykket({}, 'v', 1), 'v', 1), 1);
lik('bare kort som sier at de kan sendes, og ikke er skjermet', alt.map((k) => [k.id, k.likt]), [['v', 'ofte']]);
const best = { dagen: { ukedag: 'mandag', kl: '06:00', vakt: 'i dag' as const }, kort: vask(raa) }, m = melding(best);
lik('meldingen har ingen id-er og ingen tall fra kortene', [m.koder, /markløft"|loft:|140/.test(m.tekst), m.tekst.includes('k2 | vaer | Været ute nå')], [['loft:stille:markløft', 'vaer:na'], false, true]);
const p = (o: object = {}, k = 'k1') => ({ kort: [{ id: k, fra: '17:00', til: '22:00', grunn: 'Du har fri i kveld.', ...o }] }), les = (x: unknown) => lesPlan(x, m.koder);
lik('god plan', les(p()), { ok: true, plan: { kort: [{ id: 'loft:stille:markløft', fra: '17:00', til: '22:00', grunn: 'Du har fri i kveld.' }] } });
const daarlig: [string, unknown][] = [['kort som ikke finnes', p({}, 'k9')], ['id i stedet for kode', p({}, 'vaer:na')], ['tall i grunnen', p({ grunn: 'Du løftet 140 kg.' })], ['lenke', p({ grunn: 'Se https://x.no nå' })], ['ingen grunn', p({ grunn: '' })], ['lang grunn', p({ grunn: 'a'.repeat(120) })], ['rart klokkeslett', p({ fra: '25:00' })], ['likt fra og til', p({ til: '17:00' })], ['ekstra felt', p({ innhold: 'x' })], ['ukjent felt', { ...p(), kode: 'x' }], ['tom', { kort: [] }], ['to like', { kort: [...p().kort, ...p().kort] }], ['ett dårlig av to', { kort: [...p().kort, ...p({}, 'k7').kort] }], ['ikke noe', null], ['tekst', 'hei'], ['for mange', { kort: Array(13).fill(p().kort[0]) }]];
for (const [n, x] of daarlig) lik(`avvist: ${n}`, les(x).ok, false);
const regi = (naa: number): Regi => ({ tid: naa - T, modell: 'x', plan: { kort: [{ id: 'b', fra: '10:00', til: '14:00', grunn: 'Fra Claude.' }, { id: 'borte', fra: '00:00', til: '23:59', grunn: 'Finnes ikke.' }] } });
lik('planen løfter, med sin grunn', (({ kort: k, grunn, av }) => [k.id, grunn, av])(rekkefolge(inn(kl(0, 12), [kort('a', 60), kort('b', 40)], { regi: regi(kl(0, 12)) }))[0]), ['b', 'Fra Claude.', 'regi']);
lik('og så: bare i tidsrommet', foerst(inn(kl(0, 15), [kort('a', 60), kort('b', 40)], { regi: regi(kl(0, 15)) })), 'a');
lik('og så: aldri foran det som haster', foerst(inn(kl(0, 12), [kort('a', 92), kort('b', 80)], { regi: regi(kl(0, 12)) })), 'a');
lik('og så: og finner aldri på et kort', rekkefolge(inn(kl(0, 12), [kort('a', 60)], { regi: regi(kl(0, 12)) })).length, 1);
lik('planen fra raden: fersk, gammel, fra framtida, ødelagt', [regi(kl(0, 12)), { ...regi(0), tid: kl(-1, 12) }, { ...regi(0), tid: kl(1, 12) }, { tid: kl(0, 11), plan: { kort: [{ id: 'b' }] } }, null].map((r) => !!lesRegi(r, kl(0, 12))), [true, false, false, false, false]);
const V = (f: object[]) => ({ navn: 'Fri kveld', grunn: 'Litt av alt.', fliser: f }), T3 = ['vaer', 'loft', 'jobb'];
lik('forslag til veggen', [V([{ type: 'vaer', x: 0, y: 0, b: 2, h: 2 }, { type: 'loft', x: 2, y: 0, b: 1, h: 4 }]), V([{ type: 'vaer', x: 0, y: 0, b: 2, h: 2 }, { type: 'loft', x: 1, y: 1, b: 1, h: 1 }]), V([{ type: 'vaer', x: 2, y: 0, b: 2, h: 1 }]), V([{ type: 'brev', x: 0, y: 0, b: 1, h: 1 }]), V([])].map((x) => !!lesVegg(x, T3)), [true, false, false, false, false]);
lik('veggen tas ikke med når ingen har bedt om den', lesPlan({ ...p(), vegg: V([{ type: 'vaer', x: 0, y: 0, b: 1, h: 1 }]) }, m.koder), les(p()));
lik('over midnatt', [23, 5, 6, 12].map((t) => mellom('22:00', '06:00', t * 60)), [true, true, false, false]);
lik('valgene: av, og Haiku', [lesKiValg(null), lesKiValg({ paa: 'ja', modell: 'gpt', tider: ['7.30', '07:30', 'x', '25:00'] })], [KI_STANDARD, { ...KI_STANDARD, tider: ['07:30'] }]);
lik('dagstaket følger tidene', [dagstak(KI_STANDARD), dagstak({ ...KI_STANDARD, tider: ['06:00'] })], [9, 7]);
lik('lista over det som sendes, dekker feltene', [SENDES.length, Object.keys(vask(raa)[0]).sort()], [7, ['emne', 'flis', 'id', 'passer', 'status', 'viktig']]);

// ---- Edge-funksjonen ----
(async () => {
  let h: (r: Request) => Promise<Response>; let kall: any[] = [], rpc: any[] = [], eier = true, start: any, svarene: any[] = [];
  G.Deno = { env: { get: (n: string) => (n.endsWith('URL') ? 'https://test.invalid' : n === 'SUPABASE_ANON_KEY' ? 'anon' : 'service') }, serve: (f: any) => { h = f; } };
  G.rpc = async (n: string, a: any, nokkel: string) => { rpc.push([n, a]); if (n === 'is_owner') return { data: nokkel === 'anon' && eier }; if (n === 'hjem_regi_billett') return { data: a.p_billett === 'engang:riktig' }; if (n === 'hjem_ki_start') return { data: start }; return { data: null }; };
  G.fetch = async (u: string, i: any) => {
    if (u.includes('/rpc/')) return new Response(u.includes('ki_kvote') ? 'true' : 'null');
    const b = JSON.parse(i.body); kall.push(b); const r = svarene.shift();
    return typeof r === 'number' ? new Response('{"error":{"type":"not_found_error"}}', { status: r, headers: { 'content-type': 'application/json' } }) : new Response(JSON.stringify({ model: b.model, usage: {}, content: r }), { headers: { 'content-type': 'application/json' } });
  };
  require('../../hjem-regi/index.js');
  const gaa = async (hoder: Record<string, string> = {}, body = {}) => { kall = []; rpc = []; const r = await h!(new Request('https://x', { method: 'POST', headers: hoder, body: JSON.stringify(body) })); await new Promise((f) => setTimeout(f, 10)); return [r.status, await r.json()] as [number, any]; };
  const ferdig = () => rpc.find(([n]) => n === 'hjem_ki_ferdig')?.[1].p, bruk = (x: unknown) => [{ type: 'tool_use', id: 't', name: 'plan', input: x }];
  const god = { lov: true, id: 7, modell: 'claude-haiku-5-5', tving: true, meldt: { tid: Date.now(), dagen: best.dagen, kort: [...raa, { id: 'x', flis: 'brev', emne: 'Hemmelig e-post', status: '' }, { id: 'y', flis: 'helse', emne: 'Hemmelig puls', status: 'høy' }] } };
  start = god; eier = false; lik('uten innlogging', [(await gaa())[0], (await gaa({ 'x-hjem-push': 'engang:feil' }))[0], kall.length], [403, 403, 0]);
  svarene = [bruk(p())]; let r = await gaa({ 'x-hjem-push': 'engang:riktig' }, { kjoring: 7 });
  lik('fra databasen', [r[0], ferdig().ok, ferdig().regi.plan.kort[0].id, rpc.find(([n]) => n === 'hjem_ki_start')[1]], [200, true, 'loft:stille:markløft', { p_hva: 'regi', p_id: 7 }]);
  lik('e-post og helse går aldri ut, selv om det står i raden', /Hemmelig|140/.test(JSON.stringify(kall)), false);
  eier = true; svarene = [bruk(p({}, 'k9'))]; r = await gaa(); lik('dårlig svar lagrer ingen plan', [r[0], ferdig().ok, 'regi' in ferdig()], [422, false, false]);
  start = { ...god, modell: 'claude-sonnet-5-5', tving: false }; svarene = [[{ type: 'text', text: `Her: ${JSON.stringify(p())}` }]]; r = await gaa();
  lik('Sonnet uten tvang, svar i teksten', [r[0], kall[0].model, kall[0].tool_choice.type], [200, 'claude-sonnet-5-5', 'auto']);
  svarene = [404, bruk(p())]; r = await gaa(); lik('modellen er borte: Haiku tar over', [r[0], kall.map((k) => k.model), ferdig().brukt], [200, ['claude-sonnet-5-5', 'claude-haiku-5-5'], 'claude-haiku-5-5']);
  svarene = [500, 500]; r = await gaa(); lik('ingen svarer: reglene', [r[0], ferdig().ok, r[1].feil.includes('Reglene')], [502, false, true]);
  start = { lov: false, grunn: 'tak' }; lik('taket', [(await gaa())[0], kall.length], [429, 0]);
  start = { ...god, meldt: null }; lik('ingen vegg har meldt kort', [(await gaa())[0], kall.length, ferdig().ok], [409, 0, false]);

  // Størrelsen på oppdraget, med så mange kort som kan være der samtidig
  const mange = vask(Array.from({ length: 16 }, (_, i) => ({ id: `loft:x${i}`, flis: ['loft', 'gjoremal', 'vaer', 'jobb'][i % 4], emne: ['Knebøy', 'Et lite gjøremål', 'Fineste dagen framover', 'Når du bør legge deg'][i % 4], status: ['har stått stille lenge', 'går fort å gjøre', 'tørr og mild', 'tidlig vakt neste dag'][i % 4], viktig: 'middels', passer: ['morgen', 'dag', 'kveld'] })));
  const tegn = { system: SYSTEM.length, verktoy: JSON.stringify(VERKTOY).length, melding: melding({ ...best, kort: mange }).tekst.length, svar: JSON.stringify({ kort: Array(10).fill(p().kort[0]) }).length };
  console.log('Tegn:', JSON.stringify(tegn), 'i alt inn', tegn.system + tegn.verktoy + tegn.melding);
  lik('pris: tre ganger om dagen', perMaaned(KI_STANDARD, { inn: 1e6, ut: 0 }, { inn: 0.1, ut: 0.5 }).toFixed(2), '9.12'); lik('pris: én gang', kostnad({ inn: 2000, ut: 400 }, { inn: 0.1, ut: 0.5 }), 0.0004);
  // «Noe annet»: den kjipe viker, kommer tilbake først og med bonus
  const na_ = Date.parse('2026-12-30T12:00:00Z'), L = [{ id: 'a' }, { id: 'b' }];
  lest.utsatte = () => ({ a: { til: na_ + 1000, sist: '2026-11-04', slag: 'gjort' as const } });
  lik('noe annet: den utsatte er borte', ordne(L, na_).map((x) => x.id), ['b']);
  lik('noe annet: alene står den likevel', ordne([L[0]], na_).map((x) => x.id), ['a']);
  lik('noe annet: fylles på til tre', ordne(L, na_, 3).map((x) => x.id), ['b', 'a']);
  lik('noe annet: tilbake først', ordne([L[1], L[0]], na_ + 2000).map((x) => x.id), ['a', 'b']);
  lik('noe annet: bonus per uke', bonusFor('a', na_ + 2000), { poeng: 8, tekst: '8 uker siden sist' });
  lik('noe annet: ingen bonus mens den venter', bonusFor('a', na_), undefined);
  lest.utsatte = () => ({});
  console.log(feil ? `${feil} feil, ${ok} riktige` : `Alt riktig (${ok} prøver)`); process.exit(feil ? 1 : 0);
})();
