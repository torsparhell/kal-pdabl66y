// Edge-funksjonen «hjem-ute» (Tor 29.12.2026): det veggen i Hjemme trenger utenfra. Bare lesing.
// Inn { hva: "tog" }       Ut { dag: Togdag | null, gaa, fra, til, avganger, anbefalt? }   togtider fra Entur
// Inn { hva: "strompris" } Ut { priser: [{ tid, ore }] }                                    spotpris fra hvakosterstrommen.no
// Bare Tor (is_owner()), verify_jwt = true. Avtalene leses med hans egen innlogging og sendes aldri videre: Entur får bare stasjonene og klokka.
import { createClient } from "npm:@supabase/supabase-js@2";
import { avganger, type Avtale, osloDato, priser, type Reise, togdag } from "./ute.ts";

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const svar = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const KLIENT = { "ET-Client-Name": "sparhell-hjemme" };
const hent = (url: string, o: RequestInit = {}) => fetch(url, { ...o, signal: AbortSignal.timeout(12000) });

const stasjoner = new Map<string, string>();
async function stasjon(navn: string): Promise<string> {
  const f = stasjoner.get(navn);
  if (f) return f;
  const r = await hent(`https://api.entur.io/geocoder/v1/autocomplete?${new URLSearchParams({ text: navn, layers: "venue", size: "5", lang: "no" })}`, { headers: KLIENT });
  if (!r.ok) throw new Error(`Entur svarte ${r.status}`);
  // deno-lint-ignore no-explicit-any
  const l = ((await r.json()).features ?? []) as any[], tog = l.find((x) => (x.properties?.category ?? []).includes("railStation")) ?? l[0], id = tog?.properties?.id;
  if (!/^NSR:StopPlace:\d+$/.test(id ?? "")) throw new Error(`Fant ikke stasjonen ${navn}`);
  stasjoner.set(navn, id);
  return id;
}
const SPOR = `query($fra: String!, $til: String!, $tid: DateTime, $framme: Boolean, $n: Int) {
  trip(from: { place: $fra }, to: { place: $til }, dateTime: $tid, arriveBy: $framme, numTripPatterns: $n, modes: { transportModes: [{ transportMode: rail }] }) {
    tripPatterns { expectedEndTime legs { mode aimedStartTime expectedStartTime line { publicCode } fromEstimatedCall { cancellation } } } } }`;
async function reise(fra: string, til: string, tid: number, framme: boolean, n: number) {
  const r = await hent("https://api.entur.io/journey-planner/v3/graphql", { method: "POST", headers: { ...KLIENT, "Content-Type": "application/json" }, body: JSON.stringify({ query: SPOR, variables: { fra, til, tid: new Date(tid).toISOString(), framme, n } }) });
  const d = await r.json().catch(() => ({}));
  if (!r.ok || d.errors) throw new Error(`Entur svarte ${r.status}${d.errors ? `: ${String(d.errors[0]?.message).slice(0, 160)}` : ""}`);
  return avganger(d);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false } });
    if ((await bruker.rpc("is_owner")).data !== true) return svar(403, { feil: "Ingen tilgang" });
    const { hva } = await req.json().catch(() => ({})), naa = Date.now();
    if (hva === "strompris") {
      const dag = async (ms: number) => {
        const d = osloDato(ms), r = await hent(`https://www.hvakosterstrommen.no/api/v1/prices/${d.slice(0, 4)}/${d.slice(5)}_NO1.json`);
        // Morgendagen finnes ikke før utpå ettermiddagen
        if (r.status === 404) return [];
        if (!r.ok) throw new Error(`Strømprisen svarte ${r.status}`);
        return await r.json();
      };
      const [a, b] = await Promise.all([dag(naa), dag(naa + 24 * 3600000)]);
      return svar(200, { priser: priser([...a, ...b]) });
    }
    if (hva === "tog") {
      const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
      const r = (await db.from("hjem_server").select("data").eq("id", "reise").maybeSingle()).data?.data as Reise | undefined;
      if (!r) return svar(200, { mangler: true });
      const l = await bruker.from("kalender_kjente").select("tittel,kalender_navn,start_tekst,slettet").in("kalender_navn", r.regler.map((x) => x.kalender)).gte("start_tid", new Date(naa - 26 * 3600000).toISOString()).lt("start_tid", new Date(naa + 50 * 3600000).toISOString()).limit(200);
      if (l.error) throw new Error("Fikk ikke lest kalenderen");
      const dag = togdag(l.data as Avtale[], r, naa), [fra, til] = await Promise.all([stasjon(r.fra), stasjon(r.til)]);
      const [av, best] = await Promise.all([reise(fra, til, naa, false, 6), dag?.start ? reise(fra, til, dag.start - r.fram * 60000, true, 3) : Promise.resolve([])]);
      // Det siste toget som er framme i tide og går
      const anbefalt = best.filter((x) => !x.innstilt && x.avgang > naa).at(-1);
      return svar(200, { dag, gaa: r.gaa, fra: r.fra.replace(/ stasjon$/, ""), til: r.til, avganger: av.filter((x) => x.avgang > naa), ...(anbefalt ? { anbefalt } : {}) });
    }
    return svar(400, { feil: "Ukjent" });
  } catch (e) { return svar(502, { feil: (e as Error).message.slice(0, 200) }); }
});
