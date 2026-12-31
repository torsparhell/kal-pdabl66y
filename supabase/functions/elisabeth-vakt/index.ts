// Edge-funksjonen «elisabeth-vakt» (Tor 15.12.2026: «vi må sjekke oftere at ingenting har hengt seg eller blitt glemt
// og at builds faktisk kommer»). Kalles av pg_cron hvert 10. minutt. Bruker ingen Claude-kvote.
//
// Står et ønske fra Elisabeth i kø (status ny) i over 20 minutter uten at byggejobben kjører, startes byggejobben.
// Byggejobben bygger også kode som ligger usluppet på main, så et appbygg som feilet blir tatt på nytt den veien.
// Høyst 3 starter per byggejobb per 6 timer, og høyst én per 12 timer etter 6 starter uten at køen er blitt tom.
// 22.12.2026 (ti stopp på rad uten at noen så det i 13 timer):
//  - Stoppet bare leveringen (jobben «publiser»), kjøres bare den på nytt – den ferdige endringen bygges ikke om igjen.
//  - Står det fast etter 3 forsøk, startes «feilmeldinger» med en gang (Claude leser loggen og retter kjeden), ikke først neste morgen.
//  - Står det fortsatt fast tre timer etter det, meldes det som en sak (se 31.12.2026). Køen tømmes: alt nullstilles.
// 23.12.2026: er nødbremsen på (30 kjøringer på et døgn, vaner_oppsett «bygg:grense»), startes ingen nye før neste morgen. Det telles ikke som et
// forsøk og gir ingen varsler. En ferdig endring leveres likevel. Ønsker som ble fanget etter at hun fikk svar, får én fast setning (siFra).
// 23.12.2026 om kvelden: et stopp på kvoten til Claude, innloggingen dit eller nettet teller ikke som et forsøk (stegene «Utenfra: …» i byggejobbene). Da prøves
// det igjen hver time, og det meldes som en sak: med en gang når innloggingen er stengt, ellers etter tre timer.
// 31.12.2026: aldri varsler til Tor. Det vakta ikke ordner selv, blir en sak (elisabeth_vakt_sak → app_feil), som Claude leser hver morgen. Databasedelen
// (elisabeth_vakt_kjor, samme cron) ser etter bestillinger som står, også uten lenke. Her: tomme skall sjekkes mot GitHub (_felles/skall.ts), og
// lenker som ikke er kommet fram, sendes (sendManglendeLenker), og skallet får navnet hun valgte (seEtterNavn).
// Sender ellers aldri meldinger til henne.
// Leser bare tall, aldri hennes tekst (elisabeth_vakt_data). Nøkkelen er den samme som brev-vakt bruker (vault brev_push_cron).
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
import { bremsen, siFra } from "../_felles/bygg.ts";
import { aktivtRepo, EIER, GAMMELT } from "../_felles/repo.ts";
import { forsteLevering, sendManglendeLenker } from "../_felles/agent.ts";
import { lastApper } from "../_felles/apper.ts";
import { seEtterInnhold, seEtterNavn, seEtterSkall } from "../_felles/skall.ts";

let repo = GAMMELT; // settes for hver runde av bryteren (_felles/repo.ts)
const JOBBER: [string, string][] = [["vaner", "vaner-claude.yml"], ["trening", "trening-claude.yml"]];
const MAKS = 3, VINDU_MS = 6 * 3600e3;
type Kjoring = { id: number; status: string; conclusion: string | null; run_attempt: number; created_at?: string; updated_at?: string };
type Jobb = { name: string; conclusion: string | null; steps?: { name: string; conclusion: string | null }[] };

/** En sak Claude må se på (null = løst). Bare teknisk tekst. Gir false når den ikke ble lagret, så den prøves igjen neste runde. */
async function sak(wf: string, slag: string, melding: string | null): Promise<boolean> {
  const { error } = await db.rpc("elisabeth_vakt_sak", { p_sak: `bygg:${wf}:${slag}`, p_melding: melding });
  if (error) console.error("sak", error.code);
  return !error;
}

async function gh(sti: string, init: RequestInit = {}) {
  const t = Deno.env.get("GITHUB_DISPATCH_TOKEN");
  if (!t) throw new Error("GITHUB_DISPATCH_TOKEN mangler");
  return await fetch(`https://api.github.com/repos/${EIER}/${repo}/${sti}`, {
    ...init,
    headers: { Authorization: `Bearer ${t}`, Accept: "application/vnd.github+json", "User-Agent": "elisabeth-vakt", "X-GitHub-Api-Version": "2022-11-28", ...(init.headers ?? {}) },
    signal: AbortSignal.timeout(10_000),
  });
}

/**
 * GitHub svarer ikke, eller nøkkelen er utløpt: da kan ingenting startes. Før sto det bare i serverloggen, og ønsket ble liggende
 * uten at noen visste det. Etter tre timer blir det en sak, som når noe står fast (22.12.2026).
 */
