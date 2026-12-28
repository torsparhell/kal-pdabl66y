// Edge-funksjonen «hjem» i Supabase-prosjektet gjoreliste.
// Holder hemmelige nøkler unna appene og videresender kall til:
//   - Home Assistant (lys, støvsuger, Tesla, musikk)   secrets: HA_URL, HA_TOKEN
//   - Julegavearket via Google Apps Script              secrets: JULEGAVE_URL, JULEGAVE_TOKEN
//   - Delte iCloud-album (bilder)                       ingen nøkkel
//   - Bilen, bare fra skjermer han har godkjent (bil.ts)  enhetene står i tabellen hjem_server, ikke her
// Bare innloggede brukere der is_owner() er sann slipper gjennom (verify_jwt = true).
// Kilden her er fasit: en push til main legger den ut (supabase/edge-kart.json, edge-utlegg.yml). Lagt inn fra v16 12.12.2026.

import { bilen, enhet, type Oppsett, posisjoner, type Register, register, trygtKall, strom, tidsplan } from "./hus.ts";
import { Avvist, type Dor, godkjenn, kommando, nySkjerm, type Skjerm, type Venter } from "./bil.ts";

const SB_URL = Deno.env.get("SUPABASE_URL")!;
const SB_ANON = Deno.env.get("SUPABASE_ANON_KEY")!;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// Tidsgrense på alle kall ut, så en hengende tjeneste ikke holder igjen appene (feiljakt gj-b24-06).
const TIDSGRENSE = 15000;

