// balanse-ok: parentesene som mangler makker, står i tekst og mønstre med vilje
// Hjemme 0.8.0: styring av huset og bilen. Bilen er falsk her. Slipper noe av dette gjennom, kan noen andre åpne den.
import assert from "node:assert/strict";
import { hent } from "./hent.ts";
const lik = assert.deepEqual;

const O = {
  brytere: ["switch.plantelys"], slag: { "binary_sensor.badedoren": "bevegelse" }, utenfor: ["testbilen"],
  bil: { enheter: { laas: "lock.testbilen", bagasje: "cover.testbilen_bak", frunk: "cover.testbilen_foran", ladeport: "cover.testbilen_port", vinduer: "cover.testbilen_vinduer", klimaPaa: "climate.testbilen" }, maalere: { batteri: "sensor.testbilen_batteri" } },
  posisjoner: [{ id: "bil", navn: "Bilen", slag: "bil", enhet: "device_tracker.b", ankomst: "sensor.ankomst", rute: "device_tracker.rute" }],
};

Deno.test("Huset: lys, varme, støvsuger og musikk slippes gjennom, resten avvises", async () => {
  const { trygtKall } = await hent("supabase/functions/hjem/hus.ts", []);
  const ja = (d: string, t: string, x: unknown) => assert(trygtKall(d, t, x, O), `${d}.${t} ${JSON.stringify(x)}`);
  const nei = (d: string, t: string, x: unknown) => lik(trygtKall(d, t, x, O), null, `${d}.${t} ${JSON.stringify(x)}`);
  ja("light", "turn_on", { entity_id: "light.a", brightness_pct: 40, transition: 2 });
  ja("light", "turn_on", { entity_id: ["light.a", "light.b"], rgb_color: [255, 0, 10] });
  ja("light", "turn_on", { entity_id: "light.a", color_temp_kelvin: 2700, effect: "candle" });
  ja("climate", "set_temperature", { entity_id: "climate.stue", temperature: 21.5 });
  ja("media_player", "select_source", { entity_id: "media_player.a", source: "Radio" });
  ja("switch", "turn_off", { entity_id: "switch.plantelys" });
  lik(trygtKall("vacuum", "rom", { entity_id: "vacuum.x", rom: [3, 4] }, O), { sti: "/api/services/dreame_vacuum/vacuum_clean_segment", data: { entity_id: ["vacuum.x"], segments: [3, 4] } });
  lik(trygtKall("scene", "turn_on", { entity_id: "scene.film" }, O).maaVaereHue, ["scene.film"]);
  // Ukjente felt tas bort
  lik(trygtKall("light", "turn_on", { entity_id: "light.a", area_id: "alle" }, O).data, { entity_id: ["light.a"] });
  nei("light", "turn_on", { entity_id: "light.a", brightness_pct: 400 });
  nei("light", "turn_on", { entity_id: "light.a", rgb_color: [1, 2] });
  nei("light", "turn_on", { entity_id: "light.a", effect: "{{ states }}" });
  nei("light", "turn_on", { entity_id: "all" });
  nei("light", "turn_on", { area_id: "stue" });
  nei("light", "turn_on", { entity_id: ["light.a", "lock.b"] });
  nei("light", "__proto__", { entity_id: "light.a" });
  nei("constructor", "turn_on", { entity_id: "constructor.a" });
  nei("climate", "set_temperature", { entity_id: "climate.stue" });
  nei("climate", "set_temperature", { entity_id: "climate.stue", temperature: 60 });
  nei("climate", "turn_on", { entity_id: "climate.testbilen" });
  nei("switch", "turn_on", { entity_id: "switch.varmtvann" });
  nei("switch", "toggle", { entity_id: "switch.plantelys" });
  nei("select", "select_option", { entity_id: "select.garage_mode", option: "x" });
  for (const [d, t] of [["lock", "unlock"], ["lock", "lock"], ["cover", "open_cover"], ["alarm_control_panel", "alarm_disarm"], ["homeassistant", "turn_on"], ["script", "turn_on"], ["button", "press"], ["automation", "trigger"]]) nei(d, t, { entity_id: `${d}.a` });
});

