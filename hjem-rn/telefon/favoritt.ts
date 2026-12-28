import { nyId } from '../bro';
import { boble } from '../meny/butikk';
import { finnType } from '../meny/katalog';
import { alle, skriv } from '../meny/lager';
import { ledig } from '../meny/plass';
import { fliser, leggTil, profil } from '../meny/vegg';
import { tillattFor } from './tilgang';

// Favoritter: ferdig tilpassede fliser han vil ha for hånden (Tor 28.12.2026 kl. 13.17). Én rad per favoritt, «fav.<profil>.<id>», så to
// skjermer kan lagre samtidig. Valgene er en kopi: det han gjør med flisa på veggen, endrer ikke favoritten.

export type Favoritt = { id: string; type: string; b: number; h: number; tid: number; valg: Record<string, unknown> };
const rad = (id: string, p: string = profil()) => `fav.${p}.${id}`;
export const favoritter = (): Favoritt[] => alle<Favoritt>(`fav.${profil()}.`).map(([, f]) => f).filter((f) => f?.id && finnType(f.type) && tillattFor(f.type)).sort((a, b) => b.tid - a.tid);
const rene = (v: Record<string, unknown>) => Object.fromEntries(Object.entries(v).filter(([k, x]) => !['type', 'lik', 'forrige'].includes(k) && x != null).sort(([a], [b]) => a.localeCompare(b)));
export const favorittnavn = (f: { type: string; valg: Record<string, unknown> }) => (typeof f.valg.navn === 'string' && f.valg.navn) || (f.valg.beskrivelse as { navn?: string } | undefined)?.navn || finnType(f.type)?.navn || 'Flisa';

export type Innhold = { type: string; b: number; h: number; valg: Record<string, unknown> };
export const somLagret = (f: Favoritt | undefined, n: Innhold) => !!f && f.type === n.type && f.b === n.b && f.h === n.h && JSON.stringify(rene(f.valg)) === JSON.stringify(rene(n.valg));
/** Lagrer, eller oppdaterer den favoritten flisa kom fra. Svarer med id-en og hvordan det angres. */
export function lagreFavoritt(n: Innhold, id = nyId()): { id: string; angre: () => void } {
  const r = rad(id), for_ = favoritter().find((f) => f.id === id) ?? null;
  skriv(r, { id, type: n.type, b: n.b, h: n.h, tid: for_?.tid ?? Date.now(), valg: rene(n.valg) } satisfies Favoritt);
  return { id, angre: () => skriv(r, for_) };
}
export function fjernFavoritt(f: Favoritt) { const r = rad(f.id); skriv(r, null); boble(`${favorittnavn(f)} er ikke lenger favoritt`, () => skriv(r, f)); }

/** Ett trykk i «Legg til» på iPaden. De andre flisene står i ro. */
export function leggFavoritt(f: Favoritt): string | null {
  const p = ledig(fliser(), f.b, f.h);
  if (!p) { boble('Veggen er full. Ta bort en flis først'); return null; }
  return leggTil(f.type, f.valg, { hit: { ...p, b: f.b, h: f.h } });
}
