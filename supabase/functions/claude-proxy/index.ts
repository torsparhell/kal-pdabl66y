// Edge-funksjonen «claude-proxy» (Tor 20.12.2026, ctx plan-kreditt-kjoringer).
// De faste kjøringene (workflowen planlagt-claude.yml, Agent SDK) går på API-kreditten i stedet for abonnementet.
// API-nøkkelen (ANTHROPIC_API_KEY) blir her i Supabase; workflowen har bare en tilfeldig nøkkel (vault claude_proxy_nokkel)
// som den sender som x-api-key. Svaret strømmes uendret tilbake.
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const VIDERE = ["anthropic-version", "anthropic-beta", "content-type", "accept"];
// Gjennomgang 21.12.2026: bare meldings-API-et, bare modellene kjøringene bruker, tak på svarlengden, og KI-sperra
// (ki_kvote «claude-proxy») som brems mot en løpsk kjøring. Godkjent nøkkel huskes i høyst 5 minutter, så en rotert nøkkel tar fort.
const STIER = /^\/v1\/messages(\/count_tokens)?$/;
const MODELLER = /^claude-(sonnet|haiku|opus|3-5-haiku|3-7-sonnet)/;
const MAKS_TOKENS = 64000;
let godkjent = ""; let godkjentTil = 0;
/** Korter svarlengden ned til taket. Tenkebudsjettet må være mindre enn svarlengden (ellers svarer API-et 400 og kjøringen
 *  stopper), så det kortes samtidig, med plass igjen til selve svaret. Svarer true når noe er endret. */
// deno-lint-ignore no-explicit-any
export function kortNed(kropp: any): boolean {
  if (!((kropp?.max_tokens ?? 0) > MAKS_TOKENS)) return false;
  kropp.max_tokens = MAKS_TOKENS;
  if ((kropp.thinking?.budget_tokens ?? 0) >= MAKS_TOKENS) kropp.thinking.budget_tokens = MAKS_TOKENS - 16000;
  return true;
}
const nei = (status: number, type: string, message: string) =>
  new Response(JSON.stringify({ type: "error", error: { type, message } }), { status, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  const nokkel = (req.headers.get("x-api-key") ?? req.headers.get("authorization")?.replace(/^Bearer\s+/i, "") ?? "").trim();
  if (!nokkel || nokkel !== godkjent || Date.now() > godkjentTil) {
    const { data } = await db.rpc("claude_proxy_sjekk", { p_nokkel: nokkel });
    if (data !== true) { godkjent = ""; return nei(401, "authentication_error", "nei"); }
    godkjent = nokkel; godkjentTil = Date.now() + 5 * 60_000;
  }
  const url = new URL(req.url);
  const i = url.pathname.indexOf("/v1/");
  if (i < 0 || !STIER.test(url.pathname.slice(i)) || req.method !== "POST") return nei(404, "not_found_error", "ukjent sti");
  const tekst = await req.text();
  let kropp: { model?: string; max_tokens?: number } = {};
  try { kropp = JSON.parse(tekst); } catch { return nei(400, "invalid_request_error", "ugyldig JSON"); }
  if (!MODELLER.test(kropp.model ?? "")) return nei(400, "invalid_request_error", `modellen ${kropp.model} er ikke tillatt i proxyen`);
  // Over taket: kortes ned til taket i stedet for å avvises (21.12.2026: Agent SDK ber om mer enn 64 000 som standard,
  // og avvisningen stoppet alle faste kjøringer fra ca. 15:42). Taket virker fortsatt som brems på svarlengden.
  const kroppTekst = kortNed(kropp) ? JSON.stringify(kropp) : tekst;
  if (!url.pathname.endsWith("/count_tokens")) {
    const { data: ok } = await db.rpc("ki_kvote", { p_funksjon: "claude-proxy" });
    if (ok === false) return nei(429, "ki_sperre", "KI-sperra: claude-proxy har brukt opp kvoten (ki_grense)");
  }
  const hoder = new Headers();
  for (const h of VIDERE) { const v = req.headers.get(h); if (v) hoder.set(h, v); }
  hoder.set("x-api-key", Deno.env.get("ANTHROPIC_API_KEY") ?? "");
  const svar = await fetch(`https://api.anthropic.com${url.pathname.slice(i)}${url.search}`, {
    method: "POST",
    headers: hoder,
    body: kroppTekst,
  });
  // Feil fra API-et logges i ki_kall (Tor 20.12.2026): avvist pga. kreditt eller fakturering betyr at nøkkelen trekker fra
  // feil pott eller at kreditten er tom – kredittvakta varsler da med en gang. Kostnaden for vellykkede kall står i kreditt_kjoring.
  if (!svar.ok) {
    const kopi = svar.clone();
    const jobb = (async () => {
      const j = await kopi.json().catch(() => null);
      await db.rpc("ki_kall_logg", { p: { funksjon: "claude-proxy", status: svar.status, feil: j?.error?.message ?? null, feiltype: j?.error?.type ?? null } });
    })().catch(() => {});
    (globalThis as any).EdgeRuntime?.waitUntil?.(jobb); // deno-lint-ignore no-explicit-any
  }
  const ut = new Headers();
  for (const [k, v] of svar.headers) if (!["content-encoding", "content-length", "transfer-encoding", "connection"].includes(k)) ut.set(k, v);
  return new Response(svar.body, { status: svar.status, headers: ut });
});
