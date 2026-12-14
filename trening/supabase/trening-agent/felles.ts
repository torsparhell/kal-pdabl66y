// Felles for trening-claude og trening-agent (14.12.2026). Som i Vaner: Elisabeth hører aldri om nye
// funksjoner før de er installert – bare at det finnes en oppdatering, med en knapp for å hente den.
export function sammenlign(a: string, b: string): number {
  const tall = (s: string) => s.split(" ")[0].split(".").map((x) => parseInt(x) || 0);
  const x = tall(a), y = tall(b);
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    const c = (x[i] ?? 0) - (y[i] ?? 0);
    if (c !== 0) return c;
  }
  return 0;
}

export function oppdateringTekst(appNavn: string): { tekst: string; knapp: string } {
  return { tekst: `Det har kommet en ny oppdatering av ${appNavn}. Trykk på knappen under for å hente den.`, knapp: "oppdater" };
}
