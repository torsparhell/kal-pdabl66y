import { type Flis, fliser as broFliser, husk, innhold, lagreFliser as broLagre, lagreInnhold, les, nyId, si, slettInnhold } from '../bro';
import { utfor } from '../fliser/data';
import { hoytidstema, tema, type TemaId, temaFarge, temaStil } from '../tema/temaer';
import { type Stil, VANLIG } from '../tema/stil';
import { boble } from './butikk';
import { finnType, tegnesHer } from './katalog';
import { alle, hent, lagButikk, skriv } from './lager';
import { medStr, pakk, settOpp, storste } from './plass';
import { veggvalg } from './veggvalg';

// Hele veggen: utseende, midlertidige oppsett, lagrede vegger, historikk, stemninger og profiler.
// Midlertidige oppsett ligger oppå veggen (raden «vis.<vegg>») og rører aldri det han har satt opp selv.

export const veggId = () => les().vegg ?? 'gang';
export const veggNavn = (id = veggId()) => les().vegger?.find((v) => v.id === id)?.navn ?? (id === 'gang' ? 'Gang' : 'Veggen');

// ---------- Profiler ----------
/** «Oss» og «Gjest» finnes bare her. Appen vet om Tor og Elisabeth. */
export type Profil = 'Tor' | 'Elisabeth' | 'Oss' | 'Gjest';
export const PROFILER: { id: Profil; ikon: string; farge: string; under: string }[] = [
  { id: 'Tor', ikon: 'mountain.2.fill', farge: '#1C4E80', under: 'Alle flisene' },
  { id: 'Elisabeth', ikon: 'moon.stars.fill', farge: '#7A2B5C', under: 'Felles fliser og hennes egne' },
  { id: 'Oss', ikon: 'heart.fill', farge: '#1F7A4D', under: 'Bare det dere deler' },
  { id: 'Gjest', ikon: 'hand.wave.fill', farge: '#B06A00', under: 'Det en gjest trenger' },
];
const egen = lagButikk<Profil | ''>('');
export const useEgenProfil = egen.bruk;
export function profil(): Profil {
  const e = egen.les() || les().husk.visProfil;
  return e === 'Oss' || e === 'Gjest' ? e : les().profil === 'Elisabeth' ? 'Elisabeth' : 'Tor';
}
export function velgProfil(p: Profil) {
  const rn = p === 'Oss' || p === 'Gjest' ? p : '';
  egen.sett(rn); husk('visProfil', rn);
  if (!rn && les().profil !== p) si({ type: 'profil', id: p });
}
export const profilnavn = (p: Profil) => (p === 'Gjest' ? hent<string>('gjestenavn', '') || 'Gjest' : p);

// ---------- Utseende ----------
export type Bak = { slag: 'tema' | 'himmel' | 'aarstid' | 'bilde' | 'album' | 'flyt' | 'omslag'; bilde?: string; album?: string };
export type Overgang = { slag?: string; fart?: number; sprett?: number; rekke?: string };
export type VeggStil = {
  tema?: TemaId; hoytider?: boolean; bak?: Bak; glass?: boolean; hjorne?: number; luft?: number; skrift?: string; skala?: number;
  overgang?: Overgang; feiring?: string; hilsen?: string; feirer?: Record<string, boolean>;
};
const stilrad = (p: string = profil()) => `stil.${veggId()}.${p}`;
export const egenStil = (p?: string): VeggStil => hent<VeggStil>(stilrad(p), {});
/** Det veggen viser nå: midlertidig oppsett foran høytid foran eget valg */
export function visStil(d = new Date()): VeggStil & { tema: TemaId } {
  const e = egenStil(), o = visning()?.stil, h = e.hoytider ? hoytidstema(d) : null;
  return { ...e, ...(h ? { tema: h } : {}), ...o, tema: o?.tema ?? h ?? e.tema ?? 'vanlig' };
}
export function settStil(endring: Partial<VeggStil>, tekst?: string, p: string = profil()) {
  const rad = stilrad(p), for_ = hent<VeggStil>(rad, {});
  skriv(rad, { ...for_, ...endring });
  if (tekst) boble(tekst, () => skriv(rad, for_));
}

