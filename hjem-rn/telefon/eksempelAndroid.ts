import { Platform } from 'react-native';
import { les } from '../bro';
import type { Gjoremal, Hendelse, Kilde, Laat, Mote, Vakt } from '../fliser/data';
import type { FlisType } from '../fliser/typer';

// Kildene iPaden og iPhone har, men Android-appen ikke. Uten dette sto det «Kobles til …» på fliser som virker på iPaden. Alt er
// oppdiktet, merket «Eksempel», og gjelder bare inne i forhåndsvisningen.

function lag(naa = Date.now()): Record<string, Kilde<unknown>> {
  const t = 3600000, d = 24 * t, morgen = new Date(naa); morgen.setHours(0, 0, 0, 0); const dag = morgen.getTime();
  const kalender: Hendelse[] = [['Eksempel: middag', 18, 20], ['Eksempel: kino', 20, 22], ['Eksempel: tur', 24 + 11, 24 + 13], ['Eksempel: kaffe', 48 + 9, 48 + 10]].map(([tittel, a, b], i) => ({ id: `e${i}`, tittel: String(tittel), start: dag + Number(a) * t, slutt: dag + Number(b) * t, heldag: false, kalender: 'Eksempel', kalenderId: 'e', farge: ['#2F86F0', '#C2410C', '#1F7A4D', '#8E2F63'][i] }));
  const vakter: Vakt[] = [1, 2, 4].map((n) => ({ id: `v${n}`, start: dag + n * d + 6 * t, slutt: dag + n * d + 14 * t, tittel: 'Eksempel', slag: 'tidlig' }));
  const gjoremal: Gjoremal[] = ['Eksempel: bytte lyspære', 'Eksempel: hente pakke', 'Eksempel: vanne planter', 'Eksempel: støvsuge'].map((tekst, i) => ({ id: `g${i}`, tekst, poeng: 5 + i * 5, husarbeid: i > 1, minutter: 10 }));
  const musikk: Laat = { navn: 'Eksempelsangen', artist: 'Eksempelbandet', spiller: true, posisjon: 60, lengde: 200 };
  const moter: Mote[] = [{ id: 'm', navn: 'Eksempelmøte', start: dag + 3 * d + 10 * t, saker: [{ nr: '1', tittel: 'Eksempelsak' }, { nr: '2', tittel: 'Enda en eksempelsak' }] }];
  return Object.fromEntries(Object.entries({ kalender, vakter, gjoremal, musikk, moter, kalendere: [{ id: 'e', navn: 'Eksempel', farge: '#2F86F0' }] }).map(([k, data]) => [k, { status: 'klar', data }]));
}
let alle: Record<string, Kilde<unknown>> | null = null;
/** Eksemplene en flis trenger her, eller null når alt den bruker, finnes i appen */
export function androidEksempler(t: FlisType): Record<string, Kilde<unknown>> | null {
  if (Platform.OS !== 'android') return null;
  const har = new Set(les().kilder ?? []), e = (alle ??= lag()), mangler = t.kilder.filter((k) => e[k] && !har.has(k));
  return mangler.length ? Object.fromEntries(mangler.map((k) => [k, e[k]])) : null;
}
