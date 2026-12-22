// Edge-funksjonen «commit-logg» (22.12.2026, funn gk-oppsett-1-9). Workflowen commit-logg.yml sender de siste commitene på main hit,
// og de legges i tabellen git_commits. Før gjorde jobben det med SUPABASE_ACCESS_TOKEN, som har full tilgang til hele kontoen.
// Innlogging: GitHubs OIDC-token for akkurat denne workflowen på main (audience «commit-logg») – ingen nøkkel å lagre noe sted.
// Kan bare legge til nye rader i git_commits: aldri lese, endre eller slette.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const UTSTEDER = "https://token.actions.githubusercontent.com";
const JWKS = createRemoteJWKSet(new URL(`${UTSTEDER}/.well-known/jwks`));
const REPO = "torsparhell/kal-pdabl66y";

/** Bare commit-logg.yml på main i vårt eget repo. */
export function slipperInn(k: Record<string, unknown>): boolean {
  return k.repository === REPO && k.ref === "refs/heads/main" && k.workflow_ref === `${REPO}/.github/workflows/commit-logg.yml@refs/heads/main`;
}

/** Radene som kan lagres, eller null når noe ikke ser ut som en commit. */
export function rader(inn: unknown): { sha: string; tid: string; forfatter: string; melding: string }[] | null {
  if (!Array.isArray(inn) || !inn.length || inn.length > 200) return null;
  const ut = [];
  for (const r of inn) {
    if (!r || typeof r !== "object" || !/^[0-9a-f]{40}$/.test(String(r.sha)) || Number.isNaN(Date.parse(String(r.tid)))) return null;
    ut.push({ sha: String(r.sha), tid: String(r.tid), forfatter: String(r.forfatter ?? "").slice(0, 200), melding: String(r.melding ?? "").slice(0, 20000) });
  }
  return ut;
}

const svar = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  try {
    const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { payload } = await jwtVerify(token, JWKS, { issuer: UTSTEDER, audience: "commit-logg" });
    if (!slipperInn(payload)) return svar({ feil: "nei" }, 403);
  } catch {
    return svar({ feil: "nei" }, 401);
  }
  const r = rader(await req.json().catch(() => null));
  if (!r) return svar({ feil: "ugyldige rader" }, 400);
  const { data, error } = await db.from("git_commits").upsert(r, { onConflict: "sha", ignoreDuplicates: true }).select("sha");
  if (error) { console.error("git_commits", error.code); return svar({ feil: "ikke lagret" }, 500); }
  return svar({ lest: r.length, nye: data?.length ?? 0 });
});
