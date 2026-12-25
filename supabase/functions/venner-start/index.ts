// Edge-funksjonen «venner-start» (23.12.2026): starter byggejobben for venneappene med en gang noen har bedt om noe. Android og iPhone.
// Ligger her fordi nøkkelen til GitHub (GITHUB_DISPATCH_TOKEN) alt gjør det. Gir ingenting tilbake enn «startet» eller «ikke».
// Bare databasen til vennene (hodet x-venner, en nøkkel fra Vault der) og byggejobbene (GitHubs bevis eller en billett) får svar. Andre får nei før
// noe slås opp hos GitHub, så ingen kan bruke opp kvoten der (Fable 23.12.2026). Nøklene er laget i hver sin Vault, og den andre siden har bare
// SHA-256: venner_start_ok() her og for_tor() hos vennene.
// Flere apper lages samtidig (Tor 23.12.2026): hver kjøring har en «plass» og lager én app, og databasen gir aldri samme app til to.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";
import { antallNye, ledigePlasser, plass, signer, sjekkBillett } from "./plasser.ts";
import { type Kalender, type Kjoring, lesJobber, sisteLiv, type Ting, vurder } from "./stans.ts";
const REPO = "torsparhell/venneapper", WF: Record<string, string> = { android: "venner-claude.yml", ios: "venner-claude-ios.yml" };
const VENNER = "https://tyqpzkyvofvjehxpqbqe.supabase.co", PUB = "sb_publishable_vhH0hhY6U6JJKbpv9Gj22Q_3gOi_1qg";
const sist: Record<string, number> = {};
const ut = (s: unknown, k = 200) => new Response(JSON.stringify({ svar: s }), { status: k, headers: { "Content-Type": "application/json" } });
const gh = (sti: string, init: RequestInit = {}) => fetch(`https://api.github.com/repos/${REPO}/actions/${sti}`, {
  ...init, signal: AbortSignal.timeout(10_000),
  headers: { Authorization: `Bearer ${Deno.env.get("GITHUB_DISPATCH_TOKEN") ?? ""}`, Accept: "application/vnd.github+json", "User-Agent": "venner-start", "X-GitHub-Api-Version": "2022-11-28" },
});
// MacBooken bråker når den bygger. Den tas bare i bruk når kalenderen sikkert sier at Tor ikke er i møte nå, og at ingen møter begynner før
// jobben er ferdig, etter målt tid (mac_minutter i databasen til vennene). Claude på PC-en venter ikke på det: koden tas vare på til Macen er ledig.
// Ellers, og ved tvil, venter ønsket til neste gang databasen spør (hvert tiende minutt). Aldri GitHubs maskiner.
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
async function macLedig(minutter: number): Promise<boolean> {
  try {
    const { data, error } = await db.rpc("venner_mac_ledig", { p_minutter: minutter });
    return !error && data === true;
  } catch { return false; }
}
// Minutter en jobb på Macen tar («test», «arkiv», «signer»). Uten jobb: det neste iPhone-bygget begynner med, og null når det begynner på PC-en.
async function macMinutter(jobb: string | null): Promise<number | null> {
  const n = await forTor("mac", jobb);
  return typeof n === "number" && n > 0 ? n : null;
}
// Rett før hver jobb på Macen spør kjeden på nytt (venner/kjede-ios/mac-ledig.sh). Svaret røper om Tor er i møte, så bare byggejobbene for iPhone
// på main i det private repoet får det. De viser GitHubs eget bevis.
const JWKS = createRemoteJWKSet(new URL("https://token.actions.githubusercontent.com/.well-known/jwks"));
async function fraKjeden(bevis: string): Promise<string | null> { // kjøringen, eller null
  const c = await jwtVerify(bevis, JWKS, { issuer: "https://token.actions.githubusercontent.com", audience: "venner-start" }).then((x) => x.payload).catch(() => null);
  return c && String(c.repository_id) === "1506935444" && c.ref === "refs/heads/main" && ["venner-ios", "venner-claude-ios", "venner-fornye-ios"].some((f) => String(c.workflow_ref ?? "").endsWith(`/.github/workflows/${f}.yml@refs/heads/main`)) ? String(c.run_id) : null;
}
// Jobbene på Macen kjører koden til vennene og får aldri et bevis fra GitHub. De spør med en billett kjøringen har hentet på forhånd (plasser.ts).
const HEMMELIG = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
async function ledigFor(jobb: unknown): Promise<boolean> {
  const n = await macMinutter(["test", "arkiv", "signer"].includes(jobb as string) ? jobb as string : "test").catch(() => null);
  return n !== null && await macLedig(n);
}
async function rpc(navn: string, data: unknown) {
  const r = await fetch(`${VENNER}/rest/v1/rpc/${navn}`, { method: "POST", headers: { apikey: PUB, "Content-Type": "application/json" }, body: JSON.stringify(data), signal: AbortSignal.timeout(10_000) });
  if (!r.ok) throw new Error(`${navn} ${r.status}`);
  return await r.json();
}
// Status, beskjeder og tall fra databasen til vennene. Krever nøkkelen i Vault her, for svaret viser id og byggestatus for alle appene
let nokkel: string | null = null;
async function forTor(hva: string, plattform?: string | null) {
  if (!nokkel) { const { data, error } = await db.rpc("venner_status_nokkel"); if (error || !data) throw new Error("nøkkelen til status mangler"); nokkel = data as string; }
  return await rpc("for_tor", { p_nokkel: nokkel, p_hva: hva, p_plattform: plattform ?? null });
}
type Run = { id: number; status: string; created_at: string; updated_at: string; display_title: string };
async function start(plattform: string): Promise<string> {
  const koe = await forTor("koe", plattform) as { venter: number; i_gang: number; samtidig: number; liten?: boolean };
  if (!(koe.venter > 0)) return "ingenting venter";
  if (Date.now() - (sist[plattform] ?? 0) < 20_000) return "nettopp"; // først her, så et tomt kall aldri stenger for et ekte
  sist[plattform] = Date.now();
  const r = await gh(`workflows/${WF[plattform]}/runs?per_page=30`);
  if (!r.ok) { console.error("GitHub", r.status); return `GitHub svarte ${r.status}`; }
  const aktive = (((await r.json()).workflow_runs ?? []) as Run[]).filter((x) => x.status !== "completed");
  // Sover en byggemaskin midt i et bygg, venter neste jobb på den og fortsetter når den er på igjen. GitHub gir selv opp etter et døgn. Bare
  // en kjøring som er eldre enn det, avbrytes, så noe som er laget eller sendt, ikke lages på nytt.
  const henger = aktive.filter((x) => Date.now() - Date.parse(x.created_at) > 26 * 36e5);
  for (const x of henger) await gh(`runs/${x.id}/cancel`, { method: "POST" }).then((c) => c.body?.cancel());
  if (henger.length) return "avbrøt en kjøring som hang";
  const plasser = ledigePlasser(koe.samtidig, aktive.map((x) => plass(x.display_title))).slice(0, antallNye(koe, aktive.length));
  if (!plasser.length) return "i gang";
  // Svaret er det samme enten Macen er ledig eller ikke: funksjonen er åpen, og forskjellen ville røpet om Tor er i møte
  if (plattform === "ios") { const n = await macMinutter(null); if (n !== null && !(await macLedig(n))) return "mottatt"; }
  for (const p of plasser) {
    const d = await gh(`workflows/${WF[plattform]}/dispatches`, { method: "POST", body: JSON.stringify({ ref: "main", inputs: { plass: String(p), ...(koe.liten === true ? { liten: "ja" } : {}) } }) });
    if (!d.ok) { console.error("start", d.status); return `GitHub svarte ${d.status}`; }
  }
  return plattform === "ios" ? "mottatt" : "startet";
}
// Har et ønske eller en bestilling ikke gitt livstegn på én time, får Tor vite det og hvorfor (stans.ts, venner_stans i databasen). Bare en beskjed.
// Alle kjøringene som går, og de siste som er ferdige for appene det spørres om
async function kjoringer(plattform: string, spurt: number[]): Promise<{ feil?: number; liste: Kjoring[] }> {
  const r = await gh(`workflows/${WF[plattform]}/runs?per_page=30`);
  if (!r.ok) return { feil: r.status, liste: [] };
  const alle = ((await r.json()).workflow_runs ?? []) as Run[];
  return { liste: await Promise.all(alle.filter((x) => x.status !== "completed" || spurt.includes(x.id)).slice(0, 14).map(async (k) => {
    const g = { id: k.id, plattform, aktiv: k.status !== "completed" };
    const j = await gh(`runs/${k.id}/jobs?per_page=100`);
    if (!j.ok) return { ...g, feil: j.status, arbeid: [], smatt: [], ko: [], liv: null };
    const jobber = (await j.json()).jobs ?? [];
    return { ...g, ...lesJobber(jobber), liv: sisteLiv(jobber) };
  })) };
}
async function stans(startet: Record<string, string>) {
  const ting = (await forTor("status")) as Ting[];
  let dommer: unknown[] = [];
  if (ting.length) {
    const spurt = ting.map((t) => t.kjoring).filter((x): x is number => typeof x === "number");
    const svar = await Promise.all(Object.keys(WF).map((p) => kjoringer(p, spurt).catch(() => ({ feil: 504, liste: [] }))));
    const alle = svar.flatMap((x) => x.liste), feil = Object.fromEntries(Object.keys(WF).map((p, i) => [p, svar[i].feil]));
    const k = await db.rpc("venner_kalender");
    const kal: Kalender = !k.error && ["ledig", "mote"].includes(k.data) ? k.data : "svarer_ikke";
    dommer = ting.map((t) => vurder(t, alle, feil[t.plattform], kal, startet[t.plattform] ?? ""));
  }
  const { error } = await db.rpc("venner_stans_oppdater", { p: dommer });
  if (error) throw error;
}
// Står noe fast hos vennene, eller er det for få reserver, legges det i feilloggen (app_feil) én gang, så Claude-chattene til Tor ser det.
// Bare app-id og faste setninger fra databasen til vennene, aldri innhold.
async function beskjeder() {
  for (const b of (await forTor("beskjeder")) as { id: number; tid: string; app: string; tekst: string }[]) {
    if (!Number.isSafeInteger(b.id)) continue;
    const { count, error } = await db.from("app_feil").select("id", { count: "exact", head: true }).eq("app", "Venneapper").eq("detaljer->>venner_id", String(b.id));
    if (error || count) continue;
    // Kalles funksjonen to ganger samtidig, stopper den unike indeksen app_feil_venner_unik den andre (23505). Det er greit.
    const { error: feil } = await db.from("app_feil").insert({ tid: b.tid, app: "Venneapper", plattform: "server", sted: String(b.app).slice(0, 40), melding: String(b.tekst).slice(0, 300), detaljer: { venner_id: b.id }, fra_eier: false });
    if (feil && feil.code !== "23505") console.error("beskjeder", feil.code);
  }
}
// Det som er stoppet akkurat nå, og som Tor må gjøre noe med, blir ett gjøremål per årsak (bare koder, aldri navn eller innhold). Borte når det går igjen.
async function gjoremal() {
  const { error } = await db.rpc("venner_gjoremal_oppdater", { p: await forTor("gjoremal") });
  if (error) throw error;
}
Deno.serve(async (req) => {
  if (req.method !== "POST") return ut("nei", 405);
  const bevis = req.headers.get("x-github-oidc");
  const inn = await req.json().catch(() => ({}));
  if (bevis) {
    const run = await fraKjeden(bevis);
    if (!run) return ut("nei", 403);
    if (inn?.billett === true) return new Response(JSON.stringify({ billett: await signer(HEMMELIG, run, Date.now() + 12 * 36e5) }), { headers: { "Content-Type": "application/json" } });
    return ut(await ledigFor(inn?.jobb) ? "ledig" : "vent");
  }
  if (typeof inn?.billett === "string") { // høyst tolv svar per kjøring, så ingen kan følge med på når Tor er i møte
    const run = await sjekkBillett(HEMMELIG, inn.billett, Date.now());
    if (!run) return ut("nei", 403);
    const { data, error } = await db.rpc("venner_billett_bruk", { p_run: Number(run) });
    return ut(!error && data === true && await ledigFor(inn.jobb) ? "ledig" : "nei");
  }
  const vist = req.headers.get("x-venner") ?? "";
  const { data: ok } = /^[0-9a-f]{64}$/.test(vist) ? await db.rpc("venner_start_ok", { p_nokkel: vist }) : { data: false };
  if (ok !== true) return ut("nei", 403);
  const svar: Record<string, string> = {};
  for (const p of Object.keys(WF)) svar[p] = await start(p).catch(() => "feil");
  await beskjeder().catch(() => console.error("beskjeder"));
  await gjoremal().catch((e) => console.error("gjoremal", (e as { code?: string })?.code ?? (e as Error)?.message));
  await stans(svar).catch((e) => console.error("stans", (e as { code?: string })?.code ?? (e as Error)?.message));
  return ut(svar, Object.values(svar).some((s) => s === "feil" || s.startsWith("GitHub")) ? 502 : 200);
});
