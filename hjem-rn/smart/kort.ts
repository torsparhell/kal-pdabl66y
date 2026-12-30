import type { ReactNode } from 'react';
import type { Kilde, Vakt } from '../fliser/data';
import type { FlisProps } from '../fliser/typer';
import { type Del, erHelse, type Viktig } from './regi/regi';

// Et kort er én ting en flis kan vise. Flisene melder inn kortene sine med meldInn(), og både «Smart» som utseende på én flis
// og den egne Smartflisa bruker de samme kortene og den samme motoren (motor.ts).

export type Kort = {
  /** Fast navn, også neste dag: «loft:stille:markløft». Det er dette han fester og som læres. */
  id: string;
  /** Flistypen kortet hører til */
  flis: string;
  tittel: string;
  /** 0–100. 90 og over haster (vakt om et par timer), 60 er verdt å se, 30 er fint når det ikke er noe annet. */
  vekt: number;
  /** Hvorfor det vises, som én hel setning til ham */
  grunn: string;
  /** Delene av døgnet det passer. Uten: når som helst. */
  passer?: Del[];
  /** Post og penger: bare når veggen er åpen */
  naer?: boolean;
  /** Det regissøren får se, uten tall. Uten dette sendes kortet aldri. */
  send?: { emne: string; status: string };
  /** Innholdet når kortet tegnes likt som de andre */
  vis?: Kortinnhold;
  /** Eller: flisa tegner innholdet selv, uten ramme og tittel */
  tegn?: (p: FlisProps, naa: number) => ReactNode;
  /** Eller: vis hele flisa slik den er ellers på veggen */
  heleFlisa?: boolean;
  /** Id-en på veggen, når det kan være flere av samme slag (lister, notater, egne fliser) */
  flisId?: string;
  /** Tegningen når kortet står øverst (motiver/). `tittel`: finn den ut fra ordene. */
  motiv?: { id?: string; tittel?: string; n?: number };
  /** Trenger bare en lav rad når det står sammen med andre kort */
  lav?: boolean;
  /** Svakt: vises bare når det er lite annet. Det som er bra, får heller større plass (Tor 29.12.2026). */
  svak?: boolean;
  /** Det kortet handler om (id-en til avtalen). To kort om det samme står aldri i flisa samtidig. */
  gjelder?: string[];
};
/** Det et trykk åpner: hendelsen, e-posten eller appen */
export type Lenke = { navn: string; data: Record<string, unknown> };
export type Kortinnhold = {
  ikon: string;
  /** Det store: et tall, et navn eller et klokkeslett */
  stort: string; enhet?: string; under?: string;
  /** Liten kurve, eldst først */
  serie?: number[]; punkter?: { tekst: string; hoyre?: string; /** Er gjort: grønn hake foran, så det ikke ser ut som noe som gjenstår */ ferdig?: boolean; lenke?: Lenke }[];
  /** Dagsmålet er nådd: tegnes som det grønne kortet i Gjøreliste (Dagsmaal.tsx) */
  maal?: { ajour?: string; til?: string };
  /** Et trykk på det store åpner dette. Uten: flisa blir stor. */
  lenke?: Lenke;
  handling?: { tekst: string; ikon: string; navn: string; data: Record<string, unknown> };
  /** Husarbeid: to–tre om gangen, hver med sin sirkel. `flere`: det finnes andre å bytte til. */
  oppgaver?: { id: string; tekst: string; lenke?: Lenke; bonus?: { poeng: number; tekst?: string } }[];
  flere?: boolean;
};
export type Situasjon = { naa: number; del: Del; vakter: Vakt[]; /** Timer til neste vakt. Uendelig uten. */ tilVakt: number; paaVakt: boolean; /** Timer siden forrige vakt sluttet */ sidenVakt: number };
export type Kortgiver = {
  flis: string; navn: string; farge: string; ikon: string; kilder: string[];
  /** Ren funksjon. Mangler en kilde, er den ikke i `d`, og da skal det ikke gjettes. */
  kort: (d: Record<string, any>, s: Situasjon) => Kort[];
  /** Flisa har flere ting å vise, så «Smart» tilbys som utseende bak blyanten */
  smart?: boolean;
  /** Vises bare i Tors profil */
  kunTor?: boolean;
};
const givere = new Map<string, Kortgiver>();
/** Kalles én gang når fila til flisa lastes. Den siste gjelder, så en flis kan bytte ut en enklere utgave. */
export function meldInn(g: Kortgiver) { givere.set(g.flis, g); }
export const giver = (flis: string) => givere.get(flis);
/** Helse, også når bare kilden røper det. Er av i Smartflisa til han slår det på, og velges bare av reglene på iPaden. */
export const erHelseflis = (flis: string, kilder: string[] = []) => erHelse(flis) || [...kilder, ...(givere.get(flis)?.kilder ?? [])].some(erHelse);
export const alleGivere = () => [...givere.values()];