Deno.test("Huset: dører, låser og bilen er ikke med i lista, folk er bare hjemme eller borte", async () => {
  const { enhet, bilen, posisjoner } = await hent("supabase/functions/hjem/hus.ts", []);
  const reg = { rom: { "light.a": "Stue" }, etasje: {} }, e = (id: string, state = "on", attributes: Record<string, unknown> = {}) => enhet({ entity_id: id, state, attributes }, O, reg);
  for (const id of ["lock.a", "cover.a", "binary_sensor.front_door", "binary_sensor.stue_window", "sensor.garage_temp", "switch.ukjent", "sensor.testbilen_batteri", "climate.testbilen", "device_tracker.x", "camera.x", "script.annet", "button.x"]) lik(e(id), null, id);
  lik(e("sensor.x", "1", { friendly_name: "Ytterdøra" }), null);
  lik(e("sensor.indoor_temperature", "21").slag, "maler");
  lik(e("binary_sensor.badedoren", "off").slag, "bevegelse");
  lik(e("person.a", "Jobb", { latitude: 1, longitude: 2, source: "x" }), { id: "person.a", navn: "person.a", state: "not_home", slag: "person", attr: {}, kan: [] });
  const l = e("light.a", "on", { friendly_name: "Lampe", supported_color_modes: ["color_temp", "xy"], brightness: 120, entity_picture: "/hemmelig?token=1" });
  lik([l.rom, l.kan, l.attr], ["Stue", ["paa", "styrke", "farge", "kelvin"], { brightness: 120 }]);
  lik(e("vacuum.x", "docked", { rooms: { Kart: [{ id: 3, name: "Kjøkken" }, { id: 4, name: "Gang" }] } }).attr, { rom: ["Kjøkken", "Gang"], romId: [3, 4] });
  const b = bilen([{ entity_id: "lock.testbilen", state: "locked" }, { entity_id: "cover.testbilen_bak", state: "open" }, { entity_id: "sensor.testbilen_batteri", state: "unavailable" }], O);
  lik([b.attr.laast, b.attr.bagasje, b.attr.batteri], [true, "åpen", undefined]);
  // Flisa får vite hva bilen kan lukke selv, så «Lukk» og Angre bare vises da
  const kan = (f: number, forHaand?: string[]) => bilen([{ entity_id: "cover.testbilen_bak", state: "open", attributes: { supported_features: f } }], { ...O, bil: { ...O.bil, forHaand } }).kan.includes("bagasjeIgjen");
  lik([b.kan.includes("bagasjeIgjen"), kan(1), kan(3), kan(3, ["bagasje"])], [false, false, true, false]);
  const om = new Date(Date.now() + 600000).toISOString();
  const p = posisjoner([{ entity_id: "zone.home", state: "0", attributes: { latitude: 60, longitude: 10, radius: 100 } }, { entity_id: "device_tracker.b", state: "not_home", attributes: { latitude: 60.1, longitude: 10, speed: 72.4 } },
    { entity_id: "sensor.ankomst", state: om }, { entity_id: "device_tracker.rute", state: "home", attributes: {} }, { entity_id: "device_tracker.annen", state: "home", attributes: { latitude: 1, longitude: 1 } }], O);
  lik(p.posisjoner.length, 1);
  lik([p.posisjoner[0].hjemme, p.posisjoner[0].fart, p.posisjoner[0].maal, p.posisjoner[0].ventetHjem], [false, 72, "Hjem", Date.parse(om)]);
  assert(Math.abs(p.posisjoner[0].fraHjem - 11119) < 30);
});

