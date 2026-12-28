import type { Flis } from '../bro';
import { ledig, over } from '../meny/plass';

// Fliser som er slått av for en profil, ligger i raden, men vises ikke. Slås de på igjen, kommer de tilbake der de sto.

/** Det som skal lagres når veggen endres: det nye, og det som er skjult */
export const medSkjulte = (raa: Flis[], ny: Flis[], vises: (f: Flis) => boolean): Flis[] => { const har = new Set(ny.map((f) => f.id)); return [...ny, ...raa.filter((f) => !har.has(f.id) && !vises(f))]; };
/** Har noe annet tatt plassen imens, får den som kommer tilbake, en ledig plass, om nødvendig mindre. Er det fullt, venter den i raden. */
export function utenKrasj(l: Flis[]): Flis[] {
  if (!l.some((f, i) => l.some((g, j) => j < i && over(f, g)))) return l;
  const ut: Flis[] = [];
  for (const f of l) {
    if (!ut.some((g) => over(f, g))) { ut.push(f); continue; }
    for (const [b, h] of [[f.b, f.h], [f.b, 1], [1, f.h], [1, 1]]) { const p = b <= f.b && h <= f.h && ledig(ut, b, h); if (p) { ut.push({ ...f, ...p, b, h }); break; } }
  }
  return ut;
}
