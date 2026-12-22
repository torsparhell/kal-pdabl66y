// Sluttkontroll 22.12.2026 av veien til Fiken: det som ikke skal kunne føres dobbelt, og det dobbeltsjekken ikke skal stoppe.
// Alle navn, nummer, beløp og kontoer er oppdiktede.
import assert from "node:assert/strict";
import { hent } from "./hent.ts";
import { finnDublett, type Kjop, type NyRegning } from "../../regnskap-ios/supabase/dublett.ts";

const R = "regnskap-ios/supabase/";
const lik = assert.deepEqual;
const kjop = (k: Partial<Kjop>): Kjop => ({ id: 1, kontakt: 10, leverandor: "Eksempel AS", nr: null, belop: 100, dato: "2026-11-15", filer: [], sha: [], betalt: false, ...k });
const ny = (n: Partial<NyRegning>): NyRegning => ({ kontakt: 10, leverandor: "Eksempel AS", nr: null, belop: 100, filer: [], sha: [], dato: "2026-11-15", ...n });

Deno.test("dublett: forsøket som ikke svarte (kjøp uten bilag og nummer, samme leverandør, beløp og dato) stoppes", () => {
  lik(finnDublett(ny({ filer: ["kvittering.pdf"], sha: ["aa"] }), [kjop({})])?.id, 1, "nytt forsøk");
  lik(finnDublett(ny({ filer: ["kvittering.pdf"], sha: ["aa"] }), [kjop({ dato: "2026-11-16" })]), null, "annen dato");
  lik(finnDublett(ny({ filer: ["kvittering.pdf"], sha: ["aa"] }), [kjop({ belop: 101 })]), null, "annet beløp");
  lik(finnDublett(ny({ filer: ["kvittering.pdf"], sha: ["aa"] }), [kjop({ filer: ["annen.pdf"], sha: ["bb"] })]), null, "kjøpet har eget bilag");
  lik(finnDublett(ny({ kontakt: null }), [kjop({ kontakt: null })]), null, "uten leverandør (kontantkjøp) vet vi ikke");
});
Deno.test("dublett: samme nummer skrevet på to måter er samme faktura", () => {
  lik(finnDublett(ny({ nr: "600755", sha: ["aa"] }), [kjop({ nr: "Faktura 600755", sha: ["aa"] })])?.id, 1, "ord foran");
  lik(finnDublett(ny({ nr: "F-600755", belop: 135 }), [kjop({ nr: "600755" })])?.id, 1, "bokstav foran");
  lik(finnDublett(ny({ nr: "600756" }), [kjop({ nr: "Faktura 600755" })]), null, "ulike nummer");
  lik(finnDublett(ny({ nr: "A12" }), [kjop({ nr: "B12", belop: 5 })]), null, "korte nummer");
});
Deno.test("dublett: kreditnota, avdrag med eget nummer og fast månedlig bilag stoppes ikke", () => {
  lik(finnDublett(ny({ nr: "600755", belop: -100 }), [kjop({ nr: "600755" })]), null, "kreditnota med fakturaens nummer");
  lik(finnDublett(ny({ belop: -100, filer: ["Kreditnota for 600755.pdf"] }), [kjop({ nr: "600755" })]), null, "kreditnota med nummeret i filnavnet");
  lik(finnDublett(ny({ nr: "600755-2" }), [kjop({ nr: "600755-1" })]), null, "avdrag 2 av samme avtale");
  lik(finnDublett(ny({ sha: ["aa"], dato: "2026-12-15" }), [kjop({ sha: ["aa"] })]), null, "samme vedtak, neste måned");
  lik(finnDublett(ny({ sha: ["aa"], dato: "2026-11-20" }), [kjop({ sha: ["aa"] })])?.id, 1, "samme fil fem dager etter");
  lik(finnDublett(ny({ sha: ["aa"], nr: "600755", dato: "2027-02-01" }), [kjop({ sha: ["aa"], nr: "600755" })])?.id, 1, "samme nummer, uansett dato");
  lik(finnDublett(ny({ nr: "600755", kontakt: 11, leverandor: "Andre AS", belop: 9 }), [kjop({ nr: "600755" })]), null, "samme nummer hos en annen leverandør");
});

