// node --experimental-strip-types supabase/tester/venner_stans_test.ts
import assert from "node:assert/strict";
import { type Kjoring, lesJobber, sisteLiv, type Ting, vurder } from "../functions/venner-start/stans.ts";
const naa = Date.parse("2026-12-23T18:00:00Z"), ID: Record<string, number> = { android: 1, ios: 2 };
const t = (x: Partial<Ting> = {}): Ting => ({ app: "a", plattform: "ios", spor: "s", i_gang: false, stopp: null, utfall: null, neste: null, bygg_tid: null, hos_apple: false, mac: false, kjoring: ID[x.plattform ?? "ios"], ...x });
const min = (m: number) => new Date(naa - m * 60_000).toISOString();
const j = (name: string, status: string, l: string, siden = 20) => ({ name, status, conclusion: null, labels: ["self-hosted", l], created_at: min(siden), started_at: status === "queued" ? null : min(siden), completed_at: null });
const les = (...x: ReturnType<typeof j>[]) => ({ ...lesJobber(x, naa), liv: null as string | null, aktiv: true });
type Del = ReturnType<typeof les>;
const d = (x: Partial<Ting>, k: Partial<Record<string, Del>> = {}, kal: "ledig" | "mote" | "svarer_ikke" = "ledig", s = "mottatt", feil?: number, flere: Kjoring[] = []) => vurder(t(x), [...Object.entries(k).map(([p, v]) => ({ id: ID[p], plattform: p, ...v! })), ...flere], feil, kal, s);
// aktivt arbeid er ikke stans, og bare ekte arbeid er framdrift
let r = d({ i_gang: true }, { ios: les(j("lag1", "in_progress", "venner-claude")) }); assert.deepEqual([r.arbeid, r.teller], [true, false]);
r = d({ i_gang: true }, { ios: les(j("test1 / test", "in_progress", "venner-mac", 170)) }); assert.equal(r.arbeid, true);
for (const n of ["hent", "svar", "test1 / klar", "signer / klar_arkiv", "spor / signer"]) { r = d({ i_gang: true }, { ios: les(j(n, "in_progress", "venner-claude")) }); assert.deepEqual([r.arbeid, r.teller], [false, false], n); }
r = d({}, { ios: les(j("lag1", "in_progress", "venner-claude")) }); assert.deepEqual([r.arbeid, r.teller], [false, false]); // en annen app lages
// livstegn: siste steg som startet eller ble ferdig i kjøringen som laget akkurat denne. Småjobber, hoppede jobber og korte stopp teller ikke
const s = (name: string, a: string | null, b: string | null, conclusion: string | null = "success") => ({ name, status: "completed", labels: [], created_at: null, conclusion, started_at: a && `2026-12-23T${a}:00Z`, completed_at: b && `2026-12-23T${b}:00Z` });
assert.equal(sisteLiv([s("lag1", "15:00", "15:40"), s("test1 / test", "15:41", "15:50", "failure"), s("test2 / klar", "17:00", "17:01"), s("lag2", "17:30", "17:30", "skipped"), s("svar", "17:40", "17:41")]), "2026-12-23T15:50:00.000Z");
assert.equal(sisteLiv([s("lag1", "15:00", null, null)]), "2026-12-23T15:00:00.000Z"); assert.equal(sisteLiv([s("hent", "15:00", "15:01")]), null);
assert.equal(sisteLiv([s("hent", "15:00", "15:01"), s("lag1", "15:01", "15:02", "failure")]), null); // kvoten er fortsatt tom
const ferdig = { ...les(), aktiv: false, liv: "2026-12-23T16:55:00.000Z" };
assert.equal(d({ utfall: "feil" }, { ios: ferdig }).liv, "2026-12-23T16:55:00.000Z"); assert.equal(d({ utfall: "feil", kjoring: 77 }, { ios: ferdig }).liv, null); // bare sin egen kjøring
// flere samtidig: den ene arbeider, den andre er borte, og den tredje står for tur
const annen: Kjoring = { id: 3, plattform: "ios", ...les(j("lag1", "in_progress", "venner-claude")) };
r = d({ i_gang: true }, { ios: { ...les(), aktiv: false } }, "ledig", "mottatt", undefined, [annen]); assert.deepEqual([r.arbeid, r.kode], [false, "borte"]);
r = d({ i_gang: true, kjoring: 3 }, {}, "ledig", "mottatt", undefined, [annen]); assert.equal(r.arbeid, true); r = d({}, {}, "ledig", "mottatt", undefined, [annen]); assert.deepEqual([r.arbeid, r.teller], [false, false]);
r = d({ i_gang: true, kjoring: null }, {}, "ledig", "mottatt", undefined, [annen]); assert.equal(r.arbeid, true); // startet før kjøringen ble ført
for (const x of [{ utfall: "sagt_fra" }, { utfall: "utenfra" }, { stopp: "dogn" }, { stopp: "forbruk" }]) assert.equal(d(x).teller, false);
// maskinene
assert.equal(d({ plattform: "android" }, { android: les(j("hent", "queued", "venner-claude")) }).kode, "pc");
assert.equal(d({ i_gang: true }, { ios: les(j("test1 / test", "queued", "venner-mac")) }).kode, "mac");
assert.equal(d({ i_gang: true }, { ios: les(j("signer / signer", "queued", "venner-signer-mac")) }).kode, "mac");
assert.equal(d({ i_gang: true }, { ios: les(j("test1 / test", "queued", "venner-mac", 1)) }).teller, false); // nettopp lagt i kø
assert.equal(d({ plattform: "android" }, { android: les(j("hent", "queued", "venner-claude")), ios: les(j("lag1", "in_progress", "venner-claude")) }).teller, false); // står for tur
assert.equal(d({ plattform: "android" }, { android: les(j("hent", "queued", "venner-claude")), ios: les(j("test1 / test", "in_progress", "venner-mac")) }).kode, "pc");
// småjobb-tjenestene borte: det sies fra også når PC-en ellers arbeider. Er hele PC-en stille, vet vi ikke hvem av dem det er, og rådet er å starte PC-en på nytt. Tar de noe, er det bare kø
assert.equal(d({ plattform: "android" }, { android: les(j("hent", "queued", "venner-liten")), ios: les(j("lag1", "in_progress", "venner-claude")) }).kode, "liten");
assert.equal(d({ i_gang: true }, { ios: les(j("lever", "queued", "venner-liten")) }, "ledig", "mottatt", undefined, [annen]).kode, "liten");
r = d({ plattform: "android" }, { android: les(j("hent", "queued", "venner-liten")) }); assert.equal(r.kode, "pc_liten"); assert.match(r.tekst!, /på nytt/);
assert.equal(d({ i_gang: true }, { ios: les(j("svar", "queued", "venner-liten")), android: les(j("test1", "in_progress", "venner-mac")) }).kode, "pc_liten"); // Macen går, PC-en vet vi ikke
assert.equal(d({ plattform: "android" }, { android: les(j("hent", "queued", "venner-liten")), ios: les(j("lag1", "in_progress", "venner-claude"), j("svar", "in_progress", "venner-liten")) }).teller, false);
assert.notEqual(d({ plattform: "android" }, { android: les(j("hent", "queued", "venner-liten", 1)), ios: les(j("lag1", "in_progress", "venner-claude")) }).kode, "liten"); // nettopp lagt i kø
// møte teller ikke, kalender uten svar gjør det
assert.equal(d({ utfall: "utsatt", mac: true }, {}, "mote").teller, false);
assert.equal(d({ utfall: "utsatt", mac: true }, {}, "svarer_ikke").kode, "kalender"); assert.equal(d({ plattform: "android", utfall: "feil" }, {}, "svarer_ikke").kode, "feil");
// kvoten: teller videre mens det spørres hvert tiende minutt om den er tilbake, men ikke når Claude faktisk arbeider igjen
assert.equal(d({ utfall: "kvote" }).kode, "kvote"); assert.equal(d({ utfall: "kvote" }, { ios: les(j("hent", "queued", "venner-claude", 0)) }).kode, "kvote");
assert.equal(d({ utfall: "kvote", i_gang: true }, { ios: les(j("lag1", "in_progress", "venner-claude", 1)) }).kode, "kvote"); assert.equal(d({ utfall: "kvote", i_gang: true }, { ios: les(j("lag1", "in_progress", "venner-claude", 9)) }).arbeid, true);
// resten
assert.equal(d({ stopp: "av" }).kode, "av"); assert.equal(d({ utfall: "utsatt", hos_apple: true }).kode, "apple"); assert.equal(d({ utfall: "utsatt", mac: true }).kode, "mac_opptatt");
assert.equal(d({ utfall: "butikk" }).kode, "butikk"); assert.match(d({ plattform: "android", utfall: "butikk" }).tekst!, /Google Play/); assert.equal(d({ i_gang: true }).kode, "borte"); assert.equal(d({}).kode, "ukjent");
assert.equal(d({}, {}, "ledig", "GitHub svarte 422").kode, "github"); assert.equal(d({}, {}, "ledig", "mottatt", 503).kode, "github"); assert.equal(d({ i_gang: true }, { ios: { ...les(), feil: 502 } as Del }).kode, "github");
console.log("venner_stans: alt stemmer");
