import type { Kategori } from '../fliser/typer';
import type { PyntSlag, Stil } from './stil';

// Ett trykk bytter farger, hjørner, skrift, pynt og bakgrunn samtidig. Innholdet i flisene er det samme.

export type TemaId = 'vanlig' | 'lokforer' | 'goth' | 'skandinavisk' | 'jul' | 'retro' | 'mai17' | 'halloween';
export type Tema = {
  id: TemaId; navn: string; ikon: string; under: string;
  /** Bakgrunnen øverst og nederst, lys og mørk */
  lys: [string, string]; mork: [string, string];
  /** Åtte farger å fordele på flisene. Tomt: flisas egen farge. Alle tåler hvit tekst. */
  farger: string[];
  hjorne: number; luft: number; skrift: string; kant?: string; pynt: PyntSlag;
  /** Fargen på det som er tegnet i bakgrunnen */
  strek: string;
  feiring: string;
};

export const KATEGORIER: Kategori[] = ['Jobb og reise', 'Hjemme', 'Oss', 'Mat og lister', 'Musikk og bilder', 'Tid og vær', 'Prosjekter', 'Moro', 'Gjester', 'Penger og post'];

export const TEMAER: Tema[] = [
  { id: 'vanlig', navn: 'Vanlig', ikon: 'square.grid.2x2.fill', under: 'Flisenes egne farger', lys: ['#F2F2F7', '#E6E6EE'], mork: ['#000000', '#101014'], farger: [], hjorne: 28, luft: 16, skrift: 'ui-rounded', pynt: 'ingen', strek: '#8E8E93', feiring: 'konfetti' },
  { id: 'lokforer', navn: 'Lokfører', ikon: 'tram.fill', under: 'Fjell, skinner og signallys', lys: ['#C9DBE6', '#8FA9B5'], mork: ['#0B1926', '#16303F'], farger: ['#17324D', '#1F5A4A', '#75490F', '#3B4149', '#7E3322', '#26597A', '#46552A', '#503C66'], hjorne: 14, luft: 16, skrift: 'DIN Alternate', kant: '#F2C14E55', pynt: 'skinner', strek: '#F2C14E', feiring: 'tog' },
  { id: 'goth', navn: 'Søt goth', ikon: 'moon.stars.fill', under: 'Måne, flaggermus og blonder', lys: ['#EBCFE0', '#B58BB0'], mork: ['#1A0F24', '#3A1C42'], farger: ['#4A1E4F', '#7A2B5C', '#2E2140', '#87395F', '#3B2A5E', '#5C1F3A', '#57407A', '#1F1A2B'], hjorne: 34, luft: 18, skrift: 'Baskerville', kant: '#F3B6D580', pynt: 'blonde', strek: '#F3B6D5', feiring: 'flaggermus' },
  { id: 'skandinavisk', navn: 'Skandinavisk', ikon: 'leaf.fill', under: 'Lin, tre og dempede farger', lys: ['#F3EEE4', '#DDD3C2'], mork: ['#23231F', '#37342C'], farger: ['#4A5D50', '#475A6C', '#764C37', '#645438', '#455C67', '#704C56', '#5C544A', '#435E4A'], hjorne: 20, luft: 20, skrift: 'Avenir Next', pynt: 'kvist', strek: '#A08C6A', feiring: 'blader' },
  { id: 'jul', navn: 'Jul', ikon: 'snowflake', under: 'Snø, gran og stjernelys', lys: ['#CFE0EA', '#EEF4F7'], mork: ['#0B1B2E', '#1D3A4A'], farger: ['#1D4D3A', '#692435', '#6E5010', '#24574B', '#243B5A', '#54352E', '#355A2A', '#542A48'], hjorne: 26, luft: 16, skrift: 'ui-rounded', kant: '#FFFFFF40', pynt: 'sno', strek: '#F4D58A', feiring: 'sno' },
  { id: 'retro', navn: 'Retro stasjon', ikon: 'clock.fill', under: 'Vendetavle, emalje og messing', lys: ['#E8DDC4', '#CDBD98'], mork: ['#1B1712', '#352B1E'], farger: ['#1E1E1C', '#2F4A3B', '#5B3A1E', '#24374A', '#622B20', '#3B3A34', '#66490C', '#45324A'], hjorne: 6, luft: 16, skrift: 'American Typewriter', kant: '#D9B45A88', pynt: 'klaff', strek: '#D9B45A', feiring: 'tog' },
  { id: 'mai17', navn: '17. mai', ikon: 'flag.fill', under: 'Bjørkeløv, bånd og blå himmel', lys: ['#BFE0F5', '#E9F5E1'], mork: ['#10274A', '#1F4A3A'], farger: ['#1C3F7A', '#28643A', '#80283A', '#36588A', '#42611F', '#52437A', '#205468', '#6E5010'], hjorne: 22, luft: 16, skrift: 'ui-rounded', kant: '#FFFFFF55', pynt: 'sloyfe', strek: '#FFFFFF', feiring: 'konfetti' },
  { id: 'halloween', navn: 'Halloween', ikon: 'moon.haze.fill', under: 'Gresskar, tåke og spindelvev', lys: ['#E9B27A', '#8C5A7A'], mork: ['#120B1C', '#3A1D3A'], farger: ['#2A1B3D', '#8F3B0C', '#3E4A1C', '#1B1A26', '#5A2A5E', '#6E360F', '#243A3A', '#4A1E2E'], hjorne: 18, luft: 16, skrift: 'ui-rounded', kant: '#F08A2455', pynt: 'spindel', strek: '#F08A24', feiring: 'flaggermus' },
];
export const tema = (id?: string): Tema => TEMAER.find((t) => t.id === id) ?? TEMAER[0];

