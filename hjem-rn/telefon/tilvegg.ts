import type { Flis } from '../bro';
import { KOL, ledig, over, RAD } from '../meny/plass';

// Regnestykkene for å legge en kladd på en vegg. Ingen tegning og ingen lagring, så de kan prøves alene (prove.ts).
// Kladden er en liste over hva han har gjort, ikke et bilde av veggen. Derfor kan den legges oppå en vegg som er endret i mellomtiden.

export type Opp = 'borte' | 'naer';
export type Kladd = {
  id: string; type: string; b: number; h: number; tid: number; av: string;
  /** Plassene han har valgt selv, og flisene han vil bytte ut (id-er). Nøkkel: «<vegg>.<oppsett>» */
  plass?: Record<string, { x: number; y: number }>; bytt?: Record<string, string[]>;
  /** Favoritten den kom fra eller ble lagret som */
  fav?: string;
  /** Hentet fra en vegg: skal tilbake på samme id */
  fra?: { vegg: string; id: string };
  /** Slik den var da den ble åpnet, så en kladd han aldri rørte kan ryddes bort */
  start?: { b: number; h: number; valg: string };
  /** Skal sendes så snart telefonen er på nett */
  sender?: { vegger: string[]; sid: string };
};
export type Lagt = { fliser: Flis[]; /** Flisa som skal ha den blå ramma */ min: string } | null;

const minst = (id: string, f: Flis[]) => f.find((x) => x.id === id);
/** Veggen slik den blir. `null`: det er ikke plass. Bare flisene han har valgt å bytte ut, blir borte. Ingen andre flyttes. */
export function legg(for_: Flis[], k: Kladd, vegg: string, opp: Opp, id = k.id): Lagt {
  const n = `${vegg}.${opp}`, hjem = k.fra?.vegg === vegg ? minst(k.fra.id, for_) : undefined, ut = new Set(k.bytt?.[n] ?? []);
  const andre = for_.filter((f) => f.id !== hjem?.id && !ut.has(f.id)), borte = for_.filter((f) => ut.has(f.id)), mal = { b: k.b, h: k.h };
  const fri = (p: { x: number; y: number }) => p.x >= 0 && p.y >= 0 && p.x + mal.b <= KOL && p.y + mal.h <= RAD && !andre.some((a) => over({ ...p, ...mal }, a));
  // Helst der han vil ha den, så der flisa han bytter ut står, så der den dekker den, så første ledige
  const dekker: { x: number; y: number }[] = [];
  if (borte.length) for (let y = 0; y < RAD; y++) for (let x = 0; x < KOL; x++) if (borte.some((f) => over({ x, y, ...mal }, f))) dekker.push({ x, y });
  const onsker = [k.plass?.[n], ...borte.map((f) => ({ x: f.x, y: f.y })), ...dekker, hjem && { x: hjem.x, y: hjem.y }];
  const p = onsker.find((o) => o && fri(o)) ?? ledig(andre, mal.b, mal.h);
  if (!p) return null;
  const min = { ...(hjem ?? { id, type: k.type }), ...mal, x: p.x, y: p.y } as Flis;
  return { fliser: hjem ? for_.filter((f) => !ut.has(f.id)).map((f) => (f.id === hjem.id ? min : f)) : [...andre, min], min: min.id };
}

/** Den største utgaven av flisa som får plass der han har trykket. For når flisa han vil bytte ut, er for liten. */
export function storsteHer(for_: Flis[], k: Kladd, vegg: string, opp: Opp): { b: number; h: number } | null {
  let best: { b: number; h: number } | null = null;
  for (let b = k.b; b >= 1; b--) for (let h = k.h; h >= 1; h--) if (b * h < k.b * k.h && (!best || b * h > best.b * best.h) && legg(for_, { ...k, b, h }, vegg, opp)) best = { b, h };
  return best;
}

/** Tar bort det en sending gjorde, og lar alt annet på veggen stå. `forrige`: flisene slik de var da den ble sendt. */
export function angreLegg(naa: Flis[], forrige: Flis[], k: Kladd, vegg: string, opp: Opp, min: string): Flis[] {
  let ut = naa.filter((f) => f.id !== min);
  const inn = (id: string) => { const f = forrige.find((x) => x.id === id); if (!f || ut.some((x) => x.id === id)) return; const p = ut.some((a) => over(f, a)) ? ledig(ut, f.b, f.h) : f; if (p) ut = [...ut, { ...f, x: p.x, y: p.y }]; };
  inn(min);
  if (k.fra?.vegg === vegg) inn(k.fra.id);
  for (const id of k.bytt?.[`${vegg}.${opp}`] ?? []) inn(id);
  return ut;
}
