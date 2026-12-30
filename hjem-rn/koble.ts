import { bareMine } from './fliser/mine';
import { gjort } from './nylig';
import { gjoryHandling, hentGjory } from './koble-gjory';
import { alleInnhold, be, hor, lagreRad, husk, les, P, settTilpass, si, slettRad, useTilstand, V } from './bro';
import { type Kilde, type Kvittering, settHarKall, settHarKilde, settKilde, settOnsker, settUtforer } from './fliser/data';
import { regnLoft } from './fliser/loft-regn';
import { angreSviktet } from './meny/butikk';
import { startTimer } from './meny/vegg';
import { husHandling, paaNett, settHus } from './koble-hus';

// Koblingen mellom flisene (navnene i fliser/data.ts og KILDER-*.md) og det appen kan (RNBroMer.swift). Alt her kan endres
// over nett. Appen har få, faste byggesteiner; navn, former og nye kilder settes sammen her.

type D = Record<string, any>;
const s = (v: unknown) => (typeof v === 'string' ? v : '');
let onsket: string[] = [];
/** Det siste vi vet om hver kilde */
const naa: Record<string, Kilde<unknown>> = {};
/** Likt innhold sendes ikke på nytt: flisene tegnes om av hvert nye objekt */
function sett(navn: string, k: Kilde<unknown>) {
  const for_ = naa[navn];
  if (for_ && for_.status === k.status && for_.feil === k.feil && (for_.data === k.data || JSON.stringify(for_.data) === JSON.stringify(k.data))) return;
  naa[navn] = k; settKilde(navn, k);
}

// ---------- Handlinger ----------
/** Et Angre som ikke gikk, skal synes */
const sviktet = (k: Kvittering) => { if (!k.ok) angreSviktet(k.feil); };
/** Bilen kan våkne sakte, og bildet tas når han er klar */
const TID: Record<string, number> = { bil: 90000, 'kamera.ta': 300000 };
/** Kjører en handling i appen. «angre» i svaret er en ny handling. */
async function app(handling: string, data: D = {}): Promise<Kvittering> {
  const { angre, ...r } = ((await be('utfor', { handling, data }, TID[handling] ?? 60000)) ?? {}) as D;
  if (!r.ok) return { ok: false, feil: r.feil ?? 'Det gikk ikke', ...(r.ukjent ? { ukjent: true } : {}) };
  // Angre gjelder akkurat det som ble gjort, også når noe annet er gjort siden
  const igjen = angre && { handling: angre.handling as string, data: { ...(data.id ?? r.id ? { id: data.id ?? r.id } : {}), ...angre.data } };
  return { ...r, ok: true, ...(igjen ? { angre: () => { app(igjen.handling, igjen.data).catch((): Kvittering => ({ ok: false, feil: 'Appen svarte ikke' })).then(sviktet); } } : {}) };
}
const ok = async (p: Promise<unknown>): Promise<Kvittering> => { await p; return { ok: true }; };
const melding = (o: D): Kvittering => { si(o); return { ok: true }; };
const spotify = (metode: string, sti: string, sporring: Record<string, string> = {}, kropp?: unknown) => app('spotify.api', { metode, sti, sporring, ...(kropp ? { kropp } : {}) });
const spiller = () => !!(naa.musikk?.data as D | undefined)?.spiller;

