// balanse-ok: klammen som mangler makker, står i et mønster (leter etter «object Object» i feilteksten)
import { MALER } from '../maler';
import { type Alt, dagerMellom, type Gang, hentRader, LOGG_TAK, medGang, minnet, naarTekst, radene, regn, soyler, stemmer, tallTekst, utseendet, vises } from '../regn';
import { type Beskrivelse, erNaer, forklaring, KATALOG, kildene, lesBeskrivelse, SYMBOLER, type Verdi, WIDGET } from '../skjema/skjema';
declare const require: any, process: any;
const G = globalThis as any, fs = require('fs');

let feil = 0, ok = 0;
const lik = (navn: string, a: unknown, b: unknown) => { if (JSON.stringify(a) === JSON.stringify(b)) ok++; else { feil++; console.log(`FEIL ${navn}: fikk ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); } };
const kopi = <X,>(x: X): X => JSON.parse(JSON.stringify(x));

// Malene
for (const m of MALER) { const l = lesBeskrivelse(m); lik(`mal ${m.navn}`, l.ok ? '' : l.feil, ''); if (l.ok) lik(`mal ${m.navn} er uendret`, lesBeskrivelse(l.b), l); }
lik('ulike navn', new Set(MALER.map((m) => m.navn)).size, MALER.length);

// Ugyldig: alltid en forklaring, aldri krasj
const god = MALER[0];
const med = (f: (b: any) => void) => { const b = kopi(god) as any; f(b); return lesBeskrivelse(b); };
const avvist: [string, (b: any) => void][] = [
  ['ukjent felt', (b) => { b.kode = 'alert(1)'; }], ['ukjent kloss', (b) => { b.liten[0].kloss = 'html'; }], ['ukjent felt i kloss', (b) => { b.liten[0].onclick = 'x'; }], ['ny versjon', (b) => { b.v = 2; }],
  ['ukjent handling', (b) => { b.liten[1].handling = { gjor: 'laasOpp' }; }], ['adresse som app', (b) => { b.liten[1].handling = { gjor: 'aapne', app: 'https://x' }; }], ['teller som ikke finnes', (b) => { b.liten[0].verdi.teller = 'borte'; }],
  ['symbol fra prototypen', (b) => { b.symbol = 'constructor'; }], ['teller med farlig navn', (b) => { b.tellere[0].id = '__proto__'; }], ['teller constructor', (b) => { b.tellere[0].id = 'constructor'; }], ['tom liten', (b) => { b.liten = []; }],
  ['for mange', (b) => { b.stor = Array(9).fill(b.stor[0]); }], ['uendelig', (b) => { b.liten = [{ kloss: 'ring', verdi: { slag: 'fast', tall: 1 }, mal: 0 }]; }], ['ikke en dato', (b) => { b.liten = [{ kloss: 'tall', verdi: { slag: 'dato', dato: '2027-02-30', hva: 'til' } }]; }],
  ['sum av tekst', (b) => { b.liten = [{ kloss: 'tall', verdi: { slag: 'kilde', kilde: 'gjoremal', hva: 'sum', felt: 'tekst' } }]; }], ['ukjent kilde', (b) => { b.liten = [{ kloss: 'liste', kilde: 'laaser' }]; }], ['feil sil', (b) => { b.liten = [{ kloss: 'liste', kilde: 'kalender', hvor: [{ felt: 'start', er: 'over', verdi: 3 }] }]; }],
  ['graf uten noe', (b) => { b.liten = [{ kloss: 'graf' }]; }], ['ring av tekst', (b) => { b.liten = [{ kloss: 'ring', verdi: { slag: 'kilde', kilde: 'musikk', hva: 'forste', felt: 'navn' }, mal: 3 }]; }], ['klokkeslett', (b) => { b.vis = [{ klokka: { fra: '25:00', til: '06:00' } }]; }],
  ['lang tekst', (b) => { b.navn = 'x'.repeat(41); }], ['for stor', (b) => { b.tull = 'x'.repeat(10000); }],
];
for (const [n, f] of avvist) { const l = med(f); lik(n, l.ok, false); if (!l.ok) lik(`${n}: har forklaring`, l.feil.length > 8 && !/undefined|\[object/.test(l.feil), true); }
for (const x of [null, undefined, 3, 'tekst', [], {}, { v: 1 }, { liten: null }]) lik(`tull ${JSON.stringify(x)}`, lesBeskrivelse(x).ok, false);

// Regningen. Mandag 28.12.2026 kl. 12.00 i Norge
const naa = new Date(2026, 11, 28, 12).getTime(), time = 3600000, dag = 24 * time;
const g = (id: string, tid: number, n = 1, t = 'vask'): Gang => ({ id, t, n, tid });
const alt = (logg: Gang[], data: Alt['data'] = {}, n = naa, mer = {}): Alt => ({ naa: n, minne: minnet({ logg, ...mer }), data });
const siden: Verdi = { slag: 'teller', teller: 'vask', hva: 'dagerSiden' };
lik('ikke gjort', regn(siden, alt([])).v, null);
lik('i går kveld er en dag', regn(siden, alt([g('a', new Date(2026, 11, 27, 23, 50).getTime())])).v, 1);
lik('siste gang gjelder, uansett rekkefølge', regn(siden, alt([g('b', naa - 2 * dag), g('a', naa - 9 * dag)])).v, 2);
lik('over sommertid', dagerMellom(new Date(2027, 2, 27, 23).getTime(), new Date(2027, 2, 29, 0, 30).getTime()), 2);
lik('over vintertid', dagerMellom(new Date(2027, 9, 30, 1).getTime(), new Date(2027, 9, 31, 23).getTime()), 1);
const ant = (periode?: any): Verdi => ({ slag: 'teller', teller: 'vask', hva: 'antall', ...(periode ? { periode } : {}) });
const tre = [g('a', naa - time), g('b', naa - dag, 2), g('c', naa - 40 * dag, 5)];
lik('i dag, uke, måned, år, alt', ['idag', 'uke', 'maaned', 'aar', 'alt'].map((p) => regn(ant(p), alt(tre, {}, naa, { for: { vask: 10 } })).v), [1, 1, 3, 8, 18]);
lik('dato', [regn({ slag: 'dato', dato: '2027-01-01', hva: 'til' }, alt([])).v, regn({ slag: 'dato', dato: '2026-12-24', hva: 'siden' }, alt([])).v], [4, 4]);
let m = minnet({}); for (let i = 0; i < LOGG_TAK + 50; i++) m = { ...m, ...medGang(m, g(`x${i}`, naa - i * 1000)) };
lik('loggen har tak, summen er hel', [m.logg.length, regn(ant(), { naa, minne: m, data: {} }).v], [LOGG_TAK, LOGG_TAK + 50]);
lik('ødelagt minne', minnet({ logg: [null, 3, { id: 1 }], for: 'x', kryss: [] } as any), { logg: [], for: {}, kryss: {} });
lik('søyler', soyler('vask', 'dag', 3, alt(tre)).map((s) => [s.navn, s.n]), [['lø', 0], ['sø', 2], ['ma', 1]]);

const gj = [{ id: '1', tekst: 'Vaske badet', husarbeid: true, poeng: 30, rom: 'Badet' }, { id: '2', tekst: 'Støvsuge', husarbeid: true, poeng: 20, gjort: naa - time }, { id: '3', tekst: 'Annet', husarbeid: false, frist: '2026-12-29' }];
const data: Alt['data'] = { gjoremal: { status: 'klar', data: gj }, vaer: { status: 'henter' }, post: { status: 'laast' }, vakter: { status: 'klar', data: [{ id: 'b', tittel: 'Sen', slag: 'sen', start: naa + dag, slutt: naa + dag + 8 * time }, { id: 'a', tittel: 'Over', slag: 'dag', start: naa - dag, slutt: naa - time }] } };
const k = (x: object) => regn({ slag: 'kilde', ...x } as Verdi, alt([], data));
lik('antall igjen', k({ kilde: 'gjoremal', hva: 'antall', hvor: [{ felt: 'gjort', er: 'lik', verdi: false }] }).v, 2);
lik('poeng i dag', k({ kilde: 'gjoremal', hva: 'sum', felt: 'poeng', hvor: [{ felt: 'gjortTid', er: 'idag' }] }).v, 20);
lik('frist i morgen', k({ kilde: 'gjoremal', hva: 'antall', hvor: [{ felt: 'frist', er: 'imorgen' }] }).v, 1);
lik('store og små bokstaver', k({ kilde: 'gjoremal', hva: 'antall', hvor: [{ felt: 'rom', er: 'lik', verdi: 'badet' }] }).v, 1);
lik('ferdige vakter er borte', k({ kilde: 'vakter', hva: 'forste', felt: 'tittel' }).v, 'Sen');
lik('henter, låst og mangler er aldri 0', [k({ kilde: 'vaer', hva: 'antall' }), k({ kilde: 'post', hva: 'antall' }), k({ kilde: 'hus', hva: 'antall' })].map((s) => [s.tilstand, s.v]), [['henter', null], ['laast', null], ['mangler', null]]);
lik('data med feil form krasjer ikke', hentRader('kalender', undefined, alt([], { kalender: { status: 'klar', data: [null] } })).tilstand, 'feil');
for (const n of Object.keys(KATALOG)) { lik(`${n}: tom`, Array.isArray(radene(n, [], naa)), true); lik(`${n}: tittelen er et felt`, KATALOG[n].tittel in KATALOG[n].felt, true); }

// Regler og når den vises
lik('gul etter en uke', [6, 7].map((d) => utseendet(god, alt([g('a', naa - d * dag)])).farge), ['turkis', 'gul']);
lik('klokka over midnatt', [[23, 0], [5, 59], [6, 0], [12, 0]].map(([t, mi]) => stemmer({ klokka: { fra: '22:00', til: '06:00' } }, alt([], {}, new Date(2026, 11, 28, t, mi).getTime()))), [true, true, false, false]);
lik('mandag er 1', stemmer({ dager: [1] }, alt([])), true);
const natt: Beskrivelse = { ...god, vis: [{ klokka: { fra: '22:00', til: '06:00' } }] }; lik('skjult om dagen', vises(natt, alt([])), false);
lik('ukjent kilde skjuler ikke', vises({ ...god, vis: [{ verdi: { slag: 'kilde', kilde: 'vaer', hva: 'forste', felt: 'temp' }, er: 'over', tall: 3 }] }, alt([], data)), true);
lik('penger er skjermet', [erNaer(god), erNaer({ ...god, liten: [{ kloss: 'liste', kilde: 'penger' }] })], [false, true]);
lik('kildene', kildene(MALER[5]), ['vaer']);
lik('tekst', [tallTekst(12345.6), tallTekst(-2.25), tallTekst(3), naarTekst(naa + dag, naa), naarTekst(naa - dag, naa, false)], ['12\u00a0346', '−2,2', '3', 'I morgen 12:00', 'I går']);
lik('widgeten kjenner alle klossene', Object.keys(WIDGET).length, 11);
lik('forklaringen har alle symbolene', Object.keys(SYMBOLER).every((s) => forklaring().includes(s)), true);

// Eksempler som Swift-utgaven kan prøves mot
const eks = MALER.map((b, i) => { const a = alt(tre.map((x) => ({ ...x, t: b.tellere[0]?.id ?? 'vask' })), data); return { nr: i, beskrivelse: b, utseende: utseendet(b, a), verdier: [...b.liten, ...b.stor].flatMap((x) => ('verdi' in x && x.verdi ? [{ verdi: x.verdi, svar: regn(x.verdi, a) }] : [])) }; });
const fil = JSON.stringify({ naa, tidssone: 'Europe/Oslo', logg: tre, _om: 'Loggen gjelder den første telleren i hver flis. Lages av kjor.sh med SKRIV=1.', data, eksempler: eks }, null, 1) + '\n';
if (process.env.SKRIV) fs.writeFileSync(process.env.EKSEMPLER, fil); else lik('eksempler.json er fersk', fs.readFileSync(process.env.EKSEMPLER, 'utf8') === fil, true);

// Edge-funksjonen med etterlignede svar
(async () => {
  let handterer: (r: Request) => Promise<Response>; const sendt: any[] = []; let kvote = true; let svarene: unknown[] = [];
  G.Deno = { env: { get: (n: string) => (n.endsWith('URL') ? 'https://test.invalid' : 'test') }, serve: (f: any) => { handterer = f; } };
  G.fetch = async (url: string, init: any) => {
    if (url.includes('ki_kvote')) { lik('kvoten spørres med navnet', JSON.parse(init.body), { p_funksjon: 'hjem-flis' }); return new Response(JSON.stringify(kvote)); }
    if (url.includes('ki_kall_logg')) { sendt.push({ logg: JSON.parse(init.body).p }); return new Response('null'); }
    sendt.push(JSON.parse(init.body));
    return new Response(JSON.stringify({ model: 'claude-haiku-5-5', usage: { input_tokens: 9 }, content: [{ type: 'tool_use', id: 't1', name: 'fliser', input: { forslag: svarene.shift() } }] }), { headers: { 'content-type': 'application/json' } });
  };
  const E = require('../../hjem-flis/index.js');
  const kall = async (b: unknown) => { sendt.length = 0; const r = await handterer!(new Request('https://x', { method: 'POST', body: JSON.stringify(b) })); await new Promise((f) => setTimeout(f, 20)); return [r.status, await r.json()] as [number, any]; };
  G.eier = false; lik('bare Tor', (await kall({ onske: 'x' }))[0], 403); lik('ingen kall uten innlogging', sendt.length, 0);
  G.eier = true;
  lik('tomt ønske', (await kall({ onske: '  ' }))[0], 400);
  lik('ødelagt flis', (await kall({ onske: 'x', naa: { v: 1 } }))[0], 400);
  svarene = [[MALER[0], MALER[1]]];
  let [st, s] = await kall({ onske: 'Dager siden vi vasket fontenen' }); lik('to forslag', [st, s.forslag.map((f: any) => f.navn)], [200, [MALER[0].navn, MALER[1].navn]]);
  lik('Haiku, logget', [sendt[0].model, sendt.some((x) => x.logg?.funksjon === 'hjem-flis')], ['claude-haiku-5-5', true]);
  svarene = [[MALER[0], { ...MALER[1], kode: 1 }]]; [st, s] = await kall({ onske: 'x' }); lik('den gyldige brukes', [st, s.forslag.length], [200, 1]);
  svarene = [[{ v: 1 }], [MALER[2], MALER[3]]]; [st, s] = await kall({ onske: 'x' }); lik('retter én gang', [st, s.forslag.length, sendt.filter((x) => x.model).length], [200, 2, 2]);
  svarene = [undefined, 'tull']; [st, s] = await kall({ onske: 'x' }); lik('aldri gyldig', [st, typeof s.feil], [422, 'string']);
  svarene = [[MALER[0]]]; [st, s] = await kall({ onske: 'gjør den blå', naa: MALER[0] }); lik('endring gir ett', [st, s.forslag.length, sendt[0].messages[0].content.includes('vask')], [200, 1, true]);
  kvote = false; [st, s] = await kall({ onske: 'x' }); lik('dagstaket', [st, s.feil.includes('i morgen'), sendt.filter((x) => x.model).length], [429, true, 0]);
  lik('meldingen har bare ønsket og dagen', E.melding('ØNSKE', null, '2026-12-28').replace(/ØNSKE|2026-12-28/g, '').length < 200, true);
  console.log(feil ? `${feil} feil, ${ok} riktige` : `Alt riktig (${ok} prøver)`); process.exit(feil ? 1 : 0);
})();
