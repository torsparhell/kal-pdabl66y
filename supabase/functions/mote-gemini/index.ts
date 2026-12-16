// Edge-funksjonen «mote-gemini» i Supabase-prosjektet gjoreliste (verify_jwt = false – gjør egen innlogging).
// Møter (iPhone og Mac) sender lydbiter og referatforespørsler hit i stedet for rett til Google (Tor 16.12.2026):
// Gemini-nøkkelen skal ikke ligge på telefonen eller i en tabell appene kan lese.
//
//   POST /mote-gemini  { deler: [...] }   – «parts» slik Gemini tar dem (tekst og inline_data med lyd)
//     → 200 { tekst }   eller   { feil, status } med Googles status (408/429/5xx = midlertidig, appen prøver igjen)
//   GET  /mote-gemini                      → { kilde: "hemmelighet" | "tabell" | "mangler" } – hvor nøkkelen hentes fra
//
// Nøkkelen: hemmeligheten GEMINI_API_KEY (Edge Functions → Secrets). Inntil Tor har lagt den inn, brukes den gamle
// raden i referat_settings, så opptak virker hele tiden. Når GET svarer «hemmelighet», tømmes gemini_key i tabellen.
// Innlogging: Tors Supabase-innlogging (is_owner()) eller x-mote-nokkel (som funksjonen «mote»).
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-mote-nokkel",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const MODELLER = ["gemini-flash-latest", "gemini-3.5-flash", "gemini-flash-lite-latest"];

async function nokkel(db: SupabaseClient): Promise<{ k: string; kilde: string }> {
  const env = Deno.env.get("GEMINI_API_KEY")?.trim();
  if (env) return { k: env, kilde: "hemmelighet" };
  const { data } = await db.from("referat_settings").select("gemini_key");
  const k = (data ?? []).map((r: { gemini_key: string | null }) => r.gemini_key ?? "").find((x) => x) ?? "";
  return { k, kilde: k ? "tabell" : "mangler" };
}

async function erTor(db: SupabaseClient, req: Request): Promise<boolean> {
  const mn = req.headers.get("x-mote-nokkel");
  if (mn) {
    const { data } = await db.rpc("mote_nokkel_ok", { t: mn });
    return data === true;
  }
  const bruker = createClient(URL_, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
  });
  const { data } = await bruker.rpc("is_owner");
  return data === true;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const db = createClient(URL_, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  try {
    if (!(await erTor(db, req))) return svar(403, { feil: "Bare for Tor" });
    const { k, kilde } = await nokkel(db);
    if (req.method === "GET") return svar(200, { kilde });
    if (!k) return svar(200, { feil: "Gemini-nøkkelen mangler i Supabase (hemmeligheten GEMINI_API_KEY)", status: 401 });

    const inn = await req.json().catch(() => ({}));
    if (!Array.isArray(inn.deler) || !inn.deler.length) return svar(400, { feil: "Mangler deler" });

    // Én felles frist for hele kallet (feiljakt 16.12.2026): Edge-funksjonen stoppes etter ~150 s, så modellene
    // deler 140 s. Et tidsavbrudd eller en nettfeil på én modell går videre til neste i stedet for å hoppe over dem.
    const start = Date.now();
    const FRIST = 140000;
    let siste = "Ukjent feil";
    let sisteStatus = 0;
    for (const modell of MODELLER) {
      const igjen = FRIST - (Date.now() - start);
      if (igjen < 5000) {
        if (!sisteStatus || sisteStatus === 408) { siste = "Gemini svarte ikke i tide"; sisteStatus = 408; }
        break;
      }
      let r: Response;
      try {
        r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${modell}:generateContent`, {
          method: "POST",
          signal: AbortSignal.timeout(igjen),
          headers: { "content-type": "application/json", "x-goog-api-key": k },
          body: JSON.stringify({ contents: [{ role: "user", parts: inn.deler }] }),
        });
      } catch (e) {
        const tid = (e as Error)?.name === "TimeoutError" || (e as Error)?.name === "AbortError";
        siste = tid ? "Gemini svarte ikke i tide" : "Fikk ikke kontakt med Gemini: " + String((e as Error)?.message ?? e).slice(0, 200);
        sisteStatus = tid ? 408 : 503;
        continue;
      }
      // deno-lint-ignore no-explicit-any
      const j: any = await r.json().catch(() => ({}));
      if (r.ok) {
        // deno-lint-ignore no-explicit-any
        const deler: any[] = j?.candidates?.[0]?.content?.parts ?? [];
        return svar(200, { tekst: deler.map((d) => d?.text ?? "").join("").trim() });
      }
      siste = j?.error?.message ?? `HTTP ${r.status}`;
      sisteStatus = r.status;
      if ([400, 401, 403].includes(r.status)) break;
    }
    // 200 med feil: appen viser Googles egen melding og vet om den skal prøve igjen
    return svar(200, { feil: siste, status: sisteStatus });
  } catch (e) {
    console.error(e);
    const tid = (e as Error)?.name === "TimeoutError";
    return svar(200, { feil: tid ? "Gemini svarte ikke i tide" : "Feil i mote-gemini: " + String((e as Error)?.message ?? e).slice(0, 200), status: tid ? 408 : 500 });
  }
});
