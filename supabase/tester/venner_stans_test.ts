// node --experimental-strip-types supabase/tester/venner_stans_test.ts
import assert from "node:assert/strict";
import { type Kjoring, lesJobber, sisteLiv, type Ting, vurder } from "../functions/venner-start/stans.ts";
const naa = Date.parse("2026-12-23T18:00:00Z"), tom: Kjoring = { finnes: false, arbeid: [], ko: [] };
const t = (x: Partial<Ting> = {}): Ting => ({ app: "a", plattform: "ios", spor: "s", i_gang: false, stopp: null, utfall: null, neste: null, bygg_tid: null, hos_apple: false, mac: false, ...x });
const j = (name: string, status: string, l: string) => ({ name, status, labels: ["self-hosted", l] });
const d = (x: Partial<Ting>, k: Partial<Record<string, Kjoring>> = {}, kal: "ledig" | "mote" | "svarer_ikke" = "ledig", s = "mottatt") => vurder(t(x), { android: tom, ios: tom, ...k } as Record<string, Kjoring>, kal, s, naa);
// aktivt arbeid er ikke stans, og bare ekte arbeid er framdrift
let r = d({ i_gang: true }, { ios: lesJobber([j("lag1", "in_progress", "venner-claude")]) }); assert.deepEqual([r.arbeid, r.teller], [true, false]);
r = d({ i_gang: true }, { ios: lesJobber([j("test1 / test", "in_progress", "venner-mac")]) }); assert.equal(r.arbeid, true);
for (const n of ["hent", "svar", "test1 / klar", "signer / klar_arkiv", "spor / signer"]) { r = d({ i_gang: true }, { ios: lesJobber([j(n, "in_progress", "venner-claude")]) }); assert.deepEqual([r.arbeid, r.teller], [false, false], n); }
r = d({}, { ios: lesJobber([j("lag1", "in_progress", "venner-claude")]) }); assert.deepEqual([r.arbeid, r.teller], [false, false]); // en annen app lages
// livstegn: siste steg som startet eller ble ferdig i kjøringen som laget akkurat denne. Småjobber og hoppede jobber teller ikke
const s = (name: string, a: string | null, b: string | null, conclusion: string | null = "success") => ({ name, conclusion, started_at: a && `2026-12-23T${a}:00Z`, completed_at: b && `2026-12-23T${b}:00Z` });
assert.equal(sisteLiv([s("lag1", "15:00", "15:40"), s("test1 / test", "15:41", "15:50", "failure"), s("test2 / klar", "17:00", "17:01"), s("lag2", "17:30", "17:30", "skipped"), s("svar", "17:40", "17:41")]), "2026-12-23T15:50:00.000Z");
assert.equal(sisteLiv([s("lag1", "15:00", null, null)]), "2026-12-23T15:00:00.000Z"); assert.equal(sisteLiv([s("hent", "15:00", "15:01")]), null);
const liv = [{ fra: "2026-12-23T16:00:00Z", til: "2026-12-23T17:00:00Z", liv: "2026-12-23T16:55:00.000Z" }];
assert.equal(d({ utfall: "feil", bygg_tid: "2026-12-23T16:01:00Z" }, { ios: { ...tom, liv } }).liv, "2026-12-23T16:55:00.000Z"); assert.equal(d({ utfall: "feil", bygg_tid: "2026-12-23T15:01:00Z" }, { ios: { ...tom, liv } }).liv, null);
assert.equal(d({ utfall: "sagt_fra" }).teller, false);
// maskinene
assert.equal(d({ plattform: "android" }, { android: lesJobber([j("hent", "queued", "venner-claude")]) }).kode, "pc");
assert.equal(d({ i_gang: true }, { ios: lesJobber([j("lag1", "completed", "venner-claude"), j("test1 / test", "queued", "venner-mac")]) }).kode, "mac");
assert.equal(d({ i_gang: true }, { ios: lesJobber([j("signer / signer", "queued", "venner-signer-mac")]) }).kode, "mac");
assert.equal(d({ plattform: "android" }, { android: lesJobber([j("hent", "queued", "venner-claude")]), ios: lesJobber([j("lag1", "in_progress", "venner-claude")]) }).teller, false); // står for tur
assert.equal(d({ plattform: "android" }, { android: lesJobber([j("hent", "queued", "venner-claude")]), ios: lesJobber([j("test1 / test", "in_progress", "venner-mac")]) }).kode, "pc");
// møte teller ikke, kalender uten svar gjør det
assert.equal(d({ utfall: "utsatt", mac: true }, {}, "mote").teller, false);
assert.equal(d({ utfall: "utsatt", mac: true }, {}, "svarer_ikke").kode, "kalender"); assert.equal(d({ plattform: "android", utfall: "feil" }, {}, "svarer_ikke").kode, "feil");
// kvoten, butikken og resten
r = d({ utfall: "kvote", neste: "2026-12-23T20:30:00Z" }); assert.equal(r.kode, "kvote"); assert.match(r.tekst!, /brukt opp.*kl\. 21[:.]30/); assert.match(d({ utfall: "kvote", neste: "2026-12-23T17:00:00Z" }).tekst!, /av seg selv\.$/);
assert.equal(d({ stopp: "dogn" }).kode, "dagen"); assert.equal(d({ stopp: "av" }).kode, "av"); assert.equal(d({ utfall: "utsatt", hos_apple: true }).kode, "apple"); assert.equal(d({ utfall: "utsatt", mac: true }).kode, "mac");
assert.equal(d({ utfall: "butikk" }).kode, "butikk"); assert.match(d({ plattform: "android", utfall: "butikk" }).tekst!, /Google Play/); assert.equal(d({ i_gang: true }).kode, "borte"); assert.equal(d({}).kode, "ukjent");
assert.equal(d({}, {}, "ledig", "GitHub svarte 422").kode, "github"); assert.equal(d({}, { ios: { ...tom, feil: 503 } }).kode, "github");
console.log("venner_stans: alt stemmer");
