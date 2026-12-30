// «Noe annet» (Tor 30.12.2026): en kjip husarbeidsoppgave viker for andre i tre dager. Den forsvinner ikke: er det ikke noe
// annet å vise, står den der likevel. Når den kommer igjen, står det bonus på den. Databasen fyller inn «sist» og «slag»
// (når den sist ble gjort, eller når den forfalt) og gir bonuspoengene når den krysses av.
import { boble } from '../meny/butikk';
import { hent, skriv } from '../meny/lager';
import { lest, type Utsettelse, utsatte } from './utsatt-regn';

export { bonusFor, ordne, utsatte } from './utsatt-regn';
const RAD = 'husarbeid.utsatt', DAGER = 3, DOGN = 86400000;
lest.utsatte = () => hent<Record<string, Utsettelse>>(RAD, {});

/** Alle som står framme viker på én gang (Tor 30.12.2026), med én boble */
export function utsett(ids: string[]) {
  const for_ = utsatte(), til = Date.now() + DAGER * DOGN;
  skriv(RAD, { ...for_, ...Object.fromEntries(ids.map((id) => [id, { ...for_[id], brukt: undefined, til }])) });
  boble(ids.length > 1 ? 'De får vente' : 'Den får vente', () => { const u = { ...utsatte() }; for (const id of ids) { if (for_[id]) u[id] = for_[id]; else delete u[id]; } skriv(RAD, u); });
}
