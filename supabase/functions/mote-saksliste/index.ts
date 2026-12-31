// Edge-funksjonen «mote-saksliste» i Supabase-prosjektet gjoreliste (verify_jwt = false – gjør egen innlogging).
// Skriv sakslista selv (Tor 10.12.2026): når et møte ikke har fått saksliste, skriver Tor den løst i Møter,
// og Claude (Haiku 5.5, noen øre) finpusser den til ordentlige saker i mote_saker.
//
//   POST /mote-saksliste  { mote_id, tekst }
//   Svar: { saker: [id, …] }. Sakene legges etter de som finnes fra før, med nummer 1, 2, 3 …
//   Råteksten holdes utenfor notatene (de blir til hovedpunkter, se mote-notatpunkter); utkastet ligger i appen til sakene er laget.
//
// Innlogging: Tors Supabase-innlogging (is_owner()) eller x-mote-nokkel (som funksjonen «mote»).
// Kopi av det som er deployet. Endrer du den her, deploy på nytt med deploy_edge_function.
import { createClient } from "npm:@supabase/supabase-js@2";

// KI-sperre (Tor 17.12.2026: «sett på noen sperrer … så du ikke raser av gårde med alle credittene mine»):
// spør databasen (ki_kvote) før hvert Claude-kall. Over grensa per time/døgn (tabellen ki_grense) blir kallet ikke
// sendt, og funksjonen får svar 429 som en vanlig feil. Svarer ikke databasen, går kallet som før.
// Logger hvert Claude-kall i ki_kall: modell, tokens, status og feil (Tor 20.12.2026: kredittvakta skal se hva ALT koster,
// og om API-et avviser kall fordi kreditten er tom eller nøkkelen trekker fra feil sted). Logging stopper aldri selve kallet.
function kiLogg(funksjon: string, init: RequestInit, svar: Response) {
  try {
    let modell: string | undefined;
    try { modell = JSON.parse(typeof init.body === "string" ? init.body : "{}").model; } catch { /* ikke JSON */ }
    const kopi = (svar.headers.get("content-type") ?? "").includes("json") ? svar.clone() : null;
    const jobb = (async () => {
      let usage: unknown = null, feil: string | null = null, feiltype: string | null = null;
      if (kopi) {
        const j = await kopi.json().catch(() => null);
        usage = j?.usage ?? null; modell = j?.model ?? modell;
        if (!svar.ok) { feil = j?.error?.message ?? null; feiltype = j?.error?.type ?? null; }
      }
      const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
      await globalThis.fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kall_logg`, {
        method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
        body: JSON.stringify({ p: { funksjon, modell, status: svar.status, usage, feil, feiltype } }), signal: AbortSignal.timeout(5000),
      });
    })().catch(() => {});
    (globalThis as any).EdgeRuntime?.waitUntil?.(jobb); // deno-lint-ignore no-explicit-any
  } catch { /* logging skal aldri stoppe noe */ }
}

async function kiFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kvote`, {
      method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_funksjon: funksjon }),
      signal: AbortSignal.timeout(5000), // svarer ikke databasen på 5 s, går KI-kallet videre (catch under)
    });
    if (r.ok && (await r.json()) === false) {
      return new Response(JSON.stringify({ type: "error", error: { type: "ki_sperre", message: `KI-sperra: ${funksjon} har brukt opp kvoten for Claude-kall (ki_grense)` } }),
        { status: 429, headers: { "Content-Type": "application/json" } });
    }
  } catch { /* sperra skal ikke stoppe alt når databasen ikke svarer */ }
  const svar = await skyggeFetch(funksjon, url, init);
  kiLogg(funksjon, init, svar);
  return svar;
}


const URL_ = Deno.env.get("SUPABASE_URL")!;
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-mote-nokkel",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const SYSTEM = `Tor Sparhell sitter i et møte (fagforening/politikk) og har skrevet sakslista selv, løst og raskt.
Gjør den om til en ordentlig saksliste på norsk bokmål.
- Én sak per tema Tor nevner, i den rekkefølgen han skrev dem. Ikke finn på saker han ikke nevner, og ikke slå sammen ulike temaer.
- tittel: kort og presis, stor forbokstav, uten punktum og uten «Sak 1:» (høyst ca. 8 ord, uten «…»). Rett skrivefeil.
- type: «vedtak» hvis det skal bestemmes noe, «valg» ved valg av personer, «orientering» hvis noen bare informerer,
  «diskusjon» hvis det skal drøftes uten vedtak, «eventuelt» for eventuelt. Usikker: «diskusjon».
