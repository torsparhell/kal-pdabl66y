import { type Flis, les, lagreInnhold, nyId, slettInnhold } from '../bro';
import { boble } from '../meny/butikk';
import { finnType, startFor, tegnesHer } from '../meny/katalog';
import { alle, hent, skriv } from '../meny/lager';
import { profil, settValg, valgFor } from '../meny/vegg';
import type { Favoritt } from './favoritt';
import { husket } from './husket';
import { tillattFor } from './tilgang';
import type { Kladd, Opp } from './tilvegg';

// Kladdene ligger i radene «kladd.<id>», og valgene i «innhold.<id>» som for alle andre fliser. Derfor lagres alt med en gang, og en
// kladd som er begynt på telefonen, finnes også når appen har vært lukket eller telefonen var uten nett.

export const kladder = (): Kladd[] => alle<Kladd>('kladd.').map(([, k]) => k).filter((k) => k && k.av === profil() && finnType(k.type) && tillattFor(k.type)).sort((a, b) => b.tid - a.tid);
export const hentKladd = (id: string) => hent<Kladd | null>('kladd.' + id, null);
export const lagre = (k: Kladd) => skriv('kladd.' + k.id, { ...k, tid: Date.now() });
export function endre(id: string, e: Partial<Kladd>) { const k = hentKladd(id); if (k) lagre({ ...k, ...e }); }
export const somFlis = (k: Kladd): Flis => ({ id: k.id, type: k.type, x: 0, y: 0, b: k.b, h: k.h });

const minStd = (type: string) => hent<Record<string, unknown>>(`minstd.${type}`, {});
export const verdier = (k: Kladd) => valgFor(somFlis(k));
const avtrykk = (v: Record<string, unknown>) => JSON.stringify(Object.entries(v).filter(([k, x]) => k !== 'type' && k !== 'lik' && x != null).sort(([a], [b]) => a.localeCompare(b)));

export function ny(type: string, valg: Record<string, unknown> = {}): Kladd {
  const T = finnType(type), m = minStd(type), k: Kladd = { id: nyId(), type, b: T?.b ?? 1, h: T?.h ?? 2, tid: 0, av: profil() };
  // Valgene fra sist den ble byttet ut, men ikke når han velger noe ferdig
  settValg(somFlis(k), { ...Object.fromEntries(Object.entries(startFor(type)).filter(([x]) => m[x] == null)), ...(Object.keys(valg).length ? valg : husket(k.av, type)) });
  k.start = { b: k.b, h: k.h, valg: avtrykk(verdier(k)) };
  lagre(k);
  return k;
}
/** En kladd av en favoritt. Favoritten er en kopi, og står der den sto. */
export function fraFavoritt(f: Favoritt): Kladd {
  const k: Kladd = { id: nyId(), type: f.type, b: f.b, h: f.h, tid: 0, av: profil(), fav: f.id };
  settValg(somFlis(k), f.valg);
  k.start = { b: k.b, h: k.h, valg: avtrykk(verdier(k)) };
  lagre(k);
  return k;
}
/** Id-en til valgene. Fliser appen tegner, har typen som id og egne valg for hver vegg. */
export const valgrad = (f: Flis, vegg: string) => (f.id === f.type ? `${f.type}@${vegg}.${profil()}` : f.id);
export const verdierPaa = (f: Flis, vegg: string): Record<string, unknown> => ({ ...minStd(f.type), ...hent<object>('innhold.' + valgrad(f, vegg), {}) });
/** Henter en flis fra veggen. Den på veggen er urørt til han sender. */
export function fraVegg(f: Flis, vegg: string): Kladd {
  const igjen = kladder().find((k) => k.fra?.vegg === vegg && k.fra.id === f.id);
  if (igjen) return igjen;
  const k: Kladd = { id: nyId(), type: f.type, b: f.b, h: f.h, tid: 0, av: profil(), fra: { vegg, id: f.id } }, { type: _, lik: __, ...v } = verdierPaa(f, vegg);
  settValg(somFlis(k), v);
  k.start = { b: k.b, h: k.h, valg: avtrykk(verdier(k)) };
  lagre(k);
  return k;
}
export function slettStille(id: string) { skriv('kladd.' + id, null); slettInnhold(id); }
export function slett(k: Kladd, navn: string) {
  const v = verdier(k);
  slettStille(k.id);
  boble(`${navn} er slettet`, () => gjenopprett(k, v));
}
export function gjenopprett(k: Kladd, v: Record<string, unknown>) { lagreInnhold(k.id, { ...v, type: k.type } as never); lagre(k); }
/** Så han kan se på en flis uten at det blir en kladd av det */
export const urort = (k: Kladd) => !k.plass && !k.bytt && !k.sender && !!k.start && k.b === k.start.b && k.h === k.start.h && avtrykk(verdier(k)) === k.start.valg;

/** Er valgene de samme, skal ikke noe skrives tilbake. Ellers: bare det han har endret. */
export function endringer(k: Kladd): Record<string, unknown> {
  const for_ = Object.fromEntries(JSON.parse(k.start?.valg ?? '[]') as [string, unknown][]), naa = Object.fromEntries(JSON.parse(avtrykk(verdier(k))) as [string, unknown][]);
  return Object.fromEntries([...new Set([...Object.keys(for_), ...Object.keys(naa)])].filter((x) => JSON.stringify(for_[x]) !== JSON.stringify(naa[x])).map((x) => [x, naa[x] ?? null]));
}

// ---------- Veggene ----------
export const veggrader = (vegg: string, opp: Opp, p: string = profil()) => `vegg.${vegg}.${p}.${opp}`;
/** Flisene på en vegg i ett oppsett, eller null når oppsettet ikke er lagret. Som `fliser()` i bro.ts, men for hvilken som helst vegg. */
export function paaVegg(vegg: string, opp: Opp): Flis[] | null { return hent<Flis[] | null>(veggrader(vegg, opp), null) ?? (vegg === 'gang' ? hent<Flis[] | null>(`vegg.${profil()}.${opp}`, null) : null); }
/** Oppsettene som finnes. Bare Tor har to. Er ingen lagret, er det dagens standardvegg. */
export function oppsettene(vegg: string): { opp: Opp; fliser: Flis[] }[] {
  const mulige: Opp[] = profil() === 'Tor' ? ['borte', 'naer'] : ['borte'], l = mulige.flatMap((opp) => { const f = paaVegg(vegg, opp); return f ? [{ opp, fliser: f }] : []; });
  return l.length ? l : [{ opp: profil() === 'Tor' && les().naer ? 'naer' : 'borte', fliser: les().start }];
}
/** Post og penger legges bare i «Nær» når det finnes, for i «Borte» er de skjult */
export const maal = (vegg: string, type: string) => { const o = oppsettene(vegg); return finnType(type)?.kunNaer && o.some((x) => x.opp === 'naer') ? o.filter((x) => x.opp === 'naer') : o; };
export const nyFlisId = (type: string) => (tegnesHer(type) ? nyId() : type);
