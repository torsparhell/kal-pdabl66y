// Brev: avgjør om en e-post skal til Fiken (Tor 21.12.2026: «slutt med den maskinelle sjekken og ta det via api calls»).
// Før viste Brev «Send til Fiken» ut fra ord i emnet, så et varsel fra Fiken om at Drammen vil ha fakturaer som EHF
// fikk knappen. Nå leser Claude Haiku e-posten og vedlegget og svarer: til Fiken, til en hyttekomité (Lillebu/Granholtet)
// eller ingenting. Instruksen ligger i config «brev-fiken-instruks» (testet mot 34 ekte e-poster 21.12.2026, alle riktige).
// Svaret lagres i brev_fiken_vurdering, så hver e-post vurderes én gang (iPhone og Mac deler svaret).
// Vedleggsteksten hentes fra innsamleren (brev_fiken_vedleggstekst) når appen ikke sender den med.
// Nøkkelen ligger i hemmeligheten ANTHROPIC_API_KEY. Bare Tor (is_owner()) kan bruke den.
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


// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
const _fetch = globalThis.fetch;
// deno-lint-ignore no-explicit-any
const fetch = (inn: any, init: RequestInit = {}) => _fetch(inn, { signal: AbortSignal.timeout(60000), ...init });

const MODELL = "claude-haiku-5-5";
const KASSERER = "kasserer@oslo.lokmann.no";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const VERKTOY = {
  name: "fiken",
  description: "Om e-posten skal til Fiken",
  input_schema: {
    type: "object",
    required: ["til_fiken", "type", "sikker", "hytte", "videre_til_hytte", "grunn"],
    properties: {
      til_fiken: { type: "boolean" },
      type: { type: "string", enum: ["leverandorfaktura", "kvittering_utlegg", "reiseregning", "kontingentfordeling", "purring", "ikke_bilag"] },
      sikker: { type: "boolean" },
      hytte: { type: "string", enum: ["ingen", "lillebu", "granholtet"] },
      videre_til_hytte: { type: "boolean" },
      grunn: { type: "string", description: "Én kort setning på norsk" },
    },
  },
};

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
let instruks: string | null = null;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const auth = req.headers.get("Authorization") ?? "";
    const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: auth } }, auth: { persistSession: false },
    });
    const { data: eier } = await bruker.rpc("is_owner");
    if (eier !== true) return svar(403, { feil: "Bare for Tor" });

    const inn = await req.json();
    const nokkelId = String(inn.nokkel ?? "").slice(0, 500);
    if (!nokkelId) return svar(400, { feil: "Mangler nøkkel" });

    // Bare kasserer-kontoen leses for fakturaer (Tor 22.12.2026). Eldre utgaver av Brev spør også for private kontoer:
    // de får nei uten at Claude ser e-posten, og svaret lagres ikke
    if (String(inn.konto ?? "").trim().toLowerCase() !== KASSERER) {
      return svar(200, { nokkel: nokkelId, til_fiken: false, type: null, sikker: true, hytte: null, videre_til_hytte: false,
        grunn: "Bare kasserer-kontoen leses for fakturaer", forelopig: true });
    }

    // Vurdert før (på denne eller den andre enheten): samme svar, ingen nytt KI-kall
    const { data: lagret } = await db.from("brev_fiken_vurdering").select("*").eq("nokkel", nokkelId).maybeSingle();
    if (lagret) return svar(200, lagret);

    const apiNokkel = Deno.env.get("ANTHROPIC_API_KEY");
    if (!apiNokkel) return svar(503, { feil: "Claude er ikke satt opp" });
    if (!instruks) {
      const { data } = await db.from("config").select("tekst").eq("id", "brev-fiken-instruks").maybeSingle();
      instruks = data?.tekst ?? null;
    }
    if (!instruks) return svar(503, { feil: "Instruksen brev-fiken-instruks mangler" });

    let vedlegg = String(inn.vedlegg ?? "");
    // Innsamleren har ikke hentet e-posten ennå (Tor åpnet den rett fra varselet): da er PDF-en ulest, og et «nei» bygger
    // bare på e-postteksten. Svaret vises, men lagres ikke, så den vurderes på nytt når teksten finnes (kontroll 22.12.2026)
    let forelopig = false;
    if (!vedlegg && inn.message_id) {
      const { data, error } = await db.rpc("brev_fiken_vedleggstekst", { p_message_id: String(inn.message_id) });
      if (typeof data === "string") vedlegg = data;
      else forelopig = !!error || String(inn.filnavn ?? "") !== "";
    }
    const melding = `Konto e-posten kom til: ${inn.konto ?? ""}
Fra: ${inn.fra ?? ""}
Til: ${inn.til ?? ""}
Emne: ${inn.emne ?? ""}
Vedlegg (filnavn): ${inn.filnavn ?? ""}

${String(inn.tekst ?? "").slice(0, 4000)}

VEDLEGG:
${vedlegg.slice(0, 12000) || "(ingen vedleggstekst lagret)"}`;

    const r = await kiFetch("brev-fiken-sjekk", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "x-api-key": apiNokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({
        model: MODELL,
        max_tokens: 300,
        system: instruks,
        tools: [VERKTOY],
        tool_choice: { type: "tool", name: "fiken" },
        messages: [{ role: "user", content: melding }],
      }),
    });
    if (!r.ok) {
      const t = await r.text();
      const sperre = /ki_sperre/.test(t);
      return svar(sperre ? 429 : 502, { feil: sperre ? "Claude (brev-fiken-sjekk): KI-kvoten er brukt opp for nå"
        : `Claude (brev-fiken-sjekk) svarte ${r.status}`, kode: sperre ? "ki_sperre" : `claude_${r.status}`, detalj: t.slice(0, 300) });
    }
    const j = await r.json();
    const bruk = (j.content ?? []).find((c: { type: string }) => c.type === "tool_use");
    if (!bruk) return svar(502, { feil: "Claude fant ikke noe svar" });
    const s = bruk.input ?? {};
    const rad = {
      nokkel: nokkelId,
      til_fiken: s.til_fiken === true,
      type: s.type ?? null,
      sikker: s.sikker !== false,
      hytte: s.hytte && s.hytte !== "ingen" ? s.hytte : null,
      videre_til_hytte: s.videre_til_hytte === true,
      grunn: s.grunn ?? null,
      modell: j.model ?? MODELL,
    };
    if (forelopig) return svar(200, { ...rad, forelopig: true });
    const { error: lagreFeil } = await db.from("brev_fiken_vurdering").upsert(rad);
    if (lagreFeil) console.error("brev-fiken-sjekk: lagring", lagreFeil.message);
    return svar(200, rad);
  } catch (e) {
    return svar(500, { feil: String(e).slice(0, 300) });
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
