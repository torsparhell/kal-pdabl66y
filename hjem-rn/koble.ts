import { gjoryHandling, hentGjory } from './koble-gjory';
import { alleInnhold, be, hor, lagreRad, husk, les, P, settTilpass, si, slettRad, useTilstand } from './bro';
import { type Kilde, type Kvittering, settKilde, settOnsker, settUtforer } from './fliser/data';
import { husHandling, paaNett, settHus } from './koble-hus';

// Koblingen mellom flisene (navnene i fliser/data.ts og KILDER-*.md) og det appen kan (RNBroMer.swift). Alt her kan endres
// over nett. Appen har få, faste byggesteiner; navn, former og nye kilder settes sammen her.

type D = Record<string, any>;
const s = (v: unknown) => (typeof v === 'string' ? v : '');
let onsket: string[] = [];
/** Det siste vi vet om hver kilde */
const naa: Record<string, Kilde<unknown>> = {};
function sett(navn: string, k: Kilde<unknown>) { naa[navn] = k; settKilde(navn, k); }

// ---------- Handlinger ----------
/** Kjører en handling i appen. «angre» i svaret er en ny handling. */
async function app(handling: string, data: D = {}): Promise<Kvittering> {
  const { angre, ...r } = ((await be('utfor', { handling, data }, 60000)) ?? {}) as D;
  if (!r.ok) return { ok: false, feil: r.feil ?? 'Det gikk ikke' };
  return { ...r, ok: true, ...(angre ? { angre: () => { app(angre.handling, angre.data).catch(() => {}); } } : {}) };
}
const ok = async (p: Promise<unknown>): Promise<Kvittering> => { await p; return { ok: true }; };
const melding = (o: D): Kvittering => { si(o); return { ok: true }; };
const spotify = (metode: string, sti: string, sporring: Record<string, string> = {}, kropp?: unknown) => app('spotify.api', { metode, sti, sporring, ...(kropp ? { kropp } : {}) });
const spiller = () => !!(naa.musikk?.data as D | undefined)?.spiller;

/** Samme handling, et annet navn i appen */
const SAMME: Record<string, string> = {
  'kalender.aapne': 'hendelse.vis', 'kalender.rediger': 'hendelse.rediger', 'kalender.dupliser': 'hendelse.dupliser', 'kalender.del': 'hendelse.del', 'kalender.slett': 'hendelse.slett', 'kalender.flyttDagEtter': 'hendelse.flyttDagEtter', 'kalender.hentMaaned': 'hendelse.hentMaaned',
  'post.aapne': 'post.apne', 'brev.aapne': 'post.apne', 'handleliste.kryss': 'handle.kryss', 'huskeliste.kryss': 'huske.kryss', 'bilder.hjerte': 'bilde.hjerte', 'beskjed.ny': 'beskjed.send', 'beskjeder.ny': 'beskjed.send',
  'musikk.pause': 'spotify.pause', 'musikk.neste': 'spotify.neste', 'musikk.forrige': 'spotify.forrige', 'musikk.loggInn': 'spotify.loggInn', 'musikk.loggUt': 'spotify.loggUt', 'bilder.velg': 'bilder.velg',
};
/** Bilen: navnet i flisa → kommandoen i appen */
const BIL: Record<string, (d: D) => string> = {
  'bil.varme': (d) => (d.paa === false ? 'klimaAv' : 'klimaPaa'), 'hus.bil': (d) => (d.paa === false ? 'klimaAv' : 'klimaPaa'), 'bil.laas': () => 'laas', 'bil.laasOpp': () => 'laasOpp', 'bil.bagasjerom': () => 'bagasje', 'bil.frunk': () => 'frunk',
  'bil.ladeport': (d) => (d.aapne === false ? 'ladeportIgjen' : 'ladeport'), 'bil.vinduer': (d) => (d.aapne === false ? 'vinduerIgjen' : 'vinduer'),
};
let mikrofoner = 0;

