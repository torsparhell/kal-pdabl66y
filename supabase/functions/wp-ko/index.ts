// Edge-funksjonen «wp-ko» (Tor 20.12.2026: mandagssjekken av oslo.lokmann.no på API-kreditten).
// Kjøringene på kreditten (kal-pdabl66y) kan ikke starte jobber i det private repoet torsparhell/lokmann. I stedet går jobben
// nettside-ko.yml der selv på mandager og henter WP-CLI-kommandoer fra tabellen public.wp_ko gjennom denne funksjonen.
// Innlogging: GitHubs OIDC-token for main i torsparhell/lokmann (audience «wp-ko») – ingen nøkkel å lagre noe sted.
// Bare lesing på oslo.lokmann.no slippes gjennom. Utkast lages IKKE lenger på nettsiden (Tor 21.12.2026: «lagre det internt
// hos deg selv og lag gjøremål til meg») – de ligger i tabellen nettside_utkast og i gjøremålet.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const JWKS = createRemoteJWKSet(new URL("https://token.actions.githubusercontent.com/.well-known/jwks"));
const REPOER = new Set(["torsparhell/lokmann", "torsparhell/lekmann"]);
const LES = "post list --post_type=post --post_status=publish --posts_per_page=5 --fields=ID,post_title,post_date,post_status";

// STRENG TILLATELSESLISTE (strammet 20.12.2026): kommandoen kjøres i et skall på nettserveren, så alt som ikke er
// uttrykkelig lov, avvises. Ingen linjeskift eller styretegn (ville startet en ny kommando), og bare flaggene under –
// WP-CLI har globale flagg som --exec og --require som kjører kode, og de skal aldri slippe gjennom.
const KOMMANDOER = [/^post list$/, /^post get \d+$/, /^post meta (get|list) \d+( [a-z0-9_]+)?$/, /^post term list \d+ [a-z_]+$/,
  /^media list$/, /^option get (blogname|blogdescription|home|siteurl)$/];
const FLAGG: Record<string, RegExp> = {
  post_type: /^(post|page)$/, post_status: /^(publish|draft)$/, posts_per_page: /^\d{1,2}$/, fields: /^[A-Za-z_,]+$/,
  field: /^[A-Za-z_]+$/, format: /^(table|json|csv|ids)$/, orderby: /^[a-z_]+$/, order: /^(asc|desc|ASC|DESC)$/,
  url: /^oslo\.lokmann\.no$/, post_title: /^[^"]{1,200}$/, post_content: /^[^"]{1,8000}$/, post_excerpt: /^[^"]{1,500}$/,
  post_category: /^[\d,]+$/, porcelain: /^$/,
};
export function lovlig(kommando: string): string | null {
  const k = kommando.trim().replace(/^wp\s+/, "");
  // deno-lint-ignore no-control-regex
  if (/[\u0000-\u001f\u007f`$\\]/.test(k)) return null;
  const flagg: string[] = [];
  const rest = k.replace(/\s--([a-z_]+)(?:=(?:"([^"]*)"|(\S*)))?/g, (_m, navn, q, u) => {
    flagg.push(navn + "\u0000" + (q ?? u ?? "")); return "";
  }).trim();
  if (/["']|--/.test(rest) || !KOMMANDOER.some((r) => r.test(rest))) return null;
  const navn_sett = flagg.map((f) => f.split("\u0000")[0]);
  if (new Set(navn_sett).size !== navn_sett.length) return null; // samme flagg to ganger: det siste ville vunnet
  const deler: string[] = [];
  for (const f of flagg) {
    const [navn, verdi] = f.split("\u0000");
    if (!FLAGG[navn] || !FLAGG[navn].test(verdi) || /[;&|<>]/.test(verdi) && !navn.startsWith("post_")) return null;
    if (navn === "url") continue;
    deler.push(verdi === "" && navn === "porcelain" ? "--porcelain" : `--${navn}="${verdi}"`);
  }
  const er_ny = rest === "post create";
  if (er_ny && !flagg.includes("post_status\u0000draft")) return null;
  if (er_ny && !flagg.some((f) => f.startsWith("post_title\u0000"))) return null;
  return [rest, ...deler, "--url=oslo.lokmann.no"].join(" ");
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