/** Valgene bak blyanten gir fargen, skriften, navnet og symbolet for én flis */
export function flisStil(type: string, valg: Record<string, unknown>, v: VeggStil & { tema: TemaId } = visStil()): Stil {
  const t = tema(v.tema), T = finnType(type), s = temaStil(t, v);
  const eget = (id: string) => T?.valg.some((x) => x.id === id);
  return {
    ...VANLIG, ...s,
    farge: typeof valg.farge === 'string' && valg.farge ? valg.farge : temaFarge(t, type, T?.kategori),
    skala: s.skala * (valg.skrift === 'liten' ? 0.88 : valg.skrift === 'stor' ? 1.16 : 1),
    navn: typeof valg.navn === 'string' && valg.navn.trim() && !eget('navn') ? valg.navn.trim() : undefined,
    ikon: typeof valg.symbol === 'string' && valg.symbol ? valg.symbol : undefined,
  };
}

// ---------- Midlertidig oppsett ----------
export type Visning = {
  navn: string; ikon: string; fliser?: Flis[]; stil?: Partial<VeggStil>;
  /** Går tilbake av seg selv */
  til?: number;
  /** Hvem som satte den på: «stemning:film», «regel:abc», «prov», «besok» */
  fra: string;
  /** Flisa som står stor */
  stor?: string;
};
const visrad = (v = veggId()) => `vis.${v}`;
export function visning(naa = Date.now()): Visning | null { const v = hent<Visning | null>(visrad(), null); return v && (!v.til || v.til > naa) ? v : null; }
export function settVisning(v: Visning | null, vegg = veggId()) { skriv(visrad(vegg), v); }
/** Viser noe midlertidig. Angre går til det som sto der. */
export function vis(v: Visning, tekst: string, ogsaa?: () => void) {
  const for_ = visning();
  settVisning(v);
  boble(tekst, () => { settVisning(for_); ogsaa?.(); });
}
export function tilbake() {
  const v = visning();
  if (!v) return;
  settVisning(null);
  boble('Veggen er som før', () => settVisning(v));
}
/** Gjør det midlertidige til hans vegg. Den gamle ligger i historikken. */
export function behold() {
  const v = visning();
  if (!v) return;
  const f = fliserUten(), s = egenStil(), rad = stilrad(), { naer } = les(), p = profil(), vegg = les().vegg;
  settVisning(null);
  if (v.fliser) lagreFliser(v.fliser);
  if (v.stil) skriv(rad, { ...s, ...v.stil });
  boble(`${v.navn} er veggen din nå`, () => { if (v.fliser) broLagre(f, naer, p, vegg); skriv(rad, s); settVisning(v); });
}

// ---------- Flisene ----------
/** Hvem en flis er for. Valget bak blyanten går foran flisas standard. */
export function forHvem(type: string, valg: Record<string, unknown>, p: Profil = profil()): boolean {
  const T = finnType(type), kunTor = T ? T.kunTor : les().typer.find((x) => x.type === type)?.kunTor;
  // Flisene Swift tegner: appen passer selv på at Elisabeth ikke får Tors
  const h = T && tegnesHer(type) && typeof valg.hvem === 'string' && valg.hvem ? valg.hvem : kunTor ? 'Tor' : 'alle';
  if (h === 'alle') return true;
  if (h === 'begge') return p !== 'Gjest';
  return h === p;
}
const lov = (f: Flis[]) => f.filter((x) => forHvem(x.type, valgFor(x)));
/** Det han har satt opp, uten det midlertidige */
export function fliserUten(naer = les().naer): Flis[] {
  const p = profil();
  if (p === 'Oss' || p === 'Gjest') return lov(hent<Flis[] | null>(`vegg.${veggId()}.${p}.borte`, null) ?? fraMal(p === 'Gjest' ? 'gjester' : 'oss'));
  return broFliser(naer);
}
export function fliser(naer = les().naer): Flis[] { const v = visning()?.fliser; return lov(v && naer === les().naer ? v : fliserUten(naer)); }
export function lagreFliser(f: Flis[], naer = les().naer, p: string = profil(), vegg = les().vegg) {
  const v = visning(), her = naer === les().naer && p === profil() && vegg === les().vegg;
  if (v?.fliser && her) { settVisning({ ...v, fliser: f }); return; }
  loggfor(fliserUten(naer), vegg, p, naer);
  if (p === 'Oss' || p === 'Gjest') skriv(`vegg.${vegg ?? 'gang'}.${p}.borte`, f); else broLagre(f, naer, p, vegg);
}