const EGNE: Record<string, (d: D) => Promise<Kvittering> | Kvittering> = {
  'lager.sett': (d) => {
    const id = 'lager.' + s(d.navn), for_ = les().rader[P + id];
    if (!/^[a-z0-9.-]{1,60}$/i.test(s(d.navn))) return { ok: false, feil: 'Ugyldig navn' };
    lagreRad(id, d.verdi);
    lokale();
    return { ok: true, angre: () => { if (for_ === undefined) slettRad(id); else lagreRad(id, for_); lokale(); } };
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
  'app.aapne': (d) => ok(be('aapneApp', { app: d.app, ...(d.maal ? { maal: d.maal } : {}) })),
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
  'tilgang.be': (d) => ok(be('beOmTilgang', { hva: d.id }, 0)), 'tilgang.aapne': () => ok(be('aapneSide', { navn: 'tilganger' })),
};

async function utforAlt(handling: string, data: D): Promise<Kvittering> {
  if (EGNE[handling]) return EGNE[handling](data);
  if (BIL[handling]) { const r = (await app('bil', { handling: BIL[handling](data) })) as Kvittering & { svar?: string }; return r.ok && r.svar === 'Svarer ikke' ? { ok: false, feil: 'Bilen svarer ikke' } : r; }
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
const LOKALE = new Set(['profiler', 'innstillinger', 'broen', 'gjestenett', 'kilder', 'tilganger', 'stemmer', 'lyder', 'lyd', 'lyd.av', 'tast', 'musikk.ko', 'musikk.hoyttalere', 'hus.strom', 'hus.tidsplan', 'gjory', 'gjory.rom', 'gjory.oppgaver', 'stovsugerkart', 'ki.status']);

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
  for (const n of x.kan ?? []) { if (n === 'laas') { k.add('laas'); k.add('laasOpp'); } else k.add(n === 'klimaPaa' ? 'varme' : n === 'bagasje' ? 'bagasjerom' : n); }
  return { ...x, attr: { ...a, ...(bagasje ? { bagasjerom: bagasje } : {}), ...(a.batteri != null ? { battery_level: a.batteri } : {}) }, kan: [...k] };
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
const startet = new Set<string>();
function forste(n: string) {
  if (n === 'tilganger') Promise.all(TILGANGER.map(async (id) => { const v = await be('tilgang', { hva: id }).catch(() => ''); return { id, status: v === 'gitt' ? 'ja' : v === 'nei' ? 'nei' : 'spor' }; })).then((data) => sett(n, { status: 'klar', data }));
  if (n === 'stemmer') be('valglister').then((v) => sett(n, { status: 'klar', data: v.stemmer ?? [] })).catch(() => sett(n, { status: 'mangler' }));
  if (n === 'lyder') sett(n, { status: 'klar', data: [] });
  if (n === 'lyd') sett(n, { status: 'henter' });
  if (n === 'tast') si({ type: 'tast', paa: true });
  if (n.startsWith('musikk.')) spotifyMer();
  if (n === 'ki.status') kiStatus();
  if (n === 'gjory' || n.startsWith('gjory.')) gjoryen();
  if (n === 'stovsugerkart') app('hus.bilde', { navn: 'stovsugerkart' }).then((r: D) => sett(n, r.ok && r.adresse ? { status: 'klar', data: r.adresse } : { status: 'mangler' })).catch(() => sett(n, { status: 'mangler' }));
  if (n === 'hus.strom' || n === 'hus.tidsplan') husMer();
}

/** Kalles én gang når appen starter */
export function koble() {
  settTilpass((navn, k) => {
    if (navn === 'hus' && Array.isArray(k.data)) { const data = (k.data as D[]).map((x) => (x.slag === 'bil' ? bilform(x) : x)); settHus(data); k = { ...k, data }; }
    naa[navn] = k;
    queueMicrotask(() => { for (const [n, fra] of Object.entries(AVLEDET)) if (fra === navn && onsket.includes(n)) avled(n); if (navn.startsWith('helse.') && onsket.includes('helse')) helsen(); });
    return k;
  });
  settUtforer((h, d) => utforAlt(h, d as D));
  settOnsker((navn) => {
    onsket = navn.filter((n) => n && !n.startsWith('§'));
    // Bare det flisene på veggen trenger nå, hentes
    si({ type: 'abonner', kilder: [...new Set(onsket.filter((n) => !LOKALE.has(n) && !n.startsWith('lager.')).flatMap((n) => (n === 'helse' ? HELSE.map((x) => 'helse.' + x) : [AVLEDET[n] ?? n])))].sort() });
    for (const n of startet) if (!onsket.includes(n)) { startet.delete(n); if (n === 'tast') si({ type: 'tast', paa: false }); }
    // Etter tegningen: flisene ber om kildene mens de tegnes
    queueMicrotask(() => { lokale(); for (const n of onsket) { if (AVLEDET[n]) avled(n); if (!startet.has(n)) { startet.add(n); forste(n); } } });
  });
  let sist = 0;
  const av = [
    hor('lyd', (l: number[]) => { const t = Date.now(); if (t - sist < 45 || !onsket.includes('lyd')) return; sist = t; sett('lyd', { status: 'klar', data: { niva: l[0], slag: l[1] === 1, band: l.slice(2) } }); }),
    hor('hendelse', (o) => { if (o.hva === 'tast') sett('tast', { status: 'klar', data: { nr: o.id, tid: Date.now() } }); }),
  ];
  const u = setInterval(() => { if (paaNett() && onsket.some((n) => n.startsWith('musikk.'))) spotifyMer(); }, 20000);
  const h = setInterval(() => { if (paaNett()) husMer(); }, 600000), g = setInterval(() => { if (paaNett()) gjoryen(); }, 60000);
  return () => { clearInterval(u); clearInterval(h); clearInterval(g); av.forEach((f) => f()); };
}
/** Tegnes øverst i treet, så lageret og innstillingene følger tilstanden */
export function useKobling() { useTilstand(); queueMicrotask(lokale); }
