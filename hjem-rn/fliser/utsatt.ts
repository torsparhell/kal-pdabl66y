// «Noe annet» (Tor 30.12.2026): en kjip husarbeidsoppgave viker for andre i tre dager. Den forsvinner ikke: er det ikke noe
// annet å vise, står den der likevel. Når den kommer igjen, står det bonus på den. Databasen fyller inn «sist» og «slag»
// (når den sist ble gjort, eller når den forfalt) og gir bonuspoengene når den krysses av.
import { boble } from '../meny/butikk';
import { hent, skriv } from '../meny/lager';
import { lest, type Utsettelse, utsatte } from './utsatt-regn';

export { bonusFor, ordne, utsatte } from './utsatt-regn';
const RAD = 'husarbeid.utsatt', DAGER = 3, DOGN = 86400000;
lest.utsatte = () => hent<Record<string, Utsettelse>>(RAD, {});

export function utsett(id: string) {
  const for_ = utsatte()[id];
  skriv(RAD, { ...utsatte(), [id]: { ...for_, brukt: undefined, til: Date.now() + DAGER * DOGN } });
  boble('Den får vente', () => { const u = { ...utsatte() }; if (for_) u[id] = for_; else delete u[id]; skriv(RAD, u); });
}
