import { les, si, useTilstand } from '../bro';
import { lagButikk } from '../meny/lager';

// Rader utenfor «hjem.prove.rn.»: kvitteringer og det Elisabeths profil kan bruke. Appen svarer ikke på egne skrivinger, så det
// vi skrev, gjelder her til noe nyere kommer utenfra.

export const V = 'hjem.rn.valg.';
const mine = lagButikk<Record<string, { v: unknown; grunn: unknown }>>({});
export function lesRaa<T>(id: string): T | undefined { const m = mine.les()[id], naa = les().rader[V + id]; return (m && m.grunn === naa ? m.v : naa) as T | undefined; }
export function skrivRaa(id: string, v: unknown) {
  mine.sett({ ...mine.les(), [id]: { v, grunn: les().rader[V + id] } });
  si({ type: 'lagre', id: V + id, v });
}
export function useRaa() { useTilstand(); mine.bruk(); }