Deno.test("Huset: sperrede uttak kan aldri styres, og bevegelse har ikke klokkeslett", async () => {
  const { trygtKall, enhet, strom, tidsplan } = await hent("supabase/functions/hjem/hus.ts", []);
  const P = { ...O, brytere: ["switch.plantelys", "switch.pc"], aldri: ["switch.pc"], bareLes: ["switch.ukjent_uttak", "climate.soverom"], skjul: ["media_player.dobbel"], maalere: ["vacuum.x", "sensor.printer_"], lydbok: "media_player.bok",
    tidsplan: [{ id: "automation.plante", navn: "Plantelys", tid: "05.00" }], strom: [{ id: "huset", navn: "Huset", statistikk: "sensor.kwh" }, { id: "ac", navn: "Pumpa", statistikk: "sensor.wh", kwh: 0.001 }] };
  const k = (d: string, t: string, x: unknown) => trygtKall(d, t, x, P), reg = { rom: { "binary_sensor.b": "Gang" }, etasje: {}, boks: {} };
  for (const id of ["switch.pc", "switch.ukjent_uttak", "switch.ruter"]) for (const t of ["turn_on", "turn_off"]) lik(k("switch", t, { entity_id: id }), null, id);
  // Én sperret i lista stopper hele kallet
  lik(k("switch", "turn_off", { entity_id: ["switch.plantelys", "switch.pc"] }), null);
  assert(k("switch", "turn_off", { entity_id: "switch.plantelys" }));
  lik(k("climate", "set_temperature", { entity_id: "climate.soverom", temperature: 16 }), null);
  lik(k("automation", "turn_off", { entity_id: "automation.annen" }), null); assert(k("automation", "turn_off", { entity_id: "automation.plante" }));
  lik(k("vacuum", "nullstill", { entity_id: "vacuum.x", del: "main_brush" }).data, { entity_id: ["vacuum.x"], consumable: "main_brush" });
  lik(k("vacuum", "nullstill", { entity_id: "vacuum.x", del: "alt" }), null);
  lik(k("script", "lydbok", { entity_id: "script.lydbok", handling: "stopp" }).data, { entity_id: ["script.lydbok"], variables: { handling: "stopp" } });
  lik(k("script", "lydbok", { entity_id: "script.annet", handling: "stopp" }), null); lik(k("script", "lydbok", { entity_id: "script.lydbok", handling: "{{ x }}" }), null);
  const e = (id: string, state = "on", attributes: Record<string, unknown> = {}) => enhet({ entity_id: id, state, attributes, last_changed: "2026-12-28T10:00:00Z" }, P, reg);
  lik(e("binary_sensor.b", "on", { device_class: "motion" }), { id: "binary_sensor.b", navn: "binary_sensor.b", state: "on", slag: "bevegelse", attr: {}, kan: [], rom: "Gang" });
  lik([e("switch.pc").kan, e("switch.ukjent_uttak").kan, e("media_player.dobbel"), e("sensor.tilfeldig"), e("sensor.x_firmware_version"), e("script.lydbok")], [[], [], null, null, null, null]);
  assert(e("sensor.x_main_brush_left", "10") && e("sensor.printer_print_status", "idle") && e("sensor.y", "3", { device_class: "battery" }));
  const h = e("sensor.x_cleaning_history", "t", { icon: "i", "12-01 10:00": { timestamp: 1, cleaning_time: "5 min", cleaned_area: "3 m²", completed: true, blocked_rooms: { 1: "x" } } });
  lik(h.attr["12-01 10:00"], { timestamp: 1, cleaning_time: "5 min", cleaned_area: "3 m²", completed: true });
  lik(e("media_player.bok", "playing", { media_title: "Kapittel 2.mp3", media_duration: 100, media_position: 40 }).attr.igjen, 60);
  // Strøm: kl. 03.30 i Oslo, 1 kWh i timen i dag og 2 de andre dagene. En dag med hull teller ikke.
  const naa = Date.parse("2026-12-28T02:30:00Z"), dag = Date.parse("2026-12-27T23:00:00Z"), r = [0, 1, 2].map((i) => ({ start: dag + i * 3600_000, change: 1 }));
  for (let d = 1; d <= 5; d++) for (let i = 0; i < 24; i++) if (d < 5 || i > 1) r.push({ start: dag - d * 86400_000 + i * 3600_000, change: 2 });
  const s = strom({ "sensor.kwh": r, "sensor.wh": [{ start: dag, change: 500 }] }, [], P, naa);
  lik([s[0].idag, s[0].vanlig, s[0].timer], [3, 6, [1, 1, 1]]); lik([s[1].idag, s[1].vanlig], [0.5, undefined]);
  lik(tidsplan([{ entity_id: "automation.plante", state: "off" }], P)[0].paa, false);
});

