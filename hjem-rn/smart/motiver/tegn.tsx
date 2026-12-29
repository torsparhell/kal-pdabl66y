import { createElement, type ReactNode } from 'react';
import { Circle, Ellipse, G, Path, Rect } from 'react-native-svg';

// Byggeklossene til motivene. Flata er 320 × 96. Flate former i få farger, ingen skrift.

/** Hvordan et lag beveger seg før det faller til ro. `o` er punktet det dreier eller vokser rundt. */
export type Bevegelse = {
  slag: 'opp' | 'smell' | 'fall' | 'gli' | 'vugg' | 'puls' | 'blink' | 'damp' | 'sprett' | 'voks';
  o?: [number, number]; ms?: number; vent?: number; /** Hvor mange ganger det går før det står stille */ ganger?: number;
  /** gli: hvor langt til venstre det starter. fall: hvor høyt. vugg: grader. opp, damp og sprett: hvor langt. */ n?: number;
};
export type Lag = { t: ReactNode; b?: Bevegelse };
export type Scene = { navn: string; bg: string; lag: Lag[] };

export const g = (...e: ReactNode[]) => createElement(G, null, ...e);
export const c = (x: number, y: number, r: number, f: string, o?: number) => <Circle cx={x} cy={y} r={r} fill={f} opacity={o} />;
export const e = (x: number, y: number, rx: number, ry: number, f: string, o?: number) => <Ellipse cx={x} cy={y} rx={rx} ry={ry} fill={f} opacity={o} />;
export const r = (x: number, y: number, w: number, h: number, f: string, rx = 0) => <Rect x={x} y={y} width={w} height={h} rx={rx} fill={f} />;
export const p = (d: string, f: string, o?: number) => <Path d={d} fill={f} opacity={o} />;
export const s = (d: string, f: string, w = 3, o?: number) => <Path d={d} stroke={f} strokeWidth={w} fill="none" strokeLinecap="round" strokeLinejoin="round" opacity={o} />;
export const flytt = (x: number, y: number, sk: number, ...b: ReactNode[]) => createElement(G, { transform: `translate(${x} ${y}) scale(${sk})` }, ...b);
export const lag = (t: ReactNode, slag?: Bevegelse['slag'], b: Omit<Bevegelse, 'slag'> = {}): Lag => (slag ? { t, b: { slag, ...b } } : { t });

export const bakke = (f: string, y = 80) => p(`M0 ${y}Q80 ${y - 8} 160 ${y}T320 ${y}V96H0z`, f);
export const straaler = (x: number, y: number, r1: number, r2: number, n: number, f: string, w = 3) => s(Array.from({ length: n }, (_, i) => { const a = (i / n) * Math.PI * 2; return `M${(x + Math.cos(a) * r1).toFixed(1)} ${(y + Math.sin(a) * r1).toFixed(1)}L${(x + Math.cos(a) * r2).toFixed(1)} ${(y + Math.sin(a) * r2).toFixed(1)}`; }).join(''), f, w);
export const gran = (x: number, y: number, h: number, f: string) => p(`M${x} ${y - h}l${h * 0.22} ${h * 0.38}h${-h * 0.09}l${h * 0.19} ${h * 0.34}h${-h * 0.1}l${h * 0.14} ${h * 0.28}h${-h * 0.72}l${h * 0.14} ${-h * 0.28}h${-h * 0.1}l${h * 0.19} ${-h * 0.34}h${-h * 0.09}z`, f);
export const hjerte = (x: number, y: number, k: number, f: string) => flytt(x, y, k, p('M0 8C-15 -3 -9 -15 0 -8C9 -15 15 -3 0 8z', f));
export const stjerne = (x: number, y: number, k: number, f: string) => flytt(x, y, k, p('M0 -10L2.9 -3.6L9.8 -3L4.6 1.6L6.2 8.4L0 4.8L-6.2 8.4L-4.6 1.6L-9.8 -3L-2.9 -3.6z', f));
export const prikker = (n: number, fro: number, f: string, h = 70, st = 1.6) => { let v = fro * 9301 + 49297; const t = () => (v = (v * 9301 + 49297) % 233280) / 233280; return g(...Array.from({ length: n }, () => c(Math.round(t() * 316) + 2, Math.round(t() * h) + 4, st * (0.6 + t() * 0.8), f))); };
export const sky = (x: number, y: number, k: number, f: string) => flytt(x, y, k, p('M-26 12Q-38 12 -38 2Q-38 -8 -27 -8Q-24 -20 -10 -20Q2 -20 6 -11Q22 -14 24 0Q36 0 36 7Q36 12 28 12z', f));
export const damp = (x: number, y: number, f = '#FFFFFF') => s(`M${x} ${y}q-5 -6 0 -12t0 -12`, f, 2.5, 0.7);
export const person = (x: number, y: number, k: number, f: string, hud = '#F2C9A5') => flytt(x, y, k, p('M-13 24V8Q-13 -4 0 -4T13 8V24z', f), c(0, -14, 9, hud));
export const boble = (x: number, y: number, b: number, f: string, hale: 1 | -1 = 1) => g(r(x - b / 2, y - 11, b, 22, f, 9), p(`M${x + hale * 6} ${y + 9}l${hale * 8} 9l${hale * -14} -9z`, f), c(x - 8, y, 2, '#1B2233'), c(x, y, 2, '#1B2233'), c(x + 8, y, 2, '#1B2233'));
