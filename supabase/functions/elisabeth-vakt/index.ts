// Edge-funksjonen «elisabeth-vakt» (Tor 15.12.2026: «vi må sjekke oftere at ingenting har hengt seg eller blitt glemt
// og at builds faktisk kommer»). Kalles av pg_cron hvert 10. minutt. Bruker ingen Claude-kvote.
//
// Står et ønske fra Elisabeth i kø (status ny) i over 20 minutter uten at byggejobben kjører, startes byggejobben.
// Byggejobben bygger også kode som ligger usluppet på main, så et appbygg som feilet blir tatt på nytt den veien.
// Høyst 3 starter per byggejobb per 6 timer. Deretter én linje i ctx p-elisabeth-trening, og morgensjekken
// («Nye feilmeldinger i appene», config instruks-elisabeth) tar resten. Sender aldri meldinger til henne.
// Leser bare tall, aldri hennes tekst (elisabeth_vakt_data). Nøkkelen er den samme som brev-vakt bruker (vault brev_push_cron).
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const REPO = "torsparhell/kal-pdabl66y";
const JOBBER: [string, string][] = [["vaner", "vaner-claude.yml"], ["trening", "trening-claude.yml"]];
const MAKS = 3, VINDU_MS = 6 * 3600e3;

async function gh(sti: string, init: RequestInit = {}) {
  const t = Deno.env.get("GITHUB_DISPATCH_TOKEN");
  if (!t) throw new Error("GITHUB_DISPATCH_TOKEN mangler");
  return await fetch(`https://api.github.com/repos/${REPO}/${sti}`, {
    ...init,
    headers: { Authorization: `Bearer ${t}`, Accept: "application/vnd.github+json", "User-Agent": "elisabeth-vakt", "X-GitHub-Api-Version": "2022-11-28", ...(init.headers ?? {}) },
    signal: AbortSignal.timeout(10_000),
  });
}

Deno.serve(async (req) => {
  const nokkel = (req.headers.get("x-brev-push") ?? "").trim();
  const { data, error } = await db.rpc("elisabeth_vakt_data", { p_nokkel: nokkel });
  if (error) return new Response("nei", { status: 401 });
  let logg: Record<string, unknown> = {};
  try { logg = JSON.parse(String(data.logg ?? "{}")); } catch { logg = {}; }
  const linjer: string[] = [];
  const gjort: string[] = [];
  const naa = Date.now();
  for (const [app, wf] of JOBBER) {
    const iKo = Number(data[app] ?? 0);
    if (!iKo) { delete logg[wf]; delete logg[`${wf}:ga_opp`]; continue; }
    try {
      const r = await gh(`actions/workflows/${wf}/runs?per_page=3`);
      if (!r.ok) { console.error("runs", wf, r.status); continue; }
      const runs = ((await r.json()).workflow_runs ?? []) as { status: string }[];
      if (runs.some((x) => x.status !== "completed")) continue; // kjører eller står i kø hos GitHub
      const forsok = ((logg[wf] as number[]) ?? []).filter((t) => naa - t < VINDU_MS);
      if (forsok.length >= MAKS) {
        if (!logg[`${wf}:ga_opp`]) {
          logg[`${wf}:ga_opp`] = naa;
          const kl = new Intl.DateTimeFormat("nb-NO", { timeZone: "Europe/Oslo", day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" }).format(new Date());
          linjer.push(`VAKT ${kl}: ${iKo} ønske(r) for ${app} står fast etter ${MAKS} automatiske starter av ${wf} på 6 timer. Morgensjekken må se på BYGGFEIL-linjene.`);
        }
        logg[wf] = forsok; continue;
      }
      const d = await gh(`actions/workflows/${wf}/dispatches`, { method: "POST", body: JSON.stringify({ ref: "main" }), headers: { "content-type": "application/json" } });
      if (!d.ok) { console.error("dispatch", wf, d.status, await d.text()); continue; }
      logg[wf] = [...forsok, naa];
      gjort.push(wf);
    } catch (e) { console.error(wf, e); }
  }
  const { error: e2 } = await db.rpc("elisabeth_vakt_lagre", { p_nokkel: nokkel, p_logg: logg, p_linje: linjer.join("\n") });
  if (e2) console.error("lagre", e2);
  return new Response(JSON.stringify({ ok: true, startet: gjort }), { headers: { "content-type": "application/json" } });
});
