import { bland } from './stil';

// Sol, måne og farger på himmelen, regnet ut av klokka. Oslo når ingen sted er kjent.

const RAD = Math.PI / 180;
/** Solas høyde over horisonten i grader, og hvor langt den er kommet på buen (0 = øst, 1 = vest) */
export function sol(t: number, bredde = 59.9, lengde = 10.75) {
  const d = t / 86400000 - 10957.5, g = (357.529 + 0.98560028 * d) * RAD, q = 280.459 + 0.98564736 * d;
  const L = (q + 1.915 * Math.sin(g) + 0.02 * Math.sin(2 * g)) * RAD, e = 23.439 * RAD;
  const dekl = Math.asin(Math.sin(e) * Math.sin(L)), ra = Math.atan2(Math.cos(e) * Math.sin(L), Math.cos(L));
  const st = ((((18.697374558 + 24.06570982441908 * d) % 24) + 24) % 24) * 15 * RAD + lengde * RAD;
  const H = Math.atan2(Math.sin(st - ra), Math.cos(st - ra)), b = bredde * RAD;
  return { hoyde: Math.asin(Math.sin(b) * Math.sin(dekl) + Math.cos(b) * Math.cos(dekl) * Math.cos(H)) / RAD, bue: Math.min(1, Math.max(0, H / RAD / 200 + 0.5)) };
}
/** 0 = nymåne, 0,5 = fullmåne */
export const maane = (t: number) => { const f = ((t / 86400000 - 10957.5 - 5.26) / 29.530588) % 1; return f < 0 ? f + 1 : f; };

const TRINN: [grader: number, topp: string, bunn: string][] = [
  [-18, '#050A18', '#101B33'], [-10, '#0B1631', '#2A3558'], [-5, '#1C2B55', '#7A5670'], [-1, '#3A5284', '#E08A5F'], [4, '#5B86B8', '#F2C08A'], [12, '#4E92CC', '#BFDDF0'], [40, '#3A87CE', '#A9D6F2'],
];
export function himmelfarger(hoyde: number, graa = 0): [string, string] {
  let i = TRINN.findIndex((x) => x[0] >= hoyde);
  if (i < 0) i = TRINN.length - 1;
  const b = TRINN[i], a = TRINN[Math.max(0, i - 1)], k = b[0] === a[0] ? 0 : Math.min(1, Math.max(0, (hoyde - a[0]) / (b[0] - a[0])));
  const lys = hoyde > 0 ? '#9AA8B4' : hoyde > -8 ? '#5A6474' : '#1B2230';
  return [bland(bland(a[1], b[1], k), lys, graa * 0.75), bland(bland(a[2], b[2], k), lys, graa * 0.65)];
}
export type Vaerslag = { skyer: number; fall: 'regn' | 'sno' | null; torden: boolean };
/** Forstår både Yr-navn og SF-symboler */
export function vaerslag(symbol = '', temp = 5): Vaerslag {
  const s = symbol.toLowerCase(), sno = /snow|sno|snø/.test(s), regn = /rain|sleet|regn|drizzle|sludd/.test(s);
  const skyer = /fair|partly|lett|sun/.test(s) ? 0.35 : sno || regn || /cloud|sky(?!$)|skyet|fog|tåke/.test(s.replace('clearsky', '')) ? 1 : 0;
  return { skyer, fall: sno || (regn && temp < -0.5) ? 'sno' : regn ? 'regn' : null, torden: /thunder|torden|bolt/.test(s) };
}
export type Aarstid = 'vinter' | 'vaar' | 'sommer' | 'host';
export const aarstid = (d: Date): Aarstid => (['vinter', 'vinter', 'vaar', 'vaar', 'vaar', 'sommer', 'sommer', 'sommer', 'host', 'host', 'host', 'vinter'] as const)[d.getMonth()];
