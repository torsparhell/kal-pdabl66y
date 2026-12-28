import { hor, lagreValg, les, si, V } from './bro';
import { angreSviktet, boble, gjortUt } from './meny/butikk';
import type { Kvittering } from './fliser/data';

// «Nylig gjort» (Tor 28.12.2026 kl. 13.44: «gjør det heller da mer synlig, lettere å undoe»): de 50 siste handlingene på veggen,
// med tid og Angre på det som fortsatt kan angres. Lista på serveren har bare hva slags ting det var, aldri innholdet: ingen
// titler, navn eller tekst. Angre finnes så lenge appen er i gang.

const HVA: Record<string, string> = {
  'gjoremal.kryss': 'Krysset av et gjøremål', 'gjoremal.steg': 'Krysset av et steg', 'gjoremal.ny': 'La til et gjøremål', 'gjoremal.plakatNed': 'Tok ned plakaten', 'handleliste.kryss': 'Krysset av en vare', 'handleliste.ny': 'La til en vare', 'handleliste.leggTil': 'La til varer',
  'huskeliste.kryss': 'Krysset av på huskelista', 'huskeliste.ny': 'La til på huskelista', 'huskeliste.slett': 'Slettet fra huskelista', 'sparemaal.slett': 'Slettet et sparemål', 'kalender.slett': 'Slettet en avtale', 'kalender.flyttDagEtter': 'Flyttet en avtale', 'kalender.ny': 'La til en avtale', 'beskjed.ny': 'Sendte en beskjed', 'beskjeder.ny': 'Sendte en beskjed', 'beskjed.send': 'Sendte en beskjed', 'beskjed.fjern': 'Tok bort en beskjed',
  'hus.lys': 'Endret et lys', 'hus.flereLys': 'Endret lysene', 'hus.lysnivaa': 'Endret lysene', 'hus.lysAv': 'Slo av alle lysene', 'hus.scene': 'Valgte en stemning', 'hus.varme': 'Endret varmen', 'hus.uttak': 'Endret et uttak', 'hus.stovsug': 'Startet støvsugeren', 'hus.stovsuger': 'Styrte støvsugeren', 'hus.tv': 'Slo TV-en av eller på', 'hus.tidsplan': 'Endret en tidsplan',
  'bil.laas': 'Låste bilen', 'bil.laasOpp': 'Låste opp bilen', 'bil.bagasjerom': 'Åpnet eller lukket bagasjerommet', 'bil.frunk': 'Åpnet frunken', 'bil.ladeport': 'Åpnet eller lukket ladeporten', 'bil.vinduer': 'Åpnet eller lukket vinduene', 'bil.varme': 'Endret varmen i bilen',
  'gjory.gjort': 'Krysset av i Gjøry', 'gjory.taBort': 'Tok bort en avkryssing i Gjøry', 'gjory.endre': 'Byttet tur i Gjøry',
};
const START = Date.now();
export type Nylig = { tid: number; hva: string; kan: boolean };
const rad = () => 'nylig.' + (les().vegg ?? 'gang');
/** Det som ble gjort før appen startet, til lista. Det kan ikke angres lenger. */
export const tidligere = (): Nylig[] => { return ((les().rader[V + rad()] ?? []) as Nylig[]).filter((x) => x.tid < START); };

export function gjort(handling: string, k: Kvittering) {
  const hva = HVA[handling];
  // Bare det som endrer noe. Elisabeths egne apper og Helse skal aldri stå her.
  if (!hva || !k.ok) return;
  // Selve raden i «Nylig gjort» lages av boblen (meny/butikk.ts)
  const tid = Date.now();
  lagreValg(rad(), [{ tid, hva, kan: !!k.angre }, ...((les().rader[V + rad()] ?? []) as Nylig[])].slice(0, 50));
}

/** Det som gjøres i en flis Swift tegner, havner i den samme bobla og lista. Appen viser ikke sin egen boble så lenge.
 *  `stille`: flisa viser Angre selv. Når appen ikke lenger kan angre, sier den fra med «gjortUt». */
export function kobleSwiftGjort(): () => void {
  const kjent = new Map<number, number>();
  const av = [
    hor('gjort', (o: { id: number; hva: string; tekst: string; kan?: boolean; stille?: boolean; frist?: number }) => {
      gjort(o.hva, { ok: true, ...(o.kan ? { angre: () => {} } : {}) });
      kjent.set(o.id, boble(o.tekst, o.kan ? () => { kjent.delete(o.id); si({ type: 'angreGjort', id: o.id }); } : undefined, { gjort: true, stille: o.stille, ...(o.frist ? { frist: o.frist * 1000 } : {}) }));
    }),
    hor('gjortUt', (o: { id: number }) => { const n = kjent.get(o.id); kjent.delete(o.id); if (n !== undefined) gjortUt(n); }),
    hor('angreSvar', (o: { id: number; ok: boolean; feil?: string }) => { if (!o.ok) angreSviktet(o.feil); }),
  ];
  si({ type: 'taGjort', paa: true });
  return () => { si({ type: 'taGjort', paa: false }); av.forEach((f) => f()); };
}