async function meldGithubFeil(logg: Record<string, unknown>, wf: string, hva: string, naa: number, slag = "github_feil") {
  console.error("GitHub", wf, hva);
  // Egen klokke for startene: svarer GitHub på lesing, men nekter å starte, skal det fortsatt meldes.
  logg[`${wf}:${slag}`] ??= naa;
  if (logg[`${wf}:varslet`] || naa - Number(logg[`${wf}:${slag}`]) < 3 * 3600e3) return;
  if (await sak(wf, "github", `Et ønske venter, men GitHub tar ikke imot start av ${wf} (${hva.slice(0, 80)}). Er GITHUB_DISPATCH_TOKEN i Supabase utløpt?`)) logg[`${wf}:varslet`] = naa;
}

Deno.serve(async (req) => {
  const nokkel = (req.headers.get("x-brev-push") ?? "").trim();
  const { data, error } = await db.rpc("elisabeth_vakt_data", { p_nokkel: nokkel });
  if (error) return new Response("nei", { status: 401 });
  repo = await aktivtRepo(db);
  let logg: Record<string, unknown> = {};
  try { logg = JSON.parse(String(data.logg ?? "{}")); } catch { logg = {}; }
  const linjer: string[] = [];
  const gjort: string[] = [];
  const naa = Date.now();
  const { venter } = await bremsen(db);
  // Skallene og lenkene først. Svikter det, går resten av vakta som før.
  try { gjort.push(...await seEtterSkall(db, gh, logg)); } catch (e) { console.error("skall", e instanceof Error ? e.message : "ukjent"); }
  try { gjort.push(...(await sendManglendeLenker(db)).map((a) => `${a}: lenke`)); } catch (e) { console.error("lenker", e instanceof Error ? e.message : "ukjent"); }
  try { gjort.push(...await seEtterInnhold(db, gh, (await lastApper(db, null)).nye, (uid, app, k) => forsteLevering(db, uid, app, k))); } catch (e) { console.error("innhold", e instanceof Error ? e.message : "ukjent"); }
  try { gjort.push(...await seEtterNavn(db, gh, (await lastApper(db, null)).nye)); } catch (e) { console.error("navn", e instanceof Error ? e.message : "ukjent"); }
  for (const [app, wf] of JOBBER) {
    const iKo = Number(data[app] ?? 0);
    if (!iKo) for (const s of ["github", "utenfra", "fast"]) if (logg[`${wf}:varslet`] || logg[`${wf}:varslet_utenfra`]) await sak(wf, s, null);
    if (!iKo) { for (const k of Object.keys(logg)) if (k === wf || k.startsWith(`${wf}:`)) delete logg[k]; continue; }
    let slag = "github_feil";
    try {
      const r = await gh(`actions/workflows/${wf}/runs?per_page=3`);
      if (!r.ok) { await meldGithubFeil(logg, wf, `runs ${r.status}`, naa); continue; }
      delete logg[`${wf}:github_feil`]; // GitHub svarer igjen, også når ingenting skal startes nå (ellers falsk alarm tre timer senere)
      slag = "start_feil";
      if (venter) delete logg[`${wf}:start_feil`];
      const runs = ((await r.json()).workflow_runs ?? []) as Kjoring[];
      const iGang = runs.filter((x) => x.status !== "completed");
      if (iGang.length) {
        // Slås PC-en av etter at jobben er sendt dit, venter den i et døgn (22.12.2026). Etter 150 minutter i kø avbrytes den, og
        // neste runde starter på nytt – da velges GitHub når PC-en er av.
        for (const x of iGang) {
          const jr = await gh(`actions/runs/${x.id}/jobs`);
          const jobber = jr.ok ? (((await jr.json()).jobs ?? []) as { status: string; created_at: string }[]) : [];
          if (jobber.some((j) => j.status === "queued" && naa - Date.parse(j.created_at) > 150 * 60_000)) {
            const av = await gh(`actions/runs/${x.id}/cancel`, { method: "POST" });
            gjort.push(`${wf} (avbrøt kø)`); if (!av.ok) console.error("avbryt", wf, av.status);
          }
        }
        delete logg[`${wf}:start_feil`];
        continue; // kjører eller står i kø
      }
      let forsok = ((logg[wf] as number[]) ?? []).filter((t) => naa - t < VINDU_MS);
      let totalt = Number(logg[`${wf}:totalt`] ?? 0);
      const siste = runs[0];
      let jobber: Jobb[] = [];
      if (siste?.conclusion === "failure") {
        const jr = await gh(`actions/runs/${siste.id}/jobs`);
        jobber = jr.ok ? (((await jr.json()).jobs ?? []) as Jobb[]) : [];
      }
      const utenfra = jobber.flatMap((j) => j.steps ?? []).find((x) => x.conclusion === "failure" && x.name.startsWith("Utenfra: "))?.name;
      if (utenfra) {
        logg[`${wf}:utenfra`] ??= naa;
        // Vaktas egen start av denne kjøringen trekkes fra én gang. Startet hun den selv, er det ingenting å trekke fra.
        const startet = Date.parse(siste.created_at ?? ""), min = forsok.find((t) => Math.abs(t - startet) < 5 * 60_000);
        if (min && logg[`${wf}:fratrukket`] !== siste.id) { forsok = forsok.filter((t) => t !== min); totalt = Math.max(0, totalt - 1); logg[wf] = forsok; logg[`${wf}:totalt`] = totalt; }
        logg[`${wf}:fratrukket`] = siste.id;
        const inne = utenfra.includes("innloggingen");
        if (!logg[`${wf}:varslet_utenfra`] && (inne || naa - Number(logg[`${wf}:utenfra`]) > 3 * 3600e3)) {
          if (await sak(wf, "utenfra", inne ? `Et ønske venter, for Claude slipper ikke ${wf} inn. CLAUDE_CODE_OAUTH_TOKEN i GitHub Secrets må fornyes.` : `Et ønske har ventet i over tre timer på kvoten til Claude eller på nettet (${wf}). Det prøves igjen hver time av seg selv.`)) logg[`${wf}:varslet_utenfra`] = naa;
        }
        // Er endringen ferdig og bare leveringen stoppet, prøves den igjen med en gang (under). Ellers går det en time.
        const bareLevering = siste.run_attempt === 1 && jobber.some((x) => /(^| \/ )claude$/.test(x.name) && x.conclusion === "success");
        if (!bareLevering && naa - Date.parse(siste.updated_at ?? "") < 3600e3) continue;
      } else { if (logg[`${wf}:varslet_utenfra`]) await sak(wf, "utenfra", null); delete logg[`${wf}:utenfra`]; delete logg[`${wf}:varslet_utenfra`]; }
      const sist = forsok.length ? Math.max(...forsok) : Number(logg[`${wf}:sist`] ?? 0);
      if (forsok.length >= MAKS || (totalt >= 6 && naa - sist < 12 * 3600e3)) {
        if (!logg[`${wf}:ga_opp`]) {
          logg[`${wf}:ga_opp`] = naa;
          const kl = new Intl.DateTimeFormat("nb-NO", { timeZone: "Europe/Oslo", day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" }).format(new Date());
          linjer.push(`VAKT ${kl}: ${iKo} ønske(r) for ${app} står fast etter ${MAKS} automatiske starter av ${wf} på 6 timer. ${repo === GAMMELT ? "Claude er satt på saken (jobben «feilmeldinger»)." : "Se byggekjeden i elisabeth-apper."}`);
          // Jobben «feilmeldinger» ligger i det gamle repoet og når ikke det private. Der blir det en sak med en gang (under).
          if (repo === GAMMELT) {
            const h = await gh("actions/workflows/planlagt-claude.yml/dispatches", { method: "POST", body: JSON.stringify({ ref: "main", inputs: { jobb: "feilmeldinger" } }), headers: { "content-type": "application/json" } });
            if (!h.ok) console.error("feilmeldinger", h.status, await h.text());
          }
        } else if (!logg[`${wf}:varslet`] && naa - Number(logg[`${wf}:ga_opp`]) > (repo === GAMMELT ? 3 * 3600e3 : 0)) {
          if (await sak(wf, "fast", `Et ønske for ${app} står fast etter ${MAKS} starter av ${wf}, og den automatiske rettingen har ikke løst det.`)) logg[`${wf}:varslet`] = naa;
        }
        logg[wf] = forsok; continue;
      }
      // Var endringen ferdig og bare leveringen feilet? Da kjøres bare «publiser» på nytt (én gang per kjøring).
      if (siste?.conclusion === "failure" && siste.run_attempt === 1) {
        const ok = (n: string, c: string) => jobber.some((x) => (x.name === n || x.name.endsWith(` / ${n}`)) && x.conclusion === c);
        if (ok("claude", "success") && ok("publiser", "failure")) {
          const p = await gh(`actions/runs/${siste.id}/rerun-failed-jobs`, { method: "POST" });
          if (p.ok) { logg[wf] = [...forsok, naa]; logg[`${wf}:totalt`] = totalt + 1; logg[`${wf}:sist`] = naa; gjort.push(`${wf} (bare levering)`); continue; }
          console.error("rerun", wf, p.status, await p.text());
        }
      }
      if (venter) { gjort.push(`${wf} (pause til neste morgen)`); await siFra(db, app); continue; }
      const d = await gh(`actions/workflows/${wf}/dispatches`, { method: "POST", body: JSON.stringify({ ref: "main" }), headers: { "content-type": "application/json" } });
      if (!d.ok) { await meldGithubFeil(logg, wf, `dispatch ${d.status}`, naa, slag); continue; }
      delete logg[`${wf}:start_feil`];
      logg[wf] = [...forsok, naa]; logg[`${wf}:totalt`] = totalt + 1; logg[`${wf}:sist`] = naa;
      gjort.push(wf);
    } catch (e) { await meldGithubFeil(logg, wf, e instanceof Error ? e.message : "ukjent feil", naa, slag); }
  }
  const { error: e2 } = await db.rpc("elisabeth_vakt_lagre", { p_nokkel: nokkel, p_logg: logg, p_linje: linjer.join("\n") });
  if (e2) console.error("lagre", e2);
  return new Response(JSON.stringify({ ok: true, startet: gjort }), { headers: { "content-type": "application/json" } });
});