/** Samme handling, et annet navn i appen */
const SAMME: Record<string, string> = {
  'kalender.aapne': 'hendelse.vis', 'kalender.rediger': 'hendelse.rediger', 'kalender.dupliser': 'hendelse.dupliser', 'kalender.del': 'hendelse.del', 'kalender.slett': 'hendelse.slett', 'kalender.flyttDagEtter': 'hendelse.flyttDagEtter', 'kalender.hentMaaned': 'hendelse.hentMaaned',
  'post.aapne': 'post.apne', 'brev.aapne': 'post.apne', 'handleliste.kryss': 'handle.kryss', 'huskeliste.kryss': 'huske.kryss', 'bilder.hjerte': 'bilde.hjerte', 'beskjed.ny': 'beskjed.send', 'beskjeder.ny': 'beskjed.send', 'bilder.selfie': 'kamera.ta',
  'musikk.pause': 'spotify.pause', 'musikk.neste': 'spotify.neste', 'musikk.forrige': 'spotify.forrige', 'musikk.loggInn': 'spotify.loggInn', 'musikk.loggUt': 'spotify.loggUt', 'bilder.velg': 'bilder.velg',
};
/** Bilen: navnet i flisa → kommandoen i appen */
const BIL: Record<string, (d: D) => string> = {
  'bil.varme': (d) => (d.paa === false ? 'klimaAv' : 'klimaPaa'), 'hus.bil': (d) => (d.paa === false ? 'klimaAv' : 'klimaPaa'), 'bil.laas': () => 'laas', 'bil.laasOpp': () => 'laasOpp', 'bil.bagasjerom': (d) => (d.aapne === false ? 'bagasjeIgjen' : 'bagasje'), 'bil.frunk': () => 'frunk',
  'bil.ladeport': (d) => (d.aapne === false ? 'ladeportIgjen' : 'ladeport'), 'bil.vinduer': (d) => (d.aapne === false ? 'vinduerIgjen' : 'vinduer'),
};
const BILIGJEN: Record<string, string> = { bagasje: 'bagasjeIgjen', bagasjeIgjen: 'bagasje', laas: 'laasOpp', laasOpp: 'laas', ladeport: 'ladeportIgjen', ladeportIgjen: 'ladeport', vinduer: 'vinduerIgjen', vinduerIgjen: 'vinduer', klimaPaa: 'klimaAv', klimaAv: 'klimaPaa' };
const BILAAPNER = new Set(['laasOpp', 'bagasje', 'frunk', 'ladeport', 'vinduer']);
const bilKan = (k: string) => {
  const b = ((naa.hus?.data ?? []) as D[]).find((x) => x.slag === 'bil'), lukk: Record<string, string> = { bagasjeIgjen: 'bagasjeromLukk', ladeportIgjen: 'ladeportLukk', vinduerIgjen: 'vinduerLukk' };
  return (!lukk[k] || !!b?.kan?.includes(lukk[k])) && (!BILAAPNER.has(k) || !!les().aapen);
};
async function bilen(handling: string): Promise<Kvittering> {
  const r = (await app('bil', { handling }).catch(() => ({ ok: false, feil: 'Appen svarte ikke' }))) as Kvittering & { svar?: string };
  return r.ok && r.svar === 'Svarer ikke' ? { ok: false, feil: 'Bilen svarer ikke' } : r;
}
const elisabethKilde = (k: unknown) => (s(k).startsWith('elisabeth.') ? s(k) : 'elisabeth.' + s(k));
let mikrofoner = 0;

