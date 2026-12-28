import { addMessageListener, sendMessage } from 'expo-brownfield';
import { useSyncExternalStore } from 'react';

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
  vegg?: string | null; veggNavn?: string; vegger?: { id: string; navn: string; vist: boolean }[];
  rader: Record<string, any>; husk: Record<string, string>;
  /** React Native tegner toppmenyen selv. Appen slår den av igjen når koden feiler. */
  egenTopp: boolean;
  leggTil: number; taBort: { id: string } | null; trykk: { id: string } | null; hold: { id: string } | null; nyFlis: { type: string; b: number; h: number } | null; feil: { tekst: string; kode: string } | null;
};

const P = 'hjem.prove.rn.';
let t: Tilstand = { klar: false, profil: 'Tor', naer: false, rediger: false, start: [], typer: [], rader: {}, husk: {}, egenTopp: false, leggTil: 0, taBort: null, trykk: null, hold: null, nyFlis: null, feil: null };
const lyttere = new Set<() => void>();
const svar = new Map<number, (v: any, feil?: string) => void>();
let nr = 0;

function sett(ny: Partial<Tilstand>) { t = { ...t, ...ny }; lyttere.forEach((l) => l()); }
export function si(o: Record<string, unknown>) { sendMessage({ json: JSON.stringify(o) }); }
export const les = () => t;
export function useTilstand() {
  return useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, les);
}

export function start() {
  const abo = addMessageListener((m) => {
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
      case 'flis': lagreFliser(fliser().map((f) => (f.id === o.flis.type ? { ...o.flis, id: f.id, x: f.x, y: f.y, b: f.b, h: f.h } : f))); break;
      case 'taBort': sett({ taBort: { id: o.id } }); break;
      // Trykk i en ekte flis som ikke traff en knapp
      case 'trykk': sett({ trykk: { id: o.id } }); break;
      case 'topp': sett({ egenTopp: !!o.egen }); break;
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

/** Bestillingen fra Swift er utført. Ellers kom den igjen når siden tegnes på nytt (telefonen brettes sammen og ut). */
export function utfort(hva: 'leggTil' | 'taBort' | 'trykk' | 'hold' | 'nyFlis') { sett(hva === 'leggTil' ? { leggTil: 0 } : { [hva]: null }); }

/** Lagres med en gang på enheten, og på serveren når den svarer */
function lagre(id: string, v: unknown) {
  const grunn = t.rader[P + id];
  sett({ rader: { ...t.rader, [P + id]: v } });
  // grunn: det endringen bygger på, så appen kan slå den sammen med det som kom fra den andre skjermen imens
  si({ type: 'lagre', id: P + id, v, ...(id.startsWith('innhold.') && grunn ? { grunn } : {}) });
}
function slett(id: string) { const r = { ...t.rader }; delete r[P + id]; sett({ rader: r }); si({ type: 'slett', id: P + id }); }

// Oppsettet: ett for hver profil, og for Tor ett når han er nær
// Hver iPad har sin egen vegg. Uten id (vegg er null): den gamle, felles veggen.
const nokkel = (naer: boolean, profil = t.profil, vegg = t.vegg) => `vegg.${vegg ? vegg + '.' : ''}${profil}.${profil === 'Tor' && naer ? 'naer' : 'borte'}`;
export function fliser(naer = t.naer): Flis[] { return t.rader[P + nokkel(naer)] ?? (t.vegg === 'gang' ? t.rader[P + nokkel(naer, t.profil, null)] : undefined) ?? (naer === t.naer ? t.start : []); }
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
/** Ber appen om noe og venter på svaret: «les», «hjem», «leggPaaListe» og «aapneApp» (se README) */
export function be(type: string, felt: Record<string, unknown> = {}): Promise<any> {
  const n = ++nr;
  return new Promise((ok, nei) => { svar.set(n, (v, feil) => (feil ? nei(new Error(feil)) : ok(v))); si({ ...felt, type, nr: n }); });
}
export const nyId = () => Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36);