function svar(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

async function erEier(auth: string | null): Promise<boolean> {
  if (!auth) return false;
  const r = await fetch(`${SB_URL}/rest/v1/rpc/is_owner`, {
    method: "POST",
    signal: AbortSignal.timeout(TIDSGRENSE),
    headers: { apikey: SB_ANON, Authorization: auth, "Content-Type": "application/json" },
    body: "{}",
  });
  if (!r.ok) return false;
  return (await r.json()) === true;
}

// ---------- Home Assistant ----------
// binary_sensor, device_tracker og number brukes ikke av noen flis og sendes ikke lenger (feiljakt gj-b24-05).
const HA_DOMENER = ["light", "switch", "vacuum", "climate", "media_player", "button", "scene", "script", "lock", "cover", "sensor", "select"];
// Bare attributtene appene og nettsiden faktisk viser, så svaret holder seg lite (veggskjermen henter hvert 15. sekund).
const HA_ATTR = ["brightness", "battery_level", "current_temperature", "media_title", "media_artist", "volume_level"];
function smaleAttr(a: Record<string, unknown> | undefined) {
  const ut: Record<string, unknown> = {};
  for (const k of HA_ATTR) if (a && a[k] != null) ut[k] = a[k];
  return ut;
}
// Bare tjenestene appene bruker (hjem/index.html, hjem-mac – iPhone og Android styrer ikke HA). Ingen lås, port/rullegardin,
// brytere, knapper eller scener: en lekket innlogging skal ikke kunne låse opp dører (feiljakt gj-b24-07).
const HA_TJENESTER: Record<string, string[]> = {
  light: ["turn_on", "turn_off", "toggle"],
  vacuum: ["start", "pause", "return_to_base", "locate"],
  climate: ["turn_on", "turn_off"],
  media_player: ["media_play_pause", "media_next_track", "media_previous_track", "volume_set", "volume_up", "volume_down"],
  script: ["turn_on"],
};
// Script: bare lydbok-scriptet (Mac-appens lydbokknapper).
const HA_SCRIPT = ["script.lydbok"];
// Feltene som slippes gjennom i «data» – alt annet fjernes.
const HA_DATA = ["entity_id", "volume_level", "variables"];

function sjekkTjeneste(domene: string, tjeneste: string, data: Record<string, unknown> | undefined): Record<string, unknown> | null {
  if (!HA_TJENESTER[domene]?.includes(tjeneste)) return null;
  const d: Record<string, unknown> = {};
  for (const k of HA_DATA) if (data && data[k] != null) d[k] = data[k];
  const ider = Array.isArray(d.entity_id) ? d.entity_id : [d.entity_id];
  if (!ider.length || !ider.every((id) => typeof id === "string" && id.startsWith(domene + "."))) return null;
  if (domene === "script" && !ider.every((id) => HA_SCRIPT.includes(id as string))) return null;
  if (domene !== "script") delete d.variables;
  if (!(domene === "media_player" && tjeneste === "volume_set")) delete d.volume_level;
  return d;
}

async function ha(sti: string, init?: RequestInit, ms = TIDSGRENSE) {
  const url = Deno.env.get("HA_URL"), token = Deno.env.get("HA_TOKEN");
  if (!url || !token) return { ikkeOppsatt: true } as const;
  const r = await fetch(url.replace(/\/$/, "") + sti, {
    ...init,
    signal: AbortSignal.timeout(ms),
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
  });
  if (!r.ok) throw new Error(`Home Assistant svarte ${r.status} på ${sti}: ${(await r.text()).slice(0, 300)}`);
  const t = await r.text();
  try { return JSON.parse(t); } catch { return t; }
}

// Websocket-kall mot Home Assistant (trengs for hjelpere, media-oversikt og enhetsregister).
async function haWs(kommandoer: Record<string, unknown>[], ms = 25000): Promise<any[]> {
  const url = Deno.env.get("HA_URL")!.replace(/\/$/, "").replace(/^http/, "ws") + "/api/websocket";
  const token = Deno.env.get("HA_TOKEN")!;
  return await new Promise((resolve, reject) => {
    const ws = new WebSocket(url);
    const ut: any[] = [];
    let neste = 0;
    const tid = setTimeout(() => { try { ws.close(); } catch { /* */ } reject(new Error("Websocket tidsavbrudd")); }, ms);
    const send = () => {
      if (neste >= kommandoer.length) { clearTimeout(tid); ws.close(); resolve(ut); return; }
      ws.send(JSON.stringify({ id: neste + 1, ...kommandoer[neste] }));
    };
    ws.onmessage = (m) => {
      const d = JSON.parse(String(m.data));
      if (d.type === "auth_required") ws.send(JSON.stringify({ type: "auth", access_token: token }));
      else if (d.type === "auth_ok") send();
      else if (d.type === "auth_invalid") { clearTimeout(tid); reject(new Error("Websocket-innlogging feilet")); }
      else if (d.type === "result" && d.id === neste + 1) { ut.push(d); neste++; send(); }
    };
    ws.onerror = () => { clearTimeout(tid); reject(new Error("Websocket-feil")); };
  });
}

// ---------- Hjemme 0.8.0: oppsettet på serveren, rommene og bilen ----------
// Tabellene hjem_server og hjem_bil_* er lukket for appene. Bare denne funksjonen (service_role) når dem.
async function db(sti: string, init: RequestInit = {}): Promise<any> {
  const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const r = await fetch(`${SB_URL}/rest/v1/${sti}`, { ...init, signal: AbortSignal.timeout(TIDSGRENSE), headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json", ...(init.headers ?? {}) } });
  if (!r.ok) throw Object.assign(new Error(`Databasen svarte ${r.status}`), { status: r.status });
  const t = await r.text();
  return t ? JSON.parse(t) : null;
}
let oppsettNaa: { tid: number; v: Oppsett } | null = null;
async function oppsett(): Promise<Oppsett> {
  if (oppsettNaa && Date.now() - oppsettNaa.tid < 60_000) return oppsettNaa.v;
  const v = ((await db("hjem_server?id=eq.hus&select=data"))?.[0]?.data ?? {}) as Oppsett;
  oppsettNaa = { tid: Date.now(), v };
  return v;
}
// Rommene endrer seg nesten aldri. Svarer ikke registeret, vises enhetene uten rom.
let registerNaa: { tid: number; v: Register } | null = null;
async function rommene(): Promise<Register> {
  if (registerNaa && Date.now() - registerNaa.tid < 1_800_000) return registerNaa.v;
  try {
    const [r, e, n, d] = await haWs([{ type: "config/area_registry/list" }, { type: "config/floor_registry/list" }, { type: "config/entity_registry/list" }, { type: "config/device_registry/list" }], 8000);
    registerNaa = { tid: Date.now(), v: register(r.result, e.result, n.result, d.result) };
  } catch { registerNaa = { tid: Date.now() - 1_500_000, v: registerNaa?.v ?? { rom: {}, etasje: {} } }; }
  return registerNaa.v;
}
/** Et bilde fra Home Assistant (printeren). Adressen og nøkkelen blir her. */
async function haBilde(id: string): Promise<{ type: string; data: string }> {
  const url = Deno.env.get("HA_URL")!, d = id.split(".")[0];
  if (!["image", "camera"].includes(d)) throw new Error("Ikke et bilde");
  const r = await fetch(`${url.replace(/\/$/, "")}/api/${d === "image" ? "image" : "camera"}_proxy/${id}`, { headers: { Authorization: `Bearer ${Deno.env.get("HA_TOKEN")}` }, signal: AbortSignal.timeout(TIDSGRENSE) });
  const type = r.headers.get("content-type") ?? "";
  if (!r.ok || !type.startsWith("image/")) throw new Error("Bildet svarer ikke");
  const b = new Uint8Array(await r.arrayBuffer());
  if (b.length > 4_000_000) throw new Error("Bildet er for stort");
  let t = ""; for (let i = 0; i < b.length; i += 8192) t += String.fromCharCode(...b.subarray(i, i + 8192));
  return { type, data: btoa(t) };
}
const bilDor: Dor = {
  naa: () => Date.now(),
  skjerm: async (id) => (await db(`hjem_bil_skjermer?id=eq.${encodeURIComponent(id)}`))?.[0] as Skjerm ?? null,
  venter: async () => (await db("hjem_bil_venter?select=*"))?.[0] as Venter ?? null,
  settVenter: async (v) => { await db("hjem_bil_venter?en=eq.true", { method: "DELETE" }); if (v) await db("hjem_bil_venter", { method: "POST", body: JSON.stringify(v) }); },
  godkjenn: async (v) => { await db("hjem_bil_skjermer", { method: "POST", body: JSON.stringify({ id: v.id, navn: v.navn, nokkel: v.nokkel }) }); await db("hjem_bil_venter?en=eq.true", { method: "DELETE" }); },
  brukNummer: async (nummer) => {
    try { await db("hjem_bil_nummer", { method: "POST", body: JSON.stringify({ nummer }) }); } catch (e) { if ((e as any).status === 409) return false; throw e; }
    await db(`hjem_bil_nummer?tid=lt.${new Date(Date.now() - 3_600_000).toISOString()}`, { method: "DELETE" }).catch(() => {});
    return true;
  },
  antall: async (h, siden) => (await db(`hjem_bil_logg?select=id&handling=in.(${h.map((x) => `"${x}"`).join(",")})&tid=gt.${new Date(siden).toISOString()}&limit=200`) ?? []).length,
  logg: async (r) => { await db("hjem_bil_logg", { method: "POST", body: JSON.stringify(r) }); },
  sett: async (id) => { await db(`hjem_bil_skjermer?id=eq.${id}`, { method: "PATCH", body: JSON.stringify({ sist: new Date().toISOString() }) }); },
  tilstander: async () => { const st = await ha("/api/states"); return Array.isArray(st) ? st : []; },
  // Bilen kan bruke litt tid på å våkne
  kall: async (domene, tjeneste, enhet) => { await ha(`/api/services/${domene}/${tjeneste}`, { method: "POST", body: JSON.stringify({ entity_id: enhet }) }, 45000); },
};

// ---------- Julegaver (Apps Script) ----------
async function julegaver(body: Record<string, unknown>) {
  const url = Deno.env.get("JULEGAVE_URL"), token = Deno.env.get("JULEGAVE_TOKEN");
  if (!url || !token) return { ikkeOppsatt: true };
  const r = await fetch(url, { method: "POST", body: JSON.stringify({ ...body, token }), redirect: "follow", signal: AbortSignal.timeout(TIDSGRENSE) });
  const t = await r.text();
  try { return JSON.parse(t); } catch { throw new Error("Julegavearket svarte ikke som forventet"); }
}

// ---------- iCloud delt album ----------
async function icloudAlbum(adresse: string) {
  const m = adresse.match(/#([A-Za-z0-9]+)/) || adresse.match(/^([A-Za-z0-9]{10,})$/);
  if (!m) throw new Error("Fant ikke album-koden i lenken");
  const token = m[1];
  let host = "p23-sharedstreams.icloud.com";
  const post = (sti: string, data: unknown) =>
    fetch(`https://${host}/${token}/sharedstreams/${sti}`, { method: "POST", headers: { "Content-Type": "text/plain" }, body: JSON.stringify(data), signal: AbortSignal.timeout(TIDSGRENSE) });
  let r = await post("webstream", { streamCtag: null });
  if (r.status === 330) {
    const j = await r.json();
    host = j["X-Apple-MMe-Host"];
    r = await post("webstream", { streamCtag: null });
  }
  if (!r.ok) throw new Error(`iCloud svarte ${r.status}`);
  const s = await r.json();
  const bilder = (s.photos || []).filter((p: any) => p.mediaAssetType !== "video").slice(-120);
  const valgt = bilder.map((p: any) => {
    const der = Object.values(p.derivatives || {}) as any[];
    der.sort((a, b) => Number(a.width) - Number(b.width));
    const d = der.find((x) => Number(x.width) >= 1600) || der[der.length - 1];
    return { guid: p.photoGuid, checksum: d?.checksum, dato: p.dateCreated, tekst: p.caption || "" };
  }).filter((x: any) => x.checksum);
  if (!valgt.length) return { tittel: s.streamName, bilder: [] };
  const r2 = await post("webasseturls", { photoGuids: valgt.map((x: any) => x.guid) });
  const a = await r2.json();
  const ut = valgt.map((x: any) => {
    const it = a.items?.[x.checksum];
    return it ? { url: `https://${it.url_location}${it.url_path}`, dato: x.dato, tekst: x.tekst } : null;
  }).filter(Boolean);
  return { tittel: s.streamName, bilder: ut };
}

// ---------- Claude-tilgang (engangskode) ----------
// Claude legger en kode med utløpstid i hjem_innstillinger (id «claude-sjekk») og kaller med
// headeren x-claude-kode. Koden slettes etter bruk. Returnerer aldri nøkler.
// Header x-claude-modus:
//   standard  – enheter og tilstand
//   system    – versjon, integrasjoner, knapper, automasjoner, høyttalere
//   les       – detaljer for lydbokoppsettet: knappens automasjon, mediaspillere med plattform,
//               filer i Medier/lydbok, hjelpere, lydbok-script/automasjoner
//   finn      – (v8) søk: entiteter og integrasjoner som matcher x-claude-ekstra.regex,
//               personer, notify-tjenester, og konfig for automasjoner som matcher
//   kjor      – (v9) kjører vedlikeholdssteg (ws/rest/vent) fra hjem_innstillinger (ekstra.oppskrift)
//   oppsett   – bruker en oppskrift i hjem_innstillinger (id = x-claude-ekstra.oppskrift,
//               standard «lydbok-oppsett»): hjelpere, script, automasjoner, slå av/på.
//               Tor har godkjent at Claude vedlikeholder Home Assistant (30.11.2026).
// Header x-claude-ekstra: JSON (bare ASCII) med parametere til modusen.
// Gjennomgang 21.12.2026: Claude-tilgangen rører aldri lås, port/rullegardin eller alarm – heller ikke via oppskrifter.
// (Oppskriftene og koden kan ikke lenger skrives fra appene: policy owner_all på hjem_innstillinger.)
// Feiljakt fe-supabase-04 (22.12.2026): den gamle sperra lette etter «lock.» o.l. i teksten og slapp gjennom
// {type: call_service, domain: lock, service: unlock, target: {entity_id: all}}. Nå sjekkes ordene hver for seg
// (delt på alt som ikke er bokstaver), i både nøkler og verdier, pluss veiene som treffer låser uten å nevne dem.
const FARLIGE_ORD = new Set(["lock", "locks", "unlock", "unlocks", "locked", "unlocked", "cover", "covers", "alarm", "door", "doors",
  "gate", "gates", "garage", "garasje", "garasjen", "dør", "døra", "døren", "dor", "dora", "lås", "låsen", "laas", "las", "porten"]);
const FARLIG_DEL = /garasje|garage|doorlock|door_?bell|dørlås|dorlas|inngangsd|ytterd|hovedd|låsopp|las_?opp|lås_?opp|unlock|alarm_control_panel|alarmo/i;
// Tjenester som slår av/på «alt» i et rom, en etasje eller på en enhet – også låser og porter.
const BRED_TJENESTE = /^(turn_on|turn_off|toggle|open|close|stop|reload_all)$/i;
function farlig(rot: unknown): string | null {
  const tekster: string[] = [];
  let funn: string | null = null;
  // deno-lint-ignore no-explicit-any
  const gå = (v: any, dybde: number) => {
    if (funn) return;
    if (dybde > 40) { funn = "for dyp struktur"; return; }
    if (typeof v === "string") { tekster.push(v); return; }
    if (Array.isArray(v)) { for (const x of v) gå(x, dybde + 1); return; }
    if (!v || typeof v !== "object") return;
    for (const [k, x] of Object.entries(v)) { if (k.toLowerCase() !== "port" || typeof x === "string") tekster.push(k); gå(x, dybde + 1); }
    // Tjenestekall: domenet «homeassistant» (turn_on/turn_off/toggle virker på alle slags enheter), og mål som ikke er
    // navngitte entiteter (all, rom, etasje, etikett, enhet) – da vet vi ikke hva som treffes.
    const tj = typeof v.service === "string" ? v.service : typeof v.action === "string" ? v.action : "";
    const dom = (typeof v.domain === "string" ? v.domain : "").toLowerCase() || (tj.includes(".") ? tj.split(".")[0].toLowerCase() : "");
    const navn = tj.includes(".") ? tj.split(".").slice(1).join(".") : tj;
    if (tj || v.type === "call_service") {
      if (/[{%]/.test(tj + dom)) funn = "tjenestenavn laget med mal";
      const mål = [v.target, v.service_data, v.data, v].filter((x) => x && typeof x === "object");
      const bredt = mål.some((m) => m.area_id != null || m.floor_id != null || m.label_id != null || m.device_id != null
        || [m.entity_id].flat().some((x: unknown) => typeof x === "string" && (/^(all|none)$/i.test(x.trim()) || /[{%*]/.test(x))));
      if (dom === "homeassistant" && BRED_TJENESTE.test(navn)) funn = "homeassistant." + navn + " kan treffe lås og port";
      else if (bredt && (BRED_TJENESTE.test(navn) || dom === "")) funn = "tjenestekall uten navngitte entiteter";
      else if (["scene", "shell_command", "python_script", "pyscript", "rest_command", "hassio"].includes(dom)) funn = "tjenesten " + dom + " er ikke tillatt";
    }
    // Kommandoer som gir ny innlogging eller kjører fritt: aldri. Supervisor bare lesing.
    if (typeof v.type === "string" && /^(auth\/|config\/auth|auth_provider|execute_script|supervisor\/api)/i.test(v.type)
      && !(v.type === "supervisor/api" && String(v.method ?? "get").toLowerCase() === "get")) funn = "kommandoen " + v.type + " er ikke tillatt";
    if (typeof v.sti === "string") {
      const m = /^\/api\/services\/([^\/]+)\/([^\/?]+)/i.exec(v.sti);
      if (m) { const f = farlig({ service: m[1] + "." + m[2], data: v.body ?? {} }); if (f) funn = f; }
      if (!/^\/api\//.test(v.sti) || /\.\.|%|\/api\/(hassio|auth|onboarding|webhook|events\/)/i.test(v.sti)) funn = "stien er ikke tillatt";
    }
  };
  gå(rot, 0);
  if (funn) return funn;
  for (const t of tekster) {
    const lav = t.toLowerCase();
    if (FARLIG_DEL.test(lav)) return "lås, dør, port, garasje og alarm er ikke tillatt";
    for (const ord of lav.split(/[^a-zæøå]+/)) if (FARLIGE_ORD.has(ord)) return "lås, dør, port, garasje og alarm er ikke tillatt";
    // «port» som eget ord i en verdi (cover.port, «Åpne port») – nøkkelen port med tall (nettverksport) er lov.
    if (/(^|[^a-zæøå])port($|[^a-zæøå])/.test(lav)) return "lås, dør, port, garasje og alarm er ikke tillatt";
  }
  return null;
}

async function claudeSjekk(req: Request) {
  const SR = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const h = { apikey: SR, Authorization: `Bearer ${SR}` };
  const kode = req.headers.get("x-claude-kode");
  if (!kode) return svar({ feil: "Ingen tilgang" }, 403);
  // Slett raden FØR noe annet, og bare hvis koden stemmer: da kan koden bare brukes én gang (feiljakt gj-b24-07).
  // Databasen lagrer bare sha256 av koden (22.12.2026): den som kan lese tabellen eller endringsloggen, kan ikke bruke den.
  const merke = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(kode)))].map((b) => b.toString(16).padStart(2, "0")).join("");
  const r = await fetch(`${SB_URL}/rest/v1/hjem_innstillinger?id=eq.claude-sjekk&data->>kode_sha256=eq.${merke}`, {
    method: "DELETE", signal: AbortSignal.timeout(TIDSGRENSE), headers: { ...h, Prefer: "return=representation" },
  });
  const rad = r.ok ? (await r.json())?.[0]?.data : null;
  const utloper = Date.parse(rad?.utloper ?? "");
  // Mangler utløpstid (NaN), er koden ugyldig.
  if (!rad || rad.kode_sha256 !== merke || isNaN(utloper) || utloper < Date.now()) return svar({ feil: "Ingen tilgang" }, 403);
  const modus = req.headers.get("x-claude-modus") || "standard";
  let ekstra: any = {};
  try { ekstra = JSON.parse(req.headers.get("x-claude-ekstra") || "{}"); } catch { ekstra = {}; }
  const ut: Record<string, unknown> = {
    ha_url_satt: !!Deno.env.get("HA_URL"), ha_token_satt: !!Deno.env.get("HA_TOKEN"),
    julegave_satt: !!Deno.env.get("JULEGAVE_URL") && !!Deno.env.get("JULEGAVE_TOKEN"),
  };

  if (modus === "system") {
    try {
      const c: any = await ha("/api/config");
      ut.versjon = c.version;
      ut.integrasjoner = [...new Set((c.components || []).map((x: string) => x.split(".")[0]))].sort();
    } catch (e) { ut.config_feil = (e as Error).message; }
    try {
      const st: any[] = await ha("/api/states");
      const rx = /xiaomi|aqara|knapp|button|switch_|action|click|remote|mi_/i;
      ut.knapper = st.filter((e) => {
        const d = e.entity_id.split(".")[0];
        return d === "event" || ((d === "sensor" || d === "binary_sensor") && rx.test(e.entity_id + " " + (e.attributes?.friendly_name || "")));
      }).map((e) => ({ id: e.entity_id, navn: e.attributes?.friendly_name, state: e.state, typer: e.attributes?.event_types }));
      ut.automasjoner = st.filter((e) => e.entity_id.startsWith("automation.") || e.entity_id.startsWith("script."))
        .map((e) => ({ id: e.entity_id, navn: e.attributes?.friendly_name, state: e.state, sist: e.attributes?.last_triggered }));
      ut.hoyttalere = st.filter((e) => e.entity_id.startsWith("media_player.")).map((e) => {
        const a = e.attributes || {};
        return { id: e.entity_id, navn: a.friendly_name, state: e.state, tittel: a.media_title, kilde: a.source, funksjoner: a.supported_features };
      });
    } catch (e) { ut.states_feil = (e as Error).message; }
    return svar(ut);
  }

  if (modus === "finn") {
    let rx: RegExp;
    try { rx = new RegExp(String(ekstra.regex || "vacuum|dreame|tplink|router"), "i"); } catch { return svar({ feil: "Ugyldig regex" }, 400); }
    try {
      const st: any[] = await ha("/api/states");
      ut.treff = st.filter((e) => rx.test(e.entity_id + " " + (e.attributes?.friendly_name || ""))).slice(0, 200)
        .map((e) => ({ id: e.entity_id, state: e.state, endret: e.last_changed, attr: JSON.stringify(e.attributes || {}).slice(0, 500) }));
      ut.personer = st.filter((e) => e.entity_id.startsWith("person.") || e.entity_id.startsWith("zone."))
        .map((e) => ({ id: e.entity_id, state: e.state, navn: e.attributes?.friendly_name, trackere: e.attributes?.device_trackers, kilde: e.attributes?.source, user_id: e.attributes?.user_id }));
      const auto = st.filter((e) => e.entity_id.startsWith("automation.") && rx.test(e.entity_id + " " + (e.attributes?.friendly_name || "")));
      ut.automasjon_konfig = {};
      for (const a of auto) {
        try { (ut.automasjon_konfig as any)[a.entity_id] = { state: a.state, konfig: a.attributes?.id ? await ha(`/api/config/automation/config/${a.attributes.id}`) : null }; }
        catch (e) { (ut.automasjon_konfig as any)[a.entity_id] = { feil: (e as Error).message }; }
      }
    } catch (e) { ut.states_feil = (e as Error).message; }
    try {
      const tj: any[] = await ha("/api/services");
      ut.tjenester = tj.filter((d) => ["notify", "vacuum", "dreame_vacuum", "xiaomi_miio"].includes(d.domain) || rx.test(d.domain))
        .map((d) => ({ domene: d.domain, tjenester: Object.keys(d.services || {}) }));
    } catch (e) { ut.tjenester_feil = (e as Error).message; }
    try {
      const [ce] = await haWs([{ type: "config_entries/get" }]);
      ut.integrasjoner = (ce.result || []).filter((x: any) => rx.test(x.domain + " " + x.title) || x.state !== "loaded")
        .map((x: any) => ({ domene: x.domain, tittel: x.title, state: x.state, grunn: x.reason, deaktivert: x.disabled_by }));
    } catch (e) { ut.ws_feil = (e as Error).message; }
    return svar(ut);
  }

  if (modus === "kjor") {
    // (v9) Vedlikehold: kjører stegene i hjem_innstillinger (id = ekstra.oppskrift) i rekkefølge.
    // Steg: { ws: {type, ...} } | { rest: { sti, metode, body } } | { vent: ms }, valgfritt filter (regex) på lister.
    // Tor ba Claude 30.11.2026 vedlikeholde og fikse Home Assistant selv.
    const oppskrift = String(ekstra.oppskrift || "claude-kommandoer");
    const or = await fetch(`${SB_URL}/rest/v1/hjem_innstillinger?id=eq.${encodeURIComponent(oppskrift)}&select=data`, { headers: h, signal: AbortSignal.timeout(TIDSGRENSE) });
    const o = (await or.json())?.[0]?.data;
    if (!o?.steg) return svar({ feil: `Fant ikke steg i ${oppskrift}` }, 400);
    const kutt = (v: unknown, filter?: string, maks = 4000) => {
      let x: any = v;
      if (filter) {
        const fx = new RegExp(filter, "i");
        const f = (a: any) => Array.isArray(a) ? a.filter((y) => fx.test(JSON.stringify(y))) : a;
        x = Array.isArray(x) ? f(x) : (x && typeof x === "object" && Array.isArray(x.result)) ? { ...x, result: f(x.result) } : x;
      }
      const s = JSON.stringify(x);
      return s && s.length > maks ? s.slice(0, maks) + "…" : s;
    };
    const res: unknown[] = [];
    for (const s of o.steg) {
      const nei = farlig(s);
      if (nei) { res.push({ steg: s.ws?.type || s.rest?.sti, feil: "Ikke tillatt: " + nei }); continue; }
      try {
        if (s.vent) { await new Promise((r) => setTimeout(r, Math.min(Number(s.vent), 60000))); res.push({ vent: s.vent }); continue; }
        if (s.ws) { const [r] = await haWs([s.ws], s.tid || 60000); res.push({ ws: s.ws.type, ok: r.success, feil: r.error, svar: kutt(r.result, s.filter, s.maks) }); continue; }
        if (s.rest) {
          const r = await ha(s.rest.sti, { method: s.rest.metode || "GET", body: s.rest.body ? JSON.stringify(s.rest.body) : undefined }, s.tid || 60000);
          res.push({ rest: s.rest.sti, ok: true, svar: kutt(r, s.filter, s.maks) }); continue;
        }
        res.push({ ukjent: s });
      } catch (e) {
        res.push({ steg: s.ws?.type || s.rest?.sti, feil: (e as Error).message });
        if (s.stopp_ved_feil) break;
      }
    }
    ut.resultat = res;
    return svar(ut);
  }

  if (modus === "les") {
    try {
      const st: any[] = await ha("/api/states");
      const auto = st.filter((e) => e.entity_id.startsWith("automation."));
      ut.automasjon_konfig = {};
      for (const a of auto) {
        if (!/potter|lydbok|knapp/i.test(a.entity_id + " " + (a.attributes?.friendly_name || ""))) continue;
        try { (ut.automasjon_konfig as any)[a.entity_id] = { state: a.state, id: a.attributes?.id, konfig: a.attributes?.id ? await ha(`/api/config/automation/config/${a.attributes.id}`) : null }; }
        catch (e) { (ut.automasjon_konfig as any)[a.entity_id] = { feil: (e as Error).message }; }
      }
      ut.lydbok_enheter = st.filter((e) => /lydbok/.test(e.entity_id)).map((e) => ({ id: e.entity_id, state: e.state, attr: e.attributes }));
      ut.spillere = st.filter((e) => e.entity_id.startsWith("media_player.")).map((e) => ({ id: e.entity_id, state: e.state, attr: e.attributes }));
    } catch (e) { ut.states_feil = (e as Error).message; }
    try {
      const [reg, medier, inum, tim] = await haWs([
        { type: "config/entity_registry/list" },
        { type: "media_source/browse_media", media_content_id: "media-source://media_source/local/lydbok" },
        { type: "input_number/list" },
        { type: "timer/list" },
      ]);
      ut.spiller_plattform = (reg.result || []).filter((e: any) => e.entity_id.startsWith("media_player.")).map((e: any) => ({ id: e.entity_id, plattform: e.platform, deaktivert: e.disabled_by }));
      ut.deconz_enheter = (reg.result || []).filter((e: any) => e.platform === "deconz").map((e: any) => ({ id: e.entity_id, navn: e.original_name || e.name, device_id: e.device_id }));
      ut.lydbok_filer = medier.success ? (medier.result?.children || []).map((c: any) => ({ tittel: c.title, id: c.media_content_id, type: c.media_content_type })) : { feil: medier.error };
      ut.input_number = inum.result;
      ut.timer = tim.result;
    } catch (e) { ut.ws_feil = (e as Error).message; }
    return svar(ut);
  }

  if (modus === "oppsett") {
    const oppskrift = String(ekstra.oppskrift || "lydbok-oppsett");
    const or = await fetch(`${SB_URL}/rest/v1/hjem_innstillinger?id=eq.${encodeURIComponent(oppskrift)}&select=data`, { headers: h, signal: AbortSignal.timeout(TIDSGRENSE) });
    const o = (await or.json())?.[0]?.data;
    if (!o) return svar({ feil: `Fant ikke oppskriften ${oppskrift}` }, 400);
    const nei = farlig(o);
    if (nei) return svar({ feil: "Oppskriften er ikke tillatt: " + nei }, 400);
    ut.oppskrift = oppskrift;
    const logg: unknown[] = [];
    try {
      // 1) Hjelpere (lages bare hvis de mangler). Gammelt format: o.input_number / o.timer.
      //    Nytt format: o.hjelpere = [{ type: "input_datetime", name: "...", ... }]
      const hjelpere: { type: string; data: Record<string, unknown> }[] = [];
      for (const x of o.input_number || []) hjelpere.push({ type: "input_number", data: x });
      for (const x of o.timer || []) hjelpere.push({ type: "timer", data: x });
      for (const x of o.hjelpere || []) { const { type, ...data } = x; hjelpere.push({ type, data }); }
      const typer = [...new Set(hjelpere.map((x) => x.type))];
      if (typer.length) {
        const lister = await haWs(typer.map((t) => ({ type: `${t}/list` })));
        const finnes = new Set<string>();
        lister.forEach((l, i) => (l.result || []).forEach((x: any) => finnes.add(`${typer[i]}:${x.name}`)));
        const nye = hjelpere.filter((x) => !finnes.has(`${x.type}:${x.data.name}`)).map((x) => ({ type: `${x.type}/create`, ...x.data }));
        if (nye.length) logg.push({ hjelpere: (await haWs(nye)).map((r, i) => ({ navn: nye[i].name, ok: r.success, feil: r.error })) });
        else logg.push({ hjelpere: "fantes fra før" });
      }
      // 2) Script
      for (const [nokkel, konfig] of Object.entries(o.script || {})) {
        await ha(`/api/config/script/config/${nokkel}`, { method: "POST", body: JSON.stringify(konfig) });
        logg.push({ script: nokkel, ok: true });
      }
      // 3) Automasjoner
      for (const [id, konfig] of Object.entries(o.automasjoner || {})) {
        await ha(`/api/config/automation/config/${id}`, { method: "POST", body: JSON.stringify(konfig) });
        logg.push({ automasjon: id, ok: true });
      }
      await new Promise((res) => setTimeout(res, 2500));
      // 4) Slå av/på automasjoner
      for (const e of o.slaa_av || []) { await ha("/api/services/automation/turn_off", { method: "POST", body: JSON.stringify({ entity_id: e }) }); logg.push({ av: e }); }
      for (const e of o.slaa_paa || []) { await ha("/api/services/automation/turn_on", { method: "POST", body: JSON.stringify({ entity_id: e }) }); logg.push({ paa: e }); }
      // 5) Valgfri test: kjør scriptet med en handling
      if (o.test) { await ha("/api/services/script/turn_on", { method: "POST", body: JSON.stringify(o.test) }); logg.push({ test: o.test }); }
      // 6) Kontroll: tilstand for entitetene oppskriften lager
      if (Array.isArray(o.sjekk) && o.sjekk.length) {
        const st: any[] = await ha("/api/states");
        ut.sjekk = o.sjekk.map((id: string) => { const e = st.find((x) => x.entity_id === id); return { id, state: e ? e.state : "finnes ikke" }; });
      }
    } catch (e) { logg.push({ feil: (e as Error).message }); }
    ut.logg = logg;
    return svar(ut);
  }

  try {
    const st = await ha("/api/states");
    if ((st as any).ikkeOppsatt) ut.ha = "ikke oppsatt";
    else {
      const vis = ["light", "switch", "vacuum", "climate", "media_player", "button", "lock", "cover", "device_tracker"];
      const liste = (st as any[]).filter((e) => vis.includes(e.entity_id.split(".")[0]) || (e.entity_id.startsWith("sensor.") && /batter|tesla|model/i.test(e.entity_id)));
      ut.ha = liste.map((e) => ({ id: e.entity_id, navn: e.attributes?.friendly_name, state: e.state }));
      ut.antall_totalt = (st as any[]).length;
    }
  } catch (e) { ut.ha_feil = (e as Error).message; }
  return svar(ut);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    const handling = new URL(req.url).pathname.split("/").filter(Boolean).pop();
    if (handling === "claude-sjekk") return await claudeSjekk(req);
    if (!(await erEier(req.headers.get("Authorization")))) return svar({ feil: "Ingen tilgang" }, 403);
    const body = req.method === "POST" ? await req.json().catch(() => ({})) : {};

    switch (handling) {
      case "ha-status": {
        const st = await ha("/api/states");
        if ((st as any).ikkeOppsatt) return svar({ ikkeOppsatt: true });
        if ((body as any).v === 2) {   // Hjemme 0.8.0: flere enheter, rom og hva hver av dem kan
          const o = await oppsett(), reg = await rommene();
          return svar({ entiteter: (st as any[]).map((e) => enhet(e, o, reg)).filter(Boolean).concat(bilen(st as any[], o) ?? []) });
        }
        const liste = (st as any[]).filter((e) => HA_DOMENER.includes(e.entity_id.split(".")[0]))
          .map((e) => ({ id: e.entity_id, state: e.state, navn: e.attributes?.friendly_name || e.entity_id, attr: smaleAttr(e.attributes) }));
        return svar({ entiteter: liste });
      }
      case "ha-tjeneste": {
        const { domene, tjeneste, data } = body as { domene: string; tjeneste: string; data?: Record<string, unknown> };
        if ((body as any).v === 2) {
          const k = trygtKall(String(domene), String(tjeneste), data, await oppsett());
          if (!k) return svar({ feil: "Ikke tillatt" }, 400);
          // Bare scener fra Hue er rene lysscener. Andre må stå i lista på serveren.
          for (const id of k.maaVaereHue ?? []) if (!(await ha(`/api/states/${id}`))?.attributes?.group_name) return svar({ feil: "Ikke tillatt" }, 400);
          await ha(k.sti, { method: "POST", body: JSON.stringify(k.data) });
          return svar({ ok: true });
        }
        const d = sjekkTjeneste(String(domene), String(tjeneste), data);
        if (!d) return svar({ feil: "Ikke tillatt" }, 400);
        const r = await ha(`/api/services/${domene}/${tjeneste}`, { method: "POST", body: JSON.stringify(d) });
        return svar({ ok: true, r });
      }
      case "posisjoner": {
        const st = await ha("/api/states");
        return Array.isArray(st) ? svar(posisjoner(st, await oppsett())) : svar({ posisjoner: [], ikkeOppsatt: true });
      }
      case "bilde": {
        const b = (await oppsett()).bilder ?? {}, navn = String((body as any).navn ?? "");
        return Object.hasOwn(b, navn) ? svar(await haBilde(b[navn])) : svar({ feil: "Ukjent bilde" }, 404);
      }
      // Navngitte lister over huset. Nye kan legges til her uten nytt bygg av appen.
      case "hus-data": {
        const o = await oppsett(), navn = String((body as any).navn ?? "");
        if (navn === "tidsplan") { const st = await ha("/api/states"); return svar({ data: Array.isArray(st) ? tidsplan(st, o) : [] }); }
        if (navn === "strom") {
          if (!o.strom?.length) return svar({ data: [] });
          const naa = Date.now(), st = await ha("/api/states");
          const [r] = await haWs([{ type: "recorder/statistics_during_period", start_time: new Date(Math.floor(naa / 3600_000) * 3600_000 - 8 * 86400_000).toISOString(), period: "hour", statistic_ids: o.strom.map((x) => x.statistikk), types: ["change"] }]);
          return svar({ data: r.success ? strom(r.result ?? {}, Array.isArray(st) ? st : [], o, naa) : [] });
        }
        return svar({ feil: "Ukjent liste" }, 404);
      }
      case "bil": return svar(await kommando(bilDor, body, await oppsett()));
      case "bil-ny-skjerm": return svar(await nySkjerm(bilDor, body, await oppsett()));
      case "bil-godkjenn": return svar(await godkjenn(bilDor, body));
      case "bil-skjermer": return svar({ skjermer: await db("hjem_bil_skjermer?select=id,navn,laget,sist&order=laget") });
      case "bil-fjern-skjerm": {
        const id = String((body as any).skjerm ?? "");
        if (!/^[0-9a-f]{32}$/.test(id)) return svar({ feil: "Ukjent skjerm" }, 400);
        const [borte] = await db(`hjem_bil_skjermer?id=eq.${id}`, { method: "DELETE", headers: { Prefer: "return=representation" } }) ?? [];
        if (borte) await bilDor.logg({ skjerm: id, navn: borte.navn, handling: "fjernet", svar: "Skjermen kan ikke styre bilen" });
        return svar({ ok: true });
      }
      case "julegaver":
        return svar(await julegaver({ handling: "hent" }));
      case "julegave-kjopt": {
        const { rad, kol, kjopt, navn } = body as { rad: number; kol: number; kjopt: boolean; navn?: string };
        if (!Number.isInteger(rad) || !Number.isInteger(kol)) return svar({ feil: "Ugyldig celle" }, 400);
        // Er arket endret siden appen lastet det (ny rad, flyttet gave), skrives ingenting: appen laster på nytt
        // (kodegjennomgang 21.12.2026, gk-hjem-03). Eldre apper uten navn skriver som før.
        if (typeof navn === "string") {
          const hent = (await julegaver({ handling: "hent" })) as { verdier?: string[][]; feil?: string };
          // Arket svarte med en feil: si det, ikke «arket har endret seg» (kontroll 22.12.2026)
          if (hent.feil) return svar({ feil: String(hent.feil) });
          const v = hent.verdier || [];
          if (String(v[rad - 1]?.[kol - 3] ?? "").trim() !== navn.trim()) return svar({ endret: true });
        }
        return svar(await julegaver({ handling: "kjopt", rad, kol, verdi: !!kjopt }));
      }
      case "album":
        return svar(await icloudAlbum(String((body as any).url || "")));
      default:
        return svar({ feil: "Ukjent handling" }, 404);
    }
  } catch (e) {
    if (e instanceof Avvist) return svar({ feil: e.message }, e.status);
    return svar({ feil: (e as Error).message }, 500);
  }
});