const EGNE: Record<string, (d: D) => Promise<Kvittering> | Kvittering> = {
  'lager.sett': (d) => {
    const id = 'lager.' + s(d.navn), for_ = les().rader[P + id];
    if (!/^[a-z0-9.-]{1,60}$/i.test(s(d.navn))) return { ok: false, feil: 'Ugyldig navn' };
    lagreRad(id, d.verdi);
    lokale();
    return { ok: true, angre: () => { if (for_ === undefined) slettRad(id); else lagreRad(id, for_); lokale(); } };
  },
  'timer.start': (d) => { const minutter = Number(d.minutter); return minutter > 0 ? { ok: true, angre: startTimer(s(d.navn) || `${minutter} minutter`, minutter) } : { ok: false, feil: 'Mangler tid' }; },
  // Bildet legges i den private mappa først, så lappen virker på alle skjermene
  'beskjed.medBilde': async (d) => {
    const f = (await app('fil.send', { adresse: d.adresse })) as Kvittering;
    return f.ok && f.id ? app('beskjed.send', { bilde: f.id, til: d.til ?? 'Alle', tekst: s(d.tekst) }) : { ok: false, feil: f.feil ?? 'Fikk ikke lagt ved bildet' };
  },
  'gjoremal.aapneApp': () => ok(be('aapneApp', { app: 'gjoreliste' })),
  'kalender.ny': (d) => (d.tittel && d.start && d.slutt ? app('hendelse.lag', d) : app('hendelse.ny', { dato: d.dag ?? d.dato ?? d.start, tittel: d.tittel })),
  'handleliste.ny': (d) => (d.tekst ? app('handle.leggTil', d) : ok(be('aapneSide', { navn: 'nyVare' }))),
  'handleliste.leggTil': async (d) => {
    // Hopper over det som alt står der
    const har = new Set(((naa.handleliste?.data ?? []) as D[]).map((x) => s(x.tekst).toLowerCase()));
    const nye = (Array.isArray(d.tekster) ? d.tekster : [d.tekst]).filter((x: unknown) => s(x) && !har.has(s(x).toLowerCase()));
    const k: Kvittering[] = [];
    for (const tekst of nye) k.push(await app('handle.leggTil', { tekst }));
    return k.find((x) => !x.ok) ?? { ok: true, id: k[0]?.id, angre: () => k.forEach((x) => x.angre?.()) };
  },
  'huskeliste.ny': (d) => (d.tekst ? app('huske.leggTil', d) : ok(be('aapneSide', { navn: 'nyttAHuske' }))),
  'app.aapne': async (d) => ((await be('aapneApp', { app: d.app, ...(d.maal ? { maal: d.maal } : {}) })) === false ? { ok: false, feil: `${s(d.app).charAt(0).toUpperCase()}${s(d.app).slice(1)} er ikke på denne skjermen` } : { ok: true }),
  'sparing.aapne': () => ok(be('aapneSide', { navn: 'sparing' })),
  'skjerm.laasOpp': () => melding({ type: 'laasOpp' }), 'skjerm.profil': (d) => melding({ type: 'profil', id: d.id }), 'skjerm.aapneProfil': (d) => melding({ type: 'aapneProfil', id: d.id }),
  'kilde.hent': (d) => ok(be('oppdater', { hva: d.navn })), hent: (d) => ok(be('oppdater', { hva: d.kilde })),
  lyd: (d) => ok(be('lyd', d)),
  'varsel.sett': (d) => ok(be('varsle', { id: d.id, tid: d.tid, tittel: d.tittel ?? d.tekst, tekst: d.tittel ? d.tekst : '' })), 'varsel.fjern': (d) => ok(be('avlys', { id: d.id })),
  // Flere fliser kan følge musikken samtidig
  'lyd.mikrofon': (d) => {
    const for_ = mikrofoner;
    mikrofoner = Math.max(0, for_ + (d.paa ? 1 : -1));
    return (for_ > 0) === (mikrofoner > 0) ? { ok: true } : ok(be('lytt', { paa: mikrofoner > 0 }, 0));
  },
  'musikk.spill': async (d) => {
    const k = await app('spotify.spill', { uri: d.liste ?? d.id ?? d.uri });
    if (k.ok && typeof d.volum === 'number') spotify('PUT', 'me/player/volume', { volume_percent: String(Math.round(d.volum)) }).catch(() => {});
    return k;
  },
  'musikk.spilleliste': (d) => app('spotify.spill', { uri: d.id }),
  'musikk.spillpause': () => app(spiller() ? 'spotify.pause' : 'spotify.spill'), 'musikk.bytt': () => app(spiller() ? 'spotify.pause' : 'spotify.spill'),
  'musikk.hoppTil': (d) => spotify('PUT', 'me/player/seek', { position_ms: String(Math.round(Number(d.til ?? d.posisjon ?? 0) * 1000)) }),
  'musikk.volum': (d) => { const v = Number(d.volum); return spotify('PUT', 'me/player/volume', { volume_percent: String(Math.round(v <= 1 ? v * 100 : v)), ...(d.id ? { device_id: d.id } : {}) }); },
  'musikk.hoyttaler': (d) => spotify('PUT', 'me/player', {}, { device_ids: [d.id], play: true }),
  'musikk.onske': async (d) => {
    const r = (await spotify('GET', 'search', { q: s(d.tekst), type: 'track', limit: '1', market: 'NO' })) as D, uri = r.svar?.tracks?.items?.[0]?.uri;
    if (!r.ok) return { ok: false, feil: r.feil };
    return uri ? spotify('POST', 'me/player/queue', { uri }) : { ok: false, feil: 'Fant ikke sangen' };
  },
  'innstilling.sett': (d) => ok(be('sett', { nokkel: d.id, verdi: d.verdi })), 'innstilling.side': (d) => ok(be('aapneSide', { navn: d.id })), 'innstilling.trykk': (d) => (d.id === 'posisjon' ? app('posisjon') : { ok: false, feil: 'Finnes ikke her' }),
  // Apples ark kommer bare etter et trykk. Målet for vekta blir på denne skjermen.
  'helse.slaaPaa': (d) => app('helse.be', { maalinger: Array.isArray(d.maalinger) ? d.maalinger : HELSE }),
  'helse.maal': (d) => { husk('helse.vektMaal', typeof d.vekt === 'number' ? String(d.vekt) : ''); helsen(); return { ok: true }; },
  // Claude på veggen. Av til Tor slår den på (hjem_ki_valg i databasen).
  'ki.tenk': async () => {
    const r = (await be('funksjon', { navn: 'hjem-regi', data: {}, tid: 100 }, 120000)) as D;
    kiStatus();
    return r?.feil ? { ok: false, feil: s(r.feil) } : { ok: true };
  },
  'elisabeth.del': (d) => app('elisabeth.del', { ...d, kilde: elisabethKilde(d.kilde) }), 'elisabeth.visLaast': (d) => app('elisabeth.visLaast', { ...d, kilde: elisabethKilde(d.kilde) }),
  'tilgang.be': (d) => ok(be('beOmTilgang', { hva: d.id }, 0)), 'tilgang.aapne': () => ok(be('aapneSide', { navn: 'tilganger' })),
};