// ---------- Valgene til hver flis ----------
/** Flisene som har typen som id, ville delt valg på alle veggene. De får en egen rad for hver vegg og profil. */
const valgId = (f: Flis) => (f.id === f.type ? `${f.type}@${veggId()}.${profil()}` : f.id);
const minStd = (type: string) => hent<Record<string, unknown>>(`minstd.${type}`, {});
export function valgFor(f: Flis): Record<string, unknown> { return { ...minStd(f.type), ...((innhold(valgId(f)) as object | undefined) ?? hent<object>('innhold.' + valgId(f), {})) }; }
const skrivValg = (id: string, type: string, e: Record<string, unknown>) => {
  // Alt går gjennom lagreInnhold, så endringer fra to skjermer slås sammen av appen
  lagreInnhold(id, { type, ...e } as never);
};
/** Det som er innhold, ikke utseende: skal aldri smitte til andre fliser */
const INNHOLD = new Set(['type', 'rader', 'tekst', 'dato', 'slutt', 'igjen', 'lengde', 'nett', 'passord', 'punkter', 'bilde', 'navn', 'fliser', 'vist']);
export function settValg(f: Flis, endring: Record<string, unknown>, tekst?: string) {
  const for_ = valgFor(f), gamle = Object.fromEntries(Object.keys(endring).map((k) => [k, for_[k] ?? null]));
  const maal = [valgId(f)];
  if ((endring.lik ?? for_.lik) === 'alle') {
    for (const [k, v] of alle<Flis[]>('vegg.')) if (Array.isArray(v)) for (const g of v) {
      const [vegg, p] = k.split('.'), id = g.id === g.type ? `${g.type}@${vegg}.${p}` : g.id;
      if (g.type === f.type && !maal.includes(id)) maal.push(id);
    }
  }
  const skrivAlle = (e: Record<string, unknown>) => maal.forEach((id, i) => { const d = i ? Object.fromEntries(Object.entries(e).filter(([k]) => !INNHOLD.has(k))) : e; if (Object.keys(d).length) skrivValg(id, f.type, d); });
  skrivAlle(endring);
  if (tekst) boble(tekst, () => skrivAlle(gamle));
  return () => skrivAlle(gamle);
}
export function lagreMinStandard(f: Flis) {
  const for_ = minStd(f.type), v = Object.fromEntries(Object.entries(valgFor(f)).filter(([k, x]) => !INNHOLD.has(k) && x != null));
  skriv(`minstd.${f.type}`, v);
  boble('Nye fliser starter slik', () => skriv(`minstd.${f.type}`, for_));
}
export function tilbakestill(f: Flis) {
  const for_ = valgFor(f), nuller = Object.fromEntries(Object.keys(for_).filter((k) => !INNHOLD.has(k)).map((k) => [k, null]));
  skriv(`minstd.${f.type}`, null);
  skrivValg(valgId(f), f.type, nuller);
  boble('Flisa er som ny', () => skrivValg(valgId(f), f.type, for_));
}

