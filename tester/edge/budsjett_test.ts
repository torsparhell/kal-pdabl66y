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
  sql.json = (x: any) => x;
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

/** «Framover» med oppdiktede tall: `rader` er budsjett.prognose, `mal` er et sparemål på 20 000 med snitt 0 */
async function framover(rader: { m: string; id: string; belop: number | null }[], til: string) {
  const kat = [
    { id: "mat", navn: "Mat", fordelt: 0, aktivitet: 0, tilgjengelig: 0, snitt12: 1000 },
    { id: "tur", navn: "Tur", fordelt: 0, aktivitet: 0, tilgjengelig: 0, snitt12: 0, mal_type: "innen_dato", mal_belop: 20000, mal_dato: "2027-12-01" }];
  const b = base((q, v) => {
    if (q.includes("budsjett.oversikt")) return [{ o: { klar_til_fordeling: 0, grupper: [{ navn: "Alt", kategorier: kat }] } }];
    if (q.includes("klar_til_fordeling")) return [{ klar: 0 }];
    const na = v[0] as string;
    if (q.startsWith("select maned::text m, kategori_id, belop::float8 belop from budsjett.prognose")) {
      return rader.filter((r) => r.m <= na).map((r) => ({ m: r.m, kategori_id: r.id, belop: r.belop }));
    }
    if (q.startsWith("select distinct on (kategori_id)")) {
      const sist = new Map<string, any>();
      for (const r of [...rader].sort((x, y) => x.m < y.m ? -1 : 1)) if (r.m <= na) sist.set(r.id, { id: r.id, belop: r.belop });
      return [...sist.values()];
    }
    return [];
  });
  const m = await last(b.sql, ["prognose", "osloMnd"]);
  const md = (n: number) => { const d = new Date(`${m.osloMnd()}T12:00:00Z`); d.setUTCMonth(d.getUTCMonth() + n); return d.toISOString().slice(0, 10); };
  for (const r of rader) if (/^[+-]?\d+$/.test(r.m)) r.m = md(Number(r.m));
  const { maneder } = await m.prognose(md(Number(til)));
  return (id: string) => maneder.map((x: any) => x.poster.find((p: any) => p.id === id));
}

Deno.test("Framover: beløp satt i en passert måned kan angres i den første måneden framover, og forslaget gjelder derfra", async () => {
  const satt = await framover([{ m: "0", id: "mat", belop: 700 }], "3");
  lik(satt("mat").map((p: any) => [p.belop, p.kilde, p.kan_angres]), [[700, "videre", true], [700, "videre", false], [700, "videre", false]]);
  const angret = await framover([{ m: "0", id: "mat", belop: 700 }, { m: "+1", id: "mat", belop: null }], "3");
  lik(angret("mat").map((p: any) => [p.belop, p.kilde, p.kan_angres]), Array(3).fill([1000, "snitt", false]));
  // Måneden der forslaget ble tatt tilbake, er selv passert
  const senere = await framover([{ m: "-1", id: "mat", belop: 700 }, { m: "0", id: "mat", belop: null }], "2");
  lik(senere("mat").map((p: any) => p.belop), [1000, 1000]);
  const nytt = await framover([{ m: "0", id: "mat", belop: null }, { m: "2", id: "mat", belop: 300 }], "3");
  lik(nytt("mat").map((p: any) => [p.belop, p.kilde]), [[1000, "snitt"], [300, "endret"], [300, "videre"]]);
});

Deno.test("Framover: videreført beløp på et sparemål stopper når målet er nådd", async () => {
  const f = await framover([{ m: "1", id: "tur", belop: 8000 }], "5");
  lik(f("tur").map((p: any) => [p.belop, p.spart]), [[8000, 8000], [8000, 16000], [4000, 20000], [0, 20000], [0, 20000]]);
});

Deno.test("Framover: «forslag» lagrer en rad uten beløp, tomt beløp sletter som før", async () => {
  const b = base();
  const { handling } = await last(b.sql, ["handling"]);
  await handling("prognose_sett", { maned: "2027-02-01", kategori_id: "a", belop: null, forslag: true }, req);
  await handling("prognose_sett", { maned: "2027-02-01", kategori_id: "a", belop: null }, req);
  const skriv = b.kall.map((k) => k.q).filter((q) => /^(insert|update|delete)/.test(q));
  assert(skriv[0].includes("values (?, ?, null)") && skriv[0].includes("do update set belop = null"));
  assert(skriv[1].startsWith("update budsjett.prognose set belop = forslag_belop") && skriv[2].startsWith("delete from budsjett.prognose"));
});

