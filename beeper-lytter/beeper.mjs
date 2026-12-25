// Beeper-lytteren (Tor 17.12.2026): henter nye meldinger fra Beeper Desktop på PC-en hvert 10. minutt og legger
// dem i databasen (innsamling.beeper). Live-løpet (Edge-funksjonen epost-live) tar én samtale om gangen i én bolk,
// så en gruppechat med hundre meldinger i timen blir ett KI-kall, ikke hundre.
// LESER BARE. Sender aldri meldinger (tokenet skal lages UTEN «Allow sensitive actions»).
// Miljø: BEEPER_TOKEN (Beeper → Settings → Developers → Approved connections), BEEPER_LYTTER_NOKKEL (Vault «beeper_lytter»).
// Ingen pakker, bare Node 18+.
import fs from "node:fs";
import path from "node:path";
import os from "node:os";

const SUPABASE = "https://oqdjxiokzjepznvhbvkn.supabase.co";
const PUBLIC_KEY = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"; // offentlig nøkkel, som i appene
const BEEPER = process.env.BEEPER_URL || "http://localhost:23373";
const TOKEN = (process.env.BEEPER_TOKEN ?? "").trim();
const NØKKEL = (process.env.BEEPER_LYTTER_NOKKEL ?? "").trim();
const HVER = Number(process.env.BEEPER_MINUTTER || 10) * 60_000;
const TILSTAND = path.join(os.homedir(), ".beeper-lytter.json");
if (!TOKEN || !NØKKEL) { console.error("Mangler BEEPER_TOKEN eller BEEPER_LYTTER_NOKKEL."); process.exit(1); }

const logg = (...a) => console.log(new Date().toISOString().slice(0, 19).replace("T", " "), ...a);
const vent = (ms) => new Promise((r) => setTimeout(r, ms));