// ---------- Vises den nå? ----------
/** Bare bestemte tider og dager. En tid som går over midnatt, hører til dagen den startet. */
export function iTid(valg: Record<string, unknown>, d: Date): boolean {
  const dager = valg.visDager as number[] | undefined, fra = valg.visFra as number | undefined, til = valg.visTil as number | undefined;
  const t = d.getHours() + d.getMinutes() / 60, over = fra != null && til != null && fra > til;
  if (fra != null && til != null && fra !== til && !(over ? t >= fra || t < til : t >= fra && t < til)) return false;
  if (!dager?.length) return true;
  const ukedag = (d.getDay() + 6) % 7;
  return dager.includes(over && t < til! ? (ukedag + 6) % 7 : ukedag);
}
/** Flisene som skal stå på veggen nå. I Rediger vises alle. `tomme`: id-ene til flisene som er tomme. */
export function synlige(f: Flis[], naa: number, tomme: Set<string>, rediger: boolean): Flis[] {
  if (rediger) return f;
  const ut = f.filter((x) => { const v = valgFor(x); return iTid(v, new Date(naa)) && !(v.tom === 'skjul' && tomme.has(x.id)); });
  return veggvalg().pakk && ut.length < f.length ? pakk(ut) : ut;
}

// ---------- Legge til, ta bort, bunker ----------
export type Bort = { id: string; type: string; b: number; h: number; tid: number };
export const tattBort = () => hent<Bort[]>('tattbort', []);
export function leggTil(type: string, b: number, h: number, valg: Record<string, unknown>, hit?: { x: number; y: number; b: number; h: number } | null, brukId?: string): string | null {
  const for_ = fliser(), { naer, vegg } = les(), p = profil(), id = brukId ?? (tegnesHer(type) ? nyId() : type);
  if (for_.some((f) => f.id === id)) return null;
  const etter = hit ? [...for_, { id, type, ...hit }] : medStr(for_, { id, type, x: 0, y: 0, b, h });
  if (!etter) return null;
  if (Object.keys(valg).length || !brukId) skrivValg(id === type ? `${type}@${veggId()}.${p}` : id, type, valg);
  lagreFliser(etter);
  if (brukId) skriv('tattbort', tattBort().filter((x) => x.id !== brukId));
  boble(`${finnType(type)?.navn ?? 'Flisa'} er lagt til`, () => lagreFliser(for_, naer, p, vegg));
  return id;
}
export function taBort(f: Flis) {
  const for_ = fliser(), borte = tattBort(), { naer, vegg } = les(), p = profil();
  lagreFliser(for_.filter((a) => a.id !== f.id));
  if (tegnesHer(f.type)) skriv('tattbort', [{ id: f.id, type: f.type, b: f.b, h: f.h, tid: Date.now() }, ...borte.filter((x) => x.id !== f.id)].slice(0, 40));
  const navn = (valgFor(f).navn as string) || finnType(f.type)?.navn || les().typer.find((x) => x.type === f.type)?.navn || 'Flisa';
  boble(`${navn} er tatt bort`, () => { lagreFliser(for_, naer, p, vegg); skriv('tattbort', borte); });
}
export function slettForGodt(b: Bort) {
  const for_ = tattBort(), i = innhold(b.id) ?? hent<object | null>('innhold.' + b.id, null);
  skriv('tattbort', for_.filter((x) => x.id !== b.id));
  slettInnhold(b.id);
  boble('Slettet', () => { skriv('tattbort', for_); if (i) skriv('innhold.' + b.id, i); });
}
/** Legger flis `a` inn i `til`. Er `til` en bunke, blir den med der. */
export function lagBunke(a: Flis, til: Flis) {
  const for_ = fliser(), { naer, vegg } = les(), p = profil();
  const fra = (f: Flis) => (f.type === 'bunke' ? (valgFor(f).fliser as Flis[] ?? []) : [f]);
  const barn = [...fra(til), ...fra(a)], id = nyId();
  skrivValg(id, 'bunke', { fliser: barn, vist: 0 });
  lagreFliser([...for_.filter((f) => f.id !== a.id && f.id !== til.id), { id, type: 'bunke', x: til.x, y: til.y, b: til.b, h: til.h }]);
  boble('Flisene ligger i en bunke', () => lagreFliser(for_, naer, p, vegg));
}
export function delBunke(f: Flis) {
  const for_ = fliser(), { naer, vegg } = les(), p = profil(), barn = (valgFor(f).fliser as Flis[]) ?? [];
  let ut = for_.filter((x) => x.id !== f.id);
  for (const b of barn) { const s = storste(ut, b.b, b.h); const n = s && medStr(ut, { ...b, x: 0, y: 0, ...s }); if (!n) { boble('Ikke plass til alle. Ta bort en flis først'); return; } ut = n; }
  lagreFliser(ut);
  boble('Bunken er delt', () => lagreFliser(for_, naer, p, vegg));
}
/** Kopi med alle valg på en annen vegg. Den har sine egne valg etterpå. */
export function kopierTil(f: Flis, vegg: string): boolean {
  const p = profil(), nokkel = `vegg.${vegg}.${p}.${p === 'Tor' && les().naer ? 'naer' : 'borte'}`, for_ = hent<Flis[]>(nokkel, []);
  const s = storste(for_, f.b, f.h), id = nyId(), etter = s && medStr(for_, { ...f, id, x: 0, y: 0, ...s });
  if (!etter) { boble(`${veggNavn(vegg)} er full`); return false; }
  const { type: _, ...v } = valgFor(f);
  skrivValg(id, f.type, v);
  skriv(nokkel, etter);
  boble(`Lagt på ${veggNavn(vegg)}`, () => skriv(nokkel, for_));
  return true;
}
/** Viser flisa stor på en annen vegg nå, i ti minutter */
export function visPaa(f: Flis, vegg: string) {
  const rad = visrad(vegg), for_ = hent<Visning | null>(rad, null), id = 'send-' + f.id;
  const { type: _, ...v } = valgFor(f);
  skrivValg(id, f.type, v);
  settVisning({ navn: (v.navn as string) || finnType(f.type)?.navn || 'Flisa', ikon: finnType(f.type)?.ikon ?? 'square.grid.2x2', fliser: [{ ...f, id, x: 0, y: 0, b: 3, h: 4 }], stor: id, til: Date.now() + 600000, fra: 'sendt' }, vegg);
  boble(`Vises på ${veggNavn(vegg)} i ti minutter`, () => settVisning(for_, vegg));
}

