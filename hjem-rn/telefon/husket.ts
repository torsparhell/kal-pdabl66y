import { hent, skriv } from '../meny/lager';

// En flis som byttes ut, husker valgene sine til neste gang samme type legges til (Tor 28.12.2026 kl. 13.17). Brukes én gang.

/** Egne fliser og bunker er forskjellige fra gang til gang. De ligger i «Tatt bort før» i stedet. */
const IKKE = new Set(['egen', 'bunke', 'smart']), TOM = new Set(['type', 'forrige', 'visSlutt', 'visHendelse', 'utkast']);
const rad = (p: string, type: string) => `husket.${p}.${type}`;
export const husket = (p: string, type: string): Record<string, unknown> => hent<Record<string, unknown> | null>(rad(p, type), null) ?? {};
export function husk(p: string, type: string, valg: Record<string, unknown>) { if (!IKKE.has(type)) skriv(rad(p, type), Object.fromEntries(Object.entries(valg).filter(([k, v]) => !TOM.has(k) && v != null))); }
export function settHusket(p: string, type: string, v: Record<string, unknown>) { skriv(rad(p, type), Object.keys(v).length ? v : null); }
/** Henter valgene og glemmer dem, så den neste av samme type starter på nytt */
export function brukHusket(p: string, type: string) { const v = husket(p, type); if (Object.keys(v).length) skriv(rad(p, type), null); return v; }