const b64 = (b: ArrayBuffer) => btoa(String.fromCharCode(...new Uint8Array(b)));
// deno-lint-ignore no-explicit-any
async function lagSkjerm(m: any) {
  const n = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]) as CryptoKeyPair;
  const nokkel = b64((await crypto.subtle.exportKey("raw", n.publicKey)).slice(1)), id = await m.skjermId(nokkel);
  const signer = async (handling: string, tid: number, nummer: string = crypto.randomUUID()) =>
    ({ skjerm: id, handling, tid, nummer, signatur: b64(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, n.privateKey, new TextEncoder().encode(m.melding(id, handling, tid, nummer)))) });
  return { id, nokkel, signer };
}
// deno-lint-ignore no-explicit-any
function falsk(): any {
  const s = { tid: 1_800_000_000_000, skjermer: new Map(), brukt: new Set(), logg: [] as any[], kall: [] as string[], st: [] as any[], bilNede: false };
  return { s, d: {
    naa: () => s.tid, skjerm: async (id: string) => s.skjermer.get(id) ?? null,
    // Som funksjonen i databasen: teller og setter inn i ett
    meldInn: async (v: any, maks: number) => { if (s.skjermer.has(v.id)) return true; if (s.skjermer.size >= maks) return false; s.skjermer.set(v.id, v); return true; },
    brukNummer: async (n: string) => { if (s.brukt.has(n)) return false; s.brukt.add(n); return true; },
    antall: async (h: string[], siden: number) => s.logg.filter((l) => h.includes(l.handling) && l.tid > siden).length,
    logg: async (r: any) => { s.logg.push({ ...r, tid: s.tid }); }, sett: async () => {},
    tilstander: async () => s.st, kall: async (d: string, t: string, e: string) => { if (s.bilNede) throw new Error("nede"); s.kall.push(`${d}.${t} ${e}`); },
  } };
}

Deno.test("Bilen: bare en innmeldt skjerm med riktig, ny og ubrukt signatur kommer gjennom", async () => {
  const m = await hent("supabase/functions/hjem/bil.ts", []), { s, d } = falsk(), a = await lagSkjerm(m), fremmed = await lagSkjerm(m);
  s.skjermer.set(a.id, { id: a.id, navn: "iPad", nokkel: a.nokkel });
  const nei = async (inn: unknown, hvorfor: RegExp) => { const n = s.kall.length; await assert.rejects(m.kommando(d, inn, O), hvorfor); lik(s.kall.length, n, "ingenting er sendt til bilen"); };
  const god = await a.signer("laasOpp", s.tid);
  await nei({}, /ikke meldt inn/); await nei(null, /ikke meldt inn/);
  await nei({ skjerm: a.id, handling: "laasOpp", tid: s.tid, nummer: crypto.randomUUID() }, /Mangler signatur/);
  await nei({ ...god, signatur: "AAAA" }, /Feil signatur/);
  await nei({ ...god, handling: "bagasje" }, /Feil signatur/);
  await nei({ ...god, tid: god.tid + 1 }, /Feil signatur/);
  await nei({ ...(await fremmed.signer("laasOpp", s.tid)), skjerm: a.id }, /Feil signatur/);
  await nei(await fremmed.signer("laasOpp", s.tid), /ikke meldt inn/);
  await nei(await a.signer("laasOpp", s.tid - 31_000), /for gammel/);
  await nei(await a.signer("laasOpp", s.tid + 31_000), /for gammel/);
  for (const h of ["valet", "constructor", "godkjenn", "__proto__"]) await nei(await a.signer(h, s.tid), /Ukjent handling/);
  lik((await m.kommando(d, god, O)).svar, "Låst opp");
  lik(s.kall, ["lock.unlock lock.testbilen"]);
  await nei(god, /brukt før/);
  s.bilNede = true;
  lik(await m.kommando(d, await a.signer("laas", s.tid), O), { svar: "Svarer ikke", tilstand: null, ok: false });
  s.bilNede = false;
  s.skjermer.delete(a.id);
  await nei(await a.signer("laas", s.tid), /ikke meldt inn/);
});

