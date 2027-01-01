import { deler } from "../../supabase/functions/handle-sorter/regler.ts";

function lik(a: unknown, b: unknown) {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${JSON.stringify(a)} != ${JSON.stringify(b)}`);
}
const g = new Set(["rema"]);
const r = (tekst: string) => ({ tekst, butikk: "rema" });

Deno.test("Handle: flere varer deles", () => {
  lik(deler("melk, egg og batterier", [r("melk"), r("egg"), r("batterier")], g).map((d) => d.tekst), ["Melk", "Egg", "Batterier"]);
});
Deno.test("Handle: en del som mangler eller er diktet opp, deler ikke", () => {
  lik(deler("melk og egg", [r("melk"), r("brød")], g), [{ tekst: "melk og egg", butikk: "rema" }]);
  lik(deler("melk egg og ost", [r("melk"), r("ost")], g).length, 1);
});
Deno.test("Handle: ukjent butikk forkastes, lenker deles aldri", () => {
  lik(deler("Skruer", [{ tekst: "Skruer", butikk: "biltema" }], g), [{ tekst: "Skruer", butikk: null }]);
  lik(deler("https://x.no/a-og-b", [r("a"), r("b")], g).length, 1);
});
Deno.test("Handle: en del uten tekst deler ikke og feiler ikke", () => {
  lik(deler("melk og egg", [r("melk"), { butikk: "rema" } as unknown as { tekst: string; butikk: string }], g).length, 1);
});
