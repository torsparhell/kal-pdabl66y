// Selvtest for knappereglene i lytter.mjs (0.7.0). Ingen nett, ingen nøkkel, bare oppdiktede hendelser.
// Kjør: node brev-lytter/lytter.test.mjs
import assert from "node:assert/strict";
process.env.BREV_LYTTER_SELVTEST = "1";
const { vurderTrykk, settUtgangspunkt, sjekkKall, sjekkVeksle, forSent, TILLATT, kontoVentetid, holdKabelLøs, erSlippKabel, KABEL } = await import("./lytter.mjs");

let antall = 0;
const prøv = (navn, f) => { f(); antall++; console.log("  ok  " + navn); };

const NÅ = Date.parse("2026-12-22T07:00:10.000Z");
const iso = (sekSiden) => new Date(NÅ - sekSiden * 1000).toISOString().replace("Z", "+00:00");
const KNAPP = "event.hue_tap_dial_switch_3_button_3";
const tilstand = (state, type = "short_release") => ({ state, attributes: { event_type: type } });
const h = (old_state, new_state, entity_id = KNAPP) => ({ entity_id, old_state, new_state });

console.log("Hva er et trykk");
prøv("ekte trykk teller", () => {
  const v = vurderTrykk(new Map(), h(tilstand(iso(3600)), tilstand(iso(1))), NÅ);
  assert.deepEqual(v, { trykk: true, type: "short_release" });
});
prøv("to ekte trykk etter hverandre teller begge, samme trykk to ganger teller én gang", () => {
  const sett = new Map();
  assert.equal(vurderTrykk(sett, h(tilstand(iso(3600)), tilstand(iso(4))), NÅ).trykk, true);
  assert.equal(vurderTrykk(sett, h(tilstand(iso(4)), tilstand(iso(2))), NÅ).trykk, true);
  assert.equal(vurderTrykk(sett, h(tilstand(iso(4)), tilstand(iso(2))), NÅ).trykk, false);
});
prøv("retur fra «utilgjengelig» med gammel tilstand er ikke et trykk", () => {
  const sett = new Map();
  assert.equal(vurderTrykk(sett, h(tilstand(iso(3600)), tilstand("unavailable")), NÅ).trykk, false);
  assert.equal(vurderTrykk(sett, h(tilstand("unavailable"), tilstand(iso(3600))), NÅ).trykk, false);
});
prøv("retur fra «utilgjengelig» er ikke et trykk selv om tidspunktet er helt ferskt", () => {
  assert.equal(vurderTrykk(new Map(), h(tilstand("unavailable"), tilstand(iso(1))), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(tilstand("unknown"), tilstand(iso(1))), NÅ).trykk, false);
});
prøv("omstart av Home Assistant: knappen dukker opp uten forrige tilstand – ikke et trykk", () => {
  assert.equal(vurderTrykk(new Map(), h(null, tilstand(iso(7200))), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(undefined, tilstand(iso(0))), NÅ).trykk, false);
});
prøv("omstart: første tilstand er utgangspunkt, og et ekte trykk etterpå teller", () => {
  const sett = new Map();
  settUtgangspunkt(sett, [{ entity_id: KNAPP, state: "unavailable" }, { entity_id: "light.gang", state: "on" }]);
  assert.equal(vurderTrykk(sett, h(null, tilstand("unavailable")), NÅ).trykk, false);
  assert.equal(vurderTrykk(sett, h(tilstand("unavailable"), tilstand(iso(5000))), NÅ).trykk, false);
  assert.equal(vurderTrykk(sett, h(tilstand(iso(5000)), tilstand(iso(1))), NÅ).trykk, true);
});
prøv("tilstand vi har sett ved oppkobling kan ikke komme igjen som trykk", () => {
  const sett = new Map();
  settUtgangspunkt(sett, [{ entity_id: KNAPP, state: iso(2) }]);
  assert.equal(vurderTrykk(sett, h(tilstand(iso(900)), tilstand(iso(2))), NÅ).trykk, false);
});
prøv("gammel tilstand (eldre enn 15 s) er ikke et trykk", () => {
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(3600)), tilstand(iso(16))), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(3600)), tilstand(iso(600))), NÅ).trykk, false);
});
prøv("tid som går bakover, fram i tid eller ikke er en tid, er ikke et trykk", () => {
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(1)), tilstand(iso(5))), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(3600)), tilstand(iso(-120))), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(3600)), tilstand("on")), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(tilstand("off"), tilstand(iso(1))), NÅ).trykk, false);
});
prøv("uten trykktype, bare endrede attributter, eller ikke en knapp: ikke et trykk", () => {
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(3600)), { state: iso(1), attributes: {} }), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(1)), tilstand(iso(1), "long_press")), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(3600)), tilstand(iso(1)), "lock.blodstrupmoen_lock"), NÅ).trykk, false);
  assert.equal(vurderTrykk(new Map(), h(tilstand(iso(3600)), null), NÅ).trykk, false);
});
prøv("handlinger kjøres ikke når svaret kommer over 30 s etter trykket", () => {
  assert.equal(forSent(iso(5), NÅ), false);
  assert.equal(forSent(iso(31), NÅ), true);
  assert.equal(forSent("unavailable", NÅ), true);
});

