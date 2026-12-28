import { useSyncExternalStore } from 'react';
import { type Beskrivelse, lesBeskrivelse } from './skjema/skjema';

// Forslagene fra Claude. Appen kobler til Edge-funksjonen hjem-flis med kobleKI (se KOBLE.md). Uten kobling: bare malene.

export type Bestilling = { onske: string; naa?: Beskrivelse };
export type KI = {
  /** Sender bestillingen til hjem-flis og gir svaret slik det kom */
  spor: (b: Bestilling) => Promise<unknown>;
  /** Tar opp tale og gir teksten. Uten den brukes mikrofonen på tastaturet. */
  lytt?: () => Promise<string>;
  /** Feil som skal finnes igjen (app_feil) */
  logg?: (sted: string, tekst: string) => void;
};
let ki: KI | null = null;
const lyttere = new Set<() => void>();
export function kobleKI(k: KI | null) { ki = k; lyttere.forEach((l) => l()); }
export const useKI = () => useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, () => ki);

const TID = 60000;
/** To forslag til en ny flis, eller ett når en flis skal endres. Alltid kontrollert med skjemaet før noe vises. */
export async function forslag(k: KI, b: Bestilling): Promise<{ forslag: Beskrivelse[]; feil?: string }> {
  let ur: ReturnType<typeof setTimeout> | undefined;
  try {
    const svar = await Promise.race([k.spor(b), new Promise<never>((_, nei) => { ur = setTimeout(() => nei(new Error('Claude svarte ikke')), TID); })]) as { forslag?: unknown; feil?: unknown } | null;
    if (typeof svar?.feil === 'string') throw new Error(svar.feil);
    const lest = (Array.isArray(svar?.forslag) ? svar.forslag : []).slice(0, 2).map(lesBeskrivelse);
    lest.forEach((l) => { if (!l.ok) k.logg?.('vegg.egenflis', l.feil); });
    const gode = lest.flatMap((l) => (l.ok ? [l.b] : []));
    return gode.length ? { forslag: gode } : { forslag: [], feil: 'Det ble ikke en flis av det. Si det gjerne på en annen måte.' };
  } catch (e) {
    const tekst = e instanceof Error ? e.message : String(e);
    k.logg?.('vegg.egenflis', tekst);
    return { forslag: [], feil: tekst };
  } finally { clearTimeout(ur); }
}
