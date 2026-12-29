// Huset for Hjemme 0.8.0 og nyere (Tor 28.12.2026): flere slag enheter, hva hver enhet kan, rommene, og hvor tingene er.
// Rene funksjoner uten nett, prøvd i tester/edge/hjem_test.ts. Eldre apper får samme svar som før (index.ts).
// Hva som finnes i huset, står i raden «hus» i tabellen hjem_server, aldri her: repoet er offentlig.

// deno-lint-ignore-file no-explicit-any
export type Oppsett = {
  /** Brytere og hjelpere som kan slås av og på. Alle andre avvises. */
  brytere?: string[];
  /** Scener som ikke er fra Hue */
  scener?: string[];
  /** Eget slag og navn på enkelte enheter: { "binary_sensor.x": "bevegelse" } */
  slag?: Record<string, string>; navn?: Record<string, string>;
  /** Deler av navn som aldri er med i lista eller kan styres med ha-tjeneste (bilen har sin egen vei) */
  utenfor?: string[];
  posisjoner?: Sporet[];
  /** Bilder veggen kan hente: { "printer": "image.x" } */
  bilder?: Record<string, string>;
  /** Uttak som aldri kan slås av eller på herfra, uansett hva annet som står i oppsettet (ruter, kjøl, frys, server, PC) */
  aldri?: string[];
  /** Vises, men kan ikke styres (uttak vi ikke vet hva står i, varmepumpa på soverommet) */
  bareLes?: string[];
  /** Dobbeltgjengere og annet som ikke skal med */
  skjul?: string[];
  /** Målere som er med i tillegg til de vanlige slagene: begynnelsen på navnet, «sensor.printer_». «vacuum.x»: delene av støvsugeren. */
  maalere?: string[];
  /** Det som lades, så «Batterier» ikke ber om nytt batteri: del av navnet */
  lades?: string[];
  strom?: { id: string; navn: string; statistikk: string; kwh?: number; effekt?: string }[];
  tidsplan?: { id: string; navn: string; tid: string; dager?: string; enhet?: string; gjor?: string }[];
  /** Spilleren skriptet for lydbok bruker */
  lydbok?: string;
  bil?: { navn?: string; /** Skjermer (id) som bare får styre varmen, aldri låsen og lukene: Macen */ bareVarme?: string[]; /** Når nye skjermer kan melde seg inn: til dette klokkeslettet, og til så mange er meldt inn. Mangler den: lukket. */ innmelding?: { til: string; maks: number }; /** Det som må lukkes for hånd, selv om Home Assistant sier noe annet: bagasje, ladeport, vinduer */ forHaand?: string[]; enheter: Record<string, string>; maalere?: Record<string, string> };
};
export type Sporet = { id: string; navn: string; slag: string; enhet: string; ikon?: string; batteri?: string; ankomst?: string; avstand?: string; rute?: string };
export type Tilstand = { entity_id: string; state: string; last_changed?: string; last_updated?: string; last_reported?: string; attributes?: Record<string, any> };
export type Register = { rom: Record<string, string>; etasje: Record<string, string>; boks?: Record<string, string> };

const DOMENER = new Set(["light", "vacuum", "climate", "media_player", "scene", "sensor", "binary_sensor", "switch", "input_boolean", "fan", "select", "person", "script"]);
const ATTR = ["brightness", "color_temp_kelvin", "rgb_color", "effect", "effect_list", "min_color_temp_kelvin", "max_color_temp_kelvin", "current_temperature", "temperature",
  "hvac_action", "hvac_modes", "preset_mode", "preset_modes", "min_temp", "max_temp", "fan_mode", "fan_speed", "fan_speed_list", "battery_level", "media_title", "media_artist", "media_duration",
  "media_position", "media_position_updated_at", "app_name", "source", "source_list", "volume_level", "is_volume_muted", "device_class", "unit_of_measurement", "percentage", "options",
  "description", "last_triggered", "name", "color", "remain", "active"];
const SPERRET = /lock|laas|lås|(^|[._ -])las_|(^|[._ -])door|dør(a|en)?($|[._ -])|(^|[._ -])dor(a|en)?($|[._ -])|gate|garage|garasje|alarm|(^|[._ -])port(en)?($|[._ -])|window|vindu/i;

