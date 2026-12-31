// Reglene for «handle-middag»: dagen i Oslo og rydding i svaret fra Haiku (prøves i tester/edge/handle_middag_test.ts).

export type Ingrediens = { vare: string; mengde: string; trolig_hjemme: boolean };
export type Rett = { navn: string; emoji: string; ny: boolean; ingredienser: Ingrediens[]; steg: string[] };

/** Dagen i Norge, «2026-12-31». Forslagene lages høyst én gang per slik dag. */
export const osloDato = (d: Date) =>
  new Intl.DateTimeFormat("sv-SE", { timeZone: "Europe/Oslo", year: "numeric", month: "2-digit", day: "2-digit" }).format(d);

const tekst = (v: unknown, maks: number) => (typeof v === "string" ? v.replace(/\s+/g, " ").trim().slice(0, maks).trim() : "");
const liste = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);

/** En vare eller rett slik den sammenlignes: uten forskjell på store og små bokstaver. */
export const nokkel = (t: string) => t.replace(/\s+/g, " ").trim().toLowerCase();

function rett(r: unknown): Rett | null {
  const o = (r ?? {}) as Record<string, unknown>;
  const navn = tekst(o.navn, 40);
  const sett = new Set<string>();
  const ingredienser = liste(o.ingredienser).flatMap((i) => {
    const x = (i ?? {}) as Record<string, unknown>;
    const vare = tekst(x.vare, 60);
    if (!vare || /https?:\/\/|www\./i.test(vare) || sett.has(nokkel(vare))) return [];
    sett.add(nokkel(vare));
    return [{ vare, mengde: tekst(x.mengde, 30), trolig_hjemme: x.trolig_hjemme === true }];
  }).slice(0, 25);
  if (!navn || !ingredienser.length) return null;
  const emoji = tekst(o.emoji, 8);
  return {
    navn, ingredienser, ny: o.ny === true,
    emoji: /\p{Extended_Pictographic}/u.test(emoji) ? emoji : "🍽️",
    steg: liste(o.steg).map((s) => tekst(s, 300)).filter(Boolean).slice(0, 12),
  };
}

/** To kjente og én ny (den står sist). Det han har svart «ikke for oss» på, og dubletter, tas bort. */
export function velg(forslag: unknown, ikke: string[]): Rett[] {
  const nei = new Set(ikke.map(nokkel));
  const sett = new Set<string>();
  const alle = liste(forslag).map(rett).filter((r): r is Rett => {
    if (!r || nei.has(nokkel(r.navn)) || sett.has(nokkel(r.navn))) return false;
    sett.add(nokkel(r.navn));
    return true;
  });
  const kjente = alle.filter((r) => !r.ny), nye = alle.filter((r) => r.ny);
  const ny = nye.slice(0, 1);
  const forst = kjente.slice(0, 3 - ny.length);
  return [...forst, ...nye.slice(ny.length).slice(0, 3 - ny.length - forst.length), ...ny];
}
