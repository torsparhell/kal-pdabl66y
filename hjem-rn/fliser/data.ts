import { useContext, useSyncExternalStore } from 'react';
import { kobling, ProvCtx } from '../telefon/prov';
import { vaskKilde } from './vask';

// Data og handlinger til flisene. I appen fyller broen disse (settKilde og settUtforer); i nettleserprøven fyller prove.ts dem.
// Kilde uten data: status «mangler». Aldri oppdiktede tall i appen.

export type Kilde<D> = { status: 'klar' | 'henter' | 'mangler' | 'feil' | 'laast'; data?: D; hentet?: number; feil?: string };
export type Kvittering = {
  ok: boolean; id?: string; angre?: () => void; feil?: string;
  /** Angre virker bare så lenge, i sekunder */ frist?: number;
  /** Han avbrøt selv. Ingenting ble gjort, og ingenting er feil. */ avbrutt?: boolean;
  /** Vi vet ikke om det gikk (bilen svarte ikke). Vises som det er, uten «Prøv igjen». */ ukjent?: boolean;
};
/** Det boblen trenger å vite fra svaret */
export const fristen = (k: Kvittering) => (k.frist ? { frist: k.frist * 1000 } : {});

export type Vakt = { id: string; start: number; slutt: number; tittel: string; slag: 'tidlig' | 'dag' | 'sen' | 'natt' | 'reserve' | 'annet'; oppgaver?: { tid?: number; sted?: string; tekst: string }[] };
export type Hendelse = { id: string; tittel: string; start: number; slutt: number; heldag: boolean; kalender: string; kalenderId: string; farge: string; sted?: string };
export type Gjoremal = { id: string; tekst: string; poeng?: number; rom?: string; prosjekt?: string; frist?: string; minutter?: number; husarbeid: boolean; gjort?: number; av?: string };
export type Punkt = { id: string; tekst: string; ferdig: boolean; kategori?: string; av?: string; frist?: string };
export type Vaertime = { tid: number; temp: number; nedbor: number; vind?: number; symbol: string };
export type Vaersted = { sted: string; naa: Vaertime; timer: Vaertime[]; dager: { dato: string; min: number; maks: number; nedbor: number; symbol: string }[]; opp?: number; ned?: number };
export type Beskjed = { id: string; fra: string; til?: string; tekst?: string; tid: number; sett: boolean; hjerte?: boolean };
export type Enhet = { id: string; navn: string; slag: 'lys' | 'varme' | 'stovsuger' | 'musikk' | 'bil' | 'printer' | 'scene' | 'maler'; rom?: string; tilstand: string; attr: Record<string, unknown>; kan: string[] };
export type Laat = { navn: string; artist: string; omslag?: string; spiller: boolean; posisjon: number; lengde: number };
export type Bilde = { id: string; adresse: string; dato?: string; sted?: string; midt?: { x: number; y: number }; motiv?: Motiv; maal?: { b: number; h: number } };
/** Det viktigste i bildet, som andeler: [x, y, bredde, høyde]. `viktig`: folk eller dyr. Kommer fra appen 0.9.3 og nyere. */
export type Motiv = { ruter: [number, number, number, number][]; ansikter?: boolean; viktig?: boolean };
export type Post = { id: string; fra: string; emne: string; utdrag?: string; tid: number; konto: string };
export type Penger = { id: string; navn: string; naa: number; mal?: number; slag: 'sparemal' | 'formue' | 'budsjett' };
export type Mote = { id: string; navn: string; start: number; sted?: string; saker: { nr?: string; tittel: string; minutter?: number }[] };
export type Skjerm = { vegg?: string; navn?: string; profil: string; naer: boolean; besok: boolean; sistRort: number; nett: boolean; batteri?: number };

/** Navnene broen skal fylle. Nye kilder kan legges til uten nytt bygg (kilder fra serveren). */
export type Kilder = {
  vakter: Vakt[]; kalender: Hendelse[]; gjoremal: Gjoremal[]; handleliste: Punkt[]; huskeliste: Punkt[]; vaer: Vaersted[]; beskjeder: Beskjed[];
  hus: Enhet[]; musikk: Laat; spillelister: { id: string; navn: string; bilde?: string }[]; bilder: Bilde[]; post: Post[]; penger: Penger[]; moter: Mote[]; skjerm: Skjerm;
};

kobling.kilder = true;
let kilder: Record<string, Kilde<unknown>> = {};
let utforer: ((handling: string, data: Record<string, unknown>) => Promise<Kvittering>) | null = null;
const lyttere = new Set<() => void>();
const onsket = new Map<string, number>();
let onsker: ((navn: string[]) => void) | null = null;
const MANGLER: Kilde<never> = { status: 'mangler' };

export function settKilde(navn: string, k: Kilde<unknown>) { kilder = { ...kilder, [navn]: vaskKilde(navn, k) }; lyttere.forEach((l) => l()); }
/** Dataene slik de er nå, utenfor tegningen */
export const lesKilde = (navn: string): Kilde<any> => (kilder[navn] ?? MANGLER) as Kilde<any>;
export function settUtforer(f: typeof utforer) { utforer = f; }
/** Broen får vite hvilke kilder veggen trenger nå, så ingenting hentes unødig */
export function settOnsker(f: typeof onsker) { onsker = f; f?.([...onsket.keys()]); }

export function useKilde<K extends string>(navn: K): Kilde<K extends keyof Kilder ? Kilder[K] : any> {
  const prov = useContext(ProvCtx)?.[navn];
  return useSyncExternalStore((l) => {
    if (prov) return () => {};
    lyttere.add(l);
    const n = onsket.get(navn) ?? 0;
    onsket.set(navn, n + 1);
    if (!n) onsker?.([...onsket.keys()]);
    return () => {
      lyttere.delete(l);
      const igjen = (onsket.get(navn) ?? 1) - 1;
      if (igjen > 0) onsket.set(navn, igjen); else { onsket.delete(navn); onsker?.([...onsket.keys()]); }
    };
  }, () => prov ?? kilder[navn] ?? MANGLER) as any;
}

// ---------- Finnes det noe bak knappen? ----------
let harKall: (navn: string) => boolean = () => true;
/** Koblingen sier hvilke handlinger som virker nå */
export function settHarKall(f: typeof harKall) { harKall = f; lyttere.forEach((l) => l()); }
/** Skjul knappen når appen ikke kan gjøre det. Den dukker opp av seg selv når den kan. */
export const useHar = (navn: string): boolean => useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, () => harKall(navn));

let harKilde: (navn: string) => boolean = () => true;
export function settHarKilde(f: typeof harKilde) { harKilde = f; lyttere.forEach((l) => l()); }
/** Kan koblingen fylle denne kilden? Nei betyr at det ikke hjelper å logge inn eller vente. */
export const kildeFinnes = (navn: string) => harKilde(navn);
export const useKildeFinnes = (navn: string): boolean => useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, () => harKilde(navn));

/** Handlinger, f.eks. utfor('gjoremal.kryss', { id }). Svarer alltid, og gir «angre» der det går. */
export async function utfor(handling: string, data: Record<string, unknown> = {}): Promise<Kvittering> {
  if (!utforer) return { ok: false, feil: 'Ikke koblet til' };
  try { return await utforer(handling, data); } catch (e) { return { ok: false, feil: e instanceof Error ? e.message : String(e) }; }
}