const MAAL = new Set(["battery", "temperature", "humidity", "carbon_dioxide", "carbon_monoxide", "pm1", "pm25", "pm10", "radon", "volatile_organic_compounds", "volatile_organic_compounds_parts", "aqi", "power", "energy", "illuminance", "moisture", "gas", "water"]);
/** Delene av støvsugeren flisene leser: sensor.<støvsuger>_<del> */
const STOV = /_(state|error|status|current_room|cleaning_progress|battery_level|cleaning_history|cleaning_count|cleaned_area|cleaning_time|total_cleaned_area|total_cleaning_time|low_water_warning|dust_bag_status|dirty_water_tank_status|clean_water_tank_status|drying_progress|[a-z_]+_left)$/;
/** Hundrevis av målere er bare støy. Med: vanlige slag, støvsugeren, og det som står i oppsettet. Uten liste: alle. */
function maalerMed(e: Tilstand, o: Oppsett): boolean {
  const id = e.entity_id;
  if (!o.maalere || o.slag?.[id] || MAAL.has(String(e.attributes?.device_class ?? "")) || /radon/.test(id)) return true;
  return o.maalere.some((x) => (x.startsWith("vacuum.") ? id.startsWith(`sensor.${x.slice(7)}_`) && STOV.test(id) : id.startsWith(x)));
}
/** Turene til støvsugeren: bare det flisene viser */
const turer = (a: Record<string, any>) => Object.fromEntries(Object.entries(a).filter(([, v]) => v && typeof v === "object" && Number.isFinite(v.timestamp)).slice(-60)
  .map(([k, v]) => [k, { timestamp: v.timestamp, cleaning_time: v.cleaning_time, cleaned_area: v.cleaned_area, completed: v.completed }]));

/** Dører, låser, porter og alarm er aldri med, heller ikke som målere */
export function utenfor(o: Oppsett, id: string, navn = ""): boolean {
  const dc = id.split(".")[0];
  if (["lock", "cover", "alarm_control_panel"].includes(dc)) return true;
  // Har den fått et slag i lista (bevegelse ved baderomsdøra), er den vurdert
  if (o.slag?.[id]) return false;
  return SPERRET.test(id) || SPERRET.test(navn) || (o.utenfor ?? []).some((x) => !!x && id.includes(x));
}

function kort(v: any, dybde = 0): any {
  if (typeof v === "string") return v.slice(0, 200);
  if (typeof v === "number" || typeof v === "boolean") return v;
  if (Array.isArray(v) && dybde < 2) return v.slice(0, 60).map((x) => kort(x, dybde + 1)).filter((x) => x != null);
  return null;
}

/** Hva akkurat denne enheten kan, så flisa ikke viser knapper uten virkning */
export function kan(e: Tilstand, o: Oppsett = {}): string[] {
  const a = e.attributes ?? {}, d = e.entity_id.split(".")[0], ut: string[] = [];
  if (o.aldri?.includes(e.entity_id) || o.bareLes?.includes(e.entity_id)) return ut;
  if (e.entity_id === o.lydbok) return ["paa"];
  if (d === "light") {
    const m: string[] = a.supported_color_modes ?? [];
    ut.push("paa");
    if (m.some((x) => x !== "onoff")) ut.push("styrke");
    if (m.some((x) => ["hs", "rgb", "rgbw", "rgbww", "xy"].includes(x))) ut.push("farge");
    if (m.includes("color_temp")) ut.push("kelvin");
    if (a.effect_list?.length) ut.push("effekt");
  } else if (d === "climate") { ut.push("paa"); if (a.min_temp != null) ut.push("grader"); if (a.hvac_modes?.length > 2) ut.push("modus"); if (a.preset_modes?.length) ut.push("forvalg"); }
  else if (d === "vacuum") { ut.push("start", "pause", "hjem", "finn"); if (a.fan_speed_list?.length) ut.push("styrke"); if (rommene(a).length) ut.push("rom"); }
  else if (d === "media_player") { ut.push("spill", "volum"); if (a.source_list?.length) ut.push("kilde"); }
  else if (d === "scene") { if (a.group_name || o.scener?.includes(e.entity_id)) ut.push("paa"); }
  else if (d === "switch" || d === "input_boolean") { if (o.brytere?.includes(e.entity_id)) ut.push("paa"); }
  else if (d === "fan") ut.push("paa", "styrke");
  else if (d === "select") ut.push("velg");
  else if (d === "script") { if (e.entity_id === "script.lydbok") ut.push("paa"); }
  return ut;
}

