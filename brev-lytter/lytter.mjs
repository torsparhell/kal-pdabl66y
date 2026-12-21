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
const NØKKEL = nøkkel();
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

// Livstegn hvert 5. minutt. Kommer det ikke (Home Assistant nede), eller lytter den ikke på alle innboksene,
// sender brev-vakt deg et varsel (Tor 2.12.2026).
setInterval(async () => {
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
        logg("HA-knapper: lytter");
      } else if (d.type === "result" && d.success === false) {
        logg("HA-handling feilet:", JSON.stringify(d.error));
      } else if (d.type === "event") {
        const e = d.event?.data;
        const id = e?.entity_id, ny = e?.new_state;
        if (!id || !id.startsWith("event.") || !ny) return;
        if (["unknown", "unavailable"].includes(ny.state) || e.old_state?.state === ny.state) return;
        const type = ny.attributes?.event_type;
        if (!type) return;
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
          // 0.6.0: HA-handlinger (f.eks. Teslaen) kjøres her, rett i Home Assistant
          const kjør = (h) => ws.send(JSON.stringify({ id: nr++, type: "call_service", domain: h.domain, service: h.service,
            service_data: h.data ?? {}, target: h.target ?? {} }));
          for (const h of r.ha ?? []) {
            // 0.6.2: {"veksle": {"entity_id", "hvis": [tilstander], "da": [...], "ellers": [...]}} – leser tilstanden først
            if (h.veksle) {
              let tilstand = "unknown";
              try {
                const sr = await fetch(`http://supervisor/core/api/states/${h.veksle.entity_id}`,
                  { headers: { Authorization: `Bearer ${token}` } });
                if (sr.ok) tilstand = (await sr.json()).state;
              } catch { /* ukjent tilstand → «ellers» */ }
              const valg = (h.veksle.hvis ?? []).includes(tilstand) ? h.veksle.da : h.veksle.ellers;
              logg(`  ${h.veksle.entity_id} er ${tilstand} → ${(valg ?? []).map((x) => x.domain + "." + x.service).join(", ")}`);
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
haKnapper();

logg(RESERVE ? "Brev-lytteren starter som reserve" : "Brev-lytteren starter");
if (!RESERVE) {
  while (true) {
    try { await oppdaterKontoer(); } catch (e) { logg("kunne ikke hente kontoene:", e.message); }
    await vent(30 * 60_000);   // nye kontoer eller passord fanges opp innen en halvtime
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