// Kontroll 26.12.2026 (2026-12-25-gj-budsjett-betal-tilbake-feil-maned): appen må vite fra hvilken måned en fordeling
// teller som tilbakebetaling, ellers legges penger av i en eldre måned uten at gjelden går ned.
Deno.test("Oversikt: «skylder Buffer» sier fra hvilken måned tilbakebetaling teller", async () => {
  const b = base((q) => q.includes("budsjett.oversikt") ? [{ o: { maned: "2026-11-01" }, a: 0 }]
    : q.includes("i.id = 'skylder_buffer'") ? (q.includes("'fra' fra") ? [{ navn: "Felles skylder Buffer", kategori_id: "k", belop: 3000, betalt: 0, fast: 500, fra: "2026-12-01" }]
      : [{ navn: "Felles skylder Buffer", kategori_id: "k", belop: 3000, betalt: 0, fast: 500 }]) : []);
  const { handling } = await last(b.sql, ["handling"]);
  const r = await handling("oversikt", { maned: "2026-11-01" }, req);
  lik(r.skylder_buffer?.fra, "2026-12-01");
});

// Tor 26.12.2026: «Skal ikke den være bare lønn?» Lista under Inntekt i «Framover» viste Vipps og refusjoner også.
Deno.test("Framover: lista under Inntekt henter bare lønn", async () => {
  const b = base();
  const { prognoseHistorikk } = await last(b.sql, ["prognoseHistorikk"]);
  await prognoseHistorikk(null);
  assert(b.kall.length === 1 && b.kall[0].q.includes("l.navn like 'Lønn%'"));
});

// Tor 26.12.2026: julegavene i desember manglet i snittet framover, fordi måneden vi er i ikke ble regnet med.
Deno.test("Framover: måneden vi er i teller i snittet når den trekker det opp, aldri når den trekker det ned", async () => {
  const kat = ["gaver", "hus"].map((id) => ({ id, navn: id, fordelt: 0, aktivitet: 0, tilgjengelig: 0, snitt12: id === "gaver" ? 126 : 22156 }));
  const b = base((q) => q.includes("budsjett.oversikt") ? [{ o: { klar_til_fordeling: 0, grupper: [{ navn: "Alt", kategorier: kat }] } }]
    : q.includes("klar_til_fordeling") ? [{ klar: 0 }]
    : q.includes("mnd - 1") ? [{ id: "gaver", snitt: 842 }, { id: "hus", snitt: 20328 }] : []);
  const m = await last(b.sql, ["prognose", "prognoseHistorikk"]);
  const { maneder } = await m.prognose("2099-01-01");
  lik(maneder[0].poster.map((p: any) => p.belop), [842, 22156]);
  const { rader } = await m.prognoseHistorikk("00000000-0000-0000-0000-000000000001");
  assert(/^[A-ZÆØÅ].*, hittil$/.test(rader[0].navn) && rader[0].dato === "");
});