// ---------- Historikk og lagrede vegger ----------
export type Historie = { tid: number; fliser: Flis[] };
const histrad = (vegg: string | null | undefined = les().vegg, p: string = profil(), naer = les().naer) => `hist.${vegg ?? 'gang'}.${p}.${p === 'Tor' && naer ? 'naer' : 'borte'}`;
export const historikk = () => hent<Historie[]>(histrad(), []);
/** Ett bilde per økt på fem minutter, og ett per dag bakover i to uker */
function loggfor(f: Flis[], vegg: string | null | undefined, p: string, naer: boolean) {
  const rad = histrad(vegg, p, naer), h = hent<Historie[]>(rad, []), naa = Date.now();
  if (!f.length || (h[0] && naa - h[0].tid < 300000)) return;
  if (h[0] && JSON.stringify(h[0].fliser) === JSON.stringify(f)) return;
  const dager = new Set<string>();
  skriv(rad, [{ tid: naa, fliser: f }, ...h].filter((x, i) => { const d = new Date(x.tid).toDateString(); if (i < 6) { dager.add(d); return true; } if (dager.has(d) || naa - x.tid > 14 * 86400000) return false; dager.add(d); return true; }));
}
export type Lagret = { navn: string; ikon: string; fliser: Flis[]; stil?: Partial<VeggStil>; tid: number };
export const lagrede = () => alle<Lagret>('lagret.').filter(([, v]) => Array.isArray(v?.fliser)).sort((a, b) => b[1].tid - a[1].tid);
export function lagreVegg(navn: string) {
  const id = nyId(), { tema: t, bak, glass } = visStil();
  skriv('lagret.' + id, { navn, ikon: 'bookmark.fill', fliser: fliser(), stil: { tema: t, bak, glass }, tid: Date.now() } satisfies Lagret);
  boble(`${navn} er lagret`, () => skriv('lagret.' + id, null));
}
export const endreLagret = (id: string, e: Partial<Lagret>) => skriv('lagret.' + id, { ...hent<Lagret | null>('lagret.' + id, null), ...e });
export function slettLagret(id: string) { const for_ = hent<Lagret | null>('lagret.' + id, null); skriv('lagret.' + id, null); boble(`${for_?.navn ?? 'Veggen'} er slettet`, () => skriv('lagret.' + id, for_)); }
/** «I ett døgn»: går tilbake av seg selv */
export const prov = (l: { navn: string; ikon?: string; fliser?: Flis[]; stil?: Partial<VeggStil> }, timer = 24) =>
  vis({ navn: l.navn, ikon: l.ikon ?? 'bookmark.fill', fliser: l.fliser, stil: l.stil, til: Date.now() + timer * 3600000, fra: 'prov' }, `${l.navn} ${timer === 24 ? 'i ett døgn' : `i ${timer} timer`}, så tilbake`);

