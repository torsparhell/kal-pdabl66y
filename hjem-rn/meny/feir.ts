import { lagButikk } from './lager';
import { spill } from './lyd';

// Feiringen som vises nå. Tegnes av tema/feiring.tsx.
export type Feiring = { nr: number; tekst: string; slag?: string };
let nr = 0;
export const feirB = lagButikk<Feiring | null>(null);
export function feir(tekst: string, slag?: string) { feirB.sett({ nr: ++nr, tekst, slag }); spill('feiring'); }
