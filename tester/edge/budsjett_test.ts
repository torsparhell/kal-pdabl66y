// Budsjett: månedsskifte, fordeling og saldo. Databasen er etterlignet – testene ser hva som skrives.
import assert from "node:assert/strict";
import { hent } from "./hent.ts";

const FIL = "budsjett-ios/supabase/index.ts";
const lik = assert.deepEqual;
const req = new Request("https://test.invalid");

/** Husker hver spørring (teksten med ? for verdiene) og svarer fra `svar` */
function base(svar: (q: string, v: any[]) => any[] = () => []) {
  const kall: { q: string; v: any[] }[] = [];
  const sql: any = (s: any, ...v: any[]) => {
    if (!Array.isArray(s) || !("raw" in s)) return s;
    const q = s.join("?").replace(/\s+/g, " ").trim();
    kall.push({ q, v });
    return Promise.resolve(svar(q, v));
  };
  sql.begin = (f: any) => f(sql);
  return { kall, sql, skrevet: () => kall.filter((k) => /^insert into budsjett\.fordeling/.test(k.q)).map((k) => k.v) };
}
const last = (sql: any, navn: string[]) => hent(FIL, navn, { "npm:postgres": () => sql });

Deno.test("Måneden regnes riktig over årsskiftet", async () => {
  const { forsteIMnd } = await last(base().sql, ["forsteIMnd"]);
  lik(["2026-12-31", "2027-01-01", "2026-12-01", "2028-02-29"].map((d) => forsteIMnd(d)), ["2026-12-01", "2027-01-01", "2026-12-01", "2028-02-01"]);
});

Deno.test("Autofordel «forrige» i januar henter desember, og skriver bare det som er endret", async () => {
  const b = base((q) => q.startsWith("with ov") ? [{ kat: [
    { id: "a", fordelt: 0, forrige: { fordelt: 500, aktivitet: -420 } },
    { id: "b", fordelt: 100, forrige: { fordelt: 100, aktivitet: 30 } }] }] : []);
  const { handling } = await last(b.sql, ["handling"]);
  const r = await handling("auto_fordel", { maned: "2027-01-01", modus: "forrige" }, req);
  assert(b.kall[0].v.includes("2026-12-01") && b.kall[0].v.includes("2027-01-01"));
  lik(b.skrevet(), [["a", "2027-01-01", 500]]);
  lik(r.fordelt, 500);
});

Deno.test("Autofordel «brukt forrige»: penger inn gir aldri negativ fordeling", async () => {
  const b = base((q) => q.startsWith("with ov") ? [{ kat: [
    { id: "a", fordelt: 0, forrige: { fordelt: 500, aktivitet: -420 } }, { id: "b", fordelt: 100, forrige: { fordelt: 0, aktivitet: 30 } }] }] : []);
  const { handling } = await last(b.sql, ["handling"]);
  await handling("auto_fordel", { maned: "2027-01-01", modus: "brukt_forrige", kategori_ids: ["a", "b"] }, req);
  lik(b.skrevet(), [["a", "2027-01-01", 420], ["b", "2027-01-01", 0]]);
});

Deno.test("Autofordel «mål» legger behovet oppå det som er fordelt, og rører bare de valgte", async () => {
  const b = base((q) => q.includes("budsjett.oversikt") ? [{ o: { grupper: [{ kategorier: [{ id: "a", fordelt: 100, mal_behov: 50 }, { id: "b", fordelt: 5, mal_behov: 9 }, { id: "c", fordelt: 7 }] }] } }] : []);
  const { handling } = await last(b.sql, ["handling"]);
  await handling("auto_fordel", { maned: "2026-12-01", modus: "mal", kategori_ids: ["a", "c"] }, req);
  lik(b.skrevet(), [["a", "2026-12-01", 150]]);
});

Deno.test("Flytting trekker like mye fra den ene som den legger til den andre", async () => {
  const b = base();
  const { handling } = await last(b.sql, ["handling"]);
  await handling("flytt", { maned: "2026-12-01", fra_kategori_id: "a", til_kategori_id: "b", belop: 120.5 }, req);
  lik(b.skrevet(), [["a", "2026-12-01", -120.5], ["b", "2026-12-01", 120.5]]);
  await handling("flytt", { maned: "2026-12-01", til_kategori_id: "b", belop: 10 }, req);
  lik(b.skrevet().length, 3);
});

Deno.test("Planlagte: husleia føres én gang per måned etter en pause, over årsskiftet, og den 31. holdes", async () => {
  // Datoregningen gjøres av databasen; her etterlignes bare «+ 1 måned» slik SQL-en sier det
  const b = base((q, v) => {
    if (q.includes("Europe/Oslo")) return [{ idag: "2027-01-31" }];
    if (q.startsWith("select * from budsjett.planlagte")) return [{ id: "p", konto_id: "k", belop: -9000, motpart: "Test", neste: "2026-11-30", dag: 31, gjentakelse: "manedlig" }];
    if (q.includes("date_trunc('month'") && q.includes("least")) {
      const [fra, , dag] = v; const [y, m] = String(fra).split("-").map(Number);
      const siste = new Date(Date.UTC(y, m + 1, 0)).getUTCDate();
      return [{ d: new Date(Date.UTC(y, m, Math.min(Number(dag), siste))).toISOString().slice(0, 10) }];
    }
    return [];
  });
  const sql = b.sql;
  const rader: any[] = [];
  const tx: any = (s: any, ...v: any[]) => { if (!Array.isArray(s) || !("raw" in s)) { rader.push(s); return s; } return sql(s, ...v); };
  sql.begin = (f: any) => f(tx);
  const { handling } = await last(sql, ["handling"]);
  const r = await handling("planlagte_kjor", {}, req);
  lik(rader.map((x) => x.dato), ["2026-11-30", "2026-12-31", "2027-01-31"]);
  lik(r.fort, 3);
  lik(b.kall.at(-1)!.v, ["2027-02-28", "p"]);
});

Deno.test("Kontotype og saldo fra banken", async () => {
  const { kontotype, velgSaldo, kontonavn, gyldigId } = await last(base().sql, ["kontotype", "velgSaldo", "kontonavn", "gyldigId"]);
  lik([{ product: "Mastercard" }, { cash_account_type: "SVGS" }, { product: "Boliglån" }, { product: "Lønnskonto" }].map(kontotype), ["kredittkort", "sparekonto", "lan", "brukskonto"]);
  const s = (t: string, a: string) => ({ balance_type: t, balance_amount: { amount: a } });
  lik(velgSaldo([s("ITAV", "5"), s("CLBD", "-12.50")], "brukskonto"), -12.5);
  lik(velgSaldo([], "brukskonto"), null);
  lik(kontonavn({ name: "OLA TEST", product: "Brukskonto", account_id: { iban: "NO0012345678901" } }, "Testbank"), "Brukskonto ·8901");
  lik([gyldigId("x"), gyldigId("3f0e8f7a-1111-4222-8333-444455556666")], [null, "3f0e8f7a-1111-4222-8333-444455556666"]);
});
// balanse-ok: parentesene som mangler makker, står i tekst og mønstre med vilje