/** Rommene støvsugeren kjenner: [{id, navn}] */
export function rommene(a: Record<string, any>): { id: number; navn: string }[] {
  const kart = a.rooms && !Array.isArray(a.rooms) ? Object.values(a.rooms).flat() : a.rooms ?? a.segments;
  return (Array.isArray(kart) ? kart : []).map((r: any) => ({ id: Number(r?.id ?? r?.segment_id ?? r?.room_id), navn: String(r?.name ?? r?.custom_name ?? "") }))
    .filter((r) => Number.isInteger(r.id) && r.id >= 0 && r.id <= 200 && !!r.navn).slice(0, 30);
}

const SLAG: Record<string, string> = { light: "lys", climate: "varme", vacuum: "stovsuger", media_player: "musikk", scene: "scene", sensor: "maler", binary_sensor: "maler", switch: "uttak", input_boolean: "uttak", fan: "vifte", select: "valg", person: "person", script: "lydbok" };

/** Én enhet slik Hjemme får den. null: skal ikke med. */
export function enhet(e: Tilstand, o: Oppsett, reg: Register): Record<string, unknown> | null {
  const d = e.entity_id.split(".")[0], a = e.attributes ?? {}, navn = String(o.navn?.[e.entity_id] ?? a.friendly_name ?? e.entity_id);
  if (!DOMENER.has(d) || utenfor(o, e.entity_id, String(a.friendly_name ?? ""))) return null;
  if (d === "script" && (e.entity_id !== "script.lydbok" || o.lydbok)) return null;
  if ((d === "switch" || d === "input_boolean") && ![o.brytere, o.bareLes, o.aldri].some((l) => l?.includes(e.entity_id))) return null;
  if (o.skjul?.includes(e.entity_id)) return null;
  if ((d === "sensor" || d === "binary_sensor") && !(d === "binary_sensor" && ["motion", "occupancy", "presence"].includes(a.device_class)) && !maalerMed(e, o)) return null;
  const felles: Record<string, unknown> = { id: e.entity_id, navn, state: e.state, slag: o.slag?.[e.entity_id] ?? (e.entity_id === o.lydbok ? "lydbok" : d === "media_player" && a.device_class === "tv" ? "tv" : d === "binary_sensor" && ["motion", "occupancy", "presence"].includes(a.device_class) ? "bevegelse" : SLAG[d]) };
  // Folk: bare om de er hjemme. Aldri hvor de er.
  if (d === "person") return { ...felles, state: e.state === "home" ? "home" : e.state === "unknown" || e.state === "unavailable" ? "unknown" : "not_home", attr: {}, kan: [] };
  // Bevegelse: bare av eller på akkurat nå, og rommet. Uten klokkeslett kan den ikke brukes til å se tilbake.
  if (felles.slag === "bevegelse") return { ...felles, attr: {}, kan: [], ...(reg.rom[e.entity_id] ? { rom: reg.rom[e.entity_id] } : {}) };
  const attr: Record<string, unknown> = {};
  for (const k of ATTR) { const v = a[k] == null ? null : kort(a[k]); if (v != null) attr[k] = v; }
  if (d === "vacuum") { const r = rommene(a); if (r.length) { attr.rom = r.map((x) => x.navn); attr.romId = r.map((x) => x.id); } }
  if (/_cleaning_history$/.test(e.entity_id)) Object.assign(attr, turer(a));
  if (e.entity_id === o.lydbok) {
    if (typeof a.media_title === "string") attr.media_title = a.media_title.replace(/\.(mp3|m4b|m4a|ogg|flac)$/i, "");
    if (typeof a.media_duration === "number" && typeof a.media_position === "number") attr.igjen = Math.max(0, Math.round(a.media_duration - a.media_position));
  }
  if (reg.boks?.[e.entity_id]) attr.gruppe = reg.boks[e.entity_id];
  if (a.device_class === "battery" && o.lades?.some((x) => e.entity_id.includes(x))) attr.lades = true;
  const t = Date.parse(e.last_changed ?? "");
  if (!isNaN(t)) { attr.endret = t; if (d === "switch" || d === "light") attr.last_changed = e.last_changed; }
  return { ...felles, attr, kan: kan(e, o), ...(reg.rom[e.entity_id] ? { rom: reg.rom[e.entity_id] } : {}), ...(reg.etasje[e.entity_id] ? { etasje: reg.etasje[e.entity_id] } : {}) };
}

