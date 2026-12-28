// Edge-funksjonen «hjem-regi» (Tor 28.12.2026): Claude som regissør for Smartflisa. Får lista over kort veggen kan vise, og svarer
// med rekkefølge, tidsrom og én grunn per kort. Kan aldri finne på kort eller tall (hjem-rn/smart/regi/regi.ts).
// Kalles av databasen til klokkeslettene han har valgt (hjem_regi_tikk, engangsbillett i x-hjem-push, { kjoring: id }),
// eller av appen når han trykker «Tenk på nytt nå» (innlogget, {}).
// Lista ligger i raden smart.kort, vasket av veggen, og vaskes en gang til her. Aldri e-post, beløp eller noe om Elisabeth.
// Svaret lagres i raden smart.regi av hjem_ki_ferdig. Går noe galt, lagres ingenting: da gjelder reglene på veggen.
// verify_jwt = false: databasen har ingen innlogging. Uten gyldig billett eller Tors innlogging: 403.
import { createClient } from "npm:@supabase/supabase-js@2";
import { Avvist, HAIKU, spor, type Valg } from "../_hjemki/ki.ts";
import { type Bestilling, kanSendes, lesPlan, melding, type Plan, SYSTEM, vask, vaskDagen, VERKTOY } from "../regi/regi.ts";

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const svar = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
/** Eldre lister enn dette sier ikke noe om dagen lenger */
const FERSK = 26 * 3600000;

// deno-lint-ignore no-explicit-any
export function bestillingen(meldt: any, naa: number): Bestilling | null {
  if (!meldt || typeof meldt.tid !== "number" || naa - meldt.tid > FERSK) return null;
  const kort = vask(meldt.kort);
  if (kort.length < 2) return null;
  const d = new Date(naa).toLocaleString("nb-NO", { timeZone: "Europe/Oslo", weekday: "long", hour: "2-digit", minute: "2-digit", hour12: false }), kl = /(\d\d)[:.](\d\d)/.exec(d);
  // Dagen og klokka er serverens. Vakta er den veggen meldte, og gjelder bare samme dag.
  const typer = (Array.isArray(meldt.typer) ? meldt.typer : []).filter((t: unknown): t is string => typeof t === "string" && /^[\p{L}\p{N}-]{1,30}$/u.test(t) && kanSendes(t)).slice(0, 40);
  return { dagen: { ...vaskDagen({ ...meldt.dagen, ukedag: d.split(/[\s,]/)[0], kl: kl ? `${kl[1]}:${kl[2]}` : "12:00" }), ...(naa - meldt.tid > 12 * 3600000 ? { vakt: "ingen" as const } : {}) }, kort, ...(typer.length ? { vegg: { typer } } : {}) };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  let id: number | null = null, brukt = "";
  const ferdig = async (p: object) => { if (id) await db.rpc("hjem_ki_ferdig", { p_id: id, p }); };
  try {
    const billett = req.headers.get("x-hjem-push") ?? "";
    let ok = false;
    if (billett) ok = (await db.rpc("hjem_regi_billett", { p_billett: billett })).data === true;
    else {
      const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false } });
      ok = (await bruker.rpc("is_owner")).data === true;
    }
    if (!ok) return svar(403, { feil: "Bare for Tor" });
    const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
    if (!nokkel) return svar(503, { feil: "Claude er ikke satt opp" });

    const inn = await req.json().catch(() => ({}));
    const { data: start, error } = await db.rpc("hjem_ki_start", { p_hva: "regi", p_id: billett && Number.isInteger(inn?.kjoring) ? inn.kjoring : null });
    if (error || !start) return svar(503, { feil: "Databasen svarte ikke" });
    if (start.lov !== true) return svar(429, { feil: start.grunn === "av" ? "Claude er slått av" : "Den har tenkt mange nok ganger i dag. Reglene velger så lenge" });
    id = start.id;
    const valg: Valg = { modell: start.modell ?? HAIKU, tving: start.tving === true };
    brukt = valg.modell;

    const b = bestillingen(start.meldt, Date.now());
    if (!b) { await ferdig({ ok: false, brukt, feil: "Ingen vegg har meldt inn kort det siste døgnet" }); return svar(409, { feil: "Veggen har ikke noe å velge mellom ennå" }); }
    const m = melding(b), s = await spor({ funksjon: "hjem-regi", nokkel, valg, system: SYSTEM, verktoy: VERKTOY, messages: [{ role: "user", content: m.tekst }], maks: 1500 });
    brukt = s.brukt;
    const l = lesPlan(s.inn, m.koder, b.vegg?.typer);
    if (!l.ok) { await ferdig({ ok: false, brukt, feil: l.feil }); return svar(422, { feil: "Claude svarte med noe som ikke passet. Reglene velger så lenge" }); }
    const plan: Plan = l.plan;
    await ferdig({ ok: true, brukt, regi: { tid: Date.now(), modell: brukt, plan } });
    return svar(200, { ok: true, modell: brukt, kort: plan.kort.length });
  } catch (e) {
    await ferdig({ ok: false, brukt, feil: String((e as Error)?.message ?? e).slice(0, 200) }).catch(() => {});
    if (e instanceof Avvist) return svar(e.status, { feil: "Claude svarte ikke. Reglene velger så lenge" });
    return svar(500, { feil: "Claude svarte ikke. Reglene velger så lenge" });
  }
});
