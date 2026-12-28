import { useSyncExternalStore } from 'react';

/** En verdi flere deler av veggen følger, bare i minnet */
export function lagButikk<T>(start: T) {
  let v = start;
  const l = new Set<() => void>();
  return {
    les: () => v,
    sett: (ny: T) => { if (ny === v) return; v = ny; l.forEach((f) => f()); },
    bruk: () => useSyncExternalStore((f) => { l.add(f); return () => { l.delete(f); }; }, () => v),
  };
}