/** Hvilket rom hver enhet står i, fra registrene i Home Assistant */
export function register(rom: any[], etasjer: any[], enheter: any[], dingser: any[]): Register {
  const R: Record<string, any> = Object.fromEntries((rom ?? []).map((r) => [r.area_id, r])), E = Object.fromEntries((etasjer ?? []).map((x) => [x.floor_id, x.name]));
  const D: Record<string, string> = Object.fromEntries((dingser ?? []).map((x) => [x.id, x.area_id]));
  const ut: Register & { boks: Record<string, string> } = { rom: {}, etasje: {}, boks: {} };
  for (const e of enheter ?? []) {
    if (e.device_id) ut.boks[e.entity_id] = e.device_id;
    const r = R[e.area_id ?? D[e.device_id] ?? ""];
    if (!r) continue;
    ut.rom[e.entity_id] = r.name;
    if (r.floor_id && E[r.floor_id]) ut.etasje[e.entity_id] = E[r.floor_id];
  }
  return ut;
}

// ---------- Styring ----------
type Regel = (v: any) => boolean;
/** Slitedelene tillegget dreame_vacuum kan nullstille (lest fra tjenestelista i Home Assistant 28.12.2026) */
const DELER = new Set(["main_brush", "side_brush", "filter", "tank_filter", "sensor", "mop_pad", "silver_ion", "detergent", "squeegee", "onboard_dirty_water_tank", "dirty_water_tank", "deodorizer", "wheel", "scale_inhibitor", "fluffing_roller", "roller_mop_filter", "water_outlet_filter", "washboard_cleaning"]);
const tall = (fra: number, til: number): Regel => (v) => typeof v === "number" && Number.isFinite(v) && v >= fra && v <= til;
const tekst: Regel = (v) => typeof v === "string" && v.length > 0 && v.length <= 80 && !/[{}%]/.test(v);
const liste = (n: number, maks: number): Regel => (v) => Array.isArray(v) && v.length === n && v.every(tall(0, maks));
const LYS = { brightness_pct: tall(0, 100), brightness_step_pct: tall(-100, 100), rgb_color: liste(3, 255), hs_color: liste(2, 360), color_temp_kelvin: tall(1000, 10000), effect: tekst, transition: tall(0, 60) };
/** Tjeneste → feltene som er lov utover entity_id. «!» foran: må være med. */
export const TJENESTER: Record<string, Record<string, Record<string, Regel>>> = {
  light: { turn_on: LYS, turn_off: { transition: tall(0, 60) }, toggle: { transition: tall(0, 60) } },
  climate: { turn_on: {}, turn_off: {}, set_temperature: { "!temperature": tall(5, 30) }, set_hvac_mode: { "!hvac_mode": tekst }, set_preset_mode: { "!preset_mode": tekst } },
  vacuum: { start: {}, stop: {}, pause: {}, return_to_base: {}, locate: {}, set_fan_speed: { "!fan_speed": tekst }, nullstill: { "!del": (v) => typeof v === "string" && DELER.has(v) }, rom: { "!rom": (v) => Array.isArray(v) && v.length > 0 && v.length <= 20 && v.every((x) => Number.isInteger(x) && x >= 0 && x <= 200) } },
  media_player: { media_seek: { "!seek_position": tall(0, 86400) }, turn_on: {}, turn_off: {}, media_play: {}, media_pause: {}, media_play_pause: {}, media_next_track: {}, media_previous_track: {}, volume_up: {}, volume_down: {}, volume_set: { "!volume_level": tall(0, 1) }, select_source: { "!source": tekst } },
  scene: { turn_on: { transition: tall(0, 60) } },
  fan: { turn_on: {}, turn_off: {}, set_percentage: { "!percentage": tall(0, 100) } },
  select: { select_option: { "!option": tekst } },
  script: { lydbok: { "!handling": (v) => ["trykk", "stopp", "neste", "volum"].includes(v) } }, automation: { turn_on: {}, turn_off: {} },
  switch: { turn_on: {}, turn_off: {} }, input_boolean: { turn_on: {}, turn_off: {} },
};

