// Brev-lytteren: holder en åpen IMAP-forbindelse (IDLE) til hver innboks og vekker brev-push
// i Supabase i det øyeblikket en e-post kommer (Tor 2.12.2026). Ingen pakker, bare Node.
// Nøkkelen leses fra Home Assistant-valgene (/data/options.json) eller miljøvariabelen BREV_LYTTER_NOKKEL.
// 0.3.0 (Tor 17.12.2026): følger også Sendt-mappene (sendt e-post går rett i live-løpet), og kan kjøre som
// RESERVE (BREV_LYTTER_RESERVE=1, på PC-en Visning): reserven står stille så lenge Home Assistant-lytteren
// gir livstegn, og tar over når den har vært stille i over 12 minutter.
// 0.4.0 (Tor 17.12.2026): e-post som forsvinner fra innboksen (arkivert eller slettet i Gmail på nett, på Mac-en
// eller av en regel) gir EXPUNGE i IDLE. Da får iPhone og Mac et stille varsel og henter innboksen på nytt.
// 0.5.0 (Tor 19.12.2026): lytter også på knappetrykk i Home Assistant (event.*-entiteter, f.eks. Hue Tap Dial
// «Kjøkken Hvit») og sender hvert trykk med en gang til hjem_knapp i Supabase, som krysser av i Gjøreliste.
// Hvilken knapp som gjør hva, står i hjem_innstillinger «knapp-kart». Hvert trykk teller (angre i appen).
// 0.6.2 (Tor 20.12.2026): «veksle» – samme knapp slår av hvis noe står på (klima, avising, bagasjerom, lås).
// 0.6.1 (20.12.2026): kobler seg til HA igjen også når forbindelsen henger etter en omstart av HA (vakt + ping).
// 0.6.0 (Tor 20.12.2026): knapp-kart kan også gi HA-handlinger (Tesla-knappen «Gang Svart»), som lytteren kjører selv.
// 0.7.2 (Tor 22.12.2026): Tesla-knappen er flyttet fra den svarte til den hvite «Teslaknapp», og kan blinke med lysene.
// 0.8.0 (Tor 22.12.2026): ladekabelen holdes løs i 5 minutter etter trykket (se holdKabelLøs).
// 0.7.0 (22.12.2026, feiljakt fe-lytter-1 og sik-hjem-1): en knapp som kommer tilbake fra «utilgjengelig» (Hue-broen
// mistet kontakten, Home Assistant startet på nytt) er ALDRI et trykk – bare en ny, fersk trykk-hendelse teller.
// Og lytteren har sin egen faste liste (TILLATT) over hva knapper får gjøre i Home Assistant: databasen kan velge
// blant det som står der, men aldri gi noe nytt. Selvtest uten nett: node brev-lytter/lytter.test.mjs
import tls from "node:tls";
import fs from "node:fs";

const SUPABASE = "https://oqdjxiokzjepznvhbvkn.supabase.co";
const PUBLIC_KEY = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"; // offentlig nøkkel, som i appene
const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";

function nøkkel() {
  try {
    const o = JSON.parse(fs.readFileSync("/data/options.json", "utf8"));
    if (o.nokkel) return String(o.nokkel).trim();
  } catch { /* ikke i Home Assistant */ }
  return (process.env.BREV_LYTTER_NOKKEL ?? "").trim();
}
// Selvtesten (lytter.test.mjs) laster fila for å prøve reglene under, uten nøkkel, nett eller forbindelser.
const SELVTEST = process.env.BREV_LYTTER_SELVTEST === "1";
const NØKKEL = SELVTEST ? "selvtest" : nøkkel();
if (!NØKKEL) { console.error("Mangler nøkkel (valget «nokkel» eller BREV_LYTTER_NOKKEL)."); process.exit(1); }

const logg = (...a) => console.log(new Date().toISOString().slice(0, 19).replace("T", " "), ...a);
const vent = (ms) => new Promise((r) => setTimeout(r, ms));