async function beeper(sti) {
  const r = await fetch(BEEPER + sti, { headers: { authorization: `Bearer ${TOKEN}` }, signal: AbortSignal.timeout(30_000) });
  if (!r.ok) throw new Error(`Beeper ${sti}: ${r.status} ${(await r.text()).slice(0, 150)}`);
  return r.json();
}
async function rpc(navn, body) {
  const r = await fetch(`${SUPABASE}/rest/v1/rpc/${navn}`, {
    method: "POST", signal: AbortSignal.timeout(30_000),
    headers: { apikey: PUBLIC_KEY, authorization: `Bearer ${PUBLIC_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ p_nokkel: NØKKEL, ...body }),
  });
  if (!r.ok) throw new Error(`${navn}: ${r.status} ${(await r.text()).slice(0, 200)}`);
  return r.text();
}

function lesTilstand() { try { return JSON.parse(fs.readFileSync(TILSTAND, "utf8")); } catch { return { siden: new Date(Date.now() - 60 * 60_000).toISOString() }; } }
function skrivTilstand(t) { fs.writeFileSync(TILSTAND, JSON.stringify(t)); }

async function runde() {
  const t = lesTilstand();
  const start = Date.now();
  // Beeper henter ofte meldinger sent (PC-en har sovet eller vært av). Derfor leses alltid minst et døgn bakover
  // (25.12.2026: nattens meldinger kom inn etter at merket var flyttet forbi dem, og ble aldri sett).
  const merke = new Date(t.siden).getTime();
  // Har lytteren stått stille (PC-en av), henter Beeper meldingene fra pausen litt etter litt, også etter første runde.
  // Derfor leses hele pausen om igjen i hver runde det neste døgnet, høyst 14 dager bakover (25.12.2026).
  const DØGN = 24 * 60 * 60_000;
  let pause = t.pause && t.pause.til > merke ? t.pause : null;   // en pause som ikke var ferdig lest da PC-en ble slått av, er med videre
  if (start - merke > 90 * 60_000) pause = { fra: Math.min(merke, pause?.fra ?? merke), til: start + DØGN };
  const siden = Math.min(merke, start - DØGN, pause ? Math.max(pause.fra, start - 14 * DØGN) : Infinity);
  const sendt = t.sendt ?? {};  // id → tid for det som alt er lagt i databasen, så bare nytt sendes
  const meldinger = [];
  const ufullstendig = [];   // chatter vi ikke rakk helt gjennom (gjennomgang 21.12.2026: før forsvant de stille)
  let forsvinner = 0;
  let cursor = null;
  let sider = 0, sistAktiv = Infinity;
  // Chattene kommer sortert etter siste aktivitet: les til vi passerer «siden»
  for (; sider < 30; sider++) {
    const c = await beeper("/v1/chats" + (cursor ? `?cursor=${encodeURIComponent(cursor)}&direction=before` : ""));
    let ferdig = false;
    for (const chat of c.items ?? []) {
      const aktiv = new Date(chat.lastActivity ?? chat.timestamp ?? 0).getTime();
      if (aktiv) sistAktiv = aktiv;
      if (aktiv && aktiv <= siden) { ferdig = true; break; }
      // Samtaler der meldingene er satt til å forsvinne, hoppes over: de lagres ikke og blir ikke gjøremål (Tor 23.12.2026)
      if (Number(chat.messageExpirySeconds) > 0) { forsvinner++; continue; }
      // Meldinger i chatten (nyeste først) til vi passerer «siden», høyst 300 per chat
      let mc = null, n = 0, helt = false, eldste = Infinity;
      for (let ms = 0; ms < 40; ms++) {
        const m = await beeper(`/v1/chats/${encodeURIComponent(chat.id)}/messages` + (mc ? `?cursor=${encodeURIComponent(mc)}&direction=before` : ""));
        let stopp = false;
        for (const x of m.items ?? []) {
          const tid = new Date(x.timestamp ?? 0).getTime();
          if (tid < eldste) eldste = tid;
          if (tid <= siden) { stopp = true; helt = true; continue; }
          if (!x.text || sendt[String(x.id)]) continue;
          meldinger.push({ id: String(x.id), chat_id: String(chat.id), chat_navn: chat.title ?? null, nettverk: chat.network ?? chat.accountID ?? null,
            gruppe: (chat.type ?? "") === "group", fra: x.senderName ?? x.senderID ?? null, fra_meg: !!x.isSender,
            tid: new Date(tid).toISOString(), tekst: String(x.text).slice(0, 4000) });
          if (++n >= 2000) { stopp = true; break; }
        }
        if (!m.hasMore) helt = true;
        if (stopp || !m.hasMore) break;
        mc = m.oldestCursor ?? m.cursor ?? null; if (!mc) { helt = true; break; }
      }
      // Stoppet vi etter å ha passert forrige runde, er det bare gammelt som mangler: ikke noe å melde.
      if (!helt && eldste > merke) ufullstendig.push(chat.title ?? String(chat.id));
    }
    if (ferdig || !c.hasMore) break;
    cursor = c.oldestCursor ?? c.cursor ?? null; if (!cursor) break;
  }
  if (sider >= 30 && sistAktiv > merke) ufullstendig.push("flere enn 30 sider med chatter");
  for (let i = 0; i < meldinger.length; i += 200) await rpc("beeper_inn", { p_meldinger: meldinger.slice(i, i + 200) });
  for (const m of meldinger) sendt[m.id] = Date.parse(m.tid);
  for (const [id, tid] of Object.entries(sendt)) if (tid <= siden - 60 * 60_000) delete sendt[id];
  skrivTilstand({ siden: new Date(start - 60_000).toISOString(), sendt, pause });   // databasen hopper over dubletter (id)
  // Vellykket runde nullstiller feilfeltet, og det som ikke ble hentet helt, sier fra i stedet for å forsvinne stille
  const merknad = ufullstendig.length ? `ufullstendig: ${ufullstendig.slice(0, 5).join(", ")} (for mange nye meldinger på én gang)` : null;
  await rpc("beeper_puls", { p_feil: merknad }).catch(() => {});
  logg(`${meldinger.length} nye meldinger` + (forsvinner ? `, ${forsvinner} samtaler som forsvinner hoppet over` : "") + (merknad ? ` – ${merknad}` : ""));
}

logg("Beeper-lytteren starter (leser bare)");
while (true) {
  try { await runde(); } catch (e) { logg("feilet:", e.message); try { await rpc("beeper_puls", { p_feil: e.message.slice(0, 300) }); } catch { /* */ } }
  await vent(HVER);
}