export const delAv = (ms: number): Del => { const t = new Date(ms).getHours(); return t >= 5 && t < 10 ? 'morgen' : t >= 10 && t < 17 ? 'dag' : t >= 17 && t < 23 ? 'kveld' : 'natt'; };
export function situasjonen(naa: number, vakter: Vakt[] | undefined): Situasjon {
  const v = [...(vakter ?? [])].sort((a, b) => a.start - b.start), neste = v.find((x) => x.start > naa), forrige = v.filter((x) => x.slutt <= naa).pop();
  return { naa, del: delAv(naa), vakter: v, tilVakt: neste ? (neste.start - naa) / 3600000 : Infinity, sidenVakt: forrige ? (naa - forrige.slutt) / 3600000 : Infinity, paaVakt: v.some((x) => x.start <= naa && naa < x.slutt) };
}
export const viktig = (vekt: number): Viktig => (vekt >= 75 ? 'mye' : vekt >= 45 ? 'middels' : 'lite');

/** Feil i én flis skal aldri ta med seg de andre: da er kortene dens bare borte */
export function samle(flis: string[], d: Record<string, Kilde<unknown>>, s: Situasjon): Kort[] {
  const data: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(d)) if (v.data !== undefined && v.status !== 'mangler' && v.status !== 'laast') data[k] = v.data;
  const sett = new Set<string>();
  return flis.flatMap((f) => { try { const l = givere.get(f)?.kort(data, s) ?? []; return erHelseflis(f) ? l.map((k) => ({ ...k, send: undefined })) : l; } catch { return []; } }).filter((k) => k && !!k.id && Number.isFinite(k.vekt) && !sett.has(k.id) && !!sett.add(k.id));
}

/** Kort som er skrevet med `passer` og `Kort`, som i fliser/loft-kort.tsx. Flisa eier dem; her blir de til vanlige kort. */
export type PasserKort<L = any> = { id: string; navn: string; ikon: string; passer: (l: L, naa: number) => { poeng: number; hvorfor: string; nokkel: string; data: any } | null; Kort: (a: { p: FlisProps; d: any; na: number }) => ReactNode };
export function fraPasser(flis: string, l: unknown, kort: PasserKort[], naa: number, om: (id: string, data: any) => { emne: string; status: string; passer?: Del[] } | null): Kort[] {
  if (!l) return [];
  return kort.flatMap((k): Kort[] => {
    let t: ReturnType<PasserKort['passer']> = null;
    try { t = k.passer(l, naa); } catch { return []; }
    if (!t) return [];
    const o = om(k.id, t.data), { data, hvorfor } = t;
    return [{ id: `${flis}:${k.id}${o ? ':' + o.emne.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, '-') : ''}`, flis, tittel: k.navn, vekt: Math.max(0, Math.min(89, t.poeng)), grunn: /[.!?]$/.test(hvorfor) ? hvorfor : hvorfor + '.', ...(o ? { send: { emne: o.emne, status: o.status } } : {}), passer: o?.passer, tegn: (p, na) => k.Kort({ p, d: data, na }) }];
  });
}
