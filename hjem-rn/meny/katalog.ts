import type { FlisType } from '../fliser/typer';
import type { Flis } from '../bro';
import { alle, hent, skriv } from './lager';

// Alle flisene som finnes. register.ts melder dem inn; menyene og bunkene slår opp her, så ingen fil må hente registeret i ring.

let typer: FlisType[] = [];
export function settKatalog(l: FlisType[]) { typer = l; }
export const katalog = () => typer;
/** Flisene som tilhører én profil (Elisabeths egne). De finnes ikke for andre: verken i menyer, maler, moduser, Smartflisa eller på veggen. */
export const bareProfil = (t?: FlisType) => (t as (FlisType & { bareProfil?: string }) | undefined)?.bareProfil;
/** Valg som skrives på nye fliser, aldri på dem som alt står på veggen. Fra STARTVALG i registerfilene. */
let startvalg: Record<string, Record<string, unknown>> = {};
export function settStartvalg(s: typeof startvalg) { startvalg = s; }
export const startFor = (type: string) => startvalg[type] ?? {};
export const finnType = (type: string) => typer.find((t) => t.type === type);
/** Fliser Swift tegner fortsatt, selv om de finnes her. Raden er en vei tilbake uten nytt bygg. */
export const tegnesHer = (type: string) => !!finnType(type) && !hent<string[]>('valg.swift', []).includes(type);

export type ListeValg = { /** Uten: i mapper etter appen flisa kommer fra */ sorter?: 'app' | 'pop' | 'min'; mappenavn?: Record<string, string>; mappeorden?: string[]; orden?: string[]; skjult?: string[]; };
export const listeValg = () => hent<ListeValg>('leggtil', {});
export const settListeValg = (e: Partial<ListeValg>) => skriv('leggtil', { ...listeValg(), ...e });

/** Hvor mange ganger hver flis står på en vegg */
export function bruk(): Record<string, number> {
  const n: Record<string, number> = {};
  for (const [, v] of alle<Flis[]>('vegg.')) if (Array.isArray(v)) for (const f of v) n[f.type] = (n[f.type] ?? 0) + 1;
  return n;
}
export const poeng = (t: FlisType, b: Record<string, number>) => t.populær + Math.min(6, b[t.type] ?? 0) * 3;
export const populaere = (l: FlisType[], b: Record<string, number>) => [...l].sort((x, y) => poeng(y, b) - poeng(x, b) || x.navn.localeCompare(y.navn, 'nb'));
/** Hans egen rekkefølge. Fliser som er kommet til etterpå, legger seg foran den første som er mindre populær. */
export function minRekkefolge(l: FlisType[], orden: string[], b: Record<string, number>): { t: FlisType; ny: boolean }[] {
  const kjent = new Map(l.map((t) => [t.type, t]));
  const ut = orden.filter((o) => kjent.has(o)).map((o) => ({ t: kjent.get(o)!, ny: false }));
  if (!ut.length) return populaere(l, b).map((t) => ({ t, ny: false }));
  for (const t of populaere(l.filter((x) => !orden.includes(x.type)), b)) {
    const i = ut.findIndex((u) => !u.ny && poeng(u.t, b) < poeng(t, b));
    ut.splice(i < 0 ? ut.length : i, 0, { t, ny: true });
  }
  return ut;
}