/** Det som kan sendes til Home Assistant, eller null. Ukjente felt tas bort; et kjent felt med en ulovlig verdi stopper kallet. */
export function trygtKall(domene: string, tjeneste: string, data: Record<string, unknown> | undefined, o: Oppsett): { sti: string; data: Record<string, unknown>; maaVaereHue?: string[] } | null {
  const felt = Object.hasOwn(TJENESTER, domene) && Object.hasOwn(TJENESTER[domene], tjeneste) ? TJENESTER[domene][tjeneste] : null;
  if (!felt) return null;
  const ider = [data?.entity_id].flat() as unknown[];
  if (!ider.length || ider.length > 50 || !ider.every((x) => typeof x === "string" && /^[a-z_]+\.[a-z0-9_]+$/.test(x) && x.startsWith(domene + ".") && !utenfor(o, x))) return null;
  // Sperra går foran alt annet
  if (ider.some((x) => [o.aldri, o.bareLes, o.skjul].some((l) => l?.includes(x as string)))) return null;
  if (domene === "automation" && !ider.every((x) => o.tidsplan?.some((p) => p.id === x))) return null;
  if (domene === "script" && !ider.every((x) => x === "script.lydbok")) return null;
  if ((domene === "switch" || domene === "input_boolean") && !ider.every((x) => o.brytere?.includes(x as string))) return null;
  const ut: Record<string, unknown> = { entity_id: ider };
  for (const [k, ok] of Object.entries(felt)) {
    const maa = k.startsWith("!"), n = maa ? k.slice(1) : k, v = data?.[n];
    if (v == null) { if (maa) return null; continue; }
    if (!ok(v)) return null;
    ut[n] = v;
  }
  if (domene === "vacuum" && tjeneste === "rom") return { sti: "/api/services/dreame_vacuum/vacuum_clean_segment", data: { entity_id: ider, segments: ut.rom } };
  if (domene === "vacuum" && tjeneste === "nullstill") return { sti: "/api/services/dreame_vacuum/vacuum_reset_consumable", data: { entity_id: ider, consumable: ut.del } };
  if (domene === "script") return { sti: "/api/services/script/turn_on", data: { entity_id: ider, variables: { handling: ut.handling } } };
  const fremmede = domene === "scene" ? (ider as string[]).filter((x) => !o.scener?.includes(x)) : [];
  return { sti: `/api/services/${domene}/${tjeneste}`, data: ut, ...(fremmede.length ? { maaVaereHue: fremmede } : {}) };
}

// ---------- Hvor tingene er ----------
const rad = Math.PI / 180;
export function meter(a: { lat: number; lon: number }, b: { lat: number; lon: number }): number {
  const h = Math.sin((b.lat - a.lat) * rad / 2) ** 2 + Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin((b.lon - a.lon) * rad / 2) ** 2;
  return 12742000 * Math.asin(Math.min(1, Math.sqrt(h)));
}
export function posisjoner(st: Tilstand[], o: Oppsett): { posisjoner: Record<string, unknown>[]; hjemsted?: { lat: number; lon: number } } {
  const alle = new Map(st.map((e) => [e.entity_id, e])), h = alle.get("zone.home")?.attributes;
  const hjem = typeof h?.latitude === "number" && typeof h?.longitude === "number" ? { lat: h.latitude, lon: h.longitude } : undefined, radius = Number(h?.radius ?? 100);
  const tallAv = (id?: string) => { const v = Number(id ? alle.get(id)?.state : NaN); return Number.isFinite(v) ? v : undefined; };
  const ut = (o.posisjoner ?? []).flatMap((p) => {
    const e = alle.get(p.enhet);
    if (!e || ["unavailable", "unknown"].includes(e.state)) return [];
    const a = e.attributes ?? {}, her = typeof a.latitude === "number" && typeof a.longitude === "number" ? { lat: a.latitude, lon: a.longitude } : undefined;
    const r: Record<string, unknown> = { id: p.id, navn: p.navn, slag: p.slag, ...(p.ikon ? { ikon: p.ikon } : {}), ...her, hjemme: e.state === "home", tid: Date.parse(e.last_updated ?? "") || Date.now() };
    if (e.state === "home") r.sted = "Hjemme"; else if (e.state !== "not_home") r.sted = e.state;
    if (typeof a.speed === "number") r.fart = Math.round(a.speed);
    if (her && hjem) r.fraHjem = Math.round(meter(her, hjem));
    const b = tallAv(p.batteri); if (b != null) r.batteri = b;
    // Navigerer den nå: når den er framme, og om det er hjem
    const t = Date.parse(p.ankomst ? alle.get(p.ankomst)?.state ?? "" : "");
    if (!isNaN(t) && t > Date.now()) {
      r.ankomst = t;
      const m = p.rute ? alle.get(p.rute) : undefined, ma = m?.attributes;
      if (m && !["unavailable", "unknown"].includes(m.state)) r.maal = m.state === "home" ? "Hjem" : m.state === "not_home" ? undefined : m.state;
      if (m?.state === "home" || (hjem && typeof ma?.latitude === "number" && typeof ma?.longitude === "number" && meter({ lat: ma.latitude, lon: ma.longitude }, hjem) < Math.max(300, radius))) r.ventetHjem = t;
    }
    return [r];
  });
  return { posisjoner: ut, ...(hjem ? { hjemsted: hjem } : {}) };
}

