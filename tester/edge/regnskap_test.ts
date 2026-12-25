// Regnskap: beløp, mva, datoer og det som sendes til Fiken. Alle navn, beløp og bilag er oppdiktede.
import assert from "node:assert/strict";
import { hent, tomt } from "./hent.ts";

const R = "regnskap-ios/supabase/";
const lik = assert.deepEqual;

Deno.test("nettoFraBrutto: 25, 15 og 12 % mva, og netto + mva er alltid brutto", async () => {
  const { nettoFraBrutto, ore } = await hent(R + "index.ts", ["nettoFraBrutto", "ore"]);
  lik([nettoFraBrutto(12500, "HIGH"), nettoFraBrutto(11500, "MEDIUM"), nettoFraBrutto(11200, "LOW"), nettoFraBrutto(9999, "NONE")], [10000, 10000, 10000, 9999]);
  lik([ore(19.99), ore(0.1 + 0.2), ore(1.005 * 100)], [1999, 30, 10050]);
});

Deno.test("Fiken-nøkkelen sendes bare til Fikens egen https-adresse", async () => {
  for (const fil of ["index.ts", "faktura/index.ts", "epostindeks/index.ts"]) {
    const { erFikenAdresse } = await hent(R + fil, ["erFikenAdresse"]);
    lik(erFikenAdresse("https://api.fiken.no/api/v2/companies/x"), true, fil);
    for (const u of ["http://api.fiken.no/x", "https://api.fiken.no.evil.no/x", "https://api.fiken.no@evil.no/x", "https://evil.no/api.fiken.no", "https://api.fiken.no:8443/x", "tull"]) {
      lik(erFikenAdresse(u), false, `${fil}: ${u}`);
    }
  }
});

