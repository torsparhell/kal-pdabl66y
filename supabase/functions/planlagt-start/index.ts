// Edge-funksjonen «planlagt-start» (Tor 20.12.2026, ctx plan-kreditt-kjoringer).
// Kalles av public.planlagt_start(jobb) (pg_cron via planlagt_tikk, og BRIEF når den starter avkryssingen).
// Starter workflowen planlagt-claude.yml med jobben. Bruker ingen Claude-kvote.
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const REPO = "torsparhell/kal-pdabl66y";
const JOBBER = new Set(["time", "innboks", "kalender", "brief", "ettermiddag", "avkryss", "ukesjekk", "nettside", "ki-sjekk", "feilmeldinger", "byggfeil"]);

Deno.serve(async (req) => {
  const { data: ok } = await db.rpc("claude_proxy_sjekk", { p_nokkel: (req.headers.get("x-planlagt") ?? "").trim() });
  if (ok !== true) return new Response("nei", { status: 401 });
  const { jobb } = await req.json().catch(() => ({}));
  if (!JOBBER.has(jobb)) return new Response("ukjent jobb", { status: 400 });
  const t = Deno.env.get("GITHUB_DISPATCH_TOKEN");
  if (!t) return new Response("GITHUB_DISPATCH_TOKEN mangler", { status: 500 });
  const r = await fetch(`https://api.github.com/repos/${REPO}/actions/workflows/planlagt-claude.yml/dispatches`, {
    method: "POST",
    headers: { Authorization: `Bearer ${t}`, Accept: "application/vnd.github+json", "User-Agent": "planlagt-start", "X-GitHub-Api-Version": "2022-11-28" },
    body: JSON.stringify({ ref: "main", inputs: { jobb } }),
    signal: AbortSignal.timeout(10_000),
  });
  const tekst = r.ok ? "startet" : `GitHub ${r.status}: ${(await r.text()).slice(0, 200)}`;
  if (!r.ok) console.error(tekst);
  return new Response(tekst, { status: r.ok ? 200 : 502 });
});
