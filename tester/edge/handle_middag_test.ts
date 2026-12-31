import { osloDato, velg } from "../../supabase/functions/handle-middag/regler.ts";

function lik(a: unknown, b: unknown) {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${JSON.stringify(a)} != ${JSON.stringify(b)}`);
}
const r = (navn: string, ny = false) => ({ navn, emoji: "🌮", ny, ingredienser: [{ vare: "Løk", mengde: "1", trolig_hjemme: false }], steg: ["Stek."] });
const navn = (f: unknown, ikke: string[] = []) => velg(f, ikke).map((x) => x.navn);

Deno.test("handle-middag: to kjente og én ny, den nye sist", () => {
  lik(navn([r("Fiskegrateng", true), r("Taco"), r("Lasagne"), r("Pizza"), r("Ramen", true)]), ["Taco", "Lasagne", "Fiskegrateng"]);
});
Deno.test("handle-middag: «ikke for oss» og dubletter tas bort, resten fylles opp", () => {
  lik(navn([r("Taco"), r("taco"), r("Lasagne"), r("Ramen", true), r("Dal", true)], ["LASAGNE"]), ["Taco", "Dal", "Ramen"]);
  lik(navn([r("Taco"), r("Lasagne"), r("Pizza")]), ["Taco", "Lasagne", "Pizza"]);
});
Deno.test("handle-middag: tomt og ugyldig forkastes, emoji og ingredienser ryddes", () => {
  lik(velg("tull", []), []);
  lik(velg([{ navn: "Uten varer", ingredienser: [] }, { navn: "" }], []), []);
  const [x] = velg([{ ...r("Suppe"), emoji: "x", ingredienser: [{ vare: " Løk " }, { vare: "løk" }, { vare: "https://a.no" }] }], []);
  lik([x.emoji, x.ingredienser], ["🍽️", [{ vare: "Løk", mengde: "", trolig_hjemme: false }]]);
});
Deno.test("handle-middag: dagen regnes i norsk tid", () => {
  lik(osloDato(new Date("2026-12-31T23:30:00Z")), "2027-01-01");
  lik(osloDato(new Date("2026-06-30T21:30:00Z")), "2026-06-30");
});
