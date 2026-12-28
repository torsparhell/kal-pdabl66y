import type { Flis } from '../bro';
import { KOL, ledig, over, RAD } from '../meny/plass';

// Regnestykkene for å legge en kladd på en vegg. Ingen tegning og ingen lagring, så de kan prøves alene (prove.ts).
// Kladden er en liste over hva han har gjort, ikke et bilde av veggen. Derfor kan den legges oppå en vegg som er endret i mellomtiden.

export type Opp = 'borte' | 'naer';
export type Grep = { slag: 'mindre'; id: string; b: number; h: number; fra: { b: number; h: number } } | { slag: 'bunke'; id: string; bunke: string };
export type Kladd = {
  id: string; type: string; b: number; h: number; tid: number; av: string;
  /** Plassene han har valgt selv, og det han har sagt ja til for å få plass. Nøkkel: «<vegg>.<oppsett>» */
  plass?: Record<string, { x: number; y: number }>; grep?: Record<string, Grep>;
  /** Hentet fra en vegg: skal tilbake på samme id */
  fra?: { vegg: string; id: string };
  /** Slik den var da den ble åpnet, så en kladd han aldri rørte kan ryddes bort */
  start?: { b: number; h: number; valg: string };
  /** Skal sendes så snart telefonen er på nett */
  sender?: { vegger: string[]; sid: string };
};
export type Lagt = { fliser: Flis[]; /** Flisa som skal ha den blå ramma */ min: string } | null;

const minst = (id: string, f: Flis[]) => f.find((x) => x.id === id);
/** Veggen slik den blir. `null`: det er ikke plass. Ingen andre fliser flyttes, bare det han har sagt ja til endres. */
export function legg(for_: Flis[], k: Kladd, vegg: string, opp: Opp, id = k.id): Lagt {
  const n = `${vegg}.${opp}`, hjem = k.fra?.vegg === vegg ? minst(k.fra.id, for_) : undefined, g = k.grep?.[n];
  let andre = hjem ? for_.filter((f) => f.id !== hjem.id) : for_;
  if (g?.slag === 'mindre') andre = andre.map((f) => (f.id === g.id && f.b === g.fra.b && f.h === g.fra.h ? { ...f, b: g.b, h: g.h } : f));
  const til = g?.slag === 'bunke' ? minst(g.id, andre) : undefined;
  // Er flisa i bunken borte fra veggen, legges den nye som vanlig
  if (g?.slag === 'bunke' && til) return { fliser: [...andre.filter((f) => f.id !== til.id), { id: g.bunke, type: 'bunke', x: til.x, y: til.y, b: til.b, h: til.h }], min: g.bunke };
  const mal = { b: k.b, h: k.h }, onske = k.plass?.[n] ?? (hjem && { x: hjem.x, y: hjem.y });
  const fri = (p: { x: number; y: number }) => p.x >= 0 && p.y >= 0 && p.x + mal.b <= KOL && p.y + mal.h <= RAD && !andre.some((a) => over({ ...p, ...mal }, a));
  const p = onske && fri(onske) ? onske : ledig(andre, mal.b, mal.h);
  if (!p) return null;
  const min = { ...(hjem ?? { id, type: k.type }), ...mal, ...p } as Flis;
  return { fliser: hjem ? for_.map((f) => (f.id === hjem.id ? min : andre.find((a) => a.id === f.id)!)) : [...andre, min], min: min.id };
}

/** Flisene i en bunke, også når det alt ligger en bunke der */
export const iBunke = (til: Flis, valgTil: Record<string, unknown>): Flis[] => (til.type === 'bunke' ? ((valgTil.fliser as Flis[]) ?? []) : [til]);

export type Forslag = { slag: 'liten'; b: number; h: number } | { slag: 'mindre'; f: Flis; b: number; h: number } | { slag: 'bunke'; f: Flis };
/** Det han kan velge når det er fullt. Høyst tre, og ingenting skjer før han trykker. `fast`: fliser som er låst. */
export function forslag(for_: Flis[], k: Kladd, vegg: string, fast: (f: Flis) => boolean, onsket?: { x: number; y: number }): Forslag[] {
  const andre = for_.filter((f) => !(k.fra?.vegg === vegg && f.id === k.fra.id)), ut: Forslag[] = [], mal = { b: k.b, h: k.h };
  let best: { b: number; h: number } | null = null;
  for (let b = k.b; b >= 1; b--) for (let h = k.h; h >= 1; h--) if (b * h < k.b * k.h && (!best || b * h > best.b * best.h) && ledig(andre, b, h)) best = { b, h };
  if (best) ut.push({ slag: 'liten', ...best });
  const der = onsket && andre.find((a) => over({ ...onsket, ...mal }, a)), rekke = [...andre].filter((f) => !fast(f)).sort((a, b) => Number(b.id === der?.id) - Number(a.id === der?.id) || b.b * b.h - a.b * a.h);
  for (const f of rekke) {
    const m = [f.h > 1 ? { b: f.b, h: Math.ceil(f.h / 2) } : null, f.b > 1 ? { b: 1, h: f.h } : null, f.b * f.h > 1 ? { b: 1, h: 1 } : null].find((x) => x && ledig(andre.map((a) => (a.id === f.id ? { ...a, ...x } : a)), k.b, k.h));
    if (m) { ut.push({ slag: 'mindre', f, ...m }); break; }
  }
  const lik = rekke.find((f) => f.id === der?.id) ?? rekke.find((f) => f.b === k.b && f.h === k.h) ?? rekke[0];
  if (lik) ut.push({ slag: 'bunke', f: lik });
  return ut;
}

/** Tar bort det en sending gjorde, og lar alt annet på veggen stå. `forrige`: flisene slik de var da den ble sendt. */
export function angreLegg(naa: Flis[], forrige: Flis[], k: Kladd, vegg: string, opp: Opp, min: string): Flis[] {
  const g = k.grep?.[`${vegg}.${opp}`];
  let ut = naa.filter((f) => f.id !== min);
  const inn = (id: string) => { const f = forrige.find((x) => x.id === id); if (!f || ut.some((x) => x.id === id)) return; const p = ut.some((a) => over(f, a)) ? ledig(ut, f.b, f.h) : f; if (p) ut = [...ut, { ...f, x: p.x, y: p.y }]; };
  inn(min);
  if (k.fra?.vegg === vegg) inn(k.fra.id);
  if (g?.slag === 'bunke') inn(g.id);
  if (g?.slag === 'mindre') ut = ut.map((f) => { if (f.id !== g.id || f.b !== g.b || f.h !== g.h) return f; const stor = { ...f, ...g.fra }; return ut.some((a) => a.id !== f.id && over(stor, a)) || stor.x + stor.b > KOL || stor.y + stor.h > RAD ? f : stor; });
  return ut;
}