/** Kom i 0.8.0. Sier ikke appen hvilke handlinger den har, er disse borte. */
const NYE = new Set(['beskjed.spill', 'kalender.alarm', 'kamera.ta', 'tv.spill', 'vegg.visBilde', 'lydbok.spill', 'lydbok.pause', 'lydbok.spol', 'lydbok.sovetimer', 'fil.send', 'fil.hent']);
/** Finnes det noe bak knappen? */
export function harKall(h: string): boolean {
  if (h === 'beskjed.medBilde') return harKall('fil.send');
  if (EGNE[h] || BIL[h] || h.startsWith('hus.') || h.startsWith('gjory.')) return true;
  const navn = SAMME[h] ?? h, kall = les().kall;
  return kall ? kall.includes(navn) : !NYE.has(navn);
}

/** Elisabeths kilder som er regnet om til det flisene leser. Appen gir bare radene slik de ligger hos henne; regnestykkene er ikke laget ennå.
 *  Legg navnet hit når det er gjort, så kommer flisa i «Legg til» på profilen hennes. */
const HENNES = new Set<string>([]);
const harKilden = (n: string) => !n.startsWith('elisabeth.') || HENNES.has(n);

async function utforAlt(handling: string, data: D): Promise<Kvittering> {
  if (EGNE[handling]) return EGNE[handling](data);
  if (BIL[handling]) {
    const k = BIL[handling](data), igjen = BILIGJEN[k];
    if (!bilKan(k)) return { ok: false, feil: 'Bilen kan ikke gjøre det selv' };
    const r = await bilen(k);
    // Angre tilbys bare når det virker: bilen må kunne lukke selv, og det som åpner bilen, trenger at veggen er åpen
    return r.ok && igjen && bilKan(igjen) ? { ...r, angre: () => { bilen(igjen).then(sviktet); } } : r;
  }
  if (handling.startsWith('hus.')) { const k = await husHandling(handling, data, app); if (k) return k; }
  if (handling.startsWith('gjory.')) {
    const k = await gjoryHandling(handling, data).catch((): Kvittering => ({ ok: false, feil: 'Fikk ikke lagret' }));
    // Kilden er ny før svaret kommer
    if (k) { await gjoryen(); return k; }
  }
  // Finnes den ikke her, kan appen kjenne den under samme navn
  return app(SAMME[handling] ?? handling, data);
}

// ---------- Kilder ----------
/** Lages av noe appen alt sender */
const AVLEDET: Record<string, string> = { biler: 'hus', printer: 'hus', rom: 'hus', lys: 'hus', sparemaal: 'pengeframdrift', budsjettposter: 'pengeframdrift', vaersteder: 'vaer', avsendere: 'post', postkontoer: 'post', prosjekter: 'gjoremal', posisjon: 'hjemsted' };
/** Bor her, ikke i appen */
const LOKALE = new Set(['profiler', 'innstillinger', 'broen', 'gjestenett', 'kilder', 'tilganger', 'stemmer', 'lyder', 'lyd', 'lyd.av', 'tast', 'musikk.ko', 'musikk.hoyttalere', 'hus.strom', 'hus.tidsplan', 'gjory', 'gjory.rom', 'gjory.oppgaver', 'stovsugerkart', 'ki.status', 'reise', 'strompris']);

