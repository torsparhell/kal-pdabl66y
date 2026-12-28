import { addMessageListener, sendMessage } from 'expo-brownfield';
import { useSyncExternalStore } from 'react';
import { type Kilde, settKilde } from './fliser/data';

// Koblingen til Swift-siden (hjem-ios/Hjem/RNBro.swift). Alt som lagres, ligger i rader «hjem.prove.rn.…»
// i hjem_innstillinger, så iPad og iPhone er like og chatten kan legge til og endre.

export type Flis = { id: string; type: string; x: number; y: number; b: number; h: number; [felt: string]: unknown };
export type Rad = { id: string; tekst: string; ferdig: boolean };
export type Innhold = {
  type: 'nedtelling' | 'liste' | 'notat' | 'timer' | 'gjestenett';
  navn?: string; farge?: string;
  dato?: string; hilsen?: string;
  rader?: Rad[];
  tekst?: string;
  slutt?: number | null; igjen?: number | null; lengde?: number;
  nett?: string; passord?: string;
};
type FlisType = { type: string; navn: string; kunTor: boolean; kunNaer: boolean; innstillinger?: boolean; stiler?: boolean; livlig?: boolean };
export type Tilstand = {
  klar: boolean; profil: string; naer: boolean; rediger: boolean;
  start: Flis[]; typer: FlisType[]; apning?: string;
  /** Veggen som vises, og alle veggene (`velgVegg` med id bytter på iPhone) */
  vegg?: string | null; veggNavn?: string; vegger?: { id: string; navn: string; vist: boolean; b?: number; h?: number; viser?: string }[];
  rader: Record<string, any>; husk: Record<string, string>;
  /** React Native tegner toppmenyen selv. Appen slår den av igjen når koden feiler. */
  egenTopp: boolean;
  /** Åpen: e-post og penger er synlige nå (`naer` er hvilket oppsett som vises) */
  aapen?: boolean; besok?: boolean; /** Hvordan låsen virker her (fra bro 5). Uten: den spør om fingeren. */ laas?: { finger: boolean; husk: boolean }; enhet?: 'ipad' | 'iphone'; profiler?: { id: string; navn: string; ikon: string; bunn: string; tekst: string }[];
  innstillinger?: Innstilling[]; kan?: string[]; /** Handlingene appen kan utføre (`utfor`), med dens egne navn */ kall?: string[]; kilder?: string[]; innlogget?: boolean; frakoblet?: string | null; naerhet?: string; /** Profilen til den som er tett ved skjermen. Åpner ingenting. */ hvem?: string | null; mork?: boolean; aktivModus?: string | null; versjon?: string; bro?: number;
  /** Kamera, klokke og systemets søyle på en vanlig side på telefonen */
  kant?: { topp?: number; bunn?: number; venstre?: number; hoyre?: number; soyle?: { b: number; topp: number } };
  /** Hvorfor en Smartflis viser det den viser */
  smart: Record<string, { viser: string; navn: string; grunn: string }>;
  /** «Spol fram» og innstillingene på veggen er bedt åpnet */
  spol?: number; innst?: number;
  /** Når noen sist rørte skjermen, også inne i en flis Swift tegner */
  sistRort: number;
  leggTil: number; taBort: { id: string } | null; trykk: { id: string } | null; hold: { id: string } | null; nyFlis: { type: string; b: number; h: number } | null; feil: { tekst: string; kode: string } | null;
};

export type Innstilling = { id: string; navn: string; gruppe: string; enhet: string; slag: 'bryter' | 'tekst' | 'tall' | 'ett'; verdi: any; standard: any; bareAapen: boolean; min?: number; maks?: number; mulige?: { v: string; navn: string }[] };

/** Radene veggen lagrer i. `V`: fritt lager for alt nytt, felles for skjermene. */
export const P = 'hjem.prove.rn.', V = 'hjem.rn.valg.';
let t: Tilstand = { klar: false, profil: 'Tor', naer: false, rediger: false, start: [], typer: [], rader: {}, husk: {}, egenTopp: false, smart: {}, sistRort: Date.now(), leggTil: 0, taBort: null, trykk: null, hold: null, nyFlis: null, feil: null };
const lyttere = new Set<() => void>();
const svar = new Map<number, (v: any, feil?: string) => void>();
let nr = 0;

function sett(ny: Partial<Tilstand>) { t = { ...t, ...ny }; lyttere.forEach((l) => l()); }
/** Hendelser fra appen: hendelse (kom, dro, tast), bevegelse, tale, app, lyd (tall fra mikrofonen) */
const horere = new Map<string, Set<(o: any) => void>>();
export function hor(hva: string, f: (o: any) => void) { const s = horere.get(hva) ?? new Set(); s.add(f); horere.set(hva, s); return () => { s.delete(f); }; }
const fortell = (hva: string, o: any) => horere.get(hva)?.forEach((f) => { try { f(o); } catch (e) { si({ type: 'logg', tekst: `${hva}: ${e}` }); } });

