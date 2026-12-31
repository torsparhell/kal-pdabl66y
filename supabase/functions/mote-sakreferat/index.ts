// Edge-funksjonen «mote-sakreferat» i Supabase-prosjektet gjoreliste (verify_jwt = false – gjør egen innlogging).
// Kort referat per sak fra et opptak i Møter (Tor 9.12.2026): 3–5 punkter med tidspunkt, lagret i mote_saker.referat
// som { opptak_id, overskrift, punkter: [{ t, tekst }], biter, laget, tidligere? }. Er saken tatt opp i flere opptak, ligger
// siste opptak i feltene og de andre i «tidligere» (nyeste først) – før erstattet det nye referatet det gamle (22.12.2026).
// Appene viser punktene i saken, og et trykk på
// tidspunktet åpner transkripsjonen der det ble sagt.
//
//   POST /mote-sakreferat  { opptak_id, vent_sek?, vent? }
//   Appene kaller den når Tor trykker «Vi er her» på en ny sak og når opptaket stoppes. Den venter først (50 s som standard)
//   så siste bit rekker å bli tekst, går gjennom alle «SAK …»-merkene i opptaket og lager referat bare der teksten er ny.
//   Haiku 5.5 (noen øre per sak).
//
// Innlogging: Tors Supabase-innlogging (is_owner()) eller x-mote-nokkel (som funksjonen «mote»).
// Kopi av det som er deployet. Endrer du den her, deploy på nytt med deploy_edge_function.
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

// KI-sperre (Tor 17.12.2026: «sett på noen sperrer … så du ikke raser av gårde med alle credittene mine»):
// spør databasen (ki_kvote) før hvert Claude-kall. Over grensa per time/døgn (tabellen ki_grense) blir kallet ikke
// sendt, og funksjonen får svar 429 som en vanlig feil. Svarer ikke databasen, går kallet som før.
// Logger hvert Claude-kall i ki_kall: modell, tokens, status og feil (Tor 20.12.2026: kredittvakta skal se hva ALT koster,
// og om API-et avviser kall fordi kreditten er tom eller nøkkelen trekker fra feil sted). Logging stopper aldri selve kallet.
function kiLogg(funksjon: string, init: RequestInit, svar: Response) {
  try {
    let modell: string | undefined;
    try { modell = JSON.parse(typeof init.body === "string" ? init.body : "{}").model; } catch { /* ikke JSON */ }
    const kopi = (svar.headers.get("content-type") ?? "").includes("json") ? svar.clone() : null;
    const jobb = (async () => {
      let usage: unknown = null, feil: string | null = null, feiltype: string | null = null;
      if (kopi) {
        const j = await kopi.json().catch(() => null);
        usage = j?.usage ?? null; modell = j?.model ?? modell;
        if (!svar.ok) { feil = j?.error?.message ?? null; feiltype = j?.error?.type ?? null; }
      }
      const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
      await globalThis.fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kall_logg`, {
        method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
        body: JSON.stringify({ p: { funksjon, modell, status: svar.status, usage, feil, feiltype } }), signal: AbortSignal.timeout(5000),
      });
    })().catch(() => {});
    (globalThis as any).EdgeRuntime?.waitUntil?.(jobb); // deno-lint-ignore no-explicit-any
  } catch { /* logging skal aldri stoppe noe */ }
}

async function kiFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kvote`, {
      method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_funksjon: funksjon }),
      signal: AbortSignal.timeout(5000), // svarer ikke databasen på 5 s, går KI-kallet videre (catch under)
    });
    if (r.ok && (await r.json()) === false) {
      return new Response(JSON.stringify({ type: "error", error: { type: "ki_sperre", message: `KI-sperra: ${funksjon} har brukt opp kvoten for Claude-kall (ki_grense)` } }),
        { status: 429, headers: { "Content-Type": "application/json" } });
    }
  } catch { /* sperra skal ikke stoppe alt når databasen ikke svarer */ }
  const svar = await skyggeFetch(funksjon, url, init);
  kiLogg(funksjon, init, svar);
  return svar;
}


