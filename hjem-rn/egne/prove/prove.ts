// balanse-ok: klammen som mangler makker, står i et mønster (leter etter «object Object» i feilteksten)
import { MALER } from '../maler';
import { type Alt, celleTekst, dagerMellom, kurve, type Gang, hentRader, LOGG_TAK, medGang, minnet, naarTekst, radene, regn, soyler, stemmer, tallTekst, utseendet, vises } from '../regn';
import { type Beskrivelse, erNaer, forklaring, KATALOG, kildene, lesBeskrivelse, SYMBOLER, ulikeTall, type Verdi, WIDGET } from '../skjema/skjema';
declare const require: any, process: any;
const G = globalThis as any, fs = require('fs');

let feil = 0, ok = 0;
const lik = (navn: string, a: unknown, b: unknown) => { if (JSON.stringify(a) === JSON.stringify(b)) ok++; else { feil++; console.log(`FEIL ${navn}: fikk ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); } };
/** Et annet riktig svar på «dager siden vi vasket fontenen» */
const FONTENE2: Beskrivelse = { v: 1, navn: 'Siste fontenevask', symbol: 'katt', farge: 'blå', tellere: [{ id: 'fontene', navn: 'Fontenen vasket' }], vis: [], regler: [], liten: [{ kloss: 'ring', verdi: { slag: 'teller', teller: 'fontene', hva: 'dagerSiden' }, mal: 7, enhet: 'dager' }, { kloss: 'knapp', tekst: 'Ren igjen', symbol: 'dråpe', handling: { gjor: 'tell', teller: 'fontene', antall: 1 } }], stor: [{ kloss: 'ring', verdi: { slag: 'teller', teller: 'fontene', hva: 'dagerSiden' }, mal: 7, enhet: 'dager' }, { kloss: 'knapp', tekst: 'Ren igjen', symbol: 'dråpe', handling: { gjor: 'tell', teller: 'fontene', antall: 1 } }, { kloss: 'historikk', teller: 'fontene' }] };
const kopi = <X,>(x: X): X => JSON.parse(JSON.stringify(x));

// Malene
for (const m of MALER) { const l = lesBeskrivelse(m); lik(`mal ${m.navn}`, l.ok ? '' : l.feil, ''); if (l.ok) lik(`mal ${m.navn} er uendret`, lesBeskrivelse(l.b), l); }
for (const m of [...MALER, FONTENE2]) lik(`${m.navn}: samme tall og enhet i alle størrelser`, ulikeTall(m), null);
lik('annet tall eller annen enhet i stor oppdages', [{ ...MALER[4], stor: [{ kloss: 'tall', verdi: { slag: 'kilde', kilde: 'gjoremal', hva: 'sum', felt: 'poeng' }, enhet: 'poeng' }] }, { ...MALER[2], stor: [{ ...MALER[2].stor[0], enhet: 'liter' }] }].map((b) => !!ulikeTall(b as Beskrivelse)), [true, true]);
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

// Kurven: merkene står ved det høyeste og laveste i dataene, med riktig fortegn
const kr = (t: number[]) => { const rader = radene('vaer', [{ naa: { tid: naa, temp: t[0] }, timer: t.slice(1).map((temp, i) => ({ tid: naa + (i + 1) * time, temp })) }], naa); const x = kurve(rader, 'temp', 24); return [x.v, celleTekst('vaer', 'temp', x.rader[x.hoyest], naa), celleTekst('vaer', 'temp', x.rader[x.lavest], naa)]; };
lik('kurve fra minus til pluss', kr([-3.4, -1, 3, 2]), [[-3, -1, 3, 2], '3°', '−3°']);
lik('kurve bare i minus', kr([-7, -12.6, -4]), [[-7, -13, -4], '−4°', '−13°']);
lik('flat kurve', kr([0, 0]), [[0, 0], '0°', '0°']);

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
    if (url.includes('/rpc/skygge_')) return new Response('null');
    if (url.includes('ki_kall_logg')) { sendt.push({ logg: JSON.parse(init.body).p }); return new Response('null'); }
    sendt.push(JSON.parse(init.body));
    return new Response(JSON.stringify({ model: 'claude-haiku-5-5', usage: { input_tokens: 9 }, content: [{ type: 'tool_use', id: 't1', name: 'fliser', input: { forslag: svarene.shift() } }] }), { headers: { 'content-type': 'application/json' } });
  };
  let start: any = { lov: true, id: 3, modell: 'claude-haiku-5-5', tving: true }; const ki: any[] = []; G.ki = (n: string, p: any) => { ki.push([n, p]); return n === 'hjem_ki_start' ? start : null; };
  const E = require('../../hjem-flis/index.js');
  const kall = async (b: unknown) => { sendt.length = 0; const r = await handterer!(new Request('https://x', { method: 'POST', body: JSON.stringify(b) })); await new Promise((f) => setTimeout(f, 20)); return [r.status, await r.json()] as [number, any]; };
  G.eier = false; lik('bare Tor', (await kall({ onske: 'x' }))[0], 403); lik('ingen kall uten innlogging', sendt.length, 0);
  G.eier = true;
  lik('tomt ønske', (await kall({ onske: '  ' }))[0], 400);
  lik('ødelagt flis', (await kall({ onske: 'x', naa: { v: 1 } }))[0], 400);
  svarene = [[MALER[0], FONTENE2]];
  let [st, s] = await kall({ onske: 'Dager siden vi vasket fontenen' }); lik('to forslag', [st, s.forslag.map((f: any) => f.navn)], [200, [MALER[0].navn, FONTENE2.navn]]);
  lik('Haiku, logget', [sendt[0].model, sendt.some((x) => x.logg?.funksjon === 'hjem-flis')], ['claude-haiku-5-5', true]);
  svarene = [[MALER[0], { ...MALER[1], kode: 1 }]]; [st, s] = await kall({ onske: 'x' }); lik('den gyldige brukes', [st, s.forslag.length], [200, 1]);
  svarene = [[{ v: 1 }], [MALER[2], MALER[3]]]; [st, s] = await kall({ onske: 'x' }); lik('retter én gang', [st, s.forslag.length, sendt.filter((x) => x.model).length], [200, 2, 2]);
  svarene = [undefined, 'tull']; [st, s] = await kall({ onske: 'x' }); lik('aldri gyldig', [st, typeof s.feil], [422, 'string']);
  svarene = [[MALER[0]]]; [st, s] = await kall({ onske: 'gjør den blå', naa: MALER[0] }); lik('endring gir ett', [st, s.forslag.length, sendt[0].messages[0].content.includes('vask')], [200, 1, true]);
  // Forslag som er gyldige, men ikke svarer på ønsket
  const O = 'dager siden vi vasket fontenen', uten = { ...MALER[0], liten: [MALER[0].liten[0]], stor: [MALER[0].liten[0]] };
  lik('dager siden: riktig, begge', [MALER[0], FONTENE2].map((b) => E.passerIkke(O, b)), [null, null]);
  lik('dager siden: vannglass, nedtelling og uten knapp avvises', [MALER[1], MALER[7], uten].map((b) => !!E.passerIkke(O, b)), [true, true, true]);
  lik('dager til', [E.passerIkke('dager til sommeren', MALER[7]), !!E.passerIkke('dager til sommeren', MALER[0])], [null, true]);
  lik('tell', [E.passerIkke('tell kaffekoppene mine', MALER[2]), !!E.passerIkke('tell kaffekoppene mine', MALER[7])], [null, true]);
  lik('andre ønsker slipper gjennom', MALER.every((b) => E.passerIkke('noe fint til gangen', b) === null), true);
  svarene = [[MALER[0], MALER[1]]]; [st, s] = await kall({ onske: O }); lik('bare det som passer', [st, s.forslag.map((f: any) => f.navn)], [200, [MALER[0].navn]]);
  svarene = [[MALER[1], MALER[2]], [MALER[0], FONTENE2]]; [st, s] = await kall({ onske: O }); lik('passer ingen, spør vi én gang til', [st, s.forslag.length, sendt.filter((x) => x.model).length, JSON.stringify(sendt).includes('viser ikke dager siden')], [200, 2, 2, true]);
  const ulik = { ...MALER[0], stor: [MALER[2].stor[0]], tellere: [...MALER[0].tellere, ...MALER[2].tellere] };
  svarene = [[ulik], [MALER[0], FONTENE2]]; [st, s] = await kall({ onske: O }); lik('ulike tall i liten og stor avvises', [st, s.forslag.length, sendt.filter((x) => x.model).length], [200, 2, 2]);
  svarene = [[MALER[1]], [MALER[1]]]; lik('passer aldri', (await kall({ onske: O }))[0], 422);
  start = { ...start, modell: 'claude-sonnet-5-5', tving: false }; svarene = [[MALER[0]]]; await kall({ onske: 'x' }); lik('modellen han valgte, og det meldes ferdig', [sendt[0].model, sendt[0].tool_choice.type, ki.at(-1)], ['claude-sonnet-5-5', 'auto', ['hjem_ki_ferdig', { p_id: 3, p: { ok: true, brukt: 'claude-sonnet-5-5' } }]]);
  start = { lov: false, grunn: 'tak' }; lik('taket fra databasen', [(await kall({ onske: 'x' }))[0], sendt.length], [429, 0]);
  start = null; svarene = [[MALER[0]]]; await kall({ onske: 'x' }); lik('databasen svarer ikke: Haiku', sendt[0].model, 'claude-haiku-5-5');
  kvote = false; [st, s] = await kall({ onske: 'x' }); lik('dagstaket', [st, s.feil.includes('i morgen'), sendt.filter((x) => x.model).length], [429, true, 0]);
  lik('meldingen har bare ønsket og dagen', E.melding('ØNSKE', null, '2026-12-28').replace(/ØNSKE|2026-12-28/g, '').length < 200, true);
  svarene = [[MALER[0], FONTENE2]]; kvote = true; await kall({ onske: O }); console.log('Tegn inn:', sendt[0].system.length + JSON.stringify(sendt[0].tools).length + sendt[0].messages[0].content.length, 'ut:', JSON.stringify({ forslag: [MALER[0], FONTENE2] }).length);
  console.log(feil ? `${feil} feil, ${ok} riktige` : `Alt riktig (${ok} prøver)`); process.exit(feil ? 1 : 0);
})();