/** Kan bilen lukke dette selv? Home Assistant sier det (2 er CLOSE). `forHaand` i hjem_server overstyrer, for bilen kan ta feil. */
export const kanLukke = (navn: string, e: Tilstand | undefined, o: Oppsett) => !!(Number(e?.attributes?.supported_features) & 2) && !o.bil?.forHaand?.includes(navn);

/** Den gamle veien uten signatur slipper bare gjennom bilens egen varme. Varmepumpa og andre climate styres med v: 2. */
export const gammelVarme = (ider: unknown[], o: Oppsett) => !!o.bil?.enheter.klimaPaa && ider.length > 0 && ider.every((x) => x === o.bil!.enheter.klimaPaa);

/** Bilen til flisa: tall og om den er låst. Leses fra det Home Assistant alt vet, så bilen vekkes ikke. */
/** Enhetene de vanlige flisene i Hjemme (iPhone, iPad og Mac) varmer bilen med. Appen skal aldri gjette: HA har flere climate for
 *  bilen, og bare én av dem kan slås på (app_feil 28.12.2026). Enheten må kunne slås av og på (128 og 256 i supported_features). */
export function bilVarme(st: Tilstand[], o: Oppsett): { klima: string; batteri?: string } | null {
  const klima = o.bil?.enheter.klimaPaa, e = st.find((x) => x.entity_id === klima), f = e?.attributes?.supported_features;
  if (!klima || !e || !klima.startsWith("climate.") || (typeof f === "number" && (f & 384) !== 384)) return null;
  return { klima, ...(o.bil?.maalere?.batteri ? { batteri: o.bil.maalere.batteri } : {}) };
}

const VARMER = new Set(["heat", "cool", "heat_cool", "auto", "dry", "fan_only"]);
/** Varmen i bilen slik flisene skal vise den. Sovner bilen, beholder Home Assistant det siste den sa, og «Stopp» ble stående i
 *  timevis (Tor 29.12.2026). «På» gjelder derfor bare når det er meldt etter at bilen sovnet (maalere.vaaken er av).
 *  last_reported: et trykk på «Forvarm» skriver den samme tilstanden på nytt, og bare det feltet flytter seg da. */
export function bilKlima(st: Tilstand[], o: Oppsett): string | undefined {
  const finn = (id?: string) => (id ? st.find((x) => x.entity_id === id) : undefined), k = finn(o.bil?.enheter.klimaPaa), v = finn(o.bil?.maalere?.vaaken);
  if (!k || ["unavailable", "unknown", ""].includes(k.state)) return k?.state;
  if (!VARMER.has(k.state)) return "off";
  const meldt = Date.parse(k.last_reported ?? k.last_updated ?? ""), sovnet = v?.state === "off" ? Date.parse(v.last_changed ?? "") : NaN;
  return meldt < sovnet + 5000 ? "off" : k.state;
}

