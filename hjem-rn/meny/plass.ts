import type { Flis } from '../bro';

// Regnestykkene for rutenettet, uten tegning. Samme regler som i App.tsx (KOBLE.md: App henter dem herfra, så de bare finnes ett sted).

export const KOL = 3, RAD = 4;
export type Plass = { x: number; y: number; b: number; h: number };
export const over = (a: Plass, b: Plass) => a.x < b.x + b.b && b.x < a.x + a.b && a.y < b.y + b.h && b.y < a.y + a.h;

export function ledig(andre: Plass[], b: number, h: number): { x: number; y: number } | null {
  for (let y = 0; y + h <= RAD; y++) for (let x = 0; x + b <= KOL; x++) if (!andre.some((a) => over({ x, y, b, h }, a))) return { x, y };
  return null;
}
/** Setter flisa på plass. De den havner oppå, flyttes til ledig sted. Får de ikke plass, gjelder ikke flyttingen. */
export function plasser(alle: Flis[], f: Flis): Flis[] | null {
  let ut = [...alle.filter((a) => a.id !== f.id && !over(a, f)), f];
  for (const t of alle.filter((a) => a.id !== f.id && over(a, f)).sort((a, b) => b.b * b.h - a.b * a.h)) {
    const p = ledig(ut, t.b, t.h);
    if (!p) return null;
    ut = [...ut, { ...t, ...p }];
  }
  return ut;
}
/** Flisa i akkurat den størrelsen: ledig plass først, ellers der de som ligger i veien kan flyttes */
export function medStr(alle: Flis[], f: Flis): Flis[] | null {
  const p = ledig(alle, f.b, f.h);
  if (p) return [...alle, { ...f, ...p }];
  for (let y = 0; y + f.h <= RAD; y++) for (let x = 0; x + f.b <= KOL; x++) { const ut = plasser(alle, { ...f, x, y }); if (ut) return ut; }
  return null;
}
/** Den største som får plass, høyst så stor som ønsket */
export function storste(alle: Flis[], b: number, h: number): { b: number; h: number } | null {
  let best: { b: number; h: number } | null = null;
  for (let bb = b; bb >= 1; bb--) for (let hh = h; hh >= 1; hh--) if ((!best || bb * hh > best.b * best.h) && medStr(alle, { id: '§', type: '', x: 0, y: 0, b: bb, h: hh })) best = { b: bb, h: hh };
  return best;
}
/** Flytter flisene oppover når en er skjult, så det ikke blir hull midt på veggen */
export function pakk<F extends Plass>(alle: F[]): F[] {
  const ut: F[] = [];
  for (const f of [...alle].sort((a, b) => a.y - b.y || a.x - b.x)) {
    let y = f.y;
    while (y > 0 && !ut.some((a) => over({ ...f, y: y - 1 }, a))) y--;
    ut.push({ ...f, y });
  }
  return ut;
}
/** Setter opp en vegg fra en ønskeliste, i rekkefølge. Det som ikke får plass, prøves mindre, og hoppes ellers over. */
export function settOpp(onsker: Flis[]): Flis[] {
  let ut: Flis[] = [];
  for (const o of onsker) for (const [b, h] of [[o.b, o.h], [o.b, 1], [1, o.h], [1, 1]]) {
    if (b > o.b || h > o.h) continue;
    const p = ledig(ut, b, h);
    if (p) { ut = [...ut, { ...o, ...p, b, h }]; break; }
  }
  return ut;
}
