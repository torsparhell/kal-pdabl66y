// Reglene for hva vi tror på av svaret fra Haiku (prøves i tester/edge/).
export const erLenke = (t: string) => /https?:\/\/|www\./i.test(t);

/** Delingen godtas bare når hver del står ordrett i det Tor skrev, og alle ordene (utenom «og») er med. */
export function deler(tekst: string, forslag: { tekst: string; butikk: string }[], gyldig: Set<string>) {
  const butikk = (b: string | undefined) => (b && gyldig.has(b) ? b : null);
  const hele = [{ tekst, butikk: butikk(forslag[0]?.butikk) }];
  if (forslag.length < 2 || erLenke(tekst)) return hele;
  let rest = tekst.toLowerCase();
  for (const f of forslag) {
    const d = String(f?.tekst ?? "").trim().toLowerCase();
    const i = d ? rest.indexOf(d) : -1;
    if (i < 0) return hele;
    rest = rest.slice(0, i) + " " + rest.slice(i + d.length);
  }
  if (rest.replace(/(^|\s)(og|samt|pluss)(?=\s|$)/g, " ").replace(/[\s,.;+&]/g, "") !== "") return hele;
  return forslag.map((f) => ({ tekst: f.tekst.trim().replace(/^./, (c) => c.toUpperCase()), butikk: butikk(f.butikk) }));
}