const URL_ = Deno.env.get("SUPABASE_URL")!;
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-mote-nokkel",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

// deno-lint-ignore no-explicit-any
declare const EdgeRuntime: any;
const iBakgrunnen = (p: Promise<unknown>) => {
  try { EdgeRuntime.waitUntil(p); } catch { /* lokal kjøring */ }
};

const norm = (s: string) => s.toLowerCase().replace(/[*#_>\-–—:.,()«»"]/g, " ").replace(/\s+/g, " ").trim();

const SYSTEM = `Du lager et kort referat av én sak i et møte for Tor Sparhell (fagforening/politikk). Du får det som ble sagt om saken,
med tidspunkt i sekunder fra opptakets start i hakeparentes. Transkripsjonen er automatisk og kan ha feilhørte ord. «(Nå snakker: X)» viser hvem som snakket.
Skriv 1–5 punkter på norsk bokmål: det viktigste som ble sagt eller bestemt, med tall og navn der de står. Hvert punkt er én kort setning
(høyst ca. 20 ord) som kan leses på et blikk. Ble det sagt lite, skriver du få punkter. Ikke finn på noe.
Skriv bare at noe er vedtatt eller bestemt når det går klart fram at det ble det. Et forslag eller en mening er ikke et vedtak: skriv hvem som
foreslo eller mente det. Står det i parentes at møtet skiftet sak midt i en linje, tar du bare med det som handler om saken du får oppgitt.
Hvert punkt får tidspunktet (t, sekunder) for linja der det ble sagt. overskrift: hvem som snakket og om hva, f.eks. «Kari om budsjettet»
(bare tema hvis det ikke går fram hvem). Svar bare med verktøyet «referat».`;
const VERKTOY = { name: "referat", description: "Kort referat av saken", input_schema: { type: "object", properties: {
  overskrift: { type: "string" },
  punkter: { type: "array", items: { type: "object", properties: { t: { type: "number" }, tekst: { type: "string" } }, required: ["t", "tekst"] } } },
  required: ["overskrift", "punkter"] } };

// deno-lint-ignore no-explicit-any
async function claude(melding: string): Promise<any> {
  const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
  if (!nokkel) throw new Error("ANTHROPIC_API_KEY mangler");
  const r = await kiFetch("mote-sakreferat", "https://api.anthropic.com/v1/messages", {
    method: "POST",
    signal: AbortSignal.timeout(45000),   // kortere enn appens 60 s: uten grense fortsatte serveren etter at appen ga opp
    headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({ model: "claude-haiku-5-5", max_tokens: 1500, system: SYSTEM, tools: [VERKTOY], tool_choice: { type: "auto" },
      messages: [{ role: "user", content: melding }] }),
  });
  const j = await r.json();
  if (!r.ok) throw new Error(`Claude ${r.status}: ${JSON.stringify(j).slice(0, 300)}`);
  if (j.stop_reason === "max_tokens") throw new Error("Claude ble ikke ferdig med svaret");   // et avkuttet svar ser helt ut, men mangler slutten (ko-mote-14)
  const inn = j.content.find((c: { type: string }) => c.type === "tool_use")?.input;
  if (!inn) throw new Error("Claude svarte uten verktøyet");
  return inn;
}

// Saken et «SAK …»-merke gjelder. Merket er «SAK <nr>: <tittel>» eller «SAK <tittel>» slik saken het da Tor trykket.
// Tittelen avgjør først: to saker kan ha samme nummer, og en liste kan få nye numre etter opptaket – før havnet referatet
// da på feil sak uten at det syntes (kontroll 2026-12-22-ko-mote-14). Nummeret alene holder bare når det er entydig og
// titlene har et ord felles (tittelen er rettet etterpå). Ellers lages ikke noe referat.
type Sak = { id: string; nr: string | null; tittel: string };
const viktigeOrd = (s: string) => norm(s).split(" ").filter((o) => o.length >= 4);
function finnSak<T extends Sak>(navn: string, saker: T[]): T | null {
  const helt = saker.filter((s) => s.nr && navn === `${s.nr}: ${s.tittel}`);
  if (helt.length) return helt[0];
  const medNr = saker.filter((s) => s.nr && navn.startsWith(s.nr + ": "));
  const uten = medNr.length ? navn.slice((medNr[0].nr ?? "").length + 2) : navn.replace(/^[^:]{1,12}: /, "");
  const lik = saker.filter((s) => norm(s.tittel) === norm(navn) || norm(s.tittel) === norm(uten));
  if (lik.length === 1) return lik[0];
  if (lik.length > 1) return lik.find((s) => medNr.includes(s)) ?? null;
  if (medNr.length !== 1) return null;
  const ord = new Set(viktigeOrd(medNr[0].tittel));
  return viktigeOrd(uten).some((o) => ord.has(o)) ? medNr[0] : null;
}

// Appene tar opp i biter på 30 sekunder, og en bit har bare tidspunktet den startet. Skifter møtet sak midt i en bit, hører den
// til begge sakene. Før gikk hele biten til saken før, så starten på neste sak sto i feil referat.
const BITLENGDE = 30;
const MAKS_TEGN = 240000;   // ca. fem timer tale. Før ble alt etter 60 000 tegn kuttet stille – og det er på slutten det vedtas

// Referatene i mote_saker.referat som én liste, siste opptak først – og tilbake igjen
// deno-lint-ignore no-explicit-any
type Ref = Record<string, any>;
function referatListe(r: Ref | null | undefined): Ref[] {
  if (!r) return [];
  const { tidligere, ...siste } = r;
  return [siste, ...(Array.isArray(tidligere) ? tidligere : [])];
}
/** Legger referatet fra ett opptak inn: samme opptak byttes ut der det står, et nytt opptak legges først. */
function medReferat(gammelt: Ref | null | undefined, nytt: Ref): Ref {
  const liste = referatListe(gammelt), i = liste.findIndex((r) => r.opptak_id === nytt.opptak_id);
  if (i >= 0) liste[i] = nytt; else liste.unshift(nytt);
  const [siste, ...tidligere] = liste;
  return tidligere.length ? { ...siste, tidligere } : siste;
}

async function sakReferat(db: SupabaseClient, opptakId: string): Promise<string[]> {
  const { data: rad } = await db.from("referat_sessions").select("data").eq("id", opptakId).maybeSingle();
  // deno-lint-ignore no-explicit-any
  const o: any = rad?.data;
  if (!o?.mote_id) return [];
  // deno-lint-ignore no-explicit-any
  const notes: any[] = (o.notes ?? []).filter((n: any) => typeof n.text === "string");
  // deno-lint-ignore no-explicit-any
  const segs: any[] = (o.segments ?? []).filter((s: any) => s.text && s.status !== "fail").sort((a: any, b: any) => (a.t ?? 0) - (b.t ?? 0));
  // Slutten på hver bit: neste bit, men høyst 30 s. Bare biter fra appene (kilde) – diktering i artefakten har korte linjer.
  // deno-lint-ignore no-explicit-any
  const slutt = new Map<any, number>(segs.map((s, i) => [s, s.kilde ? Math.min((s.t ?? 0) + BITLENGDE, segs[i + 1]?.t ?? Infinity) : (s.t ?? 0)]));
  const merker = notes.filter((n) => n.text.startsWith("SAK ")).sort((a, b) => (a.t ?? 0) - (b.t ?? 0));
  if (!merker.length) return [];
  const { data: saker } = await db.from("mote_saker").select("id,nr,tittel,referat").eq("mote_id", o.mote_id);
  const laget: string[] = [];
  let feil: unknown = null;
  const ferdig = new Set<string>();
  for (const merke of merker) {
    if (ferdig.has(merke.text)) continue; // samme sak merket flere ganger: tas samlet ved første merke
    ferdig.add(merke.text);
    const navn: string = merke.text.slice(4);
    const sak = finnSak(navn, saker ?? []);
    if (!sak) { console.warn("mote-sakreferat: fant ikke entydig sak for et merke i opptaket", opptakId); continue; }
    // Bolkene: fra hvert merke for saken til neste merke (uansett sak)
    const bolker = merker.map((m, j) => [m, j] as const).filter(([m]) => m.text === merke.text)
      .map(([m, j]) => [m.t ?? 0, j + 1 < merker.length ? (merker[j + 1].t ?? Infinity) : Infinity] as [number, number]);
    const iBolk = (t: number) => bolker.some(([a, b]) => t >= a - 1 && t < b);
    // deno-lint-ignore no-explicit-any
    const krysserInn = (s: any) => bolker.some(([a]) => (s.t ?? 0) < a - 1 && slutt.get(s)! > a + 2);
    // deno-lint-ignore no-explicit-any
    const krysserUt = (s: any) => bolker.some(([a, b]) => (s.t ?? 0) >= a - 1 && (s.t ?? 0) < b && slutt.get(s)! > b + 2);
    const biter = segs.filter((s) => iBolk(s.t ?? 0) || krysserInn(s));
    const tegn = biter.reduce((n, b) => n + String(b.text).length, 0);
    if (tegn < 80) continue;
    // Ingenting nytt: like mange biter OG like mye tekst (samme antall biter kan ha fått ny tekst)
    const for_ = referatListe(sak.referat).find((x) => x.opptak_id === opptakId);
    if (for_ && for_.biter === biter.length && (for_.tegn ?? tegn) === tegn) continue;
    const linjer = [...biter.map((s) => ({ t: s.t ?? 0, x: String(s.text)
        + (!iBolk(s.t ?? 0) ? " (møtet skiftet til denne saken midt i denne linja – den første delen gjelder saken før)"
          : krysserUt(s) ? " (møtet gikk videre til neste sak midt i denne linja – den siste delen gjelder ikke denne saken)" : "") })),
      ...notes.filter((n) => iBolk(n.t ?? 0) && !n.text.startsWith("SAK ") && n.kind !== "vakt")
        .map((n) => ({ t: n.t ?? 0, x: n.text.startsWith("TALER: ") ? `(Nå snakker: ${n.text.slice(7)})` : `NOTAT: ${n.text}` }))]
      .sort((a, b) => a.t - b.t);
    let tekst = linjer.map((l) => `[${Math.round(l.t)}] ${l.x}`).join("\n");
    if (tekst.length > MAKS_TEGN) tekst = tekst.slice(0, MAKS_TEGN / 2) + "\n(her mangler en del i midten)\n" + tekst.slice(-MAKS_TEGN / 2);
    // Feiler én sak, lages de andre likevel
    // deno-lint-ignore no-explicit-any
    let r: any;
    try { r = await claude(`Sak: ${navn}\n\nDet som ble sagt:\n${tekst}`); } catch (e) { console.error("sakreferat", sak.id, e); feil ??= e; continue; }
    // Tidspunktet flyttes til linja det gjelder, så trykket i appen alltid havner i denne saken
    const linjeTid = (t: number) => (linjer.filter((l) => l.t <= t + 1).at(-1) ?? linjer[0]).t;
    const punkter = (r.punkter ?? []).slice(0, 5)
      .map((p: { t: number; tekst: string }) => ({ t: linjeTid(Number(p.t) || 0), tekst: String(p.tekst ?? "").trim() }))
      .filter((p: { tekst: string }) => p.tekst);
    if (!punkter.length) continue;
    // To kjøringer kan gå samtidig (hvert «Vi er her» og stopp starter en): den med minst tekst skriver ikke over den andre
    const { data: naa } = await db.from("mote_saker").select("referat").eq("id", sak.id).maybeSingle();
    if ((referatListe(naa?.referat).find((x) => x.opptak_id === opptakId)?.tegn ?? 0) > tegn) continue;
    const { error } = await db.from("mote_saker").update({
      referat: medReferat(naa?.referat, { opptak_id: opptakId, overskrift: r.overskrift || null, punkter, biter: biter.length, tegn, laget: new Date().toISOString() }),
      oppdatert: new Date().toISOString(),
    }).eq("id", sak.id);
    if (error) { feil ??= new Error(error.message); continue; }
    laget.push(sak.id);
  }
  if (feil && !laget.length) throw feil;
  return laget;
}

// Feiltekst etter feilregelen (13.12.2026, gjennomgang 21.12.2026): hvilken tjeneste, feilkode, og om det hjelper å prøve igjen.
function feilTilTor(tjeneste: string, e: unknown): { feil: string; kode: string } {
  const t = String((e as Error)?.message ?? e);
  console.error(`${tjeneste}-feil:`, t);
  if ((e as Error)?.name === "TimeoutError" || (e as Error)?.name === "AbortError")
    return { feil: `${tjeneste}: Claude svarte ikke i tide. Prøv igjen.`, kode: "tidsavbrudd" };
  if (/ki_sperre/.test(t)) return { feil: `${tjeneste}: KI-kvoten er brukt opp for nå. Å prøve igjen hjelper ikke før om en time.`, kode: "ki_sperre" };
  const k = t.match(/^Claude (\d{3})/);
  if (k) {
    const kode = Number(k[1]);
    return { feil: `${tjeneste}: Claude svarte ${kode}` + (kode === 429 || kode >= 500 ? " (overbelastet). Prøv igjen om litt." : ". Prøv igjen, eller legg inn dokumentet på nytt."), kode: `claude_${kode}` };
  }
  return { feil: `${tjeneste}: ${t.slice(0, 160)}`, kode: "intern" };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const db = createClient(URL_, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  try {
    const nokkel = req.headers.get("x-mote-nokkel");
    let ok = false;
    if (nokkel) {
      const { data } = await db.rpc("mote_nokkel_ok", { t: nokkel });
      ok = data === true;
    } else {
      const bruker = createClient(URL_, Deno.env.get("SUPABASE_ANON_KEY")!, {
        global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
      });
      const { data } = await bruker.rpc("is_owner");
      ok = data === true;
    }
    if (!ok) return svar(403, { feil: "Bare for Tor" });

    const inn = await req.json().catch(() => ({}));
    if (!inn.opptak_id) return svar(400, { feil: "Mangler opptak_id" });
    const vent = Math.min(Math.max(Number(inn.vent_sek ?? 50), 0), 120);
    const jobb = async () => {
      if (vent) await new Promise((r) => setTimeout(r, vent * 1000));
      return await sakReferat(db, String(inn.opptak_id));
    };
    if (inn.vent) return svar(200, { saker: await jobb() });
    iBakgrunnen(jobb().catch((e) => console.error("sakreferat", e)));
    return svar(202, { ok: true });
  } catch (e) {
    console.error(e);
    // Kort norsk tekst til appen; den tekniske står i loggen (feiljakt b37-05)
    return svar(500, feilTilTor("mote-sakreferat", e));
  }
});

// Skygge (Tor 31.12.2026): hvert Claude-kall kopieres til Muse på PC-en (tabellen skygge.kall). Venter aldri og stopper aldri kallet.
async function skyggeFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  const id = crypto.randomUUID(), t0 = Date.now();
  const rpc = async (navn: string, p: unknown) => {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/${navn}`, { method: "POST", signal: AbortSignal.timeout(10000),
      headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" }, body: JSON.stringify({ p }) });
    await r.body?.cancel();
  };
  // deno-lint-ignore no-explicit-any
  const bak = (j: Promise<unknown>) => (globalThis as any).EdgeRuntime?.waitUntil?.(j);
  let start: Promise<unknown> | undefined;
  try {
    if (url.endsWith("/v1/messages") && typeof init.body === "string") {
      start = rpc("skygge_start", { id, funksjon, foresporsel: JSON.parse(init.body) }).catch(() => {});
      bak(start);
    }
  } catch { /* skyggen skal aldri stoppe noe */ }
  const svar = await fetch(url, init);
  if (start) {
    try {
      const tekst = svar.clone().text(), forst = start;
      bak((async () => {
        const t = await tekst, ms = Date.now() - t0;
        await forst;
        await rpc("skygge_slutt", { id, status: svar.status, ms, svar: t });
      })().catch(() => {}));
    } catch { /* det samme */ }
  }
  return svar;
}