/** Etterlignet Fiken */
function fiken(svar: (metode: string, sti: string) => Response) {
  const kall: { metode: string; sti: string }[] = [];
  const ekte = globalThis.fetch;
  globalThis.fetch = (async (u: any, init: any = {}) => {
    const sti = String(u).replace(/^.*?companies\/[^/]+\//, "");
    kall.push({ metode: init.method ?? "GET", sti });
    return svar(init.method ?? "GET", sti);
  }) as typeof fetch;
  return { kall, slutt: () => { globalThis.fetch = ekte; } };
}
const lagSql = (rader: (s: string) => unknown[] = () => []) => {
  const sql: any = Object.assign((s: any) => Promise.resolve(String(s).includes("fiken.token") ? [{ t: "test" }] : rader(String(s))),
    { begin: (f: any) => f(sql), json: (x: any) => x, unsafe: () => Promise.resolve([]), reserve: () => Promise.resolve(Object.assign(() => Promise.resolve([{ ok: true }]), { release: () => {} })) });
  return sql;
};
const laget = (sti: string) => new Response(null, { status: 201, headers: { location: `https://api.fiken.no/api/v2/companies/x/${sti}` } });
const iFiken = (id: number, k: Record<string, unknown> = {}) => ({ purchaseId: id, date: "2026-12-02", identifier: null, paid: false,
  supplier: { contactId: 5, name: "Eksempel AS" }, lines: [{ netPrice: 10000, vat: 0 }], purchaseAttachments: [], ...k });

Deno.test("bokforKjop: nytt forsøk etter et svar som aldri kom, lager ikke kjøpet en gang til", async () => {
  const m = await hent(R + "index.ts", ["bokforKjop"], { "npm:postgres": () => lagSql() });
  const b = { kontakt_id: 5, dato: "2026-12-02", linjer: [{ belop: 100, konto: 7140 }], filnavn: "kvittering.pdf", sha256: "a".repeat(64) };
  const f = fiken((metode) => metode === "GET" ? new Response(JSON.stringify([iFiken(1)])) : laget("purchases/2"));
  try {
    const e: any = await m.bokforKjop(b).then(() => null, (x: unknown) => x);
    lik([e?.status, f.kall.filter((k) => k.metode !== "GET").length], [409, 0]);
  } finally { f.slutt(); }
  // En kvittering til fra samme sted samme dag går gjennom når den første har bilaget sitt
  const g = fiken((metode) => metode === "GET" ? new Response(JSON.stringify([iFiken(1, { purchaseAttachments: [{ uuid: "u", filename: "forste.pdf", downloadUrl: "" }] })])) : laget("purchases/2"));
  try { lik((await m.bokforKjop(b)).kjop_id, "2"); } finally { g.slutt(); }
});

Deno.test("bokforKjop: «Registrer likevel» gjelder bare kjøpet banneret viste, og bare når det ikke er samme fil", async () => {
  const m = await hent(R + "index.ts", ["bokforKjop"], { "npm:postgres": () => lagSql() });
  const pdf = new TextEncoder().encode("%PDF avdrag");
  const sha = [...new Uint8Array(await crypto.subtle.digest("SHA-256", pdf))].map((x) => x.toString(16).padStart(2, "0")).join("");
  const b = { kontakt_id: 5, dato: "2026-12-15", fakturanr: "600755", linjer: [{ belop: 100, konto: 7140 }], filnavn: "avdrag.pdf", sha256: "a".repeat(64) };
  const vedlegg = [{ uuid: "u", filename: "forrige.pdf", downloadUrl: "https://api.fiken.no/api/v2/companies/x/fil/1" }];
  const f = fiken((metode, sti) => sti.startsWith("fil/") ? new Response(pdf) : metode === "GET"
    ? new Response(JSON.stringify([iFiken(1, { identifier: "600755", paid: true, purchaseAttachments: vedlegg })])) : laget("purchases/2"));
  const feil = (x: unknown): Promise<any> => m.bokforKjop(x).then(() => null, (e: unknown) => e);
  const skrevet = () => f.kall.filter((k) => k.metode !== "GET").length;
  try {
    const e = await feil(b);
    lik([e?.status, e?.mer, skrevet()], [409, { likevel_kjop: 1 }, 0], "banneret får kjøpet");
    lik([(await feil({ ...b, likevel_kjop: 7 }))?.mer, skrevet()], [{ likevel_kjop: 1 }, 0], "flagg for et annet kjøp");
    lik([(await feil({ ...b, likevel_kjop: 1, sha256: sha }))?.mer, skrevet()], [undefined, 0], "samme fil: ingen knapp, og flagget hjelper ikke");
    lik((await m.bokforKjop({ ...b, likevel_kjop: 1 })).kjop_id, "2");
    lik(skrevet(), 1);
  } finally { f.slutt(); }
});

Deno.test("betalingSjekk: en gammel regning som ikke står i lista, sjekkes likevel – og finnes ikke kjøpet, stoppes betalingen", async () => {
  const m = await hent(R + "index.ts", ["betalingSjekk"], { "npm:postgres": () => lagSql() });
  const gammel = { date: "2026-06-01", identifier: "600755" };
  // Fiken-lista gir bare kjøp fra og med datoen det spørres om, som den ekte
  const svar = (sti: string) => {
    if (/^purchases\/\d+$/.test(sti)) return new Response(JSON.stringify(sti.endsWith("/1") ? iFiken(1, gammel) : {}), { status: sti.endsWith("/1") ? 200 : 404 });
    const fra = /dateGe=([\d-]+)/.exec(sti)?.[1] ?? "";
    return new Response(JSON.stringify([iFiken(1, gammel), iFiken(2, { ...gammel, paid: true })].filter((k) => k.date >= fra)));
  };
  const f = fiken((_m, sti) => svar(sti));
  try {
    lik((await m.betalingSjekk({ kjop_id: 1 })).dublett, { id: 2, betalt: true });
    await assert.rejects(m.betalingSjekk({ kjop_id: 9 }));
  } finally { f.slutt(); }
});

Deno.test("krediter: en faktura som alt har kreditnota, krediteres ikke en gang til", async () => {
  const m = await hent(R + "index.ts", ["krediter"], { "npm:postgres": () => lagSql() });
  let kreditert = false;
  const f = fiken((metode, sti) => {
    if (metode === "POST" && sti === "creditNotes/full") { kreditert = true; return laget("creditNotes/31"); }
    return new Response(JSON.stringify({ invoiceId: 7, invoiceNumber: 10021, associatedCreditNotes: kreditert ? [31] : [] }));
  });
  try {
    lik((await m.krediter({ faktura_id: 7 })).kreditnota_id, "31");
    const e: any = await m.krediter({ faktura_id: 7 }).then(() => null, (x: unknown) => x);
    lik([e?.status, f.kall.filter((k) => k.sti === "creditNotes/full").length], [409, 1]);
  } finally { f.slutt(); }
});

Deno.test("søknad: er utkastet borte og kjøpet finnes i Fiken, huskes kjøpet – ellers stopper første trykk som før", async () => {
  for (const [finnes, ventet] of [[true, /allerede registrert i Fiken \(kjøp 55\)/], [false, /Forrige forsøk kan ha blitt registrert/]] as const) {
    const skrevet: string[] = [];
    const sql = lagSql((s) => {
      if (s.includes("innsamling.epost")) return [{ id: "e1", message_id: "<m1>", fra_navn: "Ola Eksempel", emne: "Søknad" }];
      if (s.includes("kjop_id is not null")) return [];
      if (s.includes("utkast_id is not null")) return [{ utkast_id: 8, belop: 250 }];
      if (s.includes("update public.regnskap_soknad")) { skrevet.push(s); return []; }
      return [];
    });
    const m = await hent(R + "soknad/index.ts", ["registrer"], { "npm:postgres": () => sql });
    const f = fiken((metode, sti) => metode === "DELETE" ? new Response(JSON.stringify({ message: "not found" }), { status: 404 })
      : sti.startsWith("purchases?date=2026-12-01") ? new Response(JSON.stringify(finnes ? [iFiken(55, { date: "2026-12-01", identifier: "Utgiftsdekning 01.12.2026", lines: [{ netPrice: 25000, vat: 0 }] })] : []))
      : laget("purchases/drafts/9"));
    try {
      await assert.rejects(m.registrer({ message_id: "m1", dato: "2026-12-01", konto: "7140", linjer: [{ tekst: "Tog", belop: 25000 }] }), ventet);
      lik(f.kall.filter((k) => k.metode === "POST").length, 0, "ingenting nytt i Fiken");
    } finally { f.slutt(); }
  }
});

Deno.test("brev-faktura: norsk IBAN kontrolleres som kontonummeret, og utenlandsk konto hos kjent leverandør gir advarsel", async () => {
  const { kontoKontroll, sammeLeverandor } = await hent("supabase/functions/brev-faktura/index.ts", ["kontoKontroll", "sammeLeverandor"]);
  const kjent = () => Promise.resolve([{ faktura: { leverandor: "EKSEMPEL A/S", kontonummer: "12345678903" }, laget: "2026-01-01T00:00:00Z" }]);
  const ingen = () => Promise.resolve([]);
  const prov = async (kontonummer: string, tidligere = kjent) => { const f: any = { leverandor: "Eksempel AS", kontonummer, sikkerhet: "høy" }; await kontoKontroll(f, tidligere); return [!!f.kontonummer_advarsel, f.sikkerhet]; };
  lik(await prov("1234 56 78903"), [false, "høy"], "kjent kontonummer");
  lik(await prov("NO93 1234 5678 903"), [false, "høy"], "samme konto som IBAN");
  lik(await prov("NO93 8601 1117 947"), [true, "lav"], "annen norsk konto skrevet som IBAN");
  lik(await prov("DE89 3704 0044 0532 0130 00"), [true, "lav"], "utenlandsk konto, leverandøren brukte norsk");
  lik(await prov("DE89 3704 0044 0532 0130 00", ingen), [false, "høy"], "utenlandsk leverandør uten historikk");
  lik(await prov("86011117947"), [true, "lav"], "nytt kontonummer");
  lik(await prov("12345678901", ingen), [true, "lav"], "ugyldig kontrollsiffer");
  const advart = () => Promise.resolve([{ faktura: { leverandor: "Eksempel", kontonummer: "12345678903" }, laget: "2026-01-01T00:00:00Z" },
    { faktura: { leverandor: "Eksempel AS", kontonummer: "86011117947", kontonummer_advarsel: "Nytt" }, laget: "2026-01-02T00:00:00Z" }]);
  lik(await prov("86011117947", advart), [true, "lav"], "et nummer det er advart mot, blir ikke kjent med tiden");
  lik([sammeLeverandor("Eksempel AS", "Eksempel Drift AS"), sammeLeverandor("Eksempel Nord AS", "Eksempel Sør AS"), sammeLeverandor("AS", "Eksempel AS")], [true, false, false]);
});

Deno.test("lag_faktura: et nytt forsøk etter et svar som aldri kom, bruker fakturaen som ligger i Fiken", async () => {
  const lager = new Map<string, any>();
  const sql: any = Object.assign((s: any, ...v: any[]) => {
    const t = [...s].join("?");
    if (t.includes("fiken.token")) return Promise.resolve([{ t: "test" }]);
    if (t.includes("select status, fiken_id")) return Promise.resolve(lager.has(v[0]) ? [lager.get(v[0])] : []);
    if (t.includes("insert into public.regnskap_omfort")) lager.set(v[0], { status: "forer", fiken_id: null, dag: "2026-12-02" });
    if (t.includes("set status = 'fort'")) lager.set(v[1], { status: "fort", fiken_id: v[0] });
    if (t.includes("delete from public.regnskap_omfort")) lager.delete(v[0]);
    if (t.includes("select fiken_id from")) return Promise.resolve([...lager.values()].filter((x) => x.fiken_id));
    return Promise.resolve(t.includes("pg_try_advisory_lock") ? [{ ok: true }] : []);
  }, { begin: (f: any) => f(sql), json: (x: any) => x, unsafe: () => Promise.resolve([]), end: () => Promise.resolve(),
    reserve: () => Promise.resolve(Object.assign(() => Promise.resolve([{ ok: true }]), { release: () => {} })) });
  const m = await hent(R + "index.ts", ["lagFakturaEnGang"], { "npm:postgres": () => sql });
  const b = { nokkel: "n1", kunde_id: 5, dato: "2026-12-02", bankkonto: "1920:10001", linjer: [{ tekst: "Kurs", antall: 2, enhetspris: 50 }] };
  let modus = "brudd", finnes = false;
  const f = fiken((metode, sti) => {
    if (metode === "GET" && sti.startsWith("invoices?")) return new Response(JSON.stringify(finnes ? [{ invoiceId: 77, invoiceNumber: 1, issueDate: "2026-12-02", createdDate: "2026-12-02", net: 10000 }] : []));
    if (sti === "invoices/drafts") return laget("invoices/drafts/3");
    if (sti.endsWith("/createInvoice")) {
      if (modus === "avvist") return new Response(JSON.stringify({ message: "nei" }), { status: 400 });
      finnes = true;
      if (modus === "brudd") throw new Error("Signal timed out.");
      return laget("invoices/78");
    }
    return new Response("{}");
  });
  const antall = () => f.kall.filter((k) => k.sti.endsWith("/createInvoice")).length;
  try {
    await assert.rejects(m.lagFakturaEnGang(b), /timed out/);
    lik([(await m.lagFakturaEnGang(b)).faktura_id, antall()], ["77", 1], "fant den i Fiken");
    lik([(await m.lagFakturaEnGang(b)).faktura_id, antall()], ["77", 1], "alt ført");
    modus = "ok";
    lik([(await m.lagFakturaEnGang({ ...b, nokkel: "n2" })).faktura_id, antall()], ["78", 2], "en ny, lik faktura er lov");
    modus = "avvist";
    await assert.rejects(m.lagFakturaEnGang({ ...b, nokkel: "n3" }), /svarte 400/);
    lik(lager.has("faktura:n3"), false, "avvist: ingen reservasjon igjen");
  } finally { f.slutt(); }
});