const hash = (s: string) => [...s].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7);
/** Fargen en flis får i temaet. Samme flis har alltid samme farge, og fliser i samme kategori hører sammen. */
export function temaFarge(t: Tema, type: string, kategori?: Kategori): string | undefined {
  if (!t.farger.length) return undefined;
  const k = kategori ? KATEGORIER.indexOf(kategori) : hash(type);
  return t.farger[(k + (hash(type) % 2) * 3) % t.farger.length];
}

export const SKRIFTER: { v: string; navn: string }[] = [
  { v: '', navn: 'Temaets egen' }, { v: 'ui-rounded', navn: 'Rund' }, { v: 'System', navn: 'Vanlig' }, { v: 'DIN Alternate', navn: 'Skilt' },
  { v: 'Avenir Next', navn: 'Lett' }, { v: 'Baskerville', navn: 'Bok' }, { v: 'American Typewriter', navn: 'Skrivemaskin' },
];

export function temaStil(t: Tema, e: { hjorne?: number; luft?: number; skrift?: string; skala?: number; glass?: boolean } = {}): Stil {
  return { hjorne: e.hjorne ?? t.hjorne, luft: e.luft ?? t.luft, skrift: e.skrift || t.skrift, skala: e.skala ?? 1, vegg: e.skala ?? 1, kant: t.kant, pynt: t.pynt, glass: e.glass ? 0.86 : 1 };
}

/** Første påskedag (Gauss), til høytidene som flytter seg */
export function paaske(aar: number) {
  const a = aar % 19, b = Math.floor(aar / 100), c = aar % 100, d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25), g = Math.floor((b - f + 1) / 3);
  const h = (19 * a + b - d - g + 15) % 30, i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451);
  const n = h + l - 7 * m + 114;
  return new Date(aar, Math.floor(n / 31) - 1, (n % 31) + 1, 12);
}
/** Temaet som hører til dagen, når «Følg høytidene» er på */
export function hoytidstema(d: Date): TemaId | null {
  const n = (d.getMonth() + 1) * 100 + d.getDate();
  if (n >= 1201 || n <= 106) return 'jul';
  if (n >= 514 && n <= 517) return 'mai17';
  if (n >= 1025 && n <= 1031) return 'halloween';
  return null;
}
