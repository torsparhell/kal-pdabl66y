import type { FlisType } from '../fliser/typer';
import { appFor } from '../telefon/tilgang';
import { listeValg } from './katalog';

// Mappene i «Legg til» (Tor 28.12.2026: «det var vanskelig å finne nye fliser da de ikke lå i noen mapper etter appen de kommer fra»).
// Samme mapper på iPaden, telefonen og bak blyanten på Smartflisa. Hvor en flis hører til, bestemmes av appFor (telefon/tilgang.ts),
// som også styrer hva Elisabeth ser. Her deles bare noen av dem finere, så mappa heter det appen heter.

export type Mappe = { id: string; navn: string; ikon: string; farge: string };
export const MAPPER: Mappe[] = [
  { id: 'jobb', navn: 'Jobb', ikon: 'tram.fill', farge: '#8A4AAD' }, { id: 'almanakk', navn: 'Almanakk', ikon: 'calendar', farge: '#C2410C' },
  { id: 'gjoreliste', navn: 'Gjøreliste', ikon: 'checklist', farge: '#1F7A4D' }, { id: 'handle', navn: 'Handle', ikon: 'cart.fill', farge: '#2F8F4E' },
  { id: 'brev', navn: 'Brev', ikon: 'envelope.fill', farge: '#1F87D1' }, { id: 'hus', navn: 'Home Assistant', ikon: 'lightbulb.fill', farge: '#B06A00' },
  { id: 'bilen', navn: 'Bilen', ikon: 'car.fill', farge: '#3A3A3C' }, { id: 'vaer', navn: 'Været', ikon: 'cloud.sun.fill', farge: '#2F6FA8' },
  { id: 'musikk', navn: 'Musikk', ikon: 'music.note', farge: '#8E2F63' }, { id: 'bilder', navn: 'Bilder', ikon: 'photo.fill', farge: '#7A2B8C' },
  { id: 'loft', navn: 'Løft', ikon: 'dumbbell.fill', farge: '#8A2F3E' }, { id: 'helse', navn: 'Apple Helse', ikon: 'heart.fill', farge: '#AE3D57' },
  { id: 'moter', navn: 'Møter', ikon: 'person.3.fill', farge: '#3D4C9E' }, { id: 'regnskap', navn: 'Regnskap', ikon: 'doc.text.fill', farge: '#0F6E6E' },
  { id: 'budsjett', navn: 'Budsjett', ikon: 'creditcard.fill', farge: '#7554CC' }, { id: 'gjory', navn: 'Gjøry', ikon: 'house.fill', farge: '#96477A' },
  { id: 'elisabeth', navn: 'Dine apper', ikon: 'moon.stars.fill', farge: '#7A2B5C' }, { id: 'oss', navn: 'Oss to', ikon: 'heart.fill', farge: '#AE3D57' },
  { id: 'gjester', navn: 'Gjester', ikon: 'hand.wave.fill', farge: '#B06A00' }, { id: 'hjemme', navn: 'Hjemme', ikon: 'square.grid.2x2.fill', farge: '#5E5040' },
  { id: 'egen', navn: 'Egne fliser', ikon: 'wand.and.stars', farge: '#5E3AA8' },
];
const FLIS: Record<string, string> = { loft: 'loft', handle: 'handle', mote: 'moter', kasserer: 'regnskap', frikjop: 'jobb', ferien: 'oss', folk: 'oss', sporsmaal: 'oss', gjestenett: 'gjester', gjestebok: 'gjester', gjester: 'gjester', monster: 'hjemme', hvorer: 'hjemme' };
const FRA: Record<string, string> = { hjemmet: 'hus', vegg: 'hjemme', lister: 'hjemme', forening: 'moter' };
export function mappeFor(t: FlisType): string {
  const type = t.type.split(':')[0];
  if (FLIS[type]) return FLIS[type];
  if (type.startsWith('e-')) return 'elisabeth';
  if (t.kilder.some((k) => /^helse/.test(k))) return 'helse';
  const a = appFor({ ...t, type });
  return FRA[a] ?? (MAPPER.some((m) => m.id === a) ? a : 'hjemme');
}
export const mappenavn = (id: string) => listeValg().mappenavn?.[id] || MAPPER.find((m) => m.id === id)?.navn || 'Hjemme';
/** I rekkefølgen hans. Nye mapper kommer på sin vanlige plass bakerst. */
export function mapper(): Mappe[] { const o = listeValg().mappeorden ?? []; return [...o.flatMap((id) => MAPPER.filter((m) => m.id === id)), ...MAPPER.filter((m) => !o.includes(m.id))]; }
/** Mappene som har noe i seg, med flisene i den rekkefølgen de kom */
export const iMapper = <T extends FlisType>(l: T[]): { m: Mappe; l: T[] }[] => mapper().map((m) => ({ m, l: l.filter((t) => mappeFor(t) === m.id) })).filter((x) => x.l.length);
