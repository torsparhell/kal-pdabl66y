import { lagButikk } from './lagbutikk';

export const bobleramme = lagButikk<{ x: number; y: number; b: number; h: number }[]>([]);
/** Bare boblen på veggen melder plassen. Den i et ark ligger foran alt, og skal ikke ta den bort når arket lukkes. */
export const meldBobleramme = (paaVeggen: boolean, r: { x: number; y: number; b: number; h: number }[]) => { if (paaVeggen) bobleramme.sett(r); };
