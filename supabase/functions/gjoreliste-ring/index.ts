// gjoreliste-ring (Tor 24.12.2026: «ta i mot hva som helst av tekst … ikke så rigid»): tolker det Tor svarer i
// «Ring meg»-samtalen. Ingenting endres her – appen gjør det. Hvert svar logges i gjoreliste_ring_svar.
// Inn { task_id, tekst }  (innlogget som Tor)   Ut { handling, til?, svar }
import { createClient } from "npm:@supabase/supabase-js@2";

// KI-sperre (Tor 17.12.2026): spør ki_kvote før hvert Claude-kall.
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

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const svar = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
const HANDLINGER = ["gjort", "tar_det", "hjemme", "utsett", "ikke_viktig", "feil", "uklart"];

const SYSTEM = `Tor får en telefonsamtale fra gjørelista når han drar hjemmefra eller kommer til et hentested. Den leser ett
gjøremål og spør «Er det gjort?». Du får svaret hans, gjenkjent fra tale (kan ha småfeil), og velger hva som skal skje:
- gjort: det er allerede gjort.
- tar_det: han gjør det nå, snart eller «skal gjøre det», uten tidspunkt. Den blir stående og ringer igjen.
- hjemme: han tar det i kveld eller når han kommer hjem.
- utsett: en senere dag («i morgen», «på lørdag», «neste uke», «ikke nå»). Sett "til" (YYYY-MM-DD, etter i dag; «ikke nå» uten tid = tre dager).
- ikke_viktig: det trengs ikke noe anrop («ikke viktig», «ikke ring om den», «dropp det»).
- feil: det er feil gjøremål, eller ikke noe han skulle vært ringt om.
- uklart: du kan ikke vite hva han mener (bakgrunnsprat, noe annet). Velg heller dette enn å gjette «gjort».
"svar" er det stemmen sier tilbake: høyst ti ord, naturlig norsk, sier hva som skjer nå. Aldri et spørsmål.
Svar BARE med JSON: {"handling": "...", "til": "YYYY-MM-DD eller null", "svar": "..."}`;

Deno.serve(async (req) => {
  try {
    const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
    });
    const { data: eier } = await bruker.rpc("is_owner");
    if (eier !== true) return svar(403, { feil: "Bare for Tor" });
    const { task_id, tekst } = await req.json();
    const sagt = String(tekst ?? "").slice(0, 600).trim();
    if (!task_id || !sagt) return svar(400, { feil: "task_id og tekst må med" });
    const { data: o } = await db.from("tasks").select("t,w").eq("id", String(task_id)).maybeSingle();
    const idag = new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Oslo" });
    const ukedag = new Date().toLocaleDateString("nb-NO", { timeZone: "Europe/Oslo", weekday: "long" });
    const r = await kiFetch("gjoreliste-ring", "https://api.anthropic.com/v1/messages", {
      signal: AbortSignal.timeout(8000),
      method: "POST",
      headers: { "x-api-key": Deno.env.get("ANTHROPIC_API_KEY") ?? "", "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({ model: "claude-haiku-5-5", max_tokens: 1000, system: SYSTEM,
        messages: [{ role: "user", content: `I dag: ${ukedag} ${idag}.\nGjøremål: ${o?.t ?? ""}\nDetaljer: ${String(o?.w ?? "").slice(0, 400)}\nSvaret hans: ${sagt}` }] }),
    });
    if (!r.ok) return svar(502, { feil: `Claude svarte ${r.status}` });
    const j = await r.json();
    const t = String(j.content?.find((c: { type: string }) => c.type === "text")?.text ?? "");
    const ut = JSON.parse(t.slice(t.indexOf("{"), t.lastIndexOf("}") + 1));
    if (!HANDLINGER.includes(ut.handling)) ut.handling = "uklart";
    const til = /^\d{4}-\d{2}-\d{2}$/.test(ut.til ?? "") && ut.til > idag ? ut.til : null;
    if (ut.handling === "utsett" && !til) ut.handling = "uklart";
    const resultat = { handling: ut.handling, til, svar: String(ut.svar ?? "").slice(0, 120) };
    const { error } = await db.from("gjoreliste_ring_svar").insert({ task_id: String(task_id), tekst: sagt, ...resultat });
    if (error) console.error("gjoreliste_ring_svar", error.message);
    return svar(200, resultat);
  } catch (e) {
    console.error(e);
    return svar(500, { feil: (e as Error).message });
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
