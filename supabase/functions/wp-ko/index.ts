// Edge-funksjonen «wp-ko» (Tor 20.12.2026: mandagssjekken av oslo.lokmann.no på API-kreditten).
// Kjøringene på kreditten (kal-pdabl66y) kan ikke starte jobber i det private repoet torsparhell/lokmann. I stedet går jobben
// nettside-ko.yml der selv på mandager og henter WP-CLI-kommandoer fra tabellen public.wp_ko gjennom denne funksjonen.
// Innlogging: GitHubs OIDC-token for main i torsparhell/lokmann (audience «wp-ko») – ingen nøkkel å lagre noe sted.
// Bare lesing og utkast på oslo.lokmann.no slippes gjennom.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const JWKS = createRemoteJWKSet(new URL("https://token.actions.githubusercontent.com/.well-known/jwks"));
const REPOER = new Set(["torsparhell/lokmann", "torsparhell/lekmann"]);
const LES = "post list --post_type=post --post_status=publish --posts_per_page=5 --fields=ID,post_title,post_date,post_status --url=oslo.lokmann.no";

const LOV = [
  /^post list\b/, /^post get \d+\b/, /^post meta (get|list) \d+\b/, /^post term list \d+\b/,
  /^post create\b.*--post_status=draft\b/, /^media list\b/, /^option get (blogname|blogdescription|home|siteurl)\b/,
];
const FORBUDT = /(\bdelete\b|\bsh:|[;&|`$<>]|--url=(?!oslo\.lokmann\.no\b))/;
const UTKAST_BRUDD = /^post create\b.*--post_status=(?!draft\b)/;
export function lovlig(kommando: string): string | null {
  const k = kommando.trim().replace(/^wp\s+/, "");
  if (!LOV.some((r) => r.test(k)) || UTKAST_BRUDD.test(k) || /[`$\\]/.test(k) || (k.match(/"/g) ?? []).length % 2 !== 0 ||
      FORBUDT.test(k.replace(/--post_(content|title|excerpt)="[^"]*"/g, ""))) return null;
  return k.includes("--url=") ? k : `${k} --url=oslo.lokmann.no`;
}

const svar = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  try {
    const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { payload } = await jwtVerify(token, JWKS, { issuer: "https://token.actions.githubusercontent.com", audience: "wp-ko" });
    if (!REPOER.has(String(payload.repository)) || payload.ref !== "refs/heads/main") return svar({ feil: "nei" }, 403);
  } catch {
    return svar({ feil: "nei" }, 401);
  }
  const b = await req.json().catch(() => ({}));

  if (b.hent) {
    // Fast lesing av de nyeste innleggene, høyst én gang i timen
    const { data: fersk } = await db.from("wp_ko").select("id").eq("kilde", "fast").gt("laget", new Date(Date.now() - 3600e3).toISOString()).limit(1);
    if (!fersk?.length) await db.from("wp_ko").insert({ kommando: LES, kilde: "fast" });
    const { data: rader } = await db.from("wp_ko").select("id, kommando").eq("status", "ny").order("id").limit(10);
    const ut: { id: number; kommando: string }[] = [];
    for (const r of rader ?? []) {
      const k = lovlig(r.kommando);
      if (k) { ut.push({ id: r.id, kommando: k }); await db.from("wp_ko").update({ status: "sendt", kommando: k }).eq("id", r.id); }
      else await db.from("wp_ko").update({ status: "avvist", svar: "Ikke lov: bare lesing og utkast på oslo.lokmann.no", ferdig_at: new Date().toISOString() }).eq("id", r.id);
    }
    return svar({ kommandoer: ut });
  }
  if (Array.isArray(b.svar)) {
    for (const s of b.svar) {
      await db.from("wp_ko").update({ status: s.ok ? "ferdig" : "feil", svar: String(s.svar ?? "").slice(0, 20000), ferdig_at: new Date().toISOString() })
        .eq("id", Number(s.id)).eq("status", "sendt");
    }
    return svar({ ok: true });
  }
  return svar({ feil: "ukjent forespørsel" }, 400);
});
