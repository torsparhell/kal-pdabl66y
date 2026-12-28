import { useSyncExternalStore } from 'react';
import { les, useTilstand } from '../bro';

// Det menyene husker, ligger i de samme radene som veggen («hjem.prove.rn.…»), så iPadene og telefonen er like.
// bro.ts gir fra seg to funksjoner (se KOBLE.md). Før det er gjort, og i prøven, blir alt i minnet.

export const P = 'hjem.prove.rn.';
type Skriver = { skriv: (id: string, v: unknown) => void; slett: (id: string) => void };
let ut: Skriver | null = null;
let lokalt: Record<string, unknown> = {};
let endret = 0;
const lyttere = new Set<() => void>();

export function kobleLager(s: Skriver) { ut = s; }
export function hent<T>(id: string, standard: T): T {
  const l = ut ? undefined : lokalt[id];
  return ((l !== undefined ? l : les().rader[P + id]) as T) ?? standard;
}
export function skriv(id: string, v: unknown) {
  if (ut) { if (v == null) ut.slett(id); else ut.skriv(id, v); return; }
  lokalt = { ...lokalt, [id]: v ?? null }; endret++; lyttere.forEach((l) => l());
}
/** Alle radene som begynner med noe, uten det foran */
export function alle<T>(foran: string): [string, T][] {
  const r: Record<string, T> = {};
  for (const [k, v] of Object.entries(les().rader)) if (k.startsWith(P + foran)) r[k.slice((P + foran).length)] = v;
  if (!ut) for (const [k, v] of Object.entries(lokalt)) if (k.startsWith(foran)) { if (v == null) delete r[k.slice(foran.length)]; else r[k.slice(foran.length)] = v as T; }
  return Object.entries(r);
}
/** Tegner på nytt når noe i radene er endret */
export function useLager() {
  useTilstand();
  useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, () => endret);
}
export function useRad<T>(id: string, standard: T): [T, (v: T) => void] { useLager(); return [hent(id, standard), (v) => skriv(id, v)]; }

/** Liten butikk for ting som bare gjelder denne skjermen akkurat nå */
export function lagButikk<T>(start: T) {
  let v = start;
  const l = new Set<() => void>();
  return {
    les: () => v,
    sett: (ny: T) => { if (ny === v) return; v = ny; l.forEach((f) => f()); },
    bruk: () => useSyncExternalStore((f) => { l.add(f); return () => { l.delete(f); }; }, () => v),
  };
}
/** Id-ene til flisene som ikke har noe å vise nå */
export const tommeB = lagButikk<Set<string>>(new Set());
