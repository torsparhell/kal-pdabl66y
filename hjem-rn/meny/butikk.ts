import { lagButikk } from './lager';
import { veggvalg } from './veggvalg';

// Angre-bobla og lista over det siste som er gjort. Ett sted for hele veggen, også når et ark ligger foran.

export type Boble = { nr: number; tekst: string; angre?: () => void };
export type Gjort = { nr: number; tid: number; tekst: string; angre?: () => void };
let nr = 0, ur: ReturnType<typeof setTimeout> | undefined;
export const bobleB = lagButikk<Boble | null>(null);
export const gjortB = lagButikk<Gjort[]>([]);

export function boble(tekst: string, angre?: () => void) {
  const b = { nr: ++nr, tekst, angre };
  if (angre) gjortB.sett([{ ...b, tid: Date.now() }, ...gjortB.les()].slice(0, 20));
  bobleB.sett(b);
  clearTimeout(ur);
  ur = setTimeout(() => bobleB.sett(null), veggvalg().angreTid * 1000);
}
export function angre(n: number) {
  const g = gjortB.les().find((x) => x.nr === n) ?? bobleB.les();
  g?.angre?.();
  gjortB.sett(gjortB.les().filter((x) => x.nr !== n));
  if (bobleB.les()?.nr === n) bobleB.sett(null);
}
