// Edge-funksjonen «wp-kjor» (Tor 20.12.2026: mandagssjekken av oslo.lokmann.no går på API-kreditten).
// Kjøringen «nettside» (planlagt-claude.py) får WP-CLI på oslo.lokmann.no gjennom denne: den starter workflowen wp.yml
// i det private repoet torsparhell/lokmann og henter svaret fra jobbloggen. Bare lesing og utkast er lov – aldri publisering,
// sletting, skall eller andre nettsteder i multisiten. Krever nøkkelen claude_proxy_nokkel (x-planlagt).
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const REPO = "torsparhell/lokmann"; // het lekmann en kort stund 7.12.2026
const LOV = [
  /^post list\b/, /^post get \d+\b/, /^post meta (get|list) \d+\b/, /^post term list \d+\b/,
  /^post create\b.*--post_status=draft\b/, /^media list\b/, /^option get (blogname|blogdescription|home|siteurl)\b/,
];
const FORBUDT = /(\bdelete\b|\bsh:|[;&|`$<>]|--url=(?!oslo\.lokmann\.no\b))/;
// Lesing kan filtrere på --post_status=publish; et nytt innlegg skal bare være utkast.
const UTKAST_BRUDD = /^post create\b.*--post_status=(?!draft\b)/;

const gh = (sti: string, init: RequestInit = {}) => fetch(`https://api.github.com/repos/${REPO}${sti}`, {
  ...init,
  headers: { Authorization: `Bearer ${Deno.env.get("GITHUB_DISPATCH_TOKEN")}`, Accept: "application/vnd.github+json",
    "User-Agent": "wp-kjor", "X-GitHub-Api-Version": "2022-11-28", ...(init.headers ?? {}) },
  signal: AbortSignal.timeout(15000),
});
const svar = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });

Deno.serve(async (req) => {
  const { data: ok } = await db.rpc("claude_proxy_sjekk", { p_nokkel: (req.headers.get("x-planlagt") ?? "").trim() });
  if (ok !== true) return svar({ feil: "nei" }, 401);
  const b = await req.json().catch(() => ({}));

  if (typeof b.kommando === "string") {
    const k = b.kommando.trim().replace(/^wp\s+/, "");
    // Tekst i anførselstegn (innhold og tittel på utkast) kan ha ; og |, men aldri $, ` eller \ (de ville kjørt på serveren).
    if (!LOV.some((r) => r.test(k)) || UTKAST_BRUDD.test(k) || /[`$\\]/.test(k) || (k.match(/"/g) ?? []).length % 2 !== 0 ||
        FORBUDT.test(k.replace(/--post_(content|title|excerpt)="[^"]*"/g, ""))) {
      return svar({ feil: "Kommandoen er ikke lov her. Lov: post list/get, post meta/term, media list, option get, og post create med --post_status=draft. Bare oslo.lokmann.no." }, 400);
    }
    const kommando = k.includes("--url=") ? k : `${k} --url=oslo.lokmann.no`;
    const startet = new Date().toISOString();
    const r = await gh("/actions/workflows/wp.yml/dispatches", { method: "POST", body: JSON.stringify({ ref: "main", inputs: { kommando } }) });
    if (!r.ok) return svar({ feil: `GitHub ${r.status}: ${(await r.text()).slice(0, 200)}` }, 502);
    return svar({ startet, kommando });
  }

  if (typeof b.svar_siden === "string") {
    const siden = new Date(new Date(b.svar_siden).getTime() - 30000).toISOString();
    const runs = await (await gh(`/actions/workflows/wp.yml/runs?event=workflow_dispatch&per_page=5&created=>=${siden}`)).json();
    const run = (runs.workflow_runs ?? []).sort((a: any, c: any) => a.created_at.localeCompare(c.created_at))[0]; // deno-lint-ignore no-explicit-any
    if (!run) return svar({ ferdig: false, status: "ikke startet ennå" });
    if (run.status !== "completed") return svar({ ferdig: false, status: run.status });
    const jobs = await (await gh(`/actions/runs/${run.id}/jobs`)).json();
    const job = jobs.jobs?.[0];
    if (!job) return svar({ ferdig: true, svar: null, feil: "fant ingen jobb" });
    const logg = await (await gh(`/actions/jobs/${job.id}/logs`)).text();
    const linjer = logg.split("\n").map((l) => l.replace(/^\S+Z /, ""));
    const a = linjer.findIndex((l) => l.includes("----- SVAR -----"));
    const s = linjer.findIndex((l, i) => i > a && l.includes("----- SLUTT -----"));
    const tekst = a >= 0 ? linjer.slice(a + 1, s > a ? s : undefined).join("\n") : null;
    return svar({ ferdig: true, konklusjon: run.conclusion, svar: tekst?.slice(0, 20000) ?? null });
  }
  return svar({ feil: "ukjent forespørsel" }, 400);
});