Deno.test("Bilen: det bilen ikke kan lukke selv, blir en feil og aldri et ja", async () => {
  const m = await hent("supabase/functions/hjem/bil.ts", []), { s, d } = falsk(), a = await lagSkjerm(m);
  s.skjermer.set(a.id, { id: a.id, navn: "iPad", nokkel: a.nokkel });
  const lukk = async (o: any = O, h = "bagasjeIgjen") => m.kommando(d, await a.signer(h, s.tid), o);
  const bak = (f?: number) => { s.st = [{ entity_id: "cover.testbilen_bak", state: "open", attributes: { supported_features: f } }]; };
  for (const f of [undefined, 0, 1]) { bak(f); await assert.rejects(lukk(), /kan ikke lukke bagasjerommet selv/); }
  bak(3);
  await assert.rejects(lukk({ ...O, bil: { ...O.bil, forHaand: ["bagasje"] } }), /kan ikke lukke/);
  await assert.rejects(lukk(O, "ladeportIgjen"), /kan ikke lukke ladeporten/);
  await assert.rejects(lukk(O, "frunkIgjen"), /Ukjent handling/);
  lik(s.kall, []);
  lik((await lukk()).svar, "Bagasjerommet er lukket");
  lik(s.kall, ["cover.close_cover cover.testbilen_bak"]);
});

Deno.test("Bilen: kommer det ikke noe svar i tide, sier serveren at den ikke vet", async () => {
  const m = await hent("supabase/functions/hjem/bil.ts", []), { s, d } = falsk(), a = await lagSkjerm(m);
  s.skjermer.set(a.id, { id: a.id, navn: "iPad", nokkel: a.nokkel });
  const sen = { ...d, kall: async () => { throw new DOMException("sen", "TimeoutError"); } };
  lik(await m.kommando(sen, await a.signer("laasOpp", s.tid), O), { svar: "Vet ikke om bilen svarte", tilstand: null, ok: false, ukjent: true });
  s.bilNede = true;
  lik((await m.kommando(d, await a.signer("laasOpp", s.tid), O)).ukjent, undefined);
});

Deno.test("Bilen: høyst ti åpninger i timen, men den kan alltid låses", async () => {
  const m = await hent("supabase/functions/hjem/bil.ts", []), { s, d } = falsk(), a = await lagSkjerm(m);
  s.skjermer.set(a.id, { id: a.id, navn: "iPad", nokkel: a.nokkel });
  for (let i = 0; i < 10; i++) await m.kommando(d, await a.signer(i % 2 ? "bagasje" : "laasOpp", s.tid), O);
  await assert.rejects(m.kommando(d, await a.signer("frunk", s.tid), O), /for mange ganger/);
  lik((await m.kommando(d, await a.signer("laas", s.tid), O)).svar, "Låst");
  s.tid += 3_700_000;
  lik((await m.kommando(d, await a.signer("frunk", s.tid), O)).ok, true);
});

