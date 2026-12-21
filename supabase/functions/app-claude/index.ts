// app-claude: «Claude»-knappen i Tors apper (Brev Windows først, Tor 16.12.2026). Tor snakker OM appen – feil,
// ønsker, design, integrasjoner med andre apper, felles kode, synk. Ingenting bygges herfra: alt lagres i
// app_tilbakemelding (status venter) og bygges samlet når Tor sier «bygg tilbakemeldingene» i en chat.
// Talen gjenkjennes på PC-en (NB-Whisper); hit kommer teksten, hvor musa pekte og hva som lå under den.
// Bare Tor (is_owner()). Haiku tolker bare teksten (billig) – skjermbildet lagres til chatten som bygger.
//
// Inn { handling: "tolk", app, plattform, skjerm, tale, pek?, elementer? }  → { type, tittel, tekst }
// Inn { handling: "lagre", app, plattform, type, tittel, tekst, tale, skjerm, pek, elementer, versjon, bilde? (base64 JPEG) } → { id }
// Inn { handling: "liste", app? }  → { rader: [{ id, opprettet, app, plattform, type, tittel }] }
// Inn { handling: "dropp", id }    → { ok }
// Inn { handling: "gjenopprett", id } → { ok }  (angre dropp)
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
  const svar = await fetch(url, init);
  kiLogg(funksjon, init, svar);
  return svar;
}


const MODELL = "claude-haiku-5-5";
const TYPER = ["feil", "ønske", "design", "integrasjon", "felles", "synk", "annet"];

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const SYSTEM = `Tor melder noe om en av sine egne apper med stemmen. Han snakker OM appen (ikke om e-post eller innhold i den).
Gjør det om til en tydelig oppgave for en utvikler (en Claude-chat som bygger senere). Norsk bokmål.
- type: én av ${TYPER.join(", ")}. feil = noe virker ikke; design = utseende/plassering («her ser det shit ut»);
  ønske = ny funksjon; integrasjon = kobling til en annen av Tors apper eller tjenester; felles = endring i felles kode
  for flere apper; synk = data som skal synkes mellom apper/enheter.
- tittel: kort, uten fyllord, det som skiller oppgaven (høyst ca. 8 ord, aldri «…»).
- tekst: hva Tor vil ha, i klartekst. Ta med hvor i appen (skjerm, knapp/felt under musa når han sa «her»/«dette»).
  Finn ikke på noe han ikke sa. Talegjenkjenningen kan ha hørt feil – rett åpenbare feil ut fra appen.
- Svar BARE med JSON: {"type": "...", "tittel": "...", "tekst": "..."}`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const bruker = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
    });
    const { data: eier } = await bruker.rpc("is_owner");
    if (eier !== true) return svar(403, { feil: "Bare for Tor" });

    const inn = await req.json().catch(() => ({}));
    const t = (v: unknown, n: number) => String(v ?? "").slice(0, n);

    if (inn.handling === "liste") {
      let q = bruker.from("app_tilbakemelding").select("id, opprettet, app, plattform, type, tittel")
        .eq("status", "venter").order("opprettet", { ascending: false }).limit(100);
      if (inn.app) q = q.eq("app", t(inn.app, 40));
      const { data, error } = await q;
      if (error) return svar(500, { feil: error.message });
      return svar(200, { rader: data ?? [] });
    }

    // Angre på «Ta ut av køen» (Brev Windows, gjennomgang 21.12.2026): bare en droppet rad settes tilbake til venter
    if (inn.handling === "gjenopprett") {
      const { error } = await bruker.from("app_tilbakemelding").update({ status: "venter" }).eq("id", t(inn.id, 60)).eq("status", "droppet");
      if (error) return svar(500, { feil: error.message });
      return svar(200, { ok: true });
    }

    if (inn.handling === "dropp") {
      const { error } = await bruker.from("app_tilbakemelding").update({ status: "droppet" }).eq("id", t(inn.id, 60));
      if (error) return svar(500, { feil: error.message });
      return svar(200, { ok: true });
    }

    if (inn.handling === "lagre") {
      let bilde_sti: string | null = null;
      if (typeof inn.bilde === "string" && inn.bilde.length > 100) {
        const bytes = Uint8Array.from(atob(inn.bilde), (c) => c.charCodeAt(0));
        const sti = `${t(inn.app, 40) || "app"}/${new Date().toISOString().replace(/[:.]/g, "-")}-${crypto.randomUUID().slice(0, 8)}.jpg`;
        const tjeneste = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
        const { error } = await tjeneste.storage.from("tilbakemelding").upload(sti, bytes, { contentType: "image/jpeg" });
        if (!error) bilde_sti = sti;
      }
      const type = TYPER.includes(inn.type) ? inn.type : "annet";
      const { data, error } = await bruker.from("app_tilbakemelding").insert({
        app: t(inn.app, 40) || "ukjent", plattform: t(inn.plattform, 40) || "ukjent", type,
        tittel: t(inn.tittel, 200) || t(inn.tale, 80) || "Uten tittel", tekst: t(inn.tekst, 8000) || t(inn.tale, 8000),
        tale: t(inn.tale, 8000) || null, skjerm: t(inn.skjerm, 500) || null, pek: Array.isArray(inn.pek) ? inn.pek.slice(0, 30) : null,
        elementer: t(inn.elementer, 2000) || null, versjon: t(inn.versjon, 40) || null, bilde_sti,
      }).select("id").single();
      if (error) return svar(500, { feil: error.message });
      return svar(200, { id: data.id, bilde: bilde_sti != null });
    }

    // tolk
    const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
    if (!nokkel) return svar(500, { feil: "ANTHROPIC_API_KEY mangler" });
    const tale = t(inn.tale, 4000).trim();
    if (!tale) return svar(400, { feil: "Ingen tale" });
    const pek = Array.isArray(inn.pek) && inn.pek.length
      ? inn.pek.slice(0, 20).map((p: { ord?: string; element?: string }) => `«${t(p.ord, 20)}» → ${t(p.element, 200) || "ukjent element"}`).join("\n")
      : "";
    const melding = [
      `App: ${t(inn.app, 40)} (${t(inn.plattform, 40)})`,
      `Skjerm: ${t(inn.skjerm, 500)}`,
      inn.elementer ? `Under musa da han trykket/snakket: ${t(inn.elementer, 1500)}` : "",
      pek ? `Der han pekte mens han snakket:\n${pek}` : "",
      `Det Tor sa: «${tale}»`,
    ].filter(Boolean).join("\n\n");
    const r = await kiFetch("app-claude", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      signal: AbortSignal.timeout(30000),
      headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({ model: MODELL, max_tokens: 800, system: SYSTEM, messages: [{ role: "user", content: melding }] }),
    });
    if (!r.ok) return svar(502, { feil: `Claude svarte ${r.status}` });
    const j = await r.json();
    const tekst = (j.content ?? []).filter((c: { type: string }) => c.type === "text").map((c: { text: string }) => c.text).join("").trim();
    try {
      const o = JSON.parse(tekst.slice(tekst.indexOf("{"), tekst.lastIndexOf("}") + 1));
      return svar(200, {
        type: TYPER.includes(o.type) ? o.type : "annet",
        tittel: String(o.tittel ?? "").trim() || tale.slice(0, 60),
        tekst: String(o.tekst ?? "").trim() || tale,
      });
    } catch {
      return svar(200, { type: "annet", tittel: tale.slice(0, 60), tekst: tale });
    }
  } catch (e) {
    return svar(500, { feil: String((e as Error)?.message ?? e).slice(0, 300) });
  }
});