async function rpc(navn, body = {}) {
  const r = await fetch(`${SUPABASE}/rest/v1/rpc/${navn}`, {
    method: "POST",
    headers: { apikey: PUBLIC_KEY, authorization: `Bearer ${PUBLIC_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ p_nokkel: NØKKEL, ...body }),
    signal: AbortSignal.timeout(15_000),   // et hengende kall skal ikke holde knappetrykk og reservesjekken (feiljakt 20.12.2026)
  });
  if (!r.ok) throw new Error(`${navn}: ${r.status} ${(await r.text()).slice(0, 200)}`);
  const t = await r.text();
  return t ? JSON.parse(t) : null;
}

const RESERVE = (process.env.BREV_LYTTER_RESERVE ?? "") === "1";

// Sendt e-post: vekk innsamleren (bare e-post), samlet som over
let sendtTimer = null;
function vekkSendt(hvem) {
  if (sendtTimer) return;
  sendtTimer = setTimeout(async () => {
    sendtTimer = null;
    try { await rpc("brev_lytter_sendt"); logg(`sendt e-post (${hvem}) – innsamleren vekket`); }
    catch (e) { logg("kunne ikke vekke innsamleren:", e.message); }
  }, 1500);
}

// E-post borte fra innboksen: samle kontoene i 3 sekunder (arkivering av mange e-poster gir mange EXPUNGE)
const borteKontoer = new Set();
let borteTimer = null;
function borte(k) {
  borteKontoer.add(k.konto_id);
  if (borteTimer) return;
  borteTimer = setTimeout(async () => {
    borteTimer = null;
    const kontoer = [...borteKontoer];
    borteKontoer.clear();
    try { await rpc("brev_lytter_borte", { p_kontoer: kontoer }); logg(`e-post borte fra innboksen (${kontoer.length} konto) – stille varsel`); }
    catch (e) { logg("kunne ikke sende stille varsel:", e.message); }
  }, 3000);
}

// Vekk brev-push, men samle e-post som kommer tett (ett kall per 2 sekunder)
let vekkTimer = null;
function vekk(hvem) {
  if (vekkTimer) return;
  vekkTimer = setTimeout(async () => {
    vekkTimer = null;
    try { await rpc("brev_lytter_vekk"); logg(`ny e-post (${hvem}) – brev-push vekket`); }
    catch (e) { logg("kunne ikke vekke brev-push:", e.message); }
  }, 1500);
}

async function googleTilgang(refresh) {
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: refresh, grant_type: "refresh_token" }),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error("Google-innloggingen må fornyes i Brev (" + (j.error ?? r.status) + ")");
  return j.access_token;
}

const q = (s) => '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';

/** Én mappe (innboksen eller Sendt): logg inn, velg mappa, IDLE. Kobler til på nytt ved feil, og fornyer IDLE hvert 20. minutt. */
class Innboks {
  constructor(k, sendt = false) {
    this.k = k; this.sendt = sendt; this.navn = k.etikett + (sendt ? " (sendt)" : "");
    this.stopp = false; this.sock = null; this.tilkoblet = false; this.feil = null; this.feilSiden = null;
  }

  async kjør() {
    let pause = 5000;
    while (!this.stopp) {
      try {
        await this.økt();
        pause = 5000;
      } catch (e) {
        this.tilkoblet = false;
        this.feil = `${this.navn}: ${e.message}`;
        this.feilSiden ??= Date.now();
        if (this.stopp) break;
        logg(`${this.navn}: ${e.message} – prøver igjen om ${pause / 1000} s`);
        await vent(pause);
        pause = Math.min(pause * 2, 5 * 60 * 1000);
      }
    }
  }

  avslutt() { this.stopp = true; try { this.sock?.destroy(); } catch { /* */ } }

  økt() {
    return new Promise((ferdig, feil) => {
      const k = this.k;
      let buf = "", tag = 0, venter = null, idler = false, fornyTimer = null, livTimer = null, sendtMappe = null;
      const sock = tls.connect({ host: k.imap_host, port: k.imap_port || 993, servername: k.imap_host });
      this.sock = sock;
      sock.setEncoding("utf8");
      sock.setKeepAlive(true, 60_000);
      const slutt = (e) => {
        clearTimeout(fornyTimer); clearTimeout(livTimer);
        try { sock.destroy(); } catch { /* */ }
        e ? feil(e) : ferdig();
      };
      // Hører vi ingenting på 30 minutter, er forbindelsen død
      const liv = () => { clearTimeout(livTimer); livTimer = setTimeout(() => slutt(new Error("ingen kontakt")), 30 * 60_000); };
      const send = (cmd) => new Promise((ok, nei) => {
        const t = "L" + (++tag);
        venter = { t, ok, nei };
        sock.write(`${t} ${cmd}\r\n`);
      });
      sock.on("error", (e) => slutt(e));
      sock.on("close", () => slutt(this.stopp ? null : new Error("forbindelsen ble lukket")));
      sock.on("data", (d) => {
        liv();
        buf += d;
        let i;
        while ((i = buf.indexOf("\n")) >= 0) {
          const l = buf.slice(0, i).replace(/\r$/, "");
          buf = buf.slice(i + 1);
          if (/^\* \d+ EXISTS/i.test(l) && idler) this.sendt ? vekkSendt(k.etikett) : vekk(k.etikett);
          // Arkivert eller slettet et annet sted (Gmail på nett, Mac-en): innboksen må hentes på nytt
          if (/^\* \d+ EXPUNGE/i.test(l) && !this.sendt) borte(k);
          // Sendt-mappa har flagget \Sent i LIST-svaret (navnet varierer: «[Gmail]/Sendt e-post», «Sent», «INBOX.Sent»)
          if (/^\* LIST \([^)]*\\Sent[^)]*\)/i.test(l)) {
            const m = l.match(/\) (?:"[^"]*"|NIL) (.+)$/i);
            if (m) sendtMappe = m[1].trim().replace(/^"(.*)"$/, "$1");
          }
          if (l.startsWith("+") && idler) continue;
          if (venter && l.startsWith(venter.t + " ")) {
            const v = venter; venter = null;
            /^\S+ OK/i.test(l) ? v.ok(l) : v.nei(new Error(l.slice(v.t.length + 1, 200)));
          }
        }
      });
      sock.once("secureConnect", async () => {
        try {
          liv();
          if (k.type === "gmail") {
            const tilgang = await googleTilgang(k.hemmelighet);
            await send("AUTHENTICATE XOAUTH2 " + Buffer.from(`user=${k.brukernavn}\x01auth=Bearer ${tilgang}\x01\x01`).toString("base64"));
          } else {
            await send(`LOGIN ${q(k.brukernavn)} ${q(k.hemmelighet ?? "")}`).catch(() => { throw new Error("innloggingen ble avvist"); });
          }
          if (this.sendt) {
            await send('LIST "" "*"');
            if (!sendtMappe) throw new Error("fant ikke Sendt-mappa");
            await send(`EXAMINE ${q(sendtMappe)}`);
          } else {
            await send("SELECT INBOX");
          }
          this.tilkoblet = true;
          this.feil = null;
          this.feilSiden = null;
          logg(`${this.navn}: lytter`);
          // Gmail-tilgangen varer en time: start en ny økt etter 50 minutter
          const øktSlutt = Date.now() + (k.type === "gmail" ? 50 : 24 * 60) * 60_000;
          while (!this.stopp && Date.now() < øktSlutt) {
            idler = true;
            const idle = send("IDLE");
            await new Promise((r) => { fornyTimer = setTimeout(r, 20 * 60_000); });
            sock.write("DONE\r\n");
            await idle;
            idler = false;
          }
          await send("LOGOUT").catch(() => {});
          slutt();
        } catch (e) { slutt(e); }
      });
    });
  }
}

let aktive = new Map();   // konto_id + mappe → Innboks
let sist = "";

async function oppdaterKontoer() {
  const kontoer = (await rpc("brev_lytter_kontoer")) ?? [];
  const nøkler = JSON.stringify(kontoer.map((k) => [k.konto_id, k.imap_host, k.brukernavn, k.hemmelighet]));
  if (nøkler === sist) return;
  sist = nøkler;
  for (const i of aktive.values()) i.avslutt();
  aktive = new Map();
  for (const k of kontoer) {
    if (!k.hemmelighet) { logg(`${k.etikett}: mangler innlogging – slå Ekte push av og på i Brev`); continue; }
    for (const sendt of [false, true]) {
      const i = new Innboks(k, sendt);
      aktive.set(k.konto_id + (sendt ? ":sendt" : ""), i);
      i.kjør();
    }
  }
  logg(`${aktive.size} mapper (innboks og sendt)`);
}

function stoppAlle() {
  for (const i of aktive.values()) i.avslutt();
  aktive = new Map();
  sist = "";
}

// ───────── Knapper: hva er et trykk, og hva får en knapp gjøre (0.7.0) ─────────

const UTE = ["unknown", "unavailable"];
/** Et trykk som er eldre enn dette når vi får det, er ikke et trykk nå (gammel tilstand som kommer tilbake). */
/**
 * Ventetiden før kontoene hentes igjen: en halvtime når siste henting gikk (nye kontoer eller passord fanges opp
 * innen da), ellers 30 s, 1 min, 2 min … med dobling opp til en halvtime.
 */
export const KONTO_RYTME_MS = 30 * 60_000;
export function kontoVentetid(feilPåRad) {
  if (!(feilPåRad > 0)) return KONTO_RYTME_MS;
  return Math.min(30_000 * 2 ** Math.min(feilPåRad - 1, 10), KONTO_RYTME_MS);
}

export const TRYKK_MAKS_ALDER_MS = 15_000;

const tidMs = (s) => {
  if (typeof s !== "string" || UTE.includes(s) || !/^\d{4}-\d\d-\d\dT/.test(s)) return null;
  const t = Date.parse(s);
  return Number.isFinite(t) ? t : null;
};

/**
 * Avgjør om en tilstandsendring i Home Assistant er et ekte knappetrykk.
 * `sett` (Map entitet → tidsstempel i ms for siste tilstand vi har sett) tømmes ved hver ny forbindelse til HA,
 * så det første vi ser av en knapp etter en omstart bare blir utgangspunktet – aldri et trykk.
 * Svarer { trykk: true, type } eller { trykk: false, grunn }.
 */
export function vurderTrykk(sett, hendelse, nå = Date.now()) {
  const id = hendelse?.entity_id, ny = hendelse?.new_state, gammel = hendelse?.old_state;
  if (typeof id !== "string" || !id.startsWith("event.")) return { trykk: false, grunn: "ikke en knapp" };
  if (!ny) return { trykk: false, grunn: "knappen er fjernet" };
  const nyTid = tidMs(ny.state);
  // Til «utilgjengelig»/«ukjent»: ikke et trykk. Det vi husker om knappen beholdes.
  if (nyTid === null) return { trykk: false, grunn: "knappen er utilgjengelig" };
  const forrige = sett.get(id);
  // Husk alltid det nyeste vi har sett, også når vi svarer nei – da kan samme tilstand aldri telle senere.
  if (forrige === undefined || nyTid > forrige) sett.set(id, nyTid);
  // Fra «utilgjengelig»/«ukjent», eller en knapp som dukker opp (omstart av HA): knappen får bare tilbake
  // tidspunktet for forrige trykk. Aldri et trykk.
  const gammelTid = gammel ? tidMs(gammel.state) : null;
  if (gammelTid === null) return { trykk: false, grunn: "knappen kom tilbake – ikke et trykk" };
  if (gammel.state === ny.state || nyTid <= gammelTid) return { trykk: false, grunn: "samme tidspunkt som før" };
  if (forrige !== undefined && nyTid <= forrige) return { trykk: false, grunn: "trykket er sett før" };
  const alder = nå - nyTid;
  if (alder > TRYKK_MAKS_ALDER_MS) return { trykk: false, grunn: `gammelt trykk (${Math.round(alder / 1000)} s)` };
  if (alder < -TRYKK_MAKS_ALDER_MS) return { trykk: false, grunn: "tidspunktet ligger fram i tid" };
  const type = ny.attributes?.event_type;
  if (typeof type !== "string" || !type) return { trykk: false, grunn: "mangler trykktype" };
  return { trykk: true, type };
}

/** Handlinger i Home Assistant kjøres bare mens trykket er ferskt (30 s), ikke etter lange nye forsøk mot Supabase. */
export const HANDLING_MAKS_ALDER_MS = 30_000;
export function forSent(trykkTid, nå = Date.now()) {
  const t = tidMs(trykkTid);
  return t === null || nå - t > HANDLING_MAKS_ALDER_MS;
}

/** Utgangspunktet ved ny forbindelse: tilstanden hver knapp har akkurat nå (svaret på get_states). */
export function settUtgangspunkt(sett, tilstander) {
  for (const t of tilstander ?? []) {
    if (typeof t?.entity_id !== "string" || !t.entity_id.startsWith("event.")) continue;
    const ms = tidMs(t.state);
    if (ms !== null && (sett.get(t.entity_id) ?? -Infinity) < ms) sett.set(t.entity_id, ms);
  }
}

// DET KNAPPER FÅR GJØRE I HOME ASSISTANT. Fast liste i koden (sik-hjem-1): raden «knapp-kart» i databasen velger
// blant dette, men kan aldri gi noe som ikke står her. Skal en knapp gjøre noe nytt, må det inn her (ny versjon).
// «alle»: ufarlig, lov fra hvilken som helst knapp. Det som ÅPNER bilen er låst til knappen og trykket det står på
// i knapp-kartet. Fra 22.12.2026 kl. 13 er det den hvite «Teslaknapp» (deCONZ); den svarte «Gang Svart» åpner ikke lenger.
const VALG = { nøkler: ["option"], option: ["off", "low", "medium", "high"] };
export const TILLATT = [
  { tjeneste: "climate.turn_on",      entitet: "climate.blodstrupmoen_climate", fra: "alle" },
  { tjeneste: "climate.turn_off",     entitet: "climate.blodstrupmoen_climate", fra: "alle" },
  { tjeneste: "switch.turn_on",       entitet: "switch.blodstrupmoen_defrost", fra: "alle" },
  { tjeneste: "switch.turn_off",      entitet: "switch.blodstrupmoen_defrost", fra: "alle" },
  { tjeneste: "select.select_option", entitet: "select.blodstrupmoen_steering_wheel_heater", fra: "alle", data: VALG },
  { tjeneste: "select.select_option", entitet: "select.blodstrupmoen_seat_heater_front_left", fra: "alle", data: VALG },
  { tjeneste: "cover.close_cover",    entitet: "cover.blodstrupmoen_trunk_2", fra: "alle" },
  { tjeneste: "lock.lock",            entitet: "lock.blodstrupmoen_lock", fra: "alle" },
  // Åpner bilen – bare fra knappen og trykket de står på i dag:
  { tjeneste: "cover.open_cover", entitet: "cover.blodstrupmoen_trunk_2", fra: ["event.teslaknapp:2_kort"] },
  { tjeneste: "cover.open_cover", entitet: "cover.blodstrupmoen_frunk_2", fra: ["event.teslaknapp:2_lang"] },
  { tjeneste: "lock.unlock",      entitet: "lock.blodstrupmoen_lock", fra: ["event.teslaknapp:3_lang"] },
  { tjeneste: "lock.unlock",      entitet: "lock.blodstrupmoen_charge_cable_lock", fra: ["event.teslaknapp:4_kort"] },
  { tjeneste: "button.press",     entitet: "button.blodstrupmoen_flash_lights_2", fra: ["event.teslaknapp:4_lang"] },
];
/** Entiteter «veksle» får lese tilstanden til (bare de som står i lista over). */
const LESBARE = new Set(TILLATT.map((t) => t.entitet));

const bareNøkler = (o, lov) => o !== null && typeof o === "object" && !Array.isArray(o) && Object.keys(o).every((k) => lov.includes(k));

/**
 * Sjekker ett tjenestekall fra knapp-kartet mot TILLATT. Svarer { ok: true, kall } med et kall bygget på nytt av
 * bare de godkjente feltene, eller { ok: false, grunn }.
 */
export function sjekkKall(knapp, type, h) {
  if (!bareNøkler(h, ["domain", "service", "target", "data"])) return { ok: false, grunn: "ukjent felt i handlingen" };
  if (typeof h.domain !== "string" || typeof h.service !== "string") return { ok: false, grunn: "mangler tjeneste" };
  const tjeneste = `${h.domain}.${h.service}`;
  // Målet må være nøyaktig én entitet – aldri område, enhet, etikett eller liste.
  if (!bareNøkler(h.target, ["entity_id"]) || typeof h.target.entity_id !== "string") return { ok: false, grunn: `${tjeneste}: målet må være én entitet` };
  const entitet = h.target.entity_id;
  const regel = TILLATT.find((t) => t.tjeneste === tjeneste && t.entitet === entitet);
  if (!regel) return { ok: false, grunn: `${tjeneste} på ${entitet} står ikke i lytterens liste` };
  if (regel.fra !== "alle" && !regel.fra.includes(`${knapp}:${type}`)) return { ok: false, grunn: `${tjeneste} på ${entitet} er ikke lov fra ${knapp} (${type})` };
  const data = h.data ?? {};
  if (!bareNøkler(data, regel.data?.nøkler ?? [])) return { ok: false, grunn: `${tjeneste}: data er ikke lov` };
  for (const [k, v] of Object.entries(data)) {
    if (typeof v !== "string" || !regel.data[k].includes(v)) return { ok: false, grunn: `${tjeneste}: ${k} er ikke lov` };
  }
  return { ok: true, kall: { domain: h.domain, service: h.service, service_data: { ...data }, target: { entity_id: entitet } } };
}

/** Sjekker en «veksle» før tilstanden leses: entiteten må stå i lista, og resten må ha riktig form. */
export function sjekkVeksle(v) {
  if (!bareNøkler(v, ["entity_id", "hvis", "da", "ellers"])) return { ok: false, grunn: "ukjent felt i veksle" };
  if (typeof v.entity_id !== "string" || !LESBARE.has(v.entity_id)) return { ok: false, grunn: `veksle: ${String(v.entity_id).slice(0, 80)} står ikke i lytterens liste` };
  for (const f of ["hvis", "da", "ellers"]) if (v[f] !== undefined && !Array.isArray(v[f])) return { ok: false, grunn: `veksle: ${f} må være en liste` };
  return { ok: true };
}

// LADEKABELEN HOLDES LØS (0.8.0, Tor 22.12.2026). Teslaen låser kabelen igjen etter 20–30 sekunder. Etter trykket sendes
// «slipp ladekabelen» derfor på nytt ca. hvert 25. sekund i 5 minutter, til kabelen er ute. Tidene står fast her, og
// kan ikke endres fra databasen. Bilen spørres om kabelen FØR hver ny sending: er den ute, ville en ny sending åpnet ladeluka.
export const KABEL = {
  lås: "lock.blodstrupmoen_charge_cable_lock",
  føler: "binary_sensor.blodstrupmoen_charge_cable",
  pauseMs: 22_000,          // pluss et par sekunder til å spørre bilen ≈ 25 s mellom sendingene
  varighetMs: 5 * 60_000,
};
export const erSlippKabel = (kall) => kall?.domain === "lock" && kall?.service === "unlock" && kall?.target?.entity_id === KABEL.lås;

// 0.9.0 (Tor 23.12.2026): tiden hver HA-handling tar lagres i tabellen knapp_svar, så den kan leses etterpå.
// Feiler lagringen, går knappen som før.
function lagreSvar(handling, trykk, ok, melding) {
  const ms = Date.now() - Date.parse(trykk);
  rpc("hjem_knapp_svar", { p_handling: handling, p_trykk: trykk, p_ms: Number.isFinite(ms) ? Math.round(ms) : null, p_ok: ok, p_melding: melding })
    .catch((e) => logg("svartid ikke lagret:", e.message));
}

let kabelRunde = 0;
/**
 * Gjentar «slipp kabelen» til kabelen er ute eller tiden er gått. Et nytt trykk starter 5 nye minutter og stopper den
 * forrige runden. `hent()` gir følerens tilstand rett fra bilen («on» = kabelen står i), `send()` slipper kabelen.
 * Får vi ikke svar fra bilen, sendes det likevel. Svarer «ute», «tiden er ute» eller «avløst».
 */
export async function holdKabelLøs({ hent, send, sov = vent, nå = Date.now, skriv = logg }) {
  const min = ++kabelRunde, slutt = nå() + KABEL.varighetMs;
  let ganger = 0;
  while (true) {
    await sov(KABEL.pauseMs);
    if (min !== kabelRunde) return "avløst";
    if (nå() >= slutt) { skriv(`  ladekabel: 5 minutter er gått, stopper (sendt ${ganger} ganger til)`); return "tiden er ute"; }
    let tilstand = "unknown";
    try { tilstand = await hent(); } catch (e) { skriv("  ladekabel: fikk ikke svar fra bilen:", e.message); }
    if (min !== kabelRunde) return "avløst";
    if (tilstand === "off") { skriv(`  ladekabel: kabelen er ute, stopper (sendt ${ganger} ganger til)`); return "ute"; }
    try { await send(); ganger++; } catch (e) { skriv("  ladekabel: sendingen feilet:", e.message); }
  }
}

/** Kaller Home Assistant over HTTP (ikke websocket), så runden overlever at forbindelsen til HA brytes. */
function kabelKall(token) {
  const ha = async (sti, body) => {
    const r = await fetch(`http://supervisor/core/api/${sti}`, {
      method: body ? "POST" : "GET",
      headers: { Authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(15_000),
    });
    if (!r.ok) throw new Error(`${sti}: ${r.status}`);
    return r.json();
  };
  return {
    // Tesla-koblingen henter ellers bare hvert 10. minutt, så vi ber om fersk status først.
    hent: async () => {
      await ha("services/homeassistant/update_entity", { entity_id: KABEL.føler });
      return (await ha(`states/${KABEL.føler}`)).state;
    },
    send: () => ha("services/lock/unlock", { entity_id: KABEL.lås }),
  };
}

// Livstegn hvert 5. minutt. Kommer det ikke (Home Assistant nede), eller lytter den ikke på alle innboksene,
// sender brev-vakt deg et varsel (Tor 2.12.2026).
if (!SELVTEST) setInterval(async () => {
  const alle = [...aktive.values()];
  // En innboks regnes som nede først når den har vært uten forbindelse i over 5 minutter (korte brudd er vanlige)
  const nede = alle.filter((i) => !i.tilkoblet && i.feilSiden && Date.now() - i.feilSiden > 5 * 60_000);
  const feil = nede.map((i) => i.feil).filter(Boolean).join("; ") || null;
  if (RESERVE && !alle.length) return;   // reserven står stille: ingen livstegn
  try { await rpc("brev_lytter_puls", { p_tilkoblet: alle.length - nede.length, p_totalt: alle.length, p_feil: feil, p_kilde: RESERVE ? "reserve" : "ha" }); }
  catch (e) { logg("livstegn feilet:", e.message); }
}, 5 * 60_000);

// Knappetrykk i Home Assistant → Supabase (0.5.0). Bare i Home Assistant (SUPERVISOR_TOKEN), ikke i reserven.
function haKnapper() {
  const token = process.env.SUPERVISOR_TOKEN;
  if (!token || RESERVE) return;
  let nr = 1;
  let sistSvar = Date.now();
  const start = () => {
    let ws, innlogget = false, ferdig = false;
    // 0.7.0: siste tilstand vi har sett per knapp. Ny for hver forbindelse, så det første etter en omstart
    // (av lytteren eller Home Assistant) bare blir utgangspunktet.
    const sett = new Map();
    let tilstanderNr = null;
    const venter = new Map();   // HA-handlinger som venter på svar (id → handling og trykktid)
    const prøvIgjen = (hvorfor) => {
      if (ferdig) return;
      ferdig = true;
      clearInterval(vakt);
      try { ws.close(); } catch { /* allerede lukket */ }
      logg(`HA-knapper: ${hvorfor} – prøver igjen om 10 s`);
      setTimeout(start, 10_000);
    };
    // 0.6.1: vakt mot en forbindelse som henger (f.eks. etter omstart av HA): ikke innlogget etter 30 s,
    // eller ikke svar på ping på 90 s → ny forbindelse
    const startet = Date.now();
    const vakt = setInterval(() => {
      if (!innlogget && Date.now() - startet > 30_000) return prøvIgjen("fikk ikke logget inn");
      if (innlogget && Date.now() - sistSvar > 90_000) return prøvIgjen("ingen svar fra HA");
      if (innlogget) { try { ws.send(JSON.stringify({ id: nr++, type: "ping" })); } catch { /* fanges av vakta */ } }
    }, 30_000);
    try { ws = new WebSocket("ws://supervisor/core/websocket"); }
    catch (e) { return prøvIgjen("kunne ikke koble til: " + e.message); }
    ws.onmessage = async (m) => {
      sistSvar = Date.now();
      let d; try { d = JSON.parse(m.data); } catch { return; }
      if (d.type === "auth_required") ws.send(JSON.stringify({ type: "auth", access_token: token }));
      else if (d.type === "auth_invalid") prøvIgjen("innloggingen ble avvist");
      else if (d.type === "auth_ok") {
        innlogget = true;
        ws.send(JSON.stringify({ id: nr++, type: "subscribe_events", event_type: "state_changed" }));
        tilstanderNr = nr++;
        ws.send(JSON.stringify({ id: tilstanderNr, type: "get_states" }));
        logg("HA-knapper: lytter");
      } else if (d.type === "result" && d.id === tilstanderNr && d.success && Array.isArray(d.result)) {
        settUtgangspunkt(sett, d.result);
      } else if (d.type === "result" && venter.has(d.id)) {
        const v = venter.get(d.id);
        venter.delete(d.id);
        const feil = d.success ? null : JSON.stringify(d.error);
        if (feil) logg("HA-handling feilet:", feil);
        lagreSvar(v.handling, v.trykk, d.success === true, feil);
      } else if (d.type === "result" && d.success === false) {
        logg("HA-handling feilet:", JSON.stringify(d.error));
      } else if (d.type === "event") {
        const e = d.event?.data;
        const id = e?.entity_id, ny = e?.new_state;
        if (typeof id !== "string" || !id.startsWith("event.") || !ny) return;
        // 0.7.0: bare en ny, fersk trykk-hendelse er et trykk (se vurderTrykk). En knapp som kommer tilbake fra
        // «utilgjengelig», eller det første vi ser etter en omstart, er det aldri.
        const v = vurderTrykk(sett, e);
        if (!v.trykk) {
          if (v.grunn !== "knappen er utilgjengelig" && v.grunn !== "samme tidspunkt som før") logg(`knapp ${id}: ikke et trykk (${v.grunn})`);
          return;
        }
        const type = v.type;
        try {
          // Tre forsøk (2 s og 6 s mellom): før gikk trykket tapt om Supabase var treg én gang (gk-brev-4-25).
          // p_tid er knappens tidsstempel, så serveren kan se det samme trykket to ganger.
          let r = null, sisteFeil = null;
          for (const vent of [0, 2000, 6000]) {
            if (vent) await new Promise((ok) => setTimeout(ok, vent));
            try { r = await rpc("hjem_knapp", { p_entity: id, p_type: type, p_tid: ny.state }); sisteFeil = null; break; }
            catch (f) { sisteFeil = f; logg(`knapp ${id}: forsøk feilet (${f.message})`); }
          }
          if (sisteFeil) throw sisteFeil;
          if (!r) return;
          logg(`knapp ${id} (${type}): ${r.melding ?? JSON.stringify(r)}`);
          // 0.6.0: HA-handlinger (f.eks. Teslaen) kjøres her, rett i Home Assistant.
          // 0.7.0: bare det som står i TILLATT for akkurat denne knappen og dette trykket. Resten logges og hoppes over.
          const kjør = (h) => {
            const s = sjekkKall(id, type, h);
            if (!s.ok) return logg(`  STOPPET (ikke i lytterens liste): ${s.grunn}`);
            const kallNr = nr++;
            venter.set(kallNr, { handling: `${s.kall.domain}.${s.kall.service}`, trykk: ny.state });
            ws.send(JSON.stringify({ id: kallNr, type: "call_service", ...s.kall }));
            if (erSlippKabel(s.kall)) {
              logg("  ladekabel: holdes løs i 5 minutter, eller til den er ute");
              holdKabelLøs(kabelKall(token))
                .then((slutt) => { if (slutt !== "avløst") lagreSvar("ladekabel", ny.state, slutt === "ute", slutt); })
                .catch((e) => logg("ladekabel:", e.message));
            }
          };
          const handlinger = Array.isArray(r.ha) ? r.ha : [];
          // Svarte Supabase sent (nye forsøk), skal ikke bilen låses opp lenge etter at knappen ble trykket.
          if (handlinger.length && forSent(ny.state)) { logg("  STOPPET: svaret kom for sent etter trykket – trykk en gang til"); return; }
          for (const h of handlinger) {
            // 0.6.2: {"veksle": {"entity_id", "hvis": [tilstander], "da": [...], "ellers": [...]}} – leser tilstanden først
            if (h && typeof h === "object" && h.veksle) {
              const sv = sjekkVeksle(h.veksle);
              if (!sv.ok) { logg(`  STOPPET (ikke i lytterens liste): ${sv.grunn}`); continue; }
              let tilstand = "unknown";
              try {
                const sr = await fetch(`http://supervisor/core/api/states/${h.veksle.entity_id}`,
                  { headers: { Authorization: `Bearer ${token}` }, signal: AbortSignal.timeout(10_000) });
                if (sr.ok) tilstand = (await sr.json()).state;
              } catch { /* ukjent tilstand → «ellers» */ }
              const valg = (h.veksle.hvis ?? []).includes(tilstand) ? h.veksle.da : h.veksle.ellers;
              logg(`  ${h.veksle.entity_id} er ${tilstand} → ${(valg ?? []).map((x) => x?.domain + "." + x?.service).join(", ")}`);
              for (const x of valg ?? []) kjør(x);
            } else kjør(h);
          }
        } catch (er) { logg("knappetrykk kunne ikke sendes:", er.message); }
      }
    };
    ws.onclose = () => prøvIgjen("forbindelsen brøt");
    ws.onerror = () => { /* onclose tar seg av det */ };
  };
  start();
}
if (!SELVTEST) haKnapper();

if (!SELVTEST) logg(RESERVE ? "Brev-lytteren starter som reserve" : "Brev-lytteren starter");
if (SELVTEST) {
  // lastet av lytter.test.mjs: ingen forbindelser
} else if (!RESERVE) {
  // Feiler hentingen (nettet er ikke oppe ennå etter omstart eller strømbrudd), prøves det igjen etter 30 s, 1 min,
  // 2 min … – ikke først om en halvtime, for så lenge lytter den ikke på noen innboks (2026-12-21-ny-brev-2)
  let feilPåRad = 0;
  while (true) {
    try { await oppdaterKontoer(); feilPåRad = 0; }
    catch (e) { feilPåRad += 1; logg("kunne ikke hente kontoene:", e.message, `– nytt forsøk om ${Math.round(kontoVentetid(feilPåRad) / 1000)} s`); }
    await vent(kontoVentetid(feilPåRad));
  }
} else {
  // Reserve: sjekk hvert 2. minutt om Home Assistant-lytteren lever
  let sistKontoer = 0;
  while (true) {
    try {
      const s = await rpc("brev_lytter_status");
      const haLever = s && s.ha_sek !== null && s.ha_sek < 12 * 60;
      if (haLever && aktive.size) { logg("Home Assistant-lytteren er tilbake – reserven stopper"); stoppAlle(); }
      if (!haLever && (!aktive.size || Date.now() - sistKontoer > 30 * 60_000)) {
        if (!aktive.size) logg("Home Assistant-lytteren er stille – reserven tar over");
        await oppdaterKontoer(); sistKontoer = Date.now();
      }
    } catch (e) { logg("reserve-sjekk feilet:", e.message); }
    await vent(2 * 60_000);
  }
}