Deno.test("Bilen: en skjerm kan bare melde seg inn mens innmeldingen er åpen, og aldri flere enn avtalt", async () => {
  const m = await hent("supabase/functions/hjem/bil.ts", []), { s, d } = falsk(), a = await lagSkjerm(m), b = await lagSkjerm(m), c = await lagSkjerm(m);
  type S = typeof a;
  const inn = async (x: S, mer: object = {}, tid = s.tid) => ({ ...(await x.signer("meldInn", tid)), navn: "iPad", nokkel: x.nokkel, ...mer });
  const aapen = (maks: number, om = 60_000) => ({ ...O, bil: { ...O.bil, innmelding: { til: new Date(s.tid + om).toISOString(), maks } } });
  // Lukket: en lekket innlogging kommer ikke inn, og da kan den heller ikke styre
  for (const o of [O, {}, aapen(2, -1), aapen(0), { ...O, bil: { ...O.bil, innmelding: { til: "tull", maks: 5 } } }, { ...O, bil: { ...O.bil, innmelding: { til: new Date(s.tid + 60_000).toISOString() } } }]) await assert.rejects(m.meldInn(d, await inn(b), o), /Si fra i chatten/);
  await assert.rejects(m.kommando(d, await b.signer("laasOpp", s.tid), O), /ikke meldt inn/);
  lik([s.skjermer.size, s.kall.length], [0, 0]);
  s.tid += 90_000_000;
  // Åpen, men uten riktig bevis
  const o = aapen(2);
  await assert.rejects(m.meldInn(d, { ...(await inn(a)), skjerm: b.id }, o), /stemmer ikke/);
  await assert.rejects(m.meldInn(d, await inn(a, { nokkel: "x" }), o), /stemmer ikke/);
  await assert.rejects(m.meldInn(d, { skjerm: a.id, nokkel: a.nokkel, navn: "iPad", handling: "meldInn" }, o), /Mangler signatur/);
  await assert.rejects(m.meldInn(d, { ...(await b.signer("meldInn", s.tid)), skjerm: a.id, nokkel: a.nokkel, navn: "x" }, o), /Feil signatur/);
  await assert.rejects(m.meldInn(d, await inn(a, {}, s.tid - 31_000), o), /for gammel/);
  await assert.rejects(m.meldInn(d, { ...(await a.signer("laasOpp", s.tid)), nokkel: a.nokkel, navn: "x" }, o), /Ukjent handling/);
  const god = await inn(a);
  lik(await m.meldInn(d, god, o), { kjent: true });
  await assert.rejects(m.meldInn(d, { ...god, skjerm: b.id, nokkel: b.nokkel }, o), /Feil signatur/);
  lik((await m.kommando(d, await a.signer("laas", s.tid), O)).svar, "Låst");
  // Den som alt er inne, får ja også når det er lukket
  lik(await m.meldInn(d, await inn(a), O), { kjent: true });
  lik(await m.meldInn(d, await inn(b), o), { kjent: true });
  await assert.rejects(m.meldInn(d, await inn(c), o), /Si fra i chatten/);
  lik(s.skjermer.size, 2);
});

Deno.test("Bilen: forsøk i et lukket vindu telles ikke, så skjermen kommer inn når det åpnes", async () => {
  const m = await hent("supabase/functions/hjem/bil.ts", []), { s, d } = falsk(), a = await lagSkjerm(m);
  const inn = async (x: typeof a) => ({ ...(await x.signer("meldInn", s.tid)), navn: "iPad", nokkel: x.nokkel });
  for (let i = 0; i < 30; i++) { await assert.rejects(m.meldInn(d, await inn(a), O), /Si fra i chatten/); s.tid += 1_800_000; }
  lik([s.logg.length, s.brukt.size], [0, 0]);
  const o = { ...O, bil: { ...O.bil, innmelding: { til: new Date(s.tid + 900_000).toISOString(), maks: 1 } } };
  lik(await m.meldInn(d, await inn(a), o), { kjent: true });
  // Fullt: avvises, telles og stoppes etter noen forsøk
  for (let i = 0; i < 5; i++) await assert.rejects(m.meldInn(d, await inn(await lagSkjerm(m)), o), /Si fra i chatten/);
  await assert.rejects(m.meldInn(d, await inn(await lagSkjerm(m)), o), /For mange forsøk/);
  lik(s.skjermer.size, 1);
});

