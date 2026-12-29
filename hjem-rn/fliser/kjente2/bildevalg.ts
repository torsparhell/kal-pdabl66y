import type { Bilde } from '../data';
import { utsnitt } from './utsnitt';

// Hvilket bilde en bildeflis viser (Tor 29.12.2026: et bilde som ikke egner seg for størrelsen, går ut av rotasjonen for den).
// Appen gir seks til ti bilder om gangen. De samles her, så rotasjonen blir mye lengre, og flisa ber om flere når den snart er tom.
export type Ramme = { b: number; h: number };

/** Hvor stor del av bildet flisa viser, målt mot det beste et vanlig bilde (4:3, liggende eller stående) kan få til i samme flis */
export function dekning(m: Ramme, r: Ramme) {
  const vist = (a: number) => { const f = r.b / r.h; return Math.min(a / f, f / a); };
  return vist(m.b / m.h) / Math.max(vist(4 / 3), vist(3 / 4));
}
/** Egner bildet seg i en flis med disse målene? Vet vi ikke nok om bildet, er svaret ja. */
export function egner(x: Pick<Bilde, 'motiv' | 'maal'>, r: Ramme) {
  if (!x.maal || !(x.maal.b > 0 && x.maal.h > 0 && r.b > 0 && r.h > 0)) return true;
  if (dekning(x.maal, r) < 0.6) return false;
  return !x.motiv?.viktig || utsnitt(x.motiv, x.maal, r.b, r.h).poeng >= 0.6;
}

const MAKS = 30, lager = new Map<string, Map<string, Bilde>>();
/** Legger nye bilder til det flisene med samme kilde kan velge blant. De eldste går ut. Svarer med hvor mange som var nye. */
export function samle(kilde: string, nye: Bilde[]) {
  const l = lager.get(kilde) ?? new Map<string, Bilde>();
  lager.set(kilde, l);
  let antall = 0;
  for (const x of nye) { if (!l.delete(x.id)) antall++; l.set(x.id, x); }
  for (const id of [...l.keys()].slice(0, Math.max(0, l.size - MAKS))) l.delete(id);
  return antall;
}
export const samlet = (kilde: string) => [...(lager.get(kilde)?.values() ?? [])];

type Rekke = { steg: Map<number, Bilde>; sist: Map<string, number>; nr: number };
const rekker = new Map<string, Rekke>();
/**
 * Bildet for et steg. Er det først valgt, står det, også når nye bilder kommer til og på andre fliser med samme nøkkel.
 * Ellers det som er lengst siden, blant dem som egner seg. Egner ingen seg, brukes alle, så flisa aldri er tom.
 */
export function velg(nokkel: string, steg: number, bilder: Bilde[], passer: (x: Bilde) => boolean, unntatt: string[] = []): Bilde | undefined {
  const r = rekker.get(nokkel) ?? { steg: new Map(), sist: new Map(), nr: 0 };
  rekker.set(nokkel, r);
  const har = r.steg.get(steg);
  if (har && passer(har)) return har;
  const ledige = bilder.filter((x) => !unntatt.includes(x.id)), gode = ledige.filter(passer);
  // Et nødvalg byttes når det kommer et som egner seg
  if (har && !gode.length) return har;
  const av = gode.length ? gode : ledige.length ? ledige : bilder;
  if (!av.length) return undefined;
  const v = av.reduce((a, x) => ((r.sist.get(x.id) ?? -1) < (r.sist.get(a.id) ?? -1) ? x : a));
  r.steg.set(steg, v);
  r.sist.set(v.id, r.nr++);
  if (r.steg.size > 60) for (const k of [...r.steg.keys()].slice(0, 20)) r.steg.delete(k);
  if (r.sist.size > 400) for (const k of [...r.sist.keys()].slice(0, 200)) r.sist.delete(k);
  return v;
}
/** Hvor mange som egner seg og ikke er vist ennå i denne rekka */
export const uvist = (nokkel: string, bilder: Bilde[], passer: (x: Bilde) => boolean) => bilder.filter((x) => !rekker.get(nokkel)?.sist.has(x.id) && passer(x)).length;

const spurt = new Map<string, { tid: number; tomme: number }>();
/** Høyst én gang per `minst` ms for hver kilde, og stadig sjeldnere (ned til hver time) når det ikke kommer noe nytt som egner seg */
export function skalHente(kilde: string, naa: number, minst = 60000) {
  const s = spurt.get(kilde);
  if (s && naa - s.tid < Math.max(minst, Math.min(3600000, 60000 * 2 ** s.tomme))) return false;
  spurt.set(kilde, { tid: naa, tomme: s?.tomme ?? 0 });
  return true;
}
export function hentet(kilde: string, nye: number) { const s = spurt.get(kilde); if (s) s.tomme = nye ? 0 : Math.min(6, s.tomme + 1); }
