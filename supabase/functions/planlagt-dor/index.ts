// Edge-funksjonen «planlagt-dor» (25.12.2026). Kreditt-jobbene der Claude har Bash (planlagt-claude.yml, jobben «kode») går på
// en maskin som aldri får SUPABASE_ACCESS_TOKEN: nøkkelen til claude-proxy og tilstanden hentes her, og resultatet leveres her.
// Innlogging: GitHubs OIDC-token for akkurat den workflowen på main (audience «planlagt-dor»). Døra gir bare tilgang til den
// åpne raden i kreditt_kjoring for samme kjøring.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const UTSTEDER = "https://token.actions.githubusercontent.com";
const JWKS = createRemoteJWKSet(new URL(`${UTSTEDER}/.well-known/jwks`));
const REPO = "torsparhell/kal-pdabl66y";

const svar = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return svar({ feil: "nei" }, 405);
  let kjoring = "";
  try {
    const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { payload: k } = await jwtVerify(token, JWKS, { issuer: UTSTEDER, audience: "planlagt-dor" });
    if (k.repository !== REPO || k.ref !== "refs/heads/main" || k.event_name !== "workflow_dispatch"
      || k.workflow_ref !== `${REPO}/.github/workflows/planlagt-claude.yml@refs/heads/main`) return svar({ feil: "nei" }, 403);
    kjoring = String(k.run_id);
  } catch {
    return svar({ feil: "nei" }, 401);
  }
  const tekst = await req.text();
  if (tekst.length > 100_000) return svar({ feil: "for stort" }, 413);
  let inn: { hva?: string; resultat?: unknown };
  try { inn = JSON.parse(tekst); } catch { return svar({ feil: "ugyldig" }, 400); }

  const { data: rad, error } = await db.from("kreditt_kjoring").select("id, tilstand").eq("github_kjoring", kjoring)
    .is("ferdig", null).not("tilstand", "is", null).order("id", { ascending: false }).limit(1).maybeSingle();
  if (error) return svar({ feil: "databasen svarte ikke" }, 500);
  if (!rad) return svar({ feil: "ingen åpen kjøring" }, 404);

  if (inn.hva === "hent") {
    const { data: nokkel, error: e } = await db.rpc("claude_proxy_nokkel");
    if (e || !nokkel) return svar({ feil: "nøkkelen mangler" }, 500);
    return svar({ nokkel, tilstand: { ...rad.tilstand, rad: rad.id } });
  }
  if (inn.hva === "lever" && inn.resultat && typeof inn.resultat === "object") {
    const { error: e } = await db.from("kreditt_kjoring").update({ resultat: inn.resultat }).eq("id", rad.id).is("ferdig", null);
    return e ? svar({ feil: "ikke lagret" }, 500) : svar({ lagret: true });
  }
  return svar({ feil: "ugyldig" }, 400);
});
