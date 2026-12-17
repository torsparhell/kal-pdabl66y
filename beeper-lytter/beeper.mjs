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
  const siden = new Date(t.siden).getTime();
  const start = Date.now();
  const meldinger = [];
  let cursor = null;
  // Chattene kommer sortert etter siste aktivitet: les til vi passerer «siden»
  for (let side = 0; side < 10; side++) {
    const c = await beeper("/v1/chats" + (cursor ? `?cursor=${encodeURIComponent(cursor)}&direction=before` : ""));
    let ferdig = false;
    for (const chat of c.items ?? []) {
      const aktiv = new Date(chat.lastActivity ?? chat.timestamp ?? 0).getTime();
      if (aktiv && aktiv <= siden) { ferdig = true; break; }
      // Meldinger i chatten (nyeste først) til vi passerer «siden», høyst 300 per chat
      let mc = null, n = 0;
      for (let ms = 0; ms < 6; ms++) {
        const m = await beeper(`/v1/chats/${encodeURIComponent(chat.id)}/messages` + (mc ? `?cursor=${encodeURIComponent(mc)}&direction=before` : ""));
        let stopp = false;
        for (const x of m.items ?? []) {
          const tid = new Date(x.timestamp ?? 0).getTime();
          if (tid <= siden) { stopp = true; continue; }
          if (!x.text) continue;
          meldinger.push({ id: String(x.id), chat_id: String(chat.id), chat_navn: chat.title ?? null, nettverk: chat.network ?? chat.accountID ?? null,
            gruppe: (chat.type ?? "") === "group", fra: x.senderName ?? x.senderID ?? null, fra_meg: !!x.isSender,
            tid: new Date(tid).toISOString(), tekst: String(x.text).slice(0, 4000) });
          if (++n >= 300) { stopp = true; break; }
        }
        if (stopp || !m.hasMore) break;
        mc = m.oldestCursor ?? m.cursor ?? null; if (!mc) break;
      }
    }
    if (ferdig || !c.hasMore) break;
    cursor = c.oldestCursor ?? c.cursor ?? null; if (!cursor) break;
  }
  for (let i = 0; i < meldinger.length; i += 200) await rpc("beeper_inn", { p_meldinger: meldinger.slice(i, i + 200) });
  skrivTilstand({ siden: new Date(start - 60_000).toISOString() });   // ett minutts overlapp; databasen hopper over dubletter
  logg(`${meldinger.length} nye meldinger`);
}

logg("Beeper-lytteren starter (leser bare)");
while (true) {
  try { await runde(); } catch (e) { logg("feilet:", e.message); try { await rpc("beeper_puls", { p_feil: e.message.slice(0, 300) }); } catch { /* */ } }
  await vent(HVER);
}
