// Edge-funksjonen «claude-proxy» (Tor 20.12.2026, ctx plan-kreditt-kjoringer).
// De faste kjøringene (workflowen planlagt-claude.yml, Agent SDK) går på API-kreditten i stedet for abonnementet.
// API-nøkkelen (ANTHROPIC_API_KEY) blir her i Supabase; workflowen har bare en tilfeldig nøkkel (vault claude_proxy_nokkel)
// som den sender som x-api-key. Svaret strømmes uendret tilbake.
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const VIDERE = ["anthropic-version", "anthropic-beta", "content-type", "accept"];
let godkjent = "";

Deno.serve(async (req) => {
  const nokkel = (req.headers.get("x-api-key") ?? req.headers.get("authorization")?.replace(/^Bearer\s+/i, "") ?? "").trim();
  if (!nokkel || nokkel !== godkjent) {
    const { data } = await db.rpc("claude_proxy_sjekk", { p_nokkel: nokkel });
    if (data !== true) return new Response(JSON.stringify({ type: "error", error: { type: "authentication_error", message: "nei" } }), { status: 401 });
    godkjent = nokkel;
  }
  const url = new URL(req.url);
  const i = url.pathname.indexOf("/v1/");
  if (i < 0) return new Response("ukjent sti", { status: 404 });
  const hoder = new Headers();
  for (const h of VIDERE) { const v = req.headers.get(h); if (v) hoder.set(h, v); }
  hoder.set("x-api-key", Deno.env.get("ANTHROPIC_API_KEY") ?? "");
  const svar = await fetch(`https://api.anthropic.com${url.pathname.slice(i)}${url.search}`, {
    method: req.method,
    headers: hoder,
    body: req.method === "GET" || req.method === "HEAD" ? undefined : req.body,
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
