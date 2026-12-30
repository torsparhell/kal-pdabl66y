// «Noe annet» (Tor 30.12.2026): rekkefølgen og bonusen. En kjip oppgave viker så lenge det finnes annet å vise.
const DOGN = 86400000;
export type Utsettelse = { til: number; sist?: string; slag?: 'gjort' | 'forfalt'; brukt?: string };
/** Settes av utsatt.ts, som leser raden. Her er det bare regning, så prøvene kan kjøre uten appen. */
export const lest = { utsatte: (): Record<string, Utsettelse> => ({}) };
export const utsatte = () => lest.utsatte();

/** De som kommer igjen først, så de vanlige. De utsatte er borte så lenge det finnes noe annet. */
export function ordne<X extends { id: string }>(l: X[], naa: number, minst = 0): X[] {
  const u = utsatte(), av = (x: X) => (u[x.id] && !u[x.id].brukt ? u[x.id].til : 0);
  const framme = l.filter((x) => av(x) <= naa);
  if (!framme.length) return [...l].sort((a, b) => av(a) - av(b));
  // Skal flisa vise flere om gangen, fylles det på med dem som har ventet lengst
  const fyll = l.filter((x) => av(x) > naa).sort((a, b) => av(a) - av(b)).slice(0, Math.max(0, minst - framme.length));
  return [...framme.filter((x) => av(x)), ...framme.filter((x) => !av(x)), ...fyll];
}

/** Merket på en oppgave som er kommet tilbake. Poengene regnes likt i databasen. */
export function bonusFor(id: string, naa: number): { poeng: number; tekst?: string } | undefined {
  const x = utsatte()[id];
  if (!x || x.brukt || x.til > naa) return undefined;
  const dager = x.sist ? Math.floor((naa - Date.parse(x.sist)) / DOGN) : 0, uker = Math.floor(dager / 7);
  return { poeng: Math.min(10, Math.max(1, uker)), tekst: uker < 1 ? undefined : x.slag === 'gjort' ? `${uker} ${uker === 1 ? 'uke' : 'uker'} siden sist` : `Har ventet i ${uker} ${uker === 1 ? 'uke' : 'uker'}` };
}