export function si(o: Record<string, unknown>) { sendMessage({ json: JSON.stringify(o) }); }
export const les = () => t;
export function useTilstand() {
  return useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, les);
}

/** Veggen og sidene på telefonen deler én kobling, også når flere er framme samtidig */
let brukere = 0, stopp: (() => void) | null = null;
export function start() {
  if (brukere++ === 0) stopp = begynn();
  let ferdig = false;
  return () => { if (ferdig) return; ferdig = true; if (--brukere === 0) { stopp?.(); stopp = null; } };
}
function begynn() {
  const abo = addMessageListener((m) => {
    if (m.lyd) { fortell('lyd', m.lyd); return; }
    const o = JSON.parse(m.json as string);
    switch (o.type) {
      case 'tilstand': {
        const { type, start, ...resten } = o;
        sett({ ...resten, klar: true, start: start.map((f: any) => ({ ...f, id: f.type })) });
        break;
      }
      case 'rad': sett({ rader: { ...t.rader, [o.id]: o.v } }); break;
      case 'borte': { const r = { ...t.rader }; delete r[o.id]; sett({ rader: r }); break; }
      case 'leggTil': sett({ leggTil: t.leggTil + 1 }); break;
      // Valgene i flisas innstillinger. Plass og størrelse er det som står her.
      // Flettes inn i det som står her, så felt den appen ikke kjenner blir stående. null: valget er tatt bort.
      case 'flis': lagreFliser(fliser().map((f) => (f.id === (o.id ?? o.flis.type) ? flettFlis(f, o.flis) : f))); break;
      case 'kilde': { const { type: _, navn, ...k } = o; settKilde(navn, tilpass(navn, k)); break; }
      case 'smart': sett({ smart: { ...t.smart, [o.id]: { viser: o.viser, navn: o.navn, grunn: o.grunn } } }); break;
      case 'aktivitet': sett({ sistRort: o.tid }); break;
      case 'puls': si({ type: 'puls' }); break;
      case 'hendelse': case 'bevegelse': case 'tale': case 'app': case 'tillatt': case 'gjort': case 'gjortUt': case 'angreSvar': fortell(o.type, o); break;
      case 'taBort': sett({ taBort: { id: o.id } }); break;
      // Trykk i en ekte flis som ikke traff en knapp
      case 'trykk': sett({ trykk: { id: o.id } }); break;
      case 'topp': sett({ egenTopp: !!o.egen }); break;
      case 'spol': sett({ spol: (t.spol ?? 0) + 1 }); break;
      case 'innstillinger': aapneInnst(); break;
      case 'hold': sett({ hold: { id: o.id } }); break;
      // Størrelsen er valgt for en flis fra «Legg til»
      case 'nyFlis': sett({ nyFlis: o.flis }); break;
      case 'svar': svar.get(o.nr)?.(o.svar, o.feil); svar.delete(o.nr); break;
      case 'ikkeLagret': sett({ feil: { tekst: o.tekst, kode: String(o.kode) } }); break;
      case 'lagret': if (t.feil) sett({ feil: null }); break;
    }
  });
  si({ type: 'start' });
  return () => abo.remove();
}

/** Veggene slik de er på serveren nå. Feiler uten nett. */
export const ferske = (rader: string[]): Promise<Record<string, Flis[] | null>> => be('ferske', { rader });
export const lukkSide = () => si({ type: 'lukkSide' });
/** Systemets tilbakesveip virker bare når `n` er 0 */
export const settDybde = (n: number) => si({ type: 'dybde', n });

/** Symbolet på låsen når den er låst: fingeren, eller en vanlig bryter (iPhone fra bro 5) */
export const laasIkon = () => (t.laas?.finger === false ? 'lock.fill' : 'touchid');

export function aapneInnst() { sett({ innst: (t.innst ?? 0) + 1 }); }
/** «Legg til» i toppmenyen når den tegnes her */
export function aapneLeggTil() { sett({ leggTil: t.leggTil + 1 }); }

/** Koblingen (koble.ts) kan gjøre om en kilde til formen flisene bruker */
let tilpass: (navn: string, k: Kilde<unknown>) => Kilde<unknown> = (_, k) => k;
export function settTilpass(f: typeof tilpass) { tilpass = f; }

export const flettFlis = (f: Flis, ny: Record<string, unknown>): Flis => {
  const ut: Record<string, unknown> = { ...f, ...ny };
  for (const k of Object.keys(ut)) if (ut[k] === null) delete ut[k];
  return { ...ut, id: f.id, type: f.type, x: f.x, y: f.y, b: f.b, h: f.h };
};

/** Bestillingen fra Swift er utført. Ellers kom den igjen når siden tegnes på nytt (telefonen brettes sammen og ut). */
export function utfort(hva: 'leggTil' | 'taBort' | 'trykk' | 'hold' | 'nyFlis') { sett(hva === 'leggTil' ? { leggTil: 0 } : { [hva]: null }); }

