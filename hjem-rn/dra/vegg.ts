import { useSyncExternalStore } from 'react';

// Det fliser og draging trenger av veggen. App.tsx kobler det til med kobleVegg (se egne/KOBLE.md).
export type Plass = { x: number; y: number; b: number; h: number };
export type Resultat = { ok: boolean; angre?: () => void; feil?: string };
export type VeggKobling = {
  /** Ny flis med valgene ferdig satt. Uten plass finner veggen en ledig. `id` er den nye flisa. */
  leggTil: (type: string, valg: Record<string, unknown>, plass?: Plass) => Resultat & { id?: string };
  /** Endrer valgene i en flis som finnes. `angre` setter tilbake det som var. */
  settValg: (id: string, endring: Record<string, unknown>) => Resultat;
  /** Tar bort flisa, med veggens egen angre-boble */
  taBort: (id: string) => void;
  boble: (tekst: string, angre?: () => void) => void;
};
let vegg: VeggKobling | null = null;
const lyttere = new Set<() => void>();
export function kobleVegg(v: VeggKobling | null) { vegg = v; lyttere.forEach((l) => l()); }
export const veggen = () => vegg;
export const useVeggen = () => useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, veggen);
