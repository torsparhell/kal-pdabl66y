// Arkivet leser bare diskene som står i arkiv.oppsett. Mangler kartet, skal alt stoppe – ikke slette dokumenter.
import assert from "node:assert/strict";
import { hent } from "./hent.ts";

const FIL = "supabase/functions/arkiv-indekser/index.ts";

Deno.test("Arkivdiskene: gyldig kart leses, alt annet stopper", async () => {
  const { lesDisker } = await hent(FIL, []);
  assert.deepEqual(lesDisker('{"disk-1":"Prøvearkivet"}'), { "disk-1": "Prøvearkivet" });
  for (const v of [undefined, null, "", "{}", "[]", "tull", '["a"]', '{"disk-1":""}', '{"disk-1":3}']) assert.throws(() => lesDisker(v), String(v));
});

Deno.test("Døra til MacBooken: bare arkiv-ocr.yml på main, fra planen eller for hånd, på en selvdrevet maskin", async () => {
  const { slipperInn } = await hent(FIL, []);
  const R = "torsparhell/kal-pdabl66y";
  const ok = { repository: R, ref: "refs/heads/main", workflow_ref: `${R}/.github/workflows/arkiv-ocr.yml@refs/heads/main`, event_name: "schedule", runner_environment: "self-hosted" };
  assert.equal(slipperInn(ok), true);
  assert.equal(slipperInn({ ...ok, event_name: "workflow_dispatch" }), true);
  for (const feil of [{ repository: "andre/kal-pdabl66y" }, { ref: "refs/heads/prove" }, { event_name: "push" }, { event_name: "pull_request" }, { runner_environment: "github-hosted" },
    { workflow_ref: `${R}/.github/workflows/lesertest.yml@refs/heads/main` }, { workflow_ref: `${R}/.github/workflows/arkiv-ocr.yml@refs/heads/x` }]) assert.equal(slipperInn({ ...ok, ...feil }), false, JSON.stringify(feil));
  assert.equal(slipperInn({}), false);
});

Deno.test("Filtyper: Drive sin type først, endelsen når den er ukjent", async () => {
  const { filtype, hvemLeser } = await hent(FIL, []);
  assert.equal(filtype("application/msword", "a.pdf"), "doc");
  assert.equal(filtype("application/octet-stream", "Referat.DOC"), "doc");
  assert.equal(filtype("image/heif", "x"), "bilde");
  assert.equal(filtype("video/mp4", "film.pdf"), "annet");
  assert.equal(filtype("application/vnd.google-apps.shortcut", "x.docx"), "annet");
  assert.equal(filtype("application/zip", "x.zip"), "annet");
  assert.deepEqual([hvemLeser("pdf", 1), hvemLeser("pdf", 30 << 20), hvemLeser("bilde", 1), hvemLeser("xls", 30 << 20), hvemLeser("annet", 1), hvemLeser("google", null)], ["edge", "mac", "mac", "navn", "navn", "edge"]);
});

Deno.test("Gamle filer: tegnsett, RTF, PPT og feil endelse", async () => {
  const { dekod, rtfTekst, pptTekst, ekteType, tommeSider } = await hent(FIL, []);
  const cp = (s: string) => Uint8Array.from([...s].map((c) => c.charCodeAt(0)));
  assert.equal(dekod(cp("Møte på Hønefoss")), "Møte på Hønefoss");
  assert.equal(dekod(new TextEncoder().encode("Møte på Hønefoss")), "Møte på Hønefoss");
  assert.equal(rtfTekst("{\\rtf1\\ansi{\\fonttbl{\\f0 Arial;}}{\\*\\generator Word;}\\f0 M\\'f8te\\par \\u229?rsm\\'f8te \\{1\\}}").trim(), "Møte\nårsmøte {1}");
  const atom = (type: number, d: Uint8Array, ver = 0) => { const b = new Uint8Array(8 + d.length), v = new DataView(b.buffer); v.setUint16(0, ver, true); v.setUint16(2, type, true); v.setUint32(4, d.length, true); b.set(d, 8); return b; };
  const slaa = (...a: Uint8Array[]) => Uint8Array.from(a.flatMap((x) => [...x]));
  const u16 = (s: string) => new Uint8Array(new Uint16Array([...s].map((c) => c.charCodeAt(0))).buffer);
  assert.equal(pptTekst(slaa(atom(0x03e8, slaa(atom(0x0fa0, u16("Lønn")), atom(0x0fa8, cp("Første\rAndre")), atom(0x0fa0, u16("Lønn"))), 0xf), new Uint8Array([1, 2]))), "Lønn\n\nFørste\nAndre");
  assert.equal(ekteType("doc", cp("{\\rtf1 x")), "rtf");
  assert.equal(ekteType("xls", cp("<html><table>")), "html");
  assert.equal(ekteType("doc", new Uint8Array([0xd0, 0xcf])), "doc");
  assert.deepEqual(tommeSider(["  12 ", "Her står det nok tekst til at siden regnes som lest"]), [1]);
});

Deno.test("Fra MacBooken: egne biter per side, OCR merkes, og rart innhold nektes", async () => {
  const { macSider, stiAv } = await hent(FIL, []);
  const u = macSider({ medSidetall: true, sider: [{ t: "Side én med tekst", ocr: false }, { t: "Side to", ocr: true, maal: { konf: 0.9, "x-y": 1, felt: "a" } }] });
  assert.deepEqual(u.biter, [{ tekst: "Side én med tekst", side: 1, ocr: false, nr: 10000 }, { tekst: "Side to", side: 2, ocr: true, nr: 20000 }]);
  assert.deepEqual(u.sider, [{ side: 1, metode: "tekstlag", tegn: 14, maal: null }, { side: 2, metode: "vision", tegn: 6, maal: { konf: 0.9, aeoe: 0 } }]);
  for (const v of [null, {}, { sider: [] }, { sider: [{ t: 3 }] }, { sider: "a" }]) assert.equal(macSider(v), null);
  const m = new Map([["b", { navn: "2020", forelder: "a" }], ["a", { navn: "Møter", forelder: "disk" }]]);
  assert.equal(stiAv(m, "b", "disk"), "Møter / 2020");
  assert.equal(stiAv(m, "disk", "disk"), "");
});

Deno.test("Rett fra Google: bare et gyldig oppsett brukes, og kontrollen må stemme helt", async () => {
  const { lesDirekte, tilgangOk } = await hent(FIL, []);
  const o = { direkte_tilbyder: "projects/1/locations/global/workloadIdentityPools/arkiv-github/providers/github", direkte_konto: "arkiv-leser@prove-1.iam.gserviceaccount.com" };
  assert.deepEqual(lesDirekte(o), { tilbyder: o.direkte_tilbyder, konto: o.direkte_konto, paa: false });
  assert.equal(lesDirekte({ ...o, direkte: "paa" }).paa, true);
  for (const f of [{}, { direkte: "paa" }, { ...o, direkte_konto: "noen@ond.example" }, { ...o, direkte_tilbyder: "https://ond.example" }]) assert.equal(lesDirekte(f), null);
  const ok = { vare: 2, lesbare: 2, andre: 0, losefiler: 0, skrive: 0 };
  assert.equal(tilgangOk(ok, 2), true);
  for (const f of [{ vare: 1 }, { lesbare: 1 }, { andre: 1 }, { losefiler: 1 }, { skrive: 1 }, { andre: undefined }]) assert.equal(tilgangOk({ ...ok, ...f }, 2), false);
  assert.equal(tilgangOk({}, 0), false);
});
// balanse-ok: «{\rtf» i tekststrenger er åpnet uten makker med vilje (23.12.2026)
