// Edge-funksjonen «bygg-logg» (Tor 25.12.2026, BYGGEVAKT.md). Workflowen byggevakt.yml sender ferdige bygg hit, og de legges i
// tabellen bygg_vakt gjennom bygg_vakt_lagre(). Samme dør som commit-logg: GitHubs OIDC-token for akkurat denne workflowen på main
// (audience «bygg-logg»), ingen nøkkel. Kan bare melde bygg: aldri lese, reservere eller slette.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const UTSTEDER = "https://token.actions.githubusercontent.com";
const JWKS = createRemoteJWKSet(new URL(`${UTSTEDER}/.well-known/jwks`));
const REPO = "torsparhell/kal-pdabl66y";
const STATUS = ["gront", "rodt", "avbrutt", "uten_maskin", "apple"];

/** Bare byggevakt.yml på main i vårt eget repo. */
export function slipperInn(k: Record<string, unknown>): boolean {
  return k.repository === REPO && k.ref === "refs/heads/main" && k.workflow_ref === `${REPO}/.github/workflows/byggevakt.yml@refs/heads/main`;
}

/** Radene som kan lagres, eller null når noe ikke ser ut som et bygg. */
export function rader(inn: unknown): Record<string, unknown>[] | null {
  if (!Array.isArray(inn) || !inn.length || inn.length > 300) return null;
  const ut = [];
  for (const r of inn) {
    if (!r || typeof r !== "object" || !Number.isSafeInteger(r.run_id) || r.run_id <= 0 || !Number.isInteger(r.forsok) || r.forsok < 1
      || !/^[a-z0-9-]{2,60}$/.test(String(r.app)) || !/^[0-9a-f]{40}$/.test(String(r.sha)) || !STATUS.includes(r.status)
      || Number.isNaN(Date.parse(String(r.ferdig)))) return null;
    ut.push({ run_id: r.run_id, app: r.app, sha: r.sha, melding: String(r.melding ?? "").slice(0, 200), forsok: r.forsok, status: r.status,
      fra_code: r.fra_code === true, utdrag: r.utdrag ? String(r.utdrag).slice(0, 6000) : null, ferdig: String(r.ferdig) });
  }
  return ut;
}

const svar = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  try {
    const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { payload } = await jwtVerify(token, JWKS, { issuer: UTSTEDER, audience: "bygg-logg" });
    if (!slipperInn(payload)) return svar({ feil: "nei" }, 403);
  } catch {
    return svar({ feil: "nei" }, 401);
  }
  const r = rader(await req.json().catch(() => null));
  if (!r) return svar({ feil: "ugyldige rader" }, 400);
  const { data, error } = await db.rpc("bygg_vakt_lagre", { p: r });
  if (error) { console.error("bygg_vakt", error.code); return svar({ feil: "ikke lagret" }, 500); }
  return svar({ lest: r.length, nye: data ?? 0 });
});