// Tor 26.12.2026: forklaring på hvert beløp, egne beløp per måned, støtte som samler seg og gjeld som kommer inn igjen.
Deno.test("Framover: strøm har egne beløp med forklaring, støtten samler seg, og gjelden er inntekt til den er borte", async () => {
  const kat = [["strom", 0], ["trening", 1000], ["laan", 0]].map(([id, t]) => ({ id, navn: id, fordelt: 0, aktivitet: 0, tilgjengelig: t, snitt12: 0 }));
  let dato: string[] = [];
  const b = base((q) => {
    if (q.includes("budsjett.oversikt")) return [{ o: { klar_til_fordeling: 0, grupper: [{ navn: "Alt", kategorier: kat }] } }];
    if (q.includes("klar_til_fordeling")) return [{ klar: 0 }];
    const [n1, n2] = dato;
    const rader = [{ m: n1, id: "laan", belop: -2500, grunn: "g", forslag: -2500 }, { m: n1, id: "strom", belop: 3000, grunn: "januar", forslag: 3000 },
      { m: n2, id: "strom", belop: 2000, grunn: null, forslag: 1800, dag: "26.12.2026" }];
    if (q.includes("forslag_belop::float8 forslag")) return rader;
    if (q.startsWith("select maned::text m, kategori_id, belop") && q.includes("budsjett.prognose")) return rader.map((r) => ({ m: r.m, kategori_id: r.id, belop: r.belop }));
    if (q.includes("inntektsnavn' navn")) return [{ id: "laan", navn: "Tilbakebetaling", rest: 4000 }];
    if (q.includes("percentile_disc")) return [{ id: "trening", inn: 1500 }];
    return [];
  });
  const m = await last(b.sql, ["prognose", "osloMnd"]);
  const md = (n: number) => { const d = new Date(`${m.osloMnd()}T12:00:00Z`); d.setUTCMonth(d.getUTCMonth() + n); return d.toISOString().slice(0, 10); };
  dato = [md(1), md(2)];
  const { maneder, egne } = await m.prognose(md(3));
  const p = (id: string) => maneder.map((x: any) => x.poster.find((y: any) => y.id === id));
  lik(p("strom").map((x: any) => [x.belop, x.kilde, x.grunn]), [[3000, "beregnet", "januar"], [2000, "endret", "Satt av deg 26.12.2026."], [2000, "videre", "Satt av deg 26.12.2026."]]);
  lik(egne, { strom: [{ maned: md(1), belop: 3000 }, { maned: md(2), belop: 2000 }] });
  lik(p("trening").map((x: any) => [x.belop, x.kilde, x.fast_inn, x.spart]), [[0, "inn", 1500, 2500], [0, "inn", 1500, 4000], [0, "inn", 1500, 5500]]);
  lik(p("laan").map((x: any) => [x.navn, x.belop, x.gjeld_rest, x.som_inntekt]), [["Tilbakebetaling", -2500, 1500, true], ["Tilbakebetaling", -1500, 0, true], ["laan", 0, null, false]]);
  lik(maneder.map((x: any) => x.ut), [500, 500, 2000]);
});

// Feiljakten 27.12.2026: med snitt på en kategori som får fast støtte ble månedens utgifter trukket ned med hele snittet.
Deno.test("Framover: støtte som dekker snittet gjør ikke utgiftene lavere enn null", async () => {
  const kat = [{ id: "trening", navn: "trening", fordelt: 0, aktivitet: 0, tilgjengelig: 0, snitt12: 1200 }];
  const b = base((q) => q.includes("budsjett.oversikt") ? [{ o: { klar_til_fordeling: 0, grupper: [{ navn: "Alt", kategorier: kat }] } }]
    : q.includes("klar_til_fordeling") ? [{ klar: 0 }]
    : q.includes("percentile_disc") ? [{ id: "trening", inn: 1500 }] : []);
  const m = await last(b.sql, ["prognose"]);
  const { maneder } = await m.prognose("2099-01-01");
  lik([maneder[0].poster[0].kilde, maneder[0].poster[0].belop, maneder[0].ut], ["inn", 0, 0]);
});

Deno.test("Framover: «bare denne måneden» lar neste måned beholde sitt, «framover» fjerner de senere, og Angre legger tilbake", async () => {
  const forrige = [{ maned: "2027-07-01", belop: 2250, grunn: "g", forslag_belop: 2250, forslag_grunn: "g" }];
  const b = base((q) => q.startsWith("select maned::text maned") ? forrige : []);
  const { handling } = await last(b.sql, ["handling"]);
  const skriv = () => b.kall.splice(0).map((k) => k.q).filter((q) => /^(insert|update|delete)/.test(q));
  const r = await handling("prognose_sett", { maned: "2027-07-01", kategori_id: "a", belop: 2600, gjelder: "bare" }, req);
  lik(r.forrige, forrige);
  let s = skriv();
  assert(s.length === 2 && s[0].includes("on conflict (maned, kategori_id) do nothing"));
  await handling("prognose_sett", { maned: "2027-07-01", kategori_id: "a", belop: 2600, gjelder: "framover" }, req);
  s = skriv();
  assert(s.length === 2 && s[0].startsWith("delete from budsjett.prognose") && s[0].includes("maned > ?"));
  await handling("prognose_tilbake", { maned: "2027-07-01", kategori_id: "a", rader: [...forrige, { maned: "2027-06-01", belop: 1 }] }, req);
  s = skriv();
  assert(s.length === 2 && s[0].includes("maned >= ?") && s[1].startsWith("insert"));
  await assert.rejects(handling("prognose_sett", { maned: "2027-07-01", kategori_id: "a", belop: -5 }, req));
});