/** Lagres med en gang på enheten, og på serveren når den svarer */
function lagre(id: string, v: unknown) {
  const grunn = t.rader[P + id];
  sett({ rader: { ...t.rader, [P + id]: v } });
  // grunn: det endringen bygger på, så appen kan slå den sammen med det som kom fra den andre skjermen imens
  si({ type: 'lagre', id: P + id, v, ...((id.startsWith('innhold.') || id.startsWith('lager.') || id.startsWith('vegg.')) && grunn ? { grunn } : {}) });
}
/** Til menyene og koblingen: rader under «hjem.prove.rn.» */
export const lagreRad = lagre;
export const slettRad = (id: string) => slett(id);
/** Fritt lager under «hjem.rn.valg.» (toppmenyen, sendinger til en annen skjerm). null tar raden bort. */
export function lagreValg(id: string, v: unknown) {
  if (v == null) { const r = { ...t.rader }; delete r[V + id]; sett({ rader: r }); si({ type: 'slett', id: V + id }); return; }
  sett({ rader: { ...t.rader, [V + id]: v } });
  si({ type: 'lagre', id: V + id, v });
}
function slett(id: string) { const r = { ...t.rader }; delete r[P + id]; sett({ rader: r }); si({ type: 'slett', id: P + id }); }

// Oppsettet: ett for hver profil, og for Tor ett når han er nær
// Hver iPad har sin egen vegg. Uten id (vegg er null): den gamle, felles veggen.
const nokkel = (naer: boolean, profil = t.profil, vegg = t.vegg) => `vegg.${vegg ? vegg + '.' : ''}${profil}.${profil === 'Tor' && naer ? 'naer' : 'borte'}`;
/** Raden til et oppsett slik den ligger lagret, med den gamle, felles veggen i reserve. undefined: den finnes ikke. Alle som leser, bruker denne. */
export function lagret(naer = t.naer, profil = t.profil, vegg = t.vegg): Flis[] | undefined { return t.rader[P + nokkel(naer, profil, vegg)] ?? (vegg === 'gang' ? t.rader[P + nokkel(naer, profil, null)] : undefined) ?? undefined; }
export function fliser(naer = t.naer): Flis[] { return lagret(naer) ?? (naer === t.naer ? t.start : []); }
export function lagreFliser(f: Flis[], naer = t.naer, profil = t.profil, vegg = t.vegg) { lagre(nokkel(naer, profil, vegg), f); }
/** Hvordan en flis maksimeres. Tor prøver ut tre måter (28.12.2026); chatten bytter ved å skrive raden. */
export function storValg(): 'knapp' | 'tittel' | 'overalt' { const v = t.rader[P + 'valg.stor']; return v === 'tittel' || v === 'overalt' ? v : 'knapp'; }
/** Bare Tor har to oppsett. Det andre finnes først når det er lagret. */
export function andreOppsett(): Flis[] | null { return t.profil === 'Tor' ? t.rader[P + nokkel(!t.naer)] ?? null : null; }

/** Ligger innholdet på en av de andre veggene (Nær, Borte eller den andre profilen)? */
export function iBruk(id: string): boolean {
  return Object.entries(t.rader).some(([k, v]) => k.startsWith(P + 'vegg.') && Array.isArray(v) && v.some((f: Flis) => f.id === id));
}

export function innhold(id: string): Innhold | undefined { return t.rader[P + 'innhold.' + id]; }
export function alleInnhold(): [string, Innhold][] {
  return Object.entries(t.rader).filter(([k]) => k.startsWith(P + 'innhold.')).map(([k, v]) => [k.slice((P + 'innhold.').length), v]);
}
export function lagreInnhold(id: string, endring: Partial<Innhold>) { lagre('innhold.' + id, { ...innhold(id), ...endring }); }
export function slettInnhold(id: string) { slett('innhold.' + id); }

export function husk(navn: string, verdi: string) { sett({ husk: { ...t.husk, [navn]: verdi } }); si({ type: 'husk', navn, verdi }); }
export function velgDato(verdi: number): Promise<number> {
  const n = ++nr;
  return new Promise((ok) => { svar.set(n, (v) => ok(v ?? verdi)); si({ type: 'dato', nr: n, verdi }); });
}
/** Tegn egen toppmeny bare når `egenTopp` i tilstanden er sann, ellers blir det to når appen slår den av */
export function settTopp(egen: boolean) { sett({ egenTopp: egen }); si({ type: 'topp', egen }); }
/** Ber appen om noe og venter på svaret. Svarer den ikke i tide, feiler kallet, så ingenting blir stående og vente.
 *  `tid` 0: venter så lenge det trengs (noe han skal svare på). */
export function be(type: string, felt: Record<string, unknown> = {}, tid = 45000): Promise<any> {
  const n = ++nr;
  return new Promise((ok, nei) => {
    const u = tid ? setTimeout(() => { if (svar.delete(n)) nei(new Error('Appen svarte ikke')); }, tid) : undefined;
    svar.set(n, (v, feil) => { clearTimeout(u); if (feil) nei(new Error(feil)); else ok(v); });
    si({ ...felt, type, nr: n });
  });
}
export const nyId = () => Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36);
