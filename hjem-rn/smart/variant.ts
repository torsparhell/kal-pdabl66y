// Smartflis låst og Smartflis åpen (Tor 29.12.2026). Hvilken en flis er, bestemmes av veggen den står på (variantFor i meny/vegg.ts).

export type Variant = 'laast' | 'aapen';
export const VARIANTER: Variant[] = ['laast', 'aapen'];
export const VARIANT: Record<Variant, { navn: string; kort: string; ikon: string; farge: string; lys: string; vegg: string }> = {
  laast: { navn: 'Smartflis låst', kort: 'Låst', ikon: 'lock.fill', farge: '#3C62C8', lys: '#9DB7FF', vegg: 'den låste veggen' },
  aapen: { navn: 'Smartflis åpen', kort: 'Åpen', ikon: 'lock.open.fill', farge: '#A85A14', lys: '#FFC27A', vegg: 'den åpne veggen' },
};
/** Det en ny Smartflis viser fra start. Ligger som `std` i valgene; flisene fra før beholder det de hadde. */
export const FRA_START: Record<Variant, string[]> = { laast: ['kalender'], aapen: ['kalender', 'jobb', 'gjoremal', 'husarbeid', 'brev', 'budsjett', 'nestetog', 'bursdager', 'billetter', 'maskinene', 'ukasomgikk', 'sesongen', 'husstrom'] };
export const fraStart = (std: unknown): string[] | undefined => (std === 'laast' || std === 'aapen' ? FRA_START[std] : undefined);