Deno.test("Bilen: mange skjermer samtidig blir aldri flere enn avtalt", async () => {
  const m = await hent("supabase/functions/hjem/bil.ts", []), { s, d } = falsk(), alle = await Promise.all([1, 2, 3, 4].map(() => lagSkjerm(m)));
  const o = { ...O, bil: { ...O.bil, innmelding: { til: new Date(s.tid + 900_000).toISOString(), maks: 2 } } };
  const r = await Promise.allSettled(alle.map(async (x) => m.meldInn(d, { ...(await x.signer("meldInn", s.tid)), navn: "x", nokkel: x.nokkel }, o)));
  lik([r.filter((x) => x.status === "fulfilled").length, s.skjermer.size], [2, 2]);
});

Deno.test("Bilen: de vanlige flisene får enheten fra oppsettet, og bare når den kan slås av og på", async () => {
  const { bilVarme } = await hent("supabase/functions/hjem/hus.ts", []);
  const st = (f?: number) => [{ entity_id: "climate.testbilen_hvac_climate_system", state: "off", attributes: { supported_features: 0 } }, { entity_id: "climate.testbilen", state: "off", attributes: { supported_features: f } }];
  lik(bilVarme(st(385), O), { klima: "climate.testbilen", batteri: "sensor.testbilen_batteri" });
  lik(bilVarme(st(), O), { klima: "climate.testbilen", batteri: "sensor.testbilen_batteri" });
  lik(bilVarme(st(1), O), null);
  lik(bilVarme(st(256), O), null);
  lik(bilVarme([st(385)[0]], O), null);
  lik(bilVarme(st(385), {}), null);
});

Deno.test("Bilen: den gamle veien uten signatur når bare bilens egen varme, aldri varmepumpa", async () => {
  const { gammelVarme } = await hent("supabase/functions/hjem/hus.ts", []);
  assert(gammelVarme(["climate.testbilen"], O));
  for (const ider of [["climate.soverom"], ["climate.testbilen", "climate.soverom"], ["climate.testbilen_hvac_climate_system"], ["all"], []]) lik(gammelVarme(ider, O), false, String(ider));
  lik(gammelVarme(["climate.testbilen"], {}), false); lik(gammelVarme([undefined], {}), false);
});

Deno.test("Bilen: en skjerm som bare har varmen (Macen), kan ikke låse opp eller åpne noe", async () => {
  const m = await hent("supabase/functions/hjem/bil.ts", []), { s, d } = falsk(), a = await lagSkjerm(m);
  s.skjermer.set(a.id, { id: a.id, navn: "Mac", nokkel: a.nokkel });
  const P = { ...O, bil: { ...O.bil, bareVarme: [a.id] } };
  for (const h of ["laasOpp", "laas", "bagasje", "frunk", "ladeport", "vinduer"]) await assert.rejects(m.kommando(d, await a.signer(h, s.tid), P), /bare styre varmen/);
  lik(s.kall, []);
  await m.kommando(d, await a.signer("klimaPaa", s.tid), P); await m.kommando(d, await a.signer("klimaAv", s.tid), P);
  lik(s.kall, ["climate.turn_on climate.testbilen", "climate.turn_off climate.testbilen"]);
});

