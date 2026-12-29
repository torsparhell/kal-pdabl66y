// Veggen viser de samme kalenderne som det private settet hans i Almanakk (Tor 30.12.2026 kl. 00.07: «bare vis samme kalendere som
// Almanakk viser i Privat», «ikke fjern avtalene»). Google kaller ham eier av alle kalenderne i foreningen, så det kan ikke brukes.
// Id-ene ligger i raden «kalender.mine», som databasen skriver når settet endres. Bare visning: avtalene røres aldri.
export function erMin(id: unknown, navn: unknown, mine: unknown): boolean {
  // I appen er id-en «konto|kalender»
  if (Array.isArray(mine) && mine.length) return mine.includes(String(id ?? '').replace(/^.*\|/, ''));
  // Uten lista: en kalender som heter en e-postadresse, er en andens
  return !String(navn ?? '').includes('@');
}
type K = { id?: string; navn?: string; kalender?: string; kalenderId?: string };
export const bareMine = <X>(kilde: string, l: X[], mine: unknown): X[] => (kilde === 'kalender' ? l.filter((x) => erMin((x as K).kalenderId, (x as K).kalender, mine)) : kilde === 'kalendere' ? l.filter((x) => erMin((x as K).id, (x as K).navn, mine)) : l);