// ---------- Ferdige oppsett ----------
/** Hver plass har flere ønsker: den første som finnes i katalogen, brukes */
type Onske = [typer: string[], b: number, h: number];
export type Mal = { id: string; navn: string; ikon: string; farge: string; under: string; fliser: Onske[] };
export const MALER: Mal[] = [];
export function settMaler(m: Mal[]) { MALER.splice(0, MALER.length, ...m); }
export function fraMal(id: string): Flis[] {
  const m = MALER.find((x) => x.id === id);
  if (!m) return [];
  const brukt = new Set<string>(), onsker: Flis[] = [];
  for (const [typer, b, h] of m.fliser) {
    const type = typer.find((t) => !brukt.has(t) && (finnType(t) || les().typer.some((x) => x.type === t)));
    if (!type) continue;
    brukt.add(type);
    // Fast id i malene, så valgene i en stemning huskes til neste gang
    onsker.push({ id: tegnesHer(type) ? `mal-${id}-${type}` : type, type, x: 0, y: 0, b, h });
  }
  return settOpp(onsker);
}

// ---------- Stemninger ----------
export type Stemning = {
  id: string; navn: string; ikon: string; farge: string; under: string;
  /** Oppsettet: id i MALER, «lagret:<id>» eller tomt (samme fliser) */
  oppsett?: string; stil?: Partial<VeggStil>;
  /** Lys i prosent. 0 = av, null = rør ikke */
  lys?: number | null; varmt?: boolean;
  musikk?: { gjor: 'spill' | 'pause'; liste?: string; volum?: number } | null;
  skjerm?: number | null; stille?: boolean;
};
export const STEMNINGER: Stemning[] = [
  { id: 'hverdag', navn: 'Hverdag', ikon: 'house.fill', farge: '#1C4E80', under: 'Din vanlige vegg', lys: null, musikk: null, skjerm: null },
  { id: 'morgen', navn: 'Morgen', ikon: 'sunrise.fill', farge: '#A85A14', under: 'Været, dagen og det du må ha med', oppsett: 'morgen', stil: { bak: { slag: 'himmel' } }, lys: 60, musikk: null },
  { id: 'sen', navn: 'Sen vakt', ikon: 'moon.fill', farge: '#3B3A78', under: 'Vakta stort og alt annet stille', oppsett: 'sen', lys: 20, varmt: true, musikk: { gjor: 'pause' }, skjerm: 40, stille: true },
  { id: 'film', navn: 'Film', ikon: 'film.fill', farge: '#3A3A3C', under: 'Mørkt og rolig', oppsett: 'film', stil: { bak: { slag: 'flyt' } }, lys: 8, varmt: true, musikk: { gjor: 'pause' }, skjerm: 20, stille: true },
  { id: 'gjester', navn: 'Gjester', ikon: 'person.2.fill', farge: '#8E2F63', under: 'Velkommen, nettet og musikk', oppsett: 'gjester', lys: 70, varmt: true, musikk: { gjor: 'spill', volum: 25 } },
  { id: 'fest', navn: 'Fest', ikon: 'party.popper.fill', farge: '#A8432A', under: 'Musikk og farger', oppsett: 'fest', stil: { bak: { slag: 'omslag' }, glass: true }, lys: 50, musikk: { gjor: 'spill', volum: 45 } },
  { id: 'ferie', navn: 'Ferie', ikon: 'airplane', farge: '#0F6E6E', under: 'Uten jobb og post', oppsett: 'ferie', stil: { bak: { slag: 'aarstid' } }, lys: null, musikk: null },
  { id: 'bortreist', navn: 'Bortreist', ikon: 'suitcase.fill', farge: '#5E5040', under: 'Lyset av og skjermen mørk', oppsett: 'bortreist', lys: 0, musikk: { gjor: 'pause' }, skjerm: 10, stille: true },
];
export const stemninger = (): Stemning[] => { const e = hent<Record<string, Partial<Stemning>>>('stemninger', {}); return STEMNINGER.map((s) => ({ ...s, ...e[s.id] })); };
export function endreStemning(id: string, endring: Partial<Stemning>) { const e = hent<Record<string, object>>('stemninger', {}); skriv('stemninger', { ...e, [id]: { ...e[id], ...endring } }); }
export const stemningNaa = () => { const f = visning()?.fra; return f?.startsWith('stemning:') ? f.slice(9) : 'hverdag'; };
export const oppsettFliser = (o?: string): Flis[] | undefined => { if (!o) return undefined; const f = o.startsWith('lagret:') ? hent<Lagret | null>('lagret.' + o.slice(7), null)?.fliser : fraMal(o); return f?.length ? f : undefined; };