console.log("Hva en knapp får gjøre");
const kall = (domain, service, entity_id, data) => ({ domain, service, target: { entity_id }, ...(data ? { data } : {}) });
const B = (n) => `event.hue_tap_dial_switch_3_button_${n}`;
const T = "event.teslaknapp";
// Knapp-kartet for den hvite Tesla-knappen 22.12.2026 kl. 13 (kopi for testen): alt her skal fortsatt virke.
const DAGENS = [
  [T, "1_lang", kall("switch", "turn_off", "switch.blodstrupmoen_defrost")],
  [T, "1_lang", kall("switch", "turn_on", "switch.blodstrupmoen_defrost")],
  [T, "1_lang", kall("select", "select_option", "select.blodstrupmoen_steering_wheel_heater", { option: "high" })],
  [T, "1_lang", kall("select", "select_option", "select.blodstrupmoen_seat_heater_front_left", { option: "high" })],
  [T, "1_kort", kall("climate", "turn_off", "climate.blodstrupmoen_climate")],
  [T, "1_kort", kall("climate", "turn_on", "climate.blodstrupmoen_climate")],
  [T, "2_lang", kall("cover", "open_cover", "cover.blodstrupmoen_frunk_2")],
  [T, "2_kort", kall("cover", "close_cover", "cover.blodstrupmoen_trunk_2")],
  [T, "2_kort", kall("cover", "open_cover", "cover.blodstrupmoen_trunk_2")],
  [T, "3_lang", kall("lock", "unlock", "lock.blodstrupmoen_lock")],
  [T, "3_kort", kall("lock", "lock", "lock.blodstrupmoen_lock")],
  [T, "4_kort", kall("lock", "unlock", "lock.blodstrupmoen_charge_cable_lock")],
  [T, "4_lang", kall("button", "press", "button.blodstrupmoen_flash_lights_2")],
];
prøv("alt i dagens knapp-kart er lov fra knappen det står på", () => {
  for (const [knapp, type, k] of DAGENS) {
    const s = sjekkKall(knapp, type, k);
    assert.equal(s.ok, true, `${knapp} ${type} ${k.domain}.${k.service}: ${s.grunn}`);
    assert.deepEqual(s.kall, { domain: k.domain, service: k.service, service_data: k.data ?? {}, target: k.target });
  }
  for (const e of ["switch.blodstrupmoen_defrost", "climate.blodstrupmoen_climate", "cover.blodstrupmoen_trunk_2", "lock.blodstrupmoen_lock"]) {
    assert.equal(sjekkVeksle({ entity_id: e, hvis: ["on"], da: [], ellers: [] }).ok, true);
  }
});
prøv("lås opp og åpne er bare lov fra knappen og trykket de står på i dag", () => {
  const åpner = DAGENS.filter(([, , k]) => ["unlock", "open_cover", "press"].includes(k.service));
  assert.equal(åpner.length, 5);
  for (const [knapp, type, k] of åpner) {
    for (const annen of ["event.kjokkenknapp", B(1), B(2), B(3), B(4), T, "event.ny_knapp"]) {
      for (const t of ["short_release", "long_press", "1_kort", "2_kort", "3_kort", "3_lang", "4_kort", "initial_press"]) {
        if (annen === knapp && t === type) continue;
        assert.equal(sjekkKall(annen, t, k).ok, false, `${k.service} ${k.target.entity_id} fra ${annen} ${t}`);
      }
    }
  }
});
prøv("det ufarlige (klima, avising, lukke, låse) er lov fra andre knapper", () => {
  assert.equal(sjekkKall("event.kjokkenknapp", "1_lang", kall("climate", "turn_on", "climate.blodstrupmoen_climate")).ok, true);
  assert.equal(sjekkKall(B(4), "long_press", kall("lock", "lock", "lock.blodstrupmoen_lock")).ok, true);
  assert.equal(sjekkKall(B(1), "short_release", kall("cover", "close_cover", "cover.blodstrupmoen_trunk_2")).ok, true);
});
prøv("en endret rad i databasen gir aldri noe nytt", () => {
  const nei = [
    kall("lock", "unlock", "lock.ytterdor"),
    kall("lock", "open", "lock.blodstrupmoen_lock"),
    kall("cover", "open_cover", "cover.garasjeport"),
    kall("homeassistant", "restart", "lock.blodstrupmoen_lock"),
    kall("script", "turn_on", "script.hva_som_helst"),
    kall("shell_command", "kjor", "lock.blodstrupmoen_lock"),
    kall("alarm_control_panel", "alarm_disarm", "alarm_control_panel.hjem"),
    kall("select", "select_option", "select.blodstrupmoen_steering_wheel_heater", { option: "noe annet" }),
    kall("select", "select_option", "select.blodstrupmoen_steering_wheel_heater", { option: "high", entity_id: "lock.blodstrupmoen_lock" }),
    kall("lock", "unlock", "lock.blodstrupmoen_lock", { code: "1234" }),
    kall("climate", "set_temperature", "climate.blodstrupmoen_climate", { temperature: 30 }),
    { domain: "lock", service: "unlock", target: { entity_id: ["lock.blodstrupmoen_lock", "lock.ytterdor"] } },
    { domain: "lock", service: "unlock", target: { entity_id: "lock.blodstrupmoen_lock", area_id: "gang" } },
    { domain: "lock", service: "unlock", target: { area_id: "gang" } },
    { domain: "lock", service: "unlock", target: { device_id: "abc" } },
    { domain: "lock", service: "unlock" },
    { domain: "lock", service: "unlock", target: { entity_id: "lock.blodstrupmoen_lock" }, ekstra: 1 },
    { domain: "lock", service: "unlock", data: { entity_id: "lock.blodstrupmoen_lock" }, target: {} },
    { domain: ["lock"], service: "unlock", target: { entity_id: "lock.blodstrupmoen_lock" } },
    null, "lock.unlock", 7, [],
  ];
  for (const k of nei) for (const [knapp, type] of [[T, "3_lang"], [T, "2_lang"], ["event.kjokkenknapp", "1_kort"]]) {
    assert.equal(sjekkKall(knapp, type, k).ok, false, JSON.stringify(k));
  }
});
prøv("veksle får bare lese entiteter i lista (ingen sti-triks)", () => {
  for (const e of ["lock.ytterdor", "../../config", "lock.blodstrupmoen_lock/../x", "lock.blodstrupmoen_lock?x=1", "", null, 5, ["lock.blodstrupmoen_lock"]]) {
    assert.equal(sjekkVeksle({ entity_id: e, hvis: [], da: [], ellers: [] }).ok, false, String(e));
  }
  assert.equal(sjekkVeksle({ entity_id: "lock.blodstrupmoen_lock", hvis: "locked" }).ok, false);
  assert.equal(sjekkVeksle({ entity_id: "lock.blodstrupmoen_lock", url: "x" }).ok, false);
  assert.equal(sjekkVeksle(null).ok, false);
});
prøv("lista er liten og har ingenting utenfor bilen", () => {
  assert.equal(TILLATT.length, 13);
  for (const t of TILLATT) assert.match(t.entitet, /^(climate|switch|select|cover|lock|button)\.blodstrupmoen_/);
});

