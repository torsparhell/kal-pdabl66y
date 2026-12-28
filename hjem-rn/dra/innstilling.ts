import { useSyncExternalStore } from 'react';

// «Dra mellom fliser» er AV til Tor slår den på (28.12.2026: drag and drop «kan bli unødvendig frustrerende»).
export type DraValg = { paa: boolean; epostTilGjoreliste: boolean; epostTilFlis: boolean };
let valg: DraValg = { paa: false, epostTilGjoreliste: false, epostTilFlis: false }, lagre: ((v: DraValg) => void) | null = null;
const lyttere = new Set<() => void>();
const meld = () => lyttere.forEach((l) => l());
export const useDraValg = () => useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, () => valg);
/** Raden fra serveren. Alt annet enn et tydelig ja er av. */
export function draValgFraRad(v: unknown) {
  const o = (v && typeof v === 'object' ? v : {}) as Record<string, unknown>;
  const ny = { paa: o.paa === true, epostTilGjoreliste: o.epostTilGjoreliste === true, epostTilFlis: o.epostTilFlis === true };
  if (JSON.stringify(ny) !== JSON.stringify(valg)) { valg = ny; meld(); }
}
export function kobleDraLagring(f: typeof lagre) { lagre = f; }
export function settDraValg(e: Partial<DraValg>) { valg = { ...valg, ...e }; meld(); lagre?.(valg); }
