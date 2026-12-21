// Felles for Elisabeths Edge-funksjoner (trening-claude, trening-agent, vaner-claude, vaner-agent). Samlet her 21.12.2026
// (gk-loft-2-08) – før lå nesten like kopier i hver funksjonsmappe. Mappa legges ut sammen med funksjonene
// (feltet «delt» i supabase/edge-kart.json) og importeres som "../_felles/versjon.ts".
//
// Tor 03.12.2026: Elisabeth hører aldri om nye funksjoner før de er installert – bare at det finnes en oppdatering,
// med en knapp for å hente den.

/** Versjoner som «0.10» og «0.9» sammenlignes tall for tall. «0.4 (11)» leses som 0.4. */
export function sammenlign(a: string, b: string): number {
  const tall = (s: string) => s.split(" ")[0].split(".").map((x) => parseInt(x) || 0);
  const x = tall(a), y = tall(b);
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    const c = (x[i] ?? 0) - (y[i] ?? 0);
    if (c !== 0) return c;
  }
  return 0;
}

/**
 * Teksten om at en ny versjon finnes. `knappFra`: første versjon av appen som viser knappen «Hent oppdateringen»
 * (Vaner: 0.6.5). Har hun en eldre versjon, får hun beskjed om Play Butikk i stedet, uten knapp.
 */
export function oppdateringTekst(appNavn: string, hennes: string | null = null, knappFra: string | null = null): { tekst: string; knapp: string | null } {
  if (knappFra && !(hennes && sammenlign(hennes, knappFra) >= 0)) {
    return { tekst: `Det har kommet en ny oppdatering av ${appNavn}. Åpne Play Butikk, søk etter ${appNavn} og trykk Oppdater for å hente den.`, knapp: null };
  }
  return { tekst: `Det har kommet en ny oppdatering av ${appNavn}. Trykk på knappen under for å hente den.`, knapp: "oppdater" };
}
