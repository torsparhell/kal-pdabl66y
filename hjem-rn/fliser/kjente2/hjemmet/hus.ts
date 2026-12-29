import type { Enhet } from '../../data';

// Det alle delene av Hjemmet trenger å vite om enhetene. Delene (Lys, Scener, Varme, Støvsuger, Bil, Musikk, Plan)
// ligger hver for seg, så én kan byttes uten at de andre røres.

export type Gjor = (handling: string, data: Record<string, unknown>, tekst?: string, angre?: () => void) => Promise<{ ok: boolean }>;
/** Navn og symbol han har valgt selv, per enhet */
export type Egne = Record<string, { navn?: string; ikon?: string }>;
export type EgenScene = { id: string; navn: string; ikon: string; lys: { id: string; paa: boolean; styrke?: number; farge?: number[]; kelvin?: number }[] };

export const erPaa = (e: Enhet) => !['off', 'unavailable', 'unknown', 'idle', 'docked', 'paused', 'standby', ''].includes(e.tilstand);
/** Bilen har tilstanden «parkert» eller «kjører». Om den varmes, står for seg, og bare et klart ja fra serveren teller. */
export const varmer = (e: Enhet) => e.attr.varm === true;
export const borte = (e: Enhet) => e.tilstand === 'unavailable' || e.tilstand === 'unknown';
const tall = (e: Enhet, k: string) => (typeof e.attr[k] === 'number' ? (e.attr[k] as number) : undefined);
export const attr = tall;
/** Lysstyrken i prosent. Lys uten dimming er 100 når de er på. */
export const styrke = (e: Enhet) => (erPaa(e) ? Math.max(1, Math.round((tall(e, 'brightness') ?? 255) / 2.55)) : 0);
export const kanStyrke = (e: Enhet) => e.kan.includes('styrke') || tall(e, 'brightness') !== undefined;
export const kanFarge = (e: Enhet) => e.kan.includes('farge') || e.kan.includes('kelvin');

const hex = (r: number[]) => '#' + r.map((x) => Math.max(0, Math.min(255, Math.round(x))).toString(16).padStart(2, '0')).join('');
const VARME: [number, number[]][] = [[2000, [255, 166, 87]], [2700, [255, 197, 138]], [4000, [255, 226, 192]], [6500, [255, 250, 244]]];
export function kelvinFarge(k: number) {
  const i = Math.max(1, VARME.findIndex(([x]) => x >= k)), [a, fa] = VARME[i - 1] ?? VARME[2], [b, fb] = VARME[i] ?? VARME[3], t = Math.min(1, Math.max(0, (k - a) / (b - a)));
  return hex(fa.map((x, j) => x + (fb[j] - x) * t));
}
/** Fargen lampa lyser i nå */
export function lysfarge(e: Enhet) {
  const r = e.attr.rgb_color;
  if (Array.isArray(r) && r.length === 3 && tall(e, 'color_temp_kelvin') === undefined) return hex(r as number[]);
  return kelvinFarge(tall(e, 'color_temp_kelvin') ?? 2700);
}
/** Slik lampa står nå, så den kan settes tilbake */
export const slikNa = (e: Enhet) => ({ id: e.id, paa: erPaa(e), ...(erPaa(e) ? { styrke: styrke(e), ...(tall(e, 'color_temp_kelvin') !== undefined ? { kelvin: tall(e, 'color_temp_kelvin') } : Array.isArray(e.attr.rgb_color) ? { farge: e.attr.rgb_color as number[] } : {}) } : {}) });

export const romListe = (alle: Enhet[]) => [...new Set(alle.filter((e) => e.slag === 'lys').map((e) => e.rom ?? 'Andre lys'))].map((navn) => ({ navn, lys: alle.filter((e) => e.slag === 'lys' && (e.rom ?? 'Andre lys') === navn), andre: alle.filter((e) => e.slag !== 'lys' && e.rom === navn) }));
const ROMIKON: [RegExp, string][] = [[/stue/i, 'sofa.fill'], [/kjøkken/i, 'fork.knife'], [/sov/i, 'bed.double.fill'], [/bad|dusj/i, 'shower.fill'], [/gang|entr/i, 'door.left.hand.closed'], [/kontor/i, 'desktopcomputer'], [/ute|terrasse|platting/i, 'leaf.fill']];
export const romIkon = (n: string) => ROMIKON.find(([r]) => r.test(n))?.[1] ?? 'lightbulb.fill';
const SCENEIKON: [RegExp, string][] = [[/film|kino|tv/i, 'film.fill'], [/gjest|besøk|fest/i, 'person.2.fill'], [/natt|sove|legg/i, 'moon.stars.fill'], [/vakt|jobb/i, 'tram.fill'], [/morgen/i, 'sunrise.fill'], [/mat|middag/i, 'fork.knife'], [/les/i, 'book.fill'], [/ferie|bort/i, 'airplane']];
export const sceneIkon = (n: string) => SCENEIKON.find(([r]) => r.test(n))?.[1] ?? 'sparkles';

export const settLys = (gjor: Gjor, e: Enhet, til: Record<string, unknown>, tekst?: string) => { const for_ = slikNa(e); return gjor('hus.lys', { id: e.id, ...til }, tekst, () => { gjor('hus.lys', for_); }); };
export const settFlere = (gjor: Gjor, lys: Enhet[], paa: boolean, tekst: string) => { const for_ = lys.map(slikNa); return gjor('hus.flereLys', { lys: lys.map((e) => ({ id: e.id, paa })) }, tekst, () => { gjor('hus.flereLys', { lys: for_ }); }); };