export function bilen(st: Tilstand[], o: Oppsett): Record<string, unknown> | null {
  if (!o.bil) return null;
  const alle = new Map(st.map((e) => [e.entity_id, e])), av = (n: string) => { const id = o.bil!.enheter[n] ?? o.bil!.maalere?.[n]; return id ? alle.get(id) : undefined; };
  const verdi = (n: string) => { const e = av(n); return e && !["unavailable", "unknown", ""].includes(e.state) ? e.state : undefined; };
  const attr: Record<string, unknown> = {};
  for (const n of ["batteri", "rekkevidde", "inne", "ute", "effekt", "kmPerTime", "lagtTil"]) { const v = Number(verdi(n)); if (verdi(n) != null && Number.isFinite(v)) attr[n] = v; }
  for (const n of ["full", "ankomst"]) { const t = Date.parse(verdi(n) ?? ""); if (!isNaN(t)) attr[n] = t; }
  const lader = verdi("lader"); if (lader) attr.lader = /^(charging|starting|on)$/i.test(lader);
  const klima = bilKlima(st, o); if (klima && klima !== "unavailable" && klima !== "unknown") attr.varm = klima !== "off";
  if (verdi("laas")) attr.laast = verdi("laas") === "locked";
  for (const n of ["bagasje", "frunk", "ladeport", "vinduer"]) { const v = verdi(n); if (v) attr[n] = v === "open" ? "åpen" : "lukket"; }
  const nyest = Math.max(0, ...Object.values({ ...o.bil.enheter, ...o.bil.maalere }).map((id) => Date.parse(alle.get(id)?.last_updated ?? "") || 0));
  if (nyest) attr.sist = nyest;
  attr.svarer = verdi("laas") != null || verdi("batteri") != null;
  return { id: "bil", navn: o.bil.navn ?? "Bilen", slag: "bil", state: attr.svarer ? "parkert" : "unavailable", attr,
    kan: [...Object.keys(o.bil.enheter), ...["bagasje", "ladeport", "vinduer"].filter((n) => o.bil!.enheter[n] && kanLukke(n, av(n), o)).map((n) => n + "Igjen")] };
}

// ---------- Strøm og tidsplaner ----------
const OSLO = new Intl.DateTimeFormat("sv-SE", { timeZone: "Europe/Oslo", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", hourCycle: "h23" });
const iOslo = (ms: number) => { const [dag, t] = OSLO.format(ms).split(" "); return { dag, time: Number(t.slice(0, 2)) }; };
const r2 = (x: number) => Math.round(x * 100) / 100;
/** Bruk i dag mot en vanlig dag, fra timestatistikken i Home Assistant. «Vanlig» krever minst tre dager uten store hull. */
export function strom(stat: Record<string, { start: number; change?: number | null }[]>, st: Tilstand[], o: Oppsett, naa: number): Record<string, unknown>[] {
  const idag = iOslo(naa).dag;
  return (o.strom ?? []).flatMap((m) => {
    const dager = new Map<string, (number | undefined)[]>();
    for (const x of stat[m.statistikk] ?? []) {
      if (typeof x.change !== "number" || x.change < 0) continue;
      const { dag, time } = iOslo(x.start), d = dager.get(dag) ?? [];
      d[time] = (d[time] ?? 0) + x.change * (m.kwh ?? 1); dager.set(dag, d);
    }
    const her = dager.get(idag) ?? [], n = her.length;
    if (!n) return [];
    // En dag teller bare når den har nesten alle timene fram til nå. Hull i målingene skal ikke se ut som lavt bruk.
    const fram = (d: (number | undefined)[]) => { const l = Array.from({ length: n }, (_, i) => d[i]).filter((x): x is number => x !== undefined); return l.length >= n * 0.9 ? l.reduce((a, b) => a + b, 0) * n / l.length : undefined; };
    const andre = [...dager].filter(([k]) => k !== idag).slice(-7).map(([, d]) => d), like = andre.map(fram).filter((x): x is number => x !== undefined);
    const w = Number(m.effekt ? st.find((e) => e.entity_id === m.effekt)?.state : NaN);
    const vanligeTimer = Array.from({ length: 24 }, (_, i) => { const l = andre.map((d) => d[i]).filter((x): x is number => x !== undefined); return l.length ? r2(l.reduce((a, b) => a + b, 0) / l.length) : 0; });
    return [{ id: m.id, navn: m.navn, idag: r2(Array.from(her, (x) => x ?? 0).reduce((a, b) => a + b, 0)), timer: Array.from(her, (x) => r2(x ?? 0)),
      ...(like.length >= 3 ? { vanlig: r2(like.reduce((a, b) => a + b, 0) / like.length), vanligeTimer } : {}), ...(m.effekt && Number.isFinite(w) ? { naa: Math.round(w) } : {}) }];
  });
}
/** Tidsplanene i oppsettet, med om automatikken er på */
export function tidsplan(st: Tilstand[], o: Oppsett): Record<string, unknown>[] {
  return (o.tidsplan ?? []).flatMap((p) => { const e = st.find((x) => x.entity_id === p.id); return e && ["on", "off"].includes(e.state) ? [{ ...p, paa: e.state === "on" }] : []; });
}
