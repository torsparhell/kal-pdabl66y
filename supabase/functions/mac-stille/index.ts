// Edge-funksjonen «mac-stille» (Tor 28.12.2026, BYGG.md «MacBooken som byggemaskin»). Byggenes maskinvalg (velg-maskin.py i
// felles-apple.yml) spør her om Tor sitter i møte: da skal MacBooken være stille, og bygget går på GitHub.
// Samme dør som commit-logg og bygg-logg: GitHubs OIDC-bevis for akkurat det felles byggeoppsettet på main (audience
// «mac-stille»), ingen nøkkel. Svarer bare { stille: true | false } – aldri hvilket møte, og kan ikke endre noe.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const UTSTEDER = "https://token.actions.githubusercontent.com";
const JWKS = createRemoteJWKSet(new URL(`${UTSTEDER}/.well-known/jwks`));
const REPO = "torsparhell/kal-pdabl66y";

/** Bare jobbene i felles-apple.yml på main i vårt eget repo (appenes workflows kaller den), og skjermbildene:
 *  skjermbilder-ios.yml på main eller grenene skjermbilder/… (Tor sa ja 28.12.2026), og prøvebygget (provebygg.yml) på
 *  grenene prove/… (2.1.2027, Tor: «skal den ikke automatisk bygge på GitHub men spørre først»). */
export function slipperInn(k: Record<string, unknown>): boolean {
  if (k.repository !== REPO || typeof k.ref !== "string") return false;
  if (k.ref === "refs/heads/main" && k.job_workflow_ref === `${REPO}/.github/workflows/felles-apple.yml@refs/heads/main`) return true;
  return (k.ref === "refs/heads/main" || k.ref.startsWith("refs/heads/skjermbilder/")) &&
    k.job_workflow_ref === `${REPO}/.github/workflows/skjermbilder-ios.yml@${k.ref}` ||
    // Prøvebygget på grenene prove/… (2.1.2027): send.py stopper før push og spør Tor når han sitter i møte
    (k.ref.startsWith("refs/heads/prove/") && k.job_workflow_ref === `${REPO}/.github/workflows/provebygg.yml@${k.ref}`);
}

const svar = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  try {
    const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { payload } = await jwtVerify(token, JWKS, { issuer: UTSTEDER, audience: "mac-stille" });
    if (!slipperInn(payload)) return svar({ feil: "nei" }, 403);
  } catch {
    return svar({ feil: "nei" }, 401);
  }
  const { data, error } = await db.rpc("mac_stille");
  if (error || typeof data !== "boolean") { console.error("mac_stille", error?.code); return svar({ feil: "ikke lest" }, 500); }
  return svar({ stille: data });
});