const unike = (l: string[]) => [...new Set(l.filter(Boolean))].map((x) => ({ id: x, navn: x }));
function avled(navn: string) {
  const fra = naa[AVLEDET[navn]];
  if (!fra) return;
  if (fra.status !== 'klar') { sett(navn, { status: fra.status, feil: fra.feil }); return; }
  if (navn === 'posisjon') { sett(navn, { status: 'klar', data: fra.data }); return; }
  const l = (Array.isArray(fra.data) ? fra.data : []) as D[], klar = (data: unknown) => sett(navn, { status: 'klar', data }), navnene = (slag: string, id = 'id') => l.filter((x) => x.slag === slag).map((x) => ({ id: x[id], navn: x.navn }));
  switch (navn) {
    case 'biler': return klar(navnene('bil'));
    case 'lys': return klar(navnene('lys'));
    case 'sparemaal': return klar(navnene('sparemal'));
    case 'budsjettposter': return klar(navnene('budsjett', 'navn'));
    case 'rom': return klar(unike(l.map((x) => x.rom)));
    case 'vaersteder': return klar(unike(l.map((x) => x.sted)));
    case 'avsendere': return klar(unike(l.map((x) => x.fra)));
    case 'prosjekter': return klar(unike(l.map((x) => x.prosjekt)));
    case 'postkontoer': return klar([...new Map(l.map((x) => [x.konto, { id: x.konto, navn: x.kontonavn || 'E-post' }])).values()]);
    case 'printer': { const p = printeren(l); if (p) klar(p); else sett(navn, { status: 'mangler' }); }
  }
}
/** 3D-printeren (Bambu Lab): spredt på mange målere, samlet til én */
export function printeren(l: D[]): D | null {
  const m = l.find((x) => /_print_status$/.test(x.id));
  if (!m) return null;
  const foran = s(m.id).replace(/print_status$/, ''), t = s(m.tilstand);
  const tall = (n: string) => { const v = l.find((x) => x.id === foran + n)?.tilstand, x = Number(v); return v != null && v !== '' && Number.isFinite(x) ? x : undefined; };
  const igjen = tall('remaining_time');
  const filament = l.filter((x) => /_tray_\d$/.test(x.id)).map((x) => ({ spor: Number(s(x.id).slice(-1)), navn: s(x.tilstand), farge: /^#[0-9a-f]{6}/i.test(s(x.attr?.color)) ? s(x.attr.color).slice(0, 7) : '#8E8E93', igjen: typeof x.attr?.remain === 'number' && x.attr.remain >= 0 ? x.attr.remain : undefined, iBruk: !!x.attr?.active }));
  return { navn: 'Printeren', tilstand: /running|prepare|slicing/.test(t) ? 'skriver' : t === 'pause' ? 'pause' : t === 'finish' ? 'ferdig' : 'ledig', prosent: tall('print_progress'), ferdig: igjen ? Date.now() + igjen * 60000 : undefined, lag: tall('current_layer'), lagAv: tall('total_layer_count'), dyse: tall('nozzle_temperature'), plate: tall('bed_temperature'), filament };
}
/** Serveren bruker navnene fra bilen. Flisene har sine. */
function bilform(x: D): D {
  const { bagasje, ...a } = x.attr ?? {}, k = new Set<string>();
  for (const n of x.kan ?? []) { if (n === 'laas') { k.add('laas'); k.add('laasOpp'); } else k.add(n === 'klimaPaa' ? 'varme' : n === 'bagasje' ? 'bagasjerom' : n === 'bagasjeIgjen' ? 'bagasjeromLukk' : n.replace(/Igjen$/, 'Lukk')); }
  return { ...x, attr: { ...a, ...(bagasje ? { bagasjerom: bagasje } : {}), ...(a.batteri != null ? { battery_level: a.batteri } : {}) }, kan: [...k] };
}

/** Kilder satt sammen av råtall fra serveren («hjem.tillatt»). Reglene bor i flisene og kan endres over nett. */
const SATT: Record<string, { av: string[]; lag: (d: D[][]) => unknown }> = {
  loft: { av: ['loft.okter', 'loft.profil'], lag: ([o, p]) => regnLoft(o as any, (p[0]?.data ?? {}) as any, Date.now()) },
  'loft.ovelser': { av: ['loft.okter', 'loft.profil'], lag: ([o, p]) => regnLoft(o as any, (p[0]?.data ?? {}) as any, Date.now()).ovelser.map((x) => ({ id: x.navn, navn: x.navn })) },
  okter: { av: ['loft.okter'], lag: ([o]) => o.map((x) => ({ id: x.id, navn: x.navn || 'Økt', start: Date.parse(x.start), ...(x.slutt ? { slutt: Date.parse(x.slutt) } : {}), slag: 'styrke', sett: (x.data?.ovelser ?? []).flatMap((v: D) => v.sett ?? []).filter((y: D) => y.ferdig).length })) },
  moter: { av: ['moter.liste', 'moter.saker'], lag: ([m, sak]) => m.filter((x) => x.start && x.status !== 'avlyst').map((x) => ({ id: x.id, navn: x.tittel, start: Date.parse(x.start), ...(x.sted ? { sted: x.sted } : {}), saker: sak.filter((y) => y.mote_id === x.id).sort((a, b) => (a.rekkefolge ?? 0) - (b.rekkefolge ?? 0)).map((y) => ({ ...(y.nr ? { nr: y.nr } : {}), tittel: y.tittel })) })).sort((a, b) => a.start - b.start) },
  bilag: { av: ['bilag.mangler'], lag: ([b]) => b.map((x) => ({ id: String(x.linje_id), navn: x.mottaker || 'Kjøp uten bilag', hvorfor: 'Mangler bilag', belop: Math.abs(Number(x.belop)), dato: x.dato })) },
};
function settSammen(fra: string) {
  for (const [n, x] of Object.entries(SATT)) {
    if (!onsket.includes(n) || !x.av.includes(fra)) continue;
    const k = x.av.map((a) => naa[a]), daarlig = k.find((a) => !a || a.status !== 'klar');
    if (k.some((a) => !a)) sett(n, { status: 'henter' });
    else if (daarlig) sett(n, { status: daarlig.status, feil: daarlig.feil });
    else try { sett(n, { status: 'klar', data: x.lag(k.map((a) => (Array.isArray(a!.data) ? a!.data : []) as D[])) }); } catch (e) { si({ type: 'logg', tekst: `${n}: ${(e as Error).name}` }); sett(n, { status: 'feil', feil: 'Tallene kunne ikke leses' }); }
  }
}

/** Målingene flisene for Helse bruker. Appen leser dem på enheten; de skal aldri i lageret, i en KI eller til serveren. */
const HELSE = ['skritt', 'distanse', 'energi', 'trening', 'hvilepuls', 'hrv', 'kondisjon', 'vekt', 'sovn', 'ringer', 'applePoeng'], FASE = ['', 'ukjent', 'vaaken', 'kjerne', 'dyp', 'rem'];
function helsen() {
  const k = Object.fromEntries(HELSE.map((n) => [n, naa['helse.' + n] as (D & { tilgang?: boolean }) | undefined])), alle = Object.values(k);
  if (alle.some((x) => x?.status === 'laast')) return sett('helse', { status: 'laast' });
  if (alle.every((x) => !x || x.status === 'henter')) return sett('helse', { status: 'henter' });
  const klare = Object.entries(k).filter(([, x]) => x?.status === 'klar'), d = (n: string) => (k[n]?.status === 'klar' ? k[n]!.data : undefined) as D | undefined;
  sett('helse', { status: 'klar', data: {
    tilstand: klare.length ? 'paa' : alle.some((x) => x?.tilgang === false) ? 'av' : 'finnesIkke',
    dag: Object.fromEntries(klare.filter(([, x]) => (x!.data as D).dag).map(([n, x]) => [n, (x!.data as D).dag])),
    vekt: d('vekt')?.prover, ringer: d('ringer')?.ringer,
    // 0 er bare «i senga», ikke søvn
    sovn: d('sovn')?.prover?.filter((x: D) => FASE[x.v]).map((x: D) => ({ fra: x.fra, til: x.til, fase: FASE[x.v], kilde: x.kilde })),
    vektMaal: Number(les().husk['helse.vektMaal']) || undefined,
  } });
}

/** Gjøry. Feiler det, blir forrige innhold stående. */
async function gjoryen() {
  if (!onsket.some((n) => n === 'gjory' || n.startsWith('gjory.'))) return;
  try {
    const d = await hentGjory();
    sett('gjory', { status: 'klar', data: d });
    for (const n of ['rom', 'oppgaver']) sett('gjory.' + n, { status: 'klar', data: (d[n] as D[]).map((x) => ({ id: x.id, navn: x.navn })) });
  } catch { sett('gjory', { ...(naa.gjory?.data ? { data: naa.gjory.data } : {}), status: 'feil', feil: 'Fikk ikke hentet Gjøry' }); }
}

async function kiStatus() {
  try { sett('ki.status', { status: 'klar', data: await be('rest', { metode: 'POST', tabell: 'rpc/hjem_ki_status', valg: {}, kropp: {} }) }); }
  catch { if (naa['ki.status']?.status !== 'klar') sett('ki.status', { status: 'feil', feil: 'Fikk ikke hentet' }); }
}

/** Navngitte lister om huset fra serveren */
async function husMer() {
  for (const n of ['hus.strom', 'hus.tidsplan']) {
    if (!onsket.includes(n)) continue;
    const r = (await app('hus.data', { navn: n.slice(4) }).catch(() => ({ ok: false }))) as D;
    // Et bomskudd sletter ikke tallene som står der
    if (r.ok) sett(n, Array.isArray(r.liste) && r.liste.length ? { status: 'klar', data: r.liste } : { status: 'mangler' });
    else if (naa[n]?.status !== 'klar') sett(n, { status: 'feil', feil: 'Huset svarer ikke' });
  }
}

/** Togtider og strømpris fra Edge-funksjonen «hjem-ute». Et bomskudd lar det som står der, stå. */
async function uteMer(hva: string[]) {
  for (const n of hva) {
    if (!onsket.includes(n)) continue;
    const d = (await be('funksjon', { navn: 'hjem-ute', data: { hva: n === 'reise' ? 'tog' : n }, tid: 25 }).catch((e: Error) => ({ feil: e.message }))) as D;
    if (d && !d.feil) sett(n, { status: 'klar', data: n === 'reise' ? d : d.priser });
    else if (naa[n]?.status !== 'klar') sett(n, { status: 'feil', feil: n === 'reise' ? 'Togtidene svarer ikke' : 'Prisene svarer ikke' });
  }
}

async function spotifyMer() {
  if (onsket.includes('musikk.ko')) {
    const r = (await spotify('GET', 'me/player/queue').catch(() => ({ ok: false }))) as D;
    sett('musikk.ko', r.ok ? { status: 'klar', data: (r.svar?.queue ?? []).slice(0, 12).map((x: D, i: number) => ({ id: `${x.uri}${i}`, uri: x.uri, navn: x.name, artist: (x.artists ?? []).map((a: D) => a.name).join(', '), omslag: x.album?.images?.at(-1)?.url })) } : { status: 'mangler' });
  }
  if (onsket.includes('musikk.hoyttalere')) {
    const r = (await spotify('GET', 'me/player/devices').catch(() => ({ ok: false }))) as D;
    sett('musikk.hoyttalere', r.ok ? { status: 'klar', data: (r.svar?.devices ?? []).map((x: D) => ({ id: x.id, navn: x.name, valgt: !!x.is_active, ...(x.volume_percent == null ? {} : { volum: x.volume_percent / 100 }) })) } : { status: 'mangler' });
  }
}

const TILGANGER = ['mikrofon', 'tale', 'kamera', 'bilder', 'posisjon', 'varsler', 'bluetooth', 'kalender', 'paaminnelser', 'kontakter', 'bevegelse', 'musikk'];
let innstFra: unknown;
/** Lageret flisene fører selv, og det appen har sendt i tilstanden */
function lokale() {
  const t = les();
  for (const n of onsket) {
    const k = naa[n];
    if (n.startsWith('lager.')) { const v = t.rader[P + n]; if (!k || k.data !== v || k.status === 'henter') sett(n, !t.klar ? { status: 'henter' } : v === undefined ? { status: 'mangler' } : { status: 'klar', data: v }); }
    else if (n === 'profiler') { if (!k || k.data !== t.profiler) sett(n, { status: 'klar', data: t.profiler ?? [] }); }
    // Flere lyder enn dem appen lager selv: raden «hjem.rn.valg.lyder» med navn og https-adresse
    else if (n === 'lyder') { const v = t.rader[V + 'lyder'] ?? INGEN; if (!k || k.data !== v) sett(n, { status: 'klar', data: v }); }
    else if (n === 'broen') { if (!k) sett(n, { status: 'klar', data: { kan: t.kan ?? [] } }); }
    else if (n === 'kilder') { if (!k) sett(n, { status: 'klar', data: Object.fromEntries((t.kilder ?? []).map((x) => [x, 'klar'])) }); }
    else if (n === 'gjestenett') { const g = alleInnhold().map(([, i]) => i).find((i) => i.type === 'gjestenett' && i.nett); if (!k || g !== k.data) sett(n, g ? { status: 'klar', data: g } : { status: 'mangler' }); }
    else if (n === 'innstillinger' && (!k || innstFra !== t.innstillinger)) {
      innstFra = t.innstillinger;
      const g = new Map<string, D[]>();
      for (const v of t.innstillinger ?? []) g.set(v.gruppe, [...(g.get(v.gruppe) ?? []), v.bareAapen && !t.aapen ? { id: v.id, navn: v.navn, slag: 'vis', verdi: 'Lås opp veggen for å endre' } : v]);
      sett(n, { status: 'klar', data: [...g].map(([navn, rader]) => ({ id: navn, navn, rader })) });
    }
  }
}
const INGEN: D[] = [];
const startet = new Set<string>();
function forste(n: string) {
  if (n === 'tilganger') Promise.all(TILGANGER.map(async (id) => { const v = await be('tilgang', { hva: id }).catch(() => ''); return { id, status: v === 'gitt' ? 'ja' : v === 'nei' ? 'nei' : 'spor' }; })).then((data) => sett(n, { status: 'klar', data }));
  if (n === 'stemmer') be('valglister').then((v) => sett(n, { status: 'klar', data: v.stemmer ?? [] })).catch(() => sett(n, { status: 'mangler' }));
  if (n === 'lyd') sett(n, { status: 'henter' });
  if (n === 'tast') si({ type: 'tast', paa: true });
  if (n.startsWith('musikk.')) spotifyMer();
  if (n === 'ki.status') kiStatus();
  if (n === 'gjory' || n.startsWith('gjory.')) gjoryen();
  if (n === 'stovsugerkart') app('hus.bilde', { navn: 'stovsugerkart' }).then((r: D) => sett(n, r.ok && r.adresse ? { status: 'klar', data: r.adresse } : { status: 'mangler' })).catch(() => sett(n, { status: 'mangler' }));
  if (n === 'hus.strom' || n === 'hus.tidsplan') husMer();
  if (n === 'reise' || n === 'strompris') uteMer([n]);
}

/** Kalles én gang når appen starter */
let ber: string[] = [], venterPaa: ReturnType<typeof setTimeout> | undefined, abonnert = '';
function bruk() {
  const ny = ber.filter((n) => n && !n.startsWith('§')).sort();
  if (ny.join('\n') === onsket.join('\n')) return;
  onsket = ny;
  // Bare det flisene på veggen trenger nå, hentes
  const kilder = [...new Set(onsket.filter((n) => !LOKALE.has(n) && !n.startsWith('lager.')).flatMap((n) => (n === 'helse' ? HELSE.map((x) => 'helse.' + x) : SATT[n] ? SATT[n].av : [AVLEDET[n] ?? n])))].sort();
  if (kilder.join('\n') !== abonnert) { abonnert = kilder.join('\n'); si({ type: 'abonner', kilder }); }
  for (const n of startet) if (!onsket.includes(n)) { startet.delete(n); if (n === 'tast') si({ type: 'tast', paa: false }); }
  lokale();
  for (const n of onsket) { if (AVLEDET[n]) avled(n); if (SATT[n]) settSammen(SATT[n].av[0]); if (!startet.has(n)) { startet.add(n); forste(n); } }
}
let brukere = 0, stopp: (() => void) | null = null;
export function koble() {
  if (brukere++ === 0) stopp = begynn();
  return () => { if (--brukere === 0) { stopp?.(); stopp = null; } };
}
function begynn() {
  settTilpass((navn, k) => {
    if (navn === 'hus' && Array.isArray(k.data)) { const data = (k.data as D[]).map((x) => (x.slag === 'bil' ? bilform(x) : x)); settHus(data); k = { ...k, data }; }
    // Andres kalendere skal aldri se ut som hans
    if ((navn === 'kalender' || navn === 'kalendere') && Array.isArray(k.data)) { raaKal[navn] = k; k = { ...k, data: bareMine(navn, k.data as D[], les().rader[P + 'kalender.mine']) }; }
    naa[navn] = k;
    queueMicrotask(() => { for (const [n, fra] of Object.entries(AVLEDET)) if (fra === navn && onsket.includes(n)) avled(n); if (navn.startsWith('helse.') && onsket.includes('helse')) helsen(); settSammen(navn); });
    return k;
  });
  settHarKall(harKall);
  settHarKilde(harKilden);
  // `iShow`: ett av mange små skift i et lysshow. Showet har sin egen linje, så disse føres og lagres aldri.
  settUtforer(async (h, d) => { const { iShow, ...data } = d as D, k = await utforAlt(h, data); if (!iShow) gjort(h, k); return k; });
  settOnsker((navn) => {
    ber = navn;
    // Flisene slutter og begynner å be om det samme hver gang de tegnes. Bare det som er igjen etterpå, teller.
    venterPaa ??= setTimeout(() => { venterPaa = undefined; bruk(); }, 0);
  });
  let sist = 0;
  const av = [
    hor('lyd', (l: number[]) => { const t = Date.now(); if (t - sist < 45 || !onsket.includes('lyd')) return; sist = t; sett('lyd', { status: 'klar', data: { niva: l[0], slag: l[1] === 1, band: l.slice(2) } }); }),
    hor('hendelse', (o) => { if (o.hva === 'tast') sett('tast', { status: 'klar', data: { nr: o.id, tid: Date.now() } }); }),
  ];
  const u = setInterval(() => { if (paaNett() && onsket.some((n) => n.startsWith('musikk.'))) spotifyMer(); }, 20000);
  const h = setInterval(() => { if (paaNett()) husMer(); }, 600000), g = setInterval(() => { if (paaNett()) gjoryen(); }, 60000);
  const tog = setInterval(() => { if (paaNett()) uteMer(['reise']); }, 120000), pris = setInterval(() => { if (paaNett()) uteMer(['strompris']); }, 1800000);
  return () => { clearInterval(u); clearInterval(h); clearInterval(g); clearInterval(tog); clearInterval(pris); av.forEach((f) => f()); };
}
/** Kalenderen er endret i Almanakk, Brev eller av Claude: databasen skriver raden «kalender.endret», som kommer hit med en gang
 *  (Tor 29.12.2026: «live-live med push»). To ganger: en henting som alt var i gang, kan ha startet før endringen. */
/** Slik de kom fra appen, så de kan velges på nytt når lista over hans egne endres */
const raaKal: Record<string, any> = {};
let mineFra: unknown;
function mineEndret() {
  const m = JSON.stringify(les().rader[P + 'kalender.mine']);
  if (m === mineFra) return;
  mineFra = m;
  for (const [n, k] of Object.entries(raaKal)) sett(n, k);
}
let kalenderFra: unknown = null, igjenKal: ReturnType<typeof setTimeout> | undefined;
function kalenderEndret() {
  if (!les().klar) return;
  const v = les().rader[P + 'kalender.endret'];
  if (v === kalenderFra) return;
  const forste = kalenderFra === null;
  kalenderFra = v;
  if (forste) return;
  const hentKal = () => { be('oppdater', { hva: 'kalender' }).catch(() => {}); };
  hentKal(); clearTimeout(igjenKal); igjenKal = setTimeout(hentKal, 5000);
}
/** Tegnes øverst i treet, så lageret og innstillingene følger tilstanden */
let kallFra: unknown;
export function useKobling() {
  useTilstand();
  // Kjenner appen nye handlinger, kommer knappene fram
  queueMicrotask(() => { lokale(); mineEndret(); kalenderEndret(); const k = les().kall; if (k !== kallFra) { kallFra = k; settHarKall(harKall); } });
}
