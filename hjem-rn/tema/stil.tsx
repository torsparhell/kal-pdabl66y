import { createContext, useContext } from 'react';

// Det temaet og blyanten bestemmer for én flis. Flate, T og Knapp i felles.tsx leser dette, så alle flisene følger temaet av seg selv.

export type PyntSlag = 'ingen' | 'skinner' | 'blonde' | 'kvist' | 'sno' | 'klaff' | 'sloyfe' | 'spindel';
export type Stil = {
  /** Overstyrer flisas egen farge */
  farge?: string;
  hjorne: number; luft: number; skrift: string;
  /** All skrift i flisa. `vegg` er delen som gjelder hele veggen (profilen og temaet), uten valget på flisa. */
  skala: number; vegg: number;
  kant?: string; pynt: PyntSlag;
  /** Eget navn og symbol i tittelen */
  navn?: string; ikon?: string;
  /** 1 = tett, mindre = bakgrunnen skinner gjennom */
  glass: number;
};
export const VANLIG: Stil = { hjorne: 28, luft: 16, skrift: 'ui-rounded', skala: 1, vegg: 1, pynt: 'ingen', glass: 1 };
export const StilCtx = createContext<Stil>(VANLIG);
export const useStil = () => useContext(StilCtx);

/** Hvor tydelig fargen er: 0–255 i hver kanal */
export const rgb = (hex: string): [number, number, number] => { const n = parseInt(hex.slice(1, 7), 16); return [(n >> 16) & 255, (n >> 8) & 255, n & 255]; };
const hex2 = (v: number) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0');
export const tilHex = (r: number, g: number, b: number) => '#' + hex2(r) + hex2(g) + hex2(b);
export function bland(a: string, b: string, t: number) { const x = rgb(a), y = rgb(b); return tilHex(x[0] + (y[0] - x[0]) * t, x[1] + (y[1] - x[1]) * t, x[2] + (y[2] - x[2]) * t); }
export const medAlfa = (hex: string, a: number) => (a >= 1 ? hex : hex.slice(0, 7) + hex2(a * 255));
const lin = (v: number) => { const c = v / 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };
const lyshet = (h: string) => { const [r, g, b] = rgb(h); return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b); };
export const kontrast = (a: string, b: string) => { const x = lyshet(a), y = lyshet(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); };