console.log("Kontoene hentes igjen");
prøv("feilet henting prøves igjen etter 30 s, 1 min, 2 min, aldri senere enn en halvtime", () => {
  assert.equal(kontoVentetid(0), 30 * 60_000);
  assert.equal(kontoVentetid(1), 30_000);
  assert.equal(kontoVentetid(2), 60_000);
  assert.equal(kontoVentetid(3), 120_000);
  assert.equal(kontoVentetid(7), 30 * 60_000);
  assert.equal(kontoVentetid(500), 30 * 60_000);
});

console.log("Ladekabelen holdes løs");
const runde = (hent, sendSvar = async () => {}) => {
  let t = 0; const sendt = [];
  return { sendt, svar: holdKabelLøs({ hent: () => hent(t), send: async () => { sendt.push(t); await sendSvar(); },
    sov: async (ms) => { t += ms + 3000; }, nå: () => t, skriv: () => {} }) };
};
{
  const r = runde(async () => "on");
  const svar = await r.svar;
  prøv("kabelen står i: sendes hvert 25. s og stopper etter 5 minutter", () => {
    assert.equal(svar, "tiden er ute");
    assert.deepEqual(r.sendt, [25, 50, 75, 100, 125, 150, 175, 200, 225, 250, 275].map((x) => x * 1000));
  });
  const ute = runde(async (t) => (t >= 70_000 ? "off" : "on"));
  const uteSvar = await ute.svar;
  prøv("kabelen tas ut: ingen sending etterpå (ville åpnet ladeluka)", () => {
    assert.equal(uteSvar, "ute"); assert.deepEqual(ute.sendt, [25_000, 50_000]);
  });
  const ingen = runde(async () => "off");
  const ingenSvar = await ingen.svar;
  prøv("ingen kabel fra før: bare det første trykket", () => { assert.equal(ingenSvar, "ute"); assert.equal(ingen.sendt.length, 0); });
  const feil = runde(async () => { throw new Error("treg"); }, async () => { throw new Error("feil"); });
  const feilSvar = await feil.svar;
  prøv("feil fra bilen stopper ikke runden, men tiden gjør", () => { assert.equal(feilSvar, "tiden er ute"); assert.equal(feil.sendt.length, 11); });
  const a = runde(async () => "on"), b = runde(async () => "on");
  const [as, bs] = await Promise.all([a.svar, b.svar]);
  prøv("nytt trykk avløser forrige runde", () => { assert.equal(as, "avløst"); assert.equal(a.sendt.length, 0); assert.equal(bs, "tiden er ute"); });
  prøv("bare ladekabelen gjentas, aldri dørlåsen", () => {
    assert.equal(erSlippKabel(kall("lock", "unlock", KABEL.lås)), true);
    assert.equal(erSlippKabel(kall("lock", "unlock", "lock.blodstrupmoen_lock")), false);
  });
}

console.log(`\n${antall} prøver, alle gikk.`);