- sammendrag: én kort setning med detaljene Tor skrev om saken (navn, tall, hvem som innleder). Tom hvis han ikke skrev mer enn temaet.
Svar bare med verktøyet «saksliste».`;
const VERKTOY = { name: "saksliste", description: "Den finpussede sakslista", input_schema: { type: "object", properties: {
  saker: { type: "array", items: { type: "object", properties: {
    tittel: { type: "string" }, type: { type: "string", enum: ["vedtak", "valg", "orientering", "diskusjon", "eventuelt"] },
    sammendrag: { type: "string" } }, required: ["tittel", "type"] } } },
  required: ["saker"] } };

// deno-lint-ignore no-explicit-any
async function claude(melding: string): Promise<any> {
  const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
  if (!nokkel) throw new Error("ANTHROPIC_API_KEY mangler");
  const r = await kiFetch("mote-saksliste", "https://api.anthropic.com/v1/messages", {
    method: "POST",
    signal: AbortSignal.timeout(45000),   // kortere enn appens 60 s: uten grense fortsatte serveren etter at appen ga opp
    headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({ model: "claude-haiku-5-5", max_tokens: 8000, system: SYSTEM, tools: [VERKTOY],
      tool_choice: { type: "tool", name: "saksliste" }, messages: [{ role: "user", content: melding }] }),
  });
  const j = await r.json();
  if (!r.ok) throw new Error(`Claude ${r.status}: ${JSON.stringify(j).slice(0, 300)}`);
  if (j.stop_reason === "max_tokens") throw new Error("Claude ble ikke ferdig med svaret");   // et avkuttet svar ser helt ut, men mangler slutten (ko-mote-15)
  const inn = j.content.find((c: { type: string }) => c.type === "tool_use")?.input;
  if (!inn) throw new Error("Claude svarte uten sakslista");
  return inn;
}

// Feiltekst etter feilregelen (13.12.2026, gjennomgang 21.12.2026): hvilken tjeneste, feilkode, og om det hjelper å prøve igjen.
function feilTilTor(tjeneste: string, e: unknown): { feil: string; kode: string } {
  const t = String((e as Error)?.message ?? e);
  console.error(`${tjeneste}-feil:`, t);
  if ((e as Error)?.name === "TimeoutError" || (e as Error)?.name === "AbortError")
    return { feil: `${tjeneste}: Claude svarte ikke i tide. Prøv igjen.`, kode: "tidsavbrudd" };
  if (/ki_sperre/.test(t)) return { feil: `${tjeneste}: KI-kvoten er brukt opp for nå. Å prøve igjen hjelper ikke før om en time.`, kode: "ki_sperre" };
  const k = t.match(/^Claude (\d{3})/);
  if (k) {
    const kode = Number(k[1]);
    return { feil: `${tjeneste}: Claude svarte ${kode}` + (kode === 429 || kode >= 500 ? " (overbelastet). Prøv igjen om litt." : ". Prøv igjen, eller legg inn dokumentet på nytt."), kode: `claude_${kode}` };
  }
  return { feil: `${tjeneste}: ${t.slice(0, 160)}`, kode: "intern" };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const db = createClient(URL_, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  try {
    const nokkel = req.headers.get("x-mote-nokkel");
    let ok = false;
    if (nokkel) {
      const { data } = await db.rpc("mote_nokkel_ok", { t: nokkel });
      ok = data === true;
    } else {
      const bruker = createClient(URL_, Deno.env.get("SUPABASE_ANON_KEY")!, {
        global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
      });
      const { data } = await bruker.rpc("is_owner");
      ok = data === true;
    }
    if (!ok) return svar(403, { feil: "Bare for Tor" });

    const inn = await req.json().catch(() => ({}));
    const moteId = String(inn.mote_id ?? "");
    const tekst = String(inn.tekst ?? "").trim();
    if (!moteId || !tekst) return svar(400, { feil: "Mangler mote_id eller tekst" });

    const { data: mote } = await db.from("mote_moter").select("id,tittel,organ").eq("id", moteId).maybeSingle();
    if (!mote) return svar(404, { feil: "Fant ikke møtet" });
    // Ingen stille avkutting: er teksten for lang, sies det fra, og utkastet blir stående i appen (ko-mote-15)
    if (tekst.length > 30000) return svar(400, { feil: "Teksten er for lang til å bli én saksliste. Del den i to." });

    const r = await claude(`Møte: ${mote.tittel} (${mote.organ})\n\nDet Tor skrev:\n${tekst}`);
    // Sakene leses etter at Claude har svart: et dobbelttrykk kan ha lagt dem inn imens
    const { data: fra } = await db.from("mote_saker").select("nr,rekkefolge,tittel").eq("mote_id", moteId);
    const start = (fra ?? []).reduce((m, s) => Math.max(m, s.rekkefolge ?? 0), 0);
    // Dobbelttrykk eller nytt forsøk (gjennomgang 21.12.2026): saker som alt står på møtet, legges ikke inn igjen
    const norm = (t: unknown) => String(t ?? "").trim().replace(/[.…]+$/, "").toLowerCase();
    const finnes = new Set((fra ?? []).map((s) => norm(s.tittel)));
    // deno-lint-ignore no-explicit-any
    const alle = (r.saker ?? []).filter((s: any) => String(s.tittel ?? "").trim()).slice(0, 200);
    if (!alle.length) return svar(422, { feil: "Fant ingen saker i teksten" });
    // deno-lint-ignore no-explicit-any
    const saker = alle.filter((s: any) => !finnes.has(norm(s.tittel)));
    if (!saker.length) return svar(200, { saker: [], fantes: true });

    // Nummeret må være ledig: med «antall saker + 1» fikk to saker samme nummer når en sak manglet i rekka, og opptak og
    // program følger nummeret (ko-mote-15)
    const nr0 = (fra ?? []).reduce((m, s) => Math.max(m, /^\d+$/.test(String(s.nr ?? "").trim()) ? Number(s.nr) : 0), (fra ?? []).length);
    // deno-lint-ignore no-explicit-any
    const rader = saker.map((s: any, i: number) => ({
      mote_id: moteId,
      nr: String(nr0 + i + 1),
      rekkefolge: start + i + 1,
      tittel: String(s.tittel).trim().replace(/[.…]+$/, ""),
      type: ["vedtak", "valg", "orientering", "diskusjon", "eventuelt"].includes(s.type) ? s.type : "diskusjon",
      sammendrag: String(s.sammendrag ?? "").trim() || null,
      status: "aktiv",
      lest: true,
    }));
    const { data: nye, error } = await db.from("mote_saker").insert(rader).select("id");
    if (error) throw new Error(error.message);

    return svar(200, { saker: (nye ?? []).map((n) => n.id) });
  } catch (e) {
    console.error(e);
    // Kort norsk tekst til appen; den tekniske står i loggen (feiljakt b37-05)
    return svar(500, feilTilTor("mote-saksliste", e));
  }
});

// Skygge (Tor 31.12.2026): hvert Claude-kall kopieres til Muse på PC-en (tabellen skygge.kall). Venter aldri og stopper aldri kallet.
async function skyggeFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  const id = crypto.randomUUID(), t0 = Date.now();
  const rpc = async (navn: string, p: unknown) => {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/${navn}`, { method: "POST", signal: AbortSignal.timeout(10000),
      headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" }, body: JSON.stringify({ p }) });
    await r.body?.cancel();
  };
  // deno-lint-ignore no-explicit-any
  const bak = (j: Promise<unknown>) => (globalThis as any).EdgeRuntime?.waitUntil?.(j);
  let start: Promise<unknown> | undefined;
  try {
    if (url.endsWith("/v1/messages") && typeof init.body === "string") {
      start = rpc("skygge_start", { id, funksjon, foresporsel: JSON.parse(init.body) }).catch(() => {});
      bak(start);
    }
  } catch { /* skyggen skal aldri stoppe noe */ }
  const svar = await fetch(url, init);
  if (start) {
    try {
      const tekst = svar.clone().text(), forst = start;
      bak((async () => {
        const t = await tekst, ms = Date.now() - t0;
        await forst;
        await rpc("skygge_slutt", { id, status: svar.status, ms, svar: t });
      })().catch(() => {}));
    } catch { /* det samme */ }
  }
  return svar;
}