/** Veggen, lyset og musikken skifter sammen. Angre setter alt tilbake. */
export async function kjorStemning(id: string, stille?: boolean): Promise<() => void> {
  const s = stemninger().find((x) => x.id === id), for_ = visning();
  if (!s) return () => {};
  settVisning(id === 'hverdag' ? null : { navn: s.navn, ikon: s.ikon, fliser: oppsettFliser(s.oppsett), stil: s.stil, fra: 'stemning:' + id });
  const angrer: (() => void)[] = [() => settVisning(for_)];
  const alt = () => { while (angrer.length) angrer.pop()!(); };
  if (!stille) boble(s.navn, alt);
  if (s.skjerm != null) { si({ type: 'lysstyrke', v: Math.max(0.05, s.skjerm / 100) }); angrer.push(() => si({ type: 'lysstyrke', v: 1 })); }
  else if (for_?.fra.startsWith('stemning:')) si({ type: 'lysstyrke', v: 1 });
  const svar = await Promise.all([
    s.lys == null ? null : utfor('hus.lysnivaa', { prosent: s.lys, varmt: !!s.varmt }),
    s.musikk ? utfor(s.musikk.gjor === 'pause' ? 'musikk.pause' : 'musikk.spill', { liste: s.musikk.liste, volum: s.musikk.volum }) : null,
  ]);
  svar.forEach((k) => k?.angre && angrer.push(k.angre));
  if (!stille && svar.some((k) => k && !k.ok)) boble(`${s.navn}: ${[svar[0] && !svar[0].ok ? 'lyset' : '', svar[1] && !svar[1].ok ? 'musikken' : ''].filter(Boolean).join(' og ')} svarte ikke`, alt);
  return alt;
}
