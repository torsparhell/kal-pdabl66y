// Edge-funksjonen «venner-start» (23.12.2026): starter byggejobben for venneappene med en gang noen har bedt om noe.
// Ligger her fordi nøkkelen til GitHub (GITHUB_DISPATCH_TOKEN) alt gjør det. Leser ingenting herfra og gir ingenting tilbake.
// Åpen uten innlogging med vilje: den gjør bare noe når venneapper-databasen selv sier at noe venter innenfor kvoten, og når ingen
// jobb er i gang. Den som kaller den om igjen, får derfor ikke startet mer enn det som uansett skulle startes.
const REPO = "torsparhell/venneapper", WF = "venner-claude.yml";
const VENNER = "https://tyqpzkyvofvjehxpqbqe.supabase.co", PUB = "sb_publishable_vhH0hhY6U6JJKbpv9Gj22Q_3gOi_1qg";
let sist = 0;
const ut = (s: string, k = 200) => new Response(JSON.stringify({ svar: s }), { status: k, headers: { "Content-Type": "application/json" } });
const HODE = { Authorization: `Bearer ${Deno.env.get("GITHUB_DISPATCH_TOKEN") ?? ""}`, Accept: "application/vnd.github+json", "User-Agent": "venner-start", "X-GitHub-Api-Version": "2022-11-28" };
const gh = (sti: string, init: RequestInit = {}) => fetch(`https://api.github.com/repos/${REPO}/actions/workflows/${WF}/${sti}`, {
  ...init, signal: AbortSignal.timeout(10_000),
  headers: HODE,
});
Deno.serve(async (req) => {
  if (req.method !== "POST") return ut("nei", 405);
  try {
    const v = await fetch(`${VENNER}/rest/v1/rpc/bygg_venter`, { method: "POST", headers: { apikey: PUB, "Content-Type": "application/json" }, body: "{}", signal: AbortSignal.timeout(10_000) });
    if (!v.ok || (await v.json()) !== true) return ut("ingenting venter");
    if (Date.now() - sist < 20_000) return ut("nettopp"); // først her, så et tomt kall aldri stenger for et ekte
    sist = Date.now();
    const r = await gh("runs?per_page=5");
    if (!r.ok) { console.error("GitHub", r.status); return ut(`GitHub svarte ${r.status}`, 502); }
    const aktive = (((await r.json()).workflow_runs ?? []) as { id: number; status: string; created_at: string }[]).filter((x) => x.status !== "completed");
    // Slås PC-en av midt i et bygg, venter jobben på den i et døgn. Etter tre timer har databasen alt gitt ønsket tilbake til køen, så da
    // avbrytes kjøringen. Den neste velger GitHub når PC-en er av.
    const henger = aktive.filter((x) => Date.now() - Date.parse(x.created_at) > 3.2 * 36e5);
    for (const x of henger) await fetch(`https://api.github.com/repos/${REPO}/actions/runs/${x.id}/cancel`, { method: "POST", signal: AbortSignal.timeout(10_000), headers: HODE }).then((c) => c.body?.cancel());
    if (henger.length) return ut("avbrøt en kjøring som hang");
    if (aktive.length) return ut("i gang");
    const d = await gh("dispatches", { method: "POST", body: JSON.stringify({ ref: "main" }) });
    if (!d.ok) { console.error("start", d.status); return ut(`GitHub svarte ${d.status}`, 502); }
    return ut("startet");
  } catch { return ut("feil", 500); }
});