/** Etterlignet Fiken: tar vare på kallene og svarer det testen sier */
function fiken(svar: (metode: string, sti: string) => Response) {
  const kall: { metode: string; sti: string; body: any }[] = [];
  const ekte = globalThis.fetch;
  globalThis.fetch = (async (u: any, init: any = {}) => {
    const sti = String(u).replace(/^.*?companies\/[^/]+\//, "");
    kall.push({ metode: init.method ?? "GET", sti, body: typeof init.body === "string" ? JSON.parse(init.body) : init.body });
    return svar(init.method ?? "GET", sti);
  }) as typeof fetch;
  return { kall, slutt: () => { globalThis.fetch = ekte; } };
}
/** Etterlignet database: gir nøkkelen til Fiken og ellers ingen rader */
const sql: any = Object.assign((s: any) => Promise.resolve(String(s).includes("fiken.token") ? [{ t: "test" }] : []), { begin: (f: any) => f(sql), json: (x: any) => x, unsafe: () => Promise.resolve([]) });
const postgres = () => sql;
const laget = (sti: string) => new Response(null, { status: 201, headers: { location: `https://api.fiken.no/api/v2/companies/x/${sti}` } });

Deno.test("bokforKjop: linjer i øre med mva, KID uten mellomrom, forfall faller tilbake til fakturadato", async () => {
  const m = await hent(R + "index.ts", ["bokforKjop"], { "npm:postgres": postgres });
  const f = fiken((metode) => metode === "GET" ? new Response("[]") : laget("purchases/77"));
  try {
    const r = await m.bokforKjop({ kontakt_id: 5, dato: "2026-12-31", kid: "1234 5678 903", fakturanr: 42,
      linjer: [{ belop: 1250, mva: "HIGH", konto: 6860, tekst: "Leie" }, { belop: 99.9, konto: 7140 }] });
    lik(r.kjop_id, "77");
    const b = f.kall.find((k) => k.sti === "purchases")!.body;
    lik([b.kind, b.paid, b.date, b.dueDate, b.kid, b.identifier, b.supplierId], ["supplier", false, "2026-12-31", "2026-12-31", "12345678903", "42", 5]);
    lik(b.lines, [{ description: "Leie", account: "6860", vatType: "HIGH", netPrice: 100000, vat: 25000 },
      { description: "", account: "7140", vatType: "NONE", netPrice: 9990, vat: 0 }]);
  } finally { f.slutt(); }
});

// Samme regning skal ikke registreres eller betales to ganger (feiljakt 2026-12-22-ko4-regnskap-7). Regelen selv: regnskap-ios/supabase/tester
const iFiken = (id: number, betalt: boolean, nr = "600755") => ({ purchaseId: id, date: "2026-12-01", identifier: nr, paid: betalt,
  supplier: { contactId: 5, name: "Eksempel AS" }, lines: [{ netPrice: 10000, vat: 0 }], purchaseAttachments: [] });

Deno.test("bokforKjop: er regningen registrert fra før, eller svarer ikke Fiken, lages ikke et kjøp til", async () => {
  const m = await hent(R + "index.ts", ["bokforKjop"], { "npm:postgres": postgres });
  const b = { kontakt_id: 5, dato: "2026-12-02", fakturanr: "600755", linjer: [{ belop: 100, konto: 7140 }] };
  for (const [svar, kode] of [[() => new Response(JSON.stringify([iFiken(1, true)])), 409], [() => new Response("{}", { status: 503 }), 424]] as const) {
    const f = fiken((metode) => metode === "GET" ? svar() : laget("purchases/2"));
    try {
      const e: any = await m.bokforKjop(b).then(() => null, (x: unknown) => x);
      lik([e?.status, f.kall.filter((k) => k.metode !== "GET").length], [kode, 0]);
    } finally { f.slutt(); }
  }
  const f = fiken((metode) => metode === "GET" ? new Response(JSON.stringify([iFiken(1, true, "600754")])) : laget("purchases/2"));
  try { lik((await m.bokforKjop(b)).kjop_id, "2", "neste faktura fra samme leverandør går gjennom"); } finally { f.slutt(); }
});

Deno.test("betalingSjekk: sier fra når samme regning er betalt på et annet kjøp, og ikke om kjøpet selv", async () => {
  const m = await hent(R + "index.ts", ["betalingSjekk"], { "npm:postgres": postgres });
  for (const [andre, ventet] of [[[iFiken(2, true)], { id: 2, betalt: true }], [[iFiken(2, false)], { id: 2, betalt: false }], [[], null]] as const) {
    const f = fiken(() => new Response(JSON.stringify([iFiken(1, false), ...andre])));
    try { lik((await m.betalingSjekk({ kjop_id: 1 })).dublett, ventet); } finally { f.slutt(); }
  }
});

Deno.test("bokforKjop: mangler konto det er betalt fra, sendes ingenting til Fiken", async () => {
  const m = await hent(R + "index.ts", ["bokforKjop"], { "npm:postgres": postgres });
  const f = fiken(() => laget("purchases/1"));
  try {
    await assert.rejects(m.bokforKjop({ kontant: true, dato: "2026-12-01", linjer: [{ belop: 10, konto: 7140 }] }), /betalt fra/);
    await assert.rejects(m.bokforKjop({ kontakt_id: 1, dato: "2026-12-01", linjer: [] }), /linjer/);
    await assert.rejects(m.bokforKjop({ dato: "2026-12-01", linjer: [{ belop: 1, konto: 7140 }] }), /leverandør/);
    lik(f.kall.length, 0);
  } finally { f.slutt(); }
});

Deno.test("lagFaktura: avviser Fiken utkastet (4xx), slettes det – ved 5xx er det uvisst og røres ikke", async () => {
  const m = await hent(R + "index.ts", ["lagFaktura"], { "npm:postgres": postgres });
  const b = { kunde_id: 9, dato: "2026-12-01", bankkode: "1920:10001", linjer: [{ tekst: "Kurs", antall: 2, enhetspris: 100 }] };
  for (const [kode, slettes] of [[400, true], [503, false]] as const) {
    const f = fiken((metode, sti) => sti.endsWith("createInvoice") ? new Response("{}", { status: kode })
      : metode === "POST" ? laget("invoices/drafts/8") : new Response("[]", { status: 200 }));
    try {
      await assert.rejects(m.lagFaktura(b));
      lik(f.kall.some((k) => k.metode === "DELETE" && k.sti === "invoices/drafts/8"), slettes, String(kode));
    } finally { f.slutt(); }
  }
});

Deno.test("omfor: bare positive beløp mellom to firesifrede kontoer", async () => {
  const m = await hent(R + "index.ts", ["omfor"], { "npm:postgres": postgres });
  const f = fiken(() => laget("generalJournalEntries/3"));
  try {
    const gyldig = { dato: "2026-12-31", debet: "3908", kredit: "6861", belop: 120.5, tekst: "Vipps" };
    for (const feil of [{ belop: -5 }, { belop: 0 }, { debet: "39" }, { tekst: " " }, { dato: "31.12.2026" }]) await assert.rejects(m.omfor({ ...gyldig, ...feil }), undefined, JSON.stringify(feil));
    lik(f.kall.length, 0);
    await m.omfor(gyldig);
    lik(f.kall[0].body.journalEntries, [{ description: "Vipps", date: "2026-12-31", lines: [{ amount: 12050, debitAccount: "3908", creditAccount: "6861" }] }]);
  } finally { f.slutt(); }
});

Deno.test("Norsk dato rundt nyttår er Oslos, ikke UTC", async () => {
  for (const fil of ["index.ts", "faktura/index.ts", "soknad/index.ts"]) {
    const { osloDato } = await hent(R + fil, ["osloDato"]);
    lik(osloDato(new Date("2026-12-31T23:30:00Z")), "2027-01-01", fil);
    lik(osloDato(new Date("2026-07-01T21:59:00Z")), "2026-07-01", fil);
    lik(osloDato(new Date("2026-07-01T22:01:00Z")), "2026-07-02", fil);
  }
});

Deno.test("Fikens feil på norsk er lik i begge kopiene, og «private» er ikke mva", async () => {
  const a = await hent(R + "index.ts", ["fikenFeiltekst"]), b = await hent(R + "_felles/fiken-feil.ts", ["fikenFeiltekst"]);
  for (const [s, t] of [[400, '{"message":"email-address for the recipient is required"}'], [404, "not found"], [409, '{"errors":[{"message":"already paid"}]}'],
    [500, "<html>feil</html>"], [400, '{"message":"private field"}'], [400, "invalid VAT type"], [429, ""]] as const) {
    lik(a.fikenFeiltekst(s, t), b.fikenFeiltekst(s, t), t);
  }
  assert.match(a.fikenFeiltekst(400, "invalid VAT type"), /mva-koden/);
  assert.doesNotMatch(a.fikenFeiltekst(400, '{"message":"private field"}'), /mva/);
  assert.match(a.fikenFeiltekst(500, "<html>feil</html>"), /sjekk i Fiken/);
});

Deno.test("Beløp i e-post og PDF: 580 kr er ikke 580,19 kWh, og hovedbeløpet avgjør", async () => {
  for (const fil of ["mottak/analyse.ts", "epostindeks/index.ts"]) {
    const { belopIListe, hovedbelop } = await hent(R + fil, ["belopIListe", "hovedbelop"]);
    lik(belopIListe("Å betale 1 234,56"), [123456], fil);
    lik(belopIListe("kr 580 og 580,- og 1.089,00"), [108900, 58000, 58000], fil);
    lik(belopIListe("17.12.2026"), [], fil + " dato");
    lik(hovedbelop("Forbruk 580,19 kWh\nÅ betale: kr 642,10"), [64210], fil);
  }
  const { analyser } = await hent(R + "mottak/analyse.ts", []);
  const inn = { emne: "Fwd: Faktura", vedleggTekst: ["Strøm 580,00 kWh Å betale 642,10"], tekst: "", fra: "a@test.no", fraNavn: "A", til: [], kjente: [] };
  lik([analyser({ ...inn, mal: -580 }).treff, analyser({ ...inn, mal: -642.1 }).treff], [false, true]);
});

Deno.test("Samlet sum: kroner må stemme på øret, valuta innen 4 % av Norges Bank, aldri treff uten kurs", async () => {
  const { samletSum } = await hent(R + "mottak/analyse.ts", []);
  const kr = ["Å betale kr 100,00", "Å betale kr 50,50"];
  lik((await samletSum(-150.5, kr, () => tomt)).treff, true);
  lik(await samletSum(-150.51, kr, () => tomt), null);
  const eur = ["Total 100.00 €", "Total 20.00 €"];
  lik((await samletSum(-1420, eur, async () => 11.7)).treff, true);
  lik((await samletSum(-1500, eur, async () => 11.7)).treff, false);
  lik((await samletSum(-1420, eur, async () => null)).treff, false);
  lik(await samletSum(-100, ["Total 10.00 €", "Å betale kr 90,00"], async () => 11.7), null);
});

Deno.test("Kursdatoer uten år: kjøpt i desember for januar er neste år, kjøpt i januar for desember er i fjor", async () => {
  const { tekstSpenn, isoOgPunktum, oppholdSpenn, samlet } = await hent(R + "epostindeks/index.ts", ["tekstSpenn", "isoOgPunktum", "oppholdSpenn", "samlet"]);
  lik(tekstSpenn("Listekurs 7.–8. jan", 2026, 12), [{ fra: "2027-01-07", til: "2027-01-08" }]);
  lik(tekstSpenn("Listekurs 14. des", 2027, 1), [{ fra: "2026-12-14", til: "2026-12-14" }]);
  lik(tekstSpenn("Listekurs 7-8 okt", 2026, 10), [{ fra: "2026-10-07", til: "2026-10-08" }]);
  lik(tekstSpenn("Kurs 7. januar 2028", 2026, 12), [{ fra: "2028-01-07", til: "2028-01-07" }]);
  lik(isoOgPunktum("lunsj 6.1", 2026, 12, true), [{ fra: "2027-01-06", til: "2027-01-06" }]);
  lik(isoOgPunktum("kr 21,10 og 45.99", 2026, 10, true), []);
  lik(samlet(oppholdSpenn("Stay 30.12.2026 - 02.01.2027")), { fra: "2026-12-30", til: "2027-01-02" });
});

Deno.test("Søknadsskjema: linjer med dato blir utgifter, summen blir totalen", async () => {
  const { skjemaLinjer, belopPaLinje, kontoFor } = await hent(R + "soknad/index.ts", ["skjemaLinjer", "belopPaLinje", "kontoFor"]);
  const { linjer, total } = skjemaLinjer("Kontonummer 1234 56 78901\n7.10.2026 Taxi til kurset 236,00\n8. okt 2026 Lunsj kr 1 089,50\nTotalt 1 325,50");
  lik(linjer.map((l: any) => l.belop), [23600, 108950]);
  lik(total, 132550);
  lik(skjemaLinjer("Taxi til kurset 236,00 7.10.2026").linjer.map((l: any) => l.belop), [23600], "dato etter beløpet");
  lik(belopPaLinje("Tlf 91234567"), []);
  lik([kontoFor("Listekurs i oktober"), kontoFor("Jernbanekonferansen"), kontoFor("noe annet")], ["6864", "6863", "7140"]);
});

Deno.test("Avtrykket av et fakturautkast endres når noe Tor kan endre er endret, og bare da", async () => {
  const { avtrykkAv, sumAv, sendefeilNorsk } = await hent(R + "faktura/index.ts", ["avtrykkAv", "sumAv", "sendefeilNorsk"]);
  const u = { issueDate: "2026-12-01", customerId: 1, lines: [{ description: "Kurs", quantity: 2, unitPrice: 5000 }] };
  const a = await avtrykkAv(u);
  lik(await avtrykkAv({ ...u, lastModified: "nå", net: 1 }), a);
  for (const e of [{ invoiceText: "x" }, { issueDate: "2026-12-02" }, { lines: [{ ...u.lines[0], quantity: 3 }] }]) assert.notEqual(await avtrykkAv({ ...u, ...e }), a);
  lik(sumAv(u), 100);
  // Uvisst om den ble sendt: Tor må få beskjed om å sjekke før han sender igjen
  assert.match(sendefeilNorsk(new Error("Fiken svarte 502")), /sjekk i Fiken/);
  assert.match(sendefeilNorsk(Object.assign(new Error(""), { name: "TimeoutError" })), /sjekk i Fiken/);
  assert.doesNotMatch(sendefeilNorsk(new Error("Fiken svarte 400")), /sjekk i Fiken/);
});

Deno.test("Beløpstekster til e-postsøket dekker måtene et beløp skrives på", async () => {
  const { belopTekster, videresendtHode, navnFra } = await hent(R + "mottak/index.ts", ["belopTekster", "videresendtHode", "navnFra"]);
  lik(belopTekster(-1234.5), ["1234,50", "1234.50", "1 234,50", "1.234,50"]);
  assert(belopTekster(580).includes("580,-"));
  lik(belopTekster(0.29), ["0,29", "0.29"]);
  lik(videresendtHode("Hei\n---------- Forwarded message ---------\nFra: Ola Test <ola@test.no>\nDato: 15. okt. 2026\n").fra, "Ola Test");
  lik(navnFra({ navn: "Overføring", tekst: "Til: Kari Test" }), ["Kari Test"]);
});

Deno.test("Beløp og dato lest av et bilag (regnskap-live)", async () => {
  const { fakta } = await hent("supabase/functions/regnskap-live/index.ts", ["fakta"]);
  lik(fakta('Svar: {"dato":"2026-12-31","totalbelop":199.5}', "x.pdf"), { belop: 199.5, dato: "2026-12-31" });
  lik(fakta('{"dato":"2026-12-31","totalbelop":199.5', ""), { belop: null, dato: null });
  lik(fakta(null, "Butikken 3.1.27 249,90.pdf"), { belop: 249.9, dato: "2027-01-03" });
  lik(fakta(null, "Skann 2026-13-45.pdf"), { belop: null, dato: null });
});
// balanse-ok: parentesene som mangler makker, står i tekst og mønstre med vilje

/** Etterlignet postgres med begrenset antall plasser: hvert kall på postgres() er et eget basseng, som i pakken */
function bassengdatabase() {
  const laast = new Map<string, unknown>(); let apne = 0;
  const lag = (_u: string, { max = 10 }: { max?: number } = {}) => {
    apne++;
    let ledig = max; const ko: (() => void)[] = [];
    const ta = () => ledig > 0 ? (ledig--, Promise.resolve()) : new Promise<void>((r) => ko.push(r));
    const slipp = () => { const n = ko.shift(); if (n) n(); else ledig++; };
    const meg = {};
    const kjor = (s: any, ...v: any[]) => {
      const q = String(s);
      if (q.includes("pg_try_advisory_lock")) { const ok = !laast.has(v[0]) || laast.get(v[0]) === meg; if (ok) laast.set(v[0], meg); return [{ ok }]; }
      if (q.includes("pg_advisory_unlock")) laast.delete(v[0]);
      return [];
    };
    const med = async (s: any, ...v: any[]) => { await ta(); try { await new Promise((r) => setTimeout(r, 1)); return kjor(s, ...v); } finally { slipp(); } };
    return Object.assign(med, {
      reserve: async () => { await ta(); return Object.assign(async (s: any, ...v: any[]) => kjor(s, ...v), { release: slipp }); },
      end: () => { apne--; for (const [k, e] of laast) if (e === meg) laast.delete(k); return Promise.resolve(); },
      json: (x: any) => x, begin: (f: any) => f(med),
    });
  };
  return { lag, laast, apne: () => apne };
}

Deno.test("Låser tar ikke plassene i databasen: fire samtidige registreringer blir ferdige, og samme nøkkel stoppes", async () => {
  for (const [fil, laas] of [["index.ts", "medLas"], ["faktura/index.ts", "sendLast"], ["soknad/index.ts", "registrerLast"]]) {
    const db = bassengdatabase();
    const m = await hent(R + fil, [laas, "sql"], { "npm:postgres": db.lag });
    const jobb = (i: number) => laas === "medLas" ? m.medLas("k" + i, "opptatt", async () => { await m.sql`select 1`; return i; })
      : m[laas]({ faktura_id: 100 + i, metode: "email", message_id: `<m${i}@test>` });
    const start = db.apne();
    let ur = 0;
    const svar = await Promise.race([Promise.allSettled([0, 1, 2, 3, 4, 5].map(jobb)), new Promise((r) => ur = setTimeout(() => r("henger"), 2000))]);
    clearTimeout(ur);
    assert.notEqual(svar, "henger", fil);
    lik([db.laast.size, db.apne()], [0, start], `${fil}: låsene og forbindelsene er sluppet`);
    if (laas === "medLas") {
      lik((svar as any[]).map((s) => s.value), [0, 1, 2, 3, 4, 5]);
      const to = await Promise.allSettled([m.medLas("lik", "opptatt", () => new Promise((r) => setTimeout(() => r(1), 20))), m.medLas("lik", "opptatt", async () => 2)]);
      lik(to.map((t) => t.status), ["fulfilled", "rejected"]);
    }
  }
});