// Nettsiden: flisa kjøres slik den står i hjem/index.html, med oppdiktede enheter
Deno.test("Nettsiden: bilflisa bruker bare enheten fra serveren, og viser ingen knapp uten den", async () => {
  const t = await Deno.readTextFile(new URL("../../hjem/index.html", import.meta.url));
  const kode = t.slice(t.indexOf("R.tesla="), t.indexOf("R.musikk="));
  const alle = [{ id: "climate.varmepumpe", navn: "Modellrom", state: "off" }, { id: "climate.testbilen_hvac", navn: "Tesla", state: "off" }, { id: "climate.testbilen", navn: "Bil", state: "off" }];
  const trykk = (bil: unknown, cfg: Record<string, string> = {}) => {
    const kall: unknown[] = [], knapp: { onclick?: () => void } = {}, el = { innerHTML: "", querySelector: () => knapp }, D = { ha: { entiteter: alle, bil } };
    const R: Record<string, (f: unknown, el: unknown) => void> = {};
    new Function("R", "D", "haIkkeKlar", "haE", "haKall", kode)(R, D, () => false, (id: string) => alle.find((e) => e.id === id), (...a: unknown[]) => kall.push(a));
    R.tesla({ cfg }, el); knapp.onclick?.();
    return { kall, html: el.innerHTML };
  };
  lik(trykk({ klima: "climate.testbilen" }).kall, [["climate", "turn_on", { entity_id: "climate.testbilen" }, 3000]]);
  lik(trykk({ klima: "climate.testbilen" }, { entitet: "climate.varmepumpe" }).kall.length, 1);
  lik((trykk({ klima: "climate.testbilen" }, { entitet: "climate.varmepumpe" }).kall[0] as unknown[])[2], { entity_id: "climate.testbilen" });
  for (const bil of [null, undefined, { klima: "climate.borte" }]) { const r = trykk(bil, { entitet: "climate.varmepumpe" }); lik(r.kall, []); assert(r.html.includes("Fant ingen klimastyring")); }
});

Deno.test("Bilen: varmen vises bare som på når det er meldt etter at bilen sovnet", async () => {
  const { bilKlima, bilen } = await hent("supabase/functions/hjem/hus.ts", []);
  const P = { ...O, bil: { ...O.bil, maalere: { ...O.bil.maalere, vaaken: "binary_sensor.testbilen_status" } } }, kl = (t: string) => `2026-12-28T${t}:00+00:00`;
  const st = (state: string, meldt: string, vaaken: string, naar: string, sist = meldt) => [{ entity_id: "climate.testbilen", state, last_updated: kl(meldt), last_reported: kl(sist) }, { entity_id: "binary_sensor.testbilen_status", state: vaaken, last_changed: kl(naar) }];
  const naa = (s: unknown, varm: boolean | undefined, tilstand: string) => lik([bilKlima(s, P), bilen(s, P).attr.varm], [tilstand, varm]);
  naa(st("heat_cool", "22:27", "off", "23:47"), false, "off");                // sovnet etterpå: gammelt
  naa(st("heat_cool", "22:27", "on", "17:00"), true, "heat_cool");            // våken og varmer
  naa(st("heat_cool", "23:50", "off", "23:47"), true, "heat_cool");           // nettopp slått på, ikke meldt våken ennå
  naa(st("heat_cool", "22:27", "off", "23:47", "23:50"), true, "heat_cool");  // slått på igjen oppå den gamle tilstanden
  naa(st("off", "22:27", "on", "17:00"), false, "off");
  naa(st("noe_nytt", "22:27", "on", "17:00"), false, "off");
  naa(st("unknown", "22:27", "on", "17:00"), undefined, "unknown"); naa(st("unavailable", "22:27", "off", "23:47"), undefined, "unavailable");
  lik(bilKlima(st("heat_cool", "22:27", "off", "23:47"), O), "heat_cool");    // uten måleren i oppsettet: som før
  lik(bilKlima([], P), undefined);
});
