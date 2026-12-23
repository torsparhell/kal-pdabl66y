// Edge-funksjonen «venner-start» (23.12.2026): starter byggejobben for venneappene med en gang noen har bedt om noe. Android og iPhone.
// Ligger her fordi nøkkelen til GitHub (GITHUB_DISPATCH_TOKEN) alt gjør det. Gir ingenting tilbake enn «startet» eller «ikke».
// Åpen uten innlogging med vilje: den gjør bare noe når venneapper-databasen selv sier at noe venter innenfor kvoten, og når ingen
// jobb er i gang. Den som kaller den om igjen, får derfor ikke startet mer enn det som uansett skulle startes.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";
const REPO = "torsparhell/venneapper", WF: Record<string, string> = { android: "venner-claude.yml", ios: "venner-claude-ios.yml" };
const VENNER = "https://tyqpzkyvofvjehxpqbqe.supabase.co", PUB = "sb_publishable_vhH0hhY6U6JJKbpv9Gj22Q_3gOi_1qg";
const sist: Record<string, number> = {};
const ut = (s: unknown, k = 200) => new Response(JSON.stringify({ svar: s }), { status: k, headers: { "Content-Type": "application/json" } });
const gh = (sti: string, init: RequestInit = {}) => fetch(`https://api.github.com/repos/${REPO}/actions/${sti}`, {
  ...init, signal: AbortSignal.timeout(10_000),
  headers: { Authorization: `Bearer ${Deno.env.get("GITHUB_DISPATCH_TOKEN") ?? ""}`, Accept: "application/vnd.github+json", "User-Agent": "venner-start", "X-GitHub-Api-Version": "2022-11-28" },
});
// MacBooken bråker når den bygger. iPhone-bygg startes bare når kalenderen sikkert sier at Tor ikke er i møte.
// Ellers, og ved tvil, venter ønsket til neste gang databasen spør (hvert tiende minutt). Aldri GitHubs maskiner.
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
async function macLedig(minutter: number): Promise<boolean> {
  try {
    const { data, error } = await db.rpc("venner_mac_ledig", { p_minutter: minutter });
    return !error && data === true;
  } catch { return false; }
}
// Rett før hver jobb på Macen spør kjeden på nytt (venner/kjede-ios/mac-ledig.sh). Svaret røper om Tor er i møte, så bare byggejobbene for iPhone
// på main i det private repoet får det. De viser GitHubs eget bevis.
const JWKS = createRemoteJWKSet(new URL("https://token.actions.githubusercontent.com/.well-known/jwks"));
async function fraKjeden(bevis: string): Promise<boolean> {
  const c = await jwtVerify(bevis, JWKS, { issuer: "https://token.actions.githubusercontent.com", audience: "venner-start" }).then((x) => x.payload).catch(() => null);
  return !!c && String(c.repository_id) === "1506935444" && c.ref === "refs/heads/main" && ["venner-ios", "venner-claude-ios", "venner-fornye-ios"].some((f) => String(c.workflow_ref ?? "").endsWith(`/.github/workflows/${f}.yml@refs/heads/main`));
}
async function start(plattform: string): Promise<string> {
  const v = await fetch(`${VENNER}/rest/v1/rpc/bygg_venter`, { method: "POST", headers: { apikey: PUB, "Content-Type": "application/json" }, body: JSON.stringify({ p_plattform: plattform }), signal: AbortSignal.timeout(10_000) });
  if (!v.ok || (await v.json()) !== true) return "ingenting venter";
  if (Date.now() - (sist[plattform] ?? 0) < 20_000) return "nettopp"; // først her, så et tomt kall aldri stenger for et ekte
  sist[plattform] = Date.now();
  const r = await gh(`workflows/${WF[plattform]}/runs?per_page=5`);
  if (!r.ok) { console.error("GitHub", r.status); return `GitHub svarte ${r.status}`; }
  const aktive = (((await r.json()).workflow_runs ?? []) as { id: number; status: string; created_at: string }[]).filter((x) => x.status !== "completed");
  // Slås en egen byggemaskin av midt i et bygg, venter jobben på den i et døgn. Etter tre timer har databasen alt gitt ønsket tilbake til
  // køen, så da avbrytes kjøringen, og ønsket venter til maskinen er på.
  const henger = aktive.filter((x) => Date.now() - Date.parse(x.created_at) > 3.2 * 36e5);
  for (const x of henger) await gh(`runs/${x.id}/cancel`, { method: "POST" }).then((c) => c.body?.cancel());
  if (henger.length) return "avbrøt en kjøring som hang";
  if (aktive.length) return "i gang";
  // Svaret er det samme enten Macen er ledig eller ikke: funksjonen er åpen, og forskjellen ville røpet om Tor er i møte
  if (plattform === "ios" && !(await macLedig(90))) return "mottatt";
  const d = await gh(`workflows/${WF[plattform]}/dispatches`, { method: "POST", body: JSON.stringify({ ref: "main" }) });
  if (!d.ok) { console.error("start", d.status); return `GitHub svarte ${d.status}`; }
  return plattform === "ios" ? "mottatt" : "startet";
}
// Står noe fast hos vennene, eller er det for få reserver, legges det i feilloggen (app_feil) én gang, så Claude-chattene til Tor ser det.
// Bare app-id og faste setninger fra databasen til vennene, aldri innhold.
async function beskjeder() {
  const r = await fetch(`${VENNER}/rest/v1/rpc/tor_beskjeder`, { method: "POST", headers: { apikey: PUB, "Content-Type": "application/json" }, body: "{}", signal: AbortSignal.timeout(10_000) });
  if (!r.ok) return;
  for (const b of (await r.json()) as { id: number; tid: string; app: string; tekst: string }[]) {
    if (!Number.isSafeInteger(b.id)) continue;
    const { count, error } = await db.from("app_feil").select("id", { count: "exact", head: true }).eq("app", "Venneapper").eq("detaljer->>venner_id", String(b.id));
    if (error || count) continue;
    await db.from("app_feil").insert({ tid: b.tid, app: "Venneapper", plattform: "server", sted: String(b.app).slice(0, 40), melding: String(b.tekst).slice(0, 300), detaljer: { venner_id: b.id }, fra_eier: false });
  }
}
Deno.serve(async (req) => {
  if (req.method !== "POST") return ut("nei", 405);
  const bevis = req.headers.get("x-github-oidc");
  if (bevis) return await fraKjeden(bevis) ? ut(await macLedig(40) ? "ledig" : "vent") : ut("nei", 403);
  const svar: Record<string, string> = {};
  for (const p of Object.keys(WF)) svar[p] = await start(p).catch(() => "feil");
  await beskjeder().catch(() => console.error("beskjeder"));
  return ut(svar, Object.values(svar).some((s) => s === "feil" || s.startsWith("GitHub")) ? 502 : 200);
});
