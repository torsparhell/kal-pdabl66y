// gjoreliste-si (Tor 18.12.2026): «Si noe om denne» i Gjøreliste. Tor skriver eller dikterer noe om en oppgave
// («utkastet ligger i Make, sendes etter jul»). Claude leser oppgaven, stegene, forslagene, e-postene rundt og det
// den vet om Tor, og svarer med 2–3 valg for veien videre. Ingenting endres her: appen gjør det Tor velger, med Angre.
// Kontekst foran pris (Tor: «her er det bedre med kontekst enn pris»). Modell: Opus 5.5 som standard (målt 18.12).
//
// I BAKGRUNNEN (Tor 18.12.2026: «si noe og så gå videre og jobbe med andre ting mens den surrer»): svaret kommer med en
// gang ({ id, status: "jobber" }); Claude jobber videre, og raden i gjoreliste_si får status klar (med valg) eller feil.
// Appen spør etter raden og viser «3 valg klare» på oppgaven. «Fortell mer» sender forrige = id-en til forrige runde.
// Inn  { task_id, tekst, forrige?: uuid, modell?: "sonnet"|"opus" }   (innlogget som Tor, eller x-innsamler for test)
// Eller { modus: "forbered", ider: [...] } – se FORBERED under.
// Ut   { id, status: "jobber" }
//   type: omskriv {t, w?} | del_opp {steg:[{t,w?,m?,c?,forslag?}]} | forslag {forslag:[…]} | legg_bort {til, grunn}
//         | stryk {grunn} | gjort {} | ny_oppgave {t, w?}
// Logg: tabellen gjoreliste_si (appen setter valgt når Tor velger).
import postgres from "npm:postgres@3.4.5";
import { createClient } from "npm:@supabase/supabase-js@2";

// KI-sperre (Tor 17.12.2026): spør ki_kvote før hvert Claude-kall.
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

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2, idle_timeout: 20 });
const SONNET = "claude-sonnet-5-5", OPUS = "claude-opus-5-5";
const PRIS: Record<string, [number, number]> = { [SONNET]: [2, 10], [OPUS]: [4, 20] };
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-innsamler" };
const svar = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const SYSTEM = `Du er Tors sekretær i gjørelista hans (norsk bokmål). Tor har skrevet eller diktert noe om én oppgave.
Forstå hva han mener – også det han ikke sier rett ut, hvordan han uttrykker seg og hvem det gjelder – og gi 2–3 valg
for veien videre. Ulike valg, ikke varianter av det samme. Det beste først. Ingenting skjer før han velger ett.

Typer (bruk bare disse):
- omskriv: {"t": ny kort tittel, "w": valgfritt notat} – når oppgaven skal sies annerledes eller har endret seg.
- del_opp: {"steg": [{"t","w","m","c","forslag":[to forslag]}]} – 2–4 steg, én handling hver. Venting er ikke et steg.
- forslag: {"forslag": [to forslag]} – nye ferdige handlinger på oppgaven (se forslagformatet).
- legg_bort: {"til": "YYYY-MM-DD", "grunn": kort grunn} – når den ikke kan eller skal gjøres før en dag. Aldri i dag.
- stryk: {"grunn": kort} – når den ikke trengs lenger.
- gjort: {} – når han sier at den er gjort.
- ny_oppgave: {"t", "w"} – når han nevner noe nytt som må gjøres.
Hvert valg har også "tittel" (det som skjer, verb først, høyst 6 ord, for eksempel «Legg bort til 2. januar») og
"beskrivelse" (én kort linje med detaljene, i klartekst).

Forslagformat: {"id","type": "epost"|"ring"|"lenke"|"annet","knapp": se KNAPPETEKST,"tittel","hvorfor": én linje med det du bygger på,
"til","emne","utkast" (epost),"tlf","navn" (ring),"lenke" (lenke, bare https),"status":"ny"}. Finn aldri på e-postadresser,
telefonnumre eller lenker – bruk bare det som står i konteksten. Mangler det: bruk type annet.

KNAPPETEKST (Tor 18.12.2026): si hva som skjer når han trykker, med vanlige ord – verb + ting («Skriv spørsmålene»,
«Purr Pål», «Åpne Make», «Finn nummeret»). Aldri bilder eller påfunn («huskelapp», «dytt», «skubb»). De to knappene
deler rundt 24 tegn til sammen, så er den ene kort, kan den andre være lengre. Går det ikke å si det klart så kort:
skriv heller lengre og tydelig – klar tekst er viktigere enn kort.
Regler om Tor (følg dem): små biter, aldri en vegg; korte titler uten fyllord, aldri «…»; han velger aldri dager selv, så
foreslå dato bare når teksten hans gir grunnlag; e-post til ledelsen: kort og saklig. Kontekst om ham står under.
DATOER (Tor 21.12.2026: «du foreslår å sende "mandag" men da må det jo stå "i dag"»): valgene kan bli lest flere dager
senere, så skriv aldri en ukedag alene («mandag», «sender mandag»). Skriv datoen med ukedag og dato («mandag 21.12»);
appen gjør den om til «i dag» eller «i går» når Tor leser. Er datoen i dag når du skriver, skriv «i dag (21.12)».
Svar BARE med JSON: {"valg": [ ... ]}`;

// deno-lint-ignore no-explicit-any
declare const EdgeRuntime: any;
const bakgrunn = (p: Promise<unknown>) => { try { EdgeRuntime.waitUntil(p); } catch { /* lokalt */ } };

// deno-lint-ignore no-explicit-any
function lesJson(t: string): any {
  const a = t.indexOf("{"), b = t.lastIndexOf("}");
  return JSON.parse(t.slice(a, b + 1));
}


// FORBERED (Tor 18.12.2026: «kjør en engangsrunde på alle de 54»): gjør gamle oppgaver «Klar til å trykke» – samme
// format som morgenkjøringen legger i tasks.forslag: to likestilte handlinger (f1, f2) og en oppdeling (d1) når den
// trengs. Inn { modus: "forbered", ider: [...] }: tar den første, og kaller seg selv med resten (én kjede om gangen,
// så flere kjeder kan gå side om side). Kosten logges i gjoreliste_si som lukket rad (vises ikke i appen).
const FORBERED = `Du er Tors sekretær i gjørelista hans (norsk bokmål). Oppgaven under har ligget lenge. Gjør den klar så
Tor bare trykker: to ULIKE, likestilte handlinger som får den videre, og en oppdeling i små steg hvis den er for stor
til å tas i én bit. Bygg på e-postene og konteksten – det er derfor du får dem.

Forslagformat: {"id": "f1"|"f2","type": "epost"|"ring"|"lenke"|"annet","knapp": se KNAPPETEKST,"tittel": verb først, høyst 6 ord,"hvorfor": én kort linje med det du bygger på,
"til","emne","utkast" (epost: kort ferdig tekst i Tors tone, ingen smisking),"tlf","navn" (ring),"lenke" (bare https),"status":"ny"}.
Finn aldri på e-postadresser, telefonnumre eller lenker – bruk bare det som står i konteksten. Mangler det: type annet
(«Godkjenn» betyr at Claude gjør det i neste kjøring). Aldri legg bort, stryk eller kryss av – det spør du Tor om.
Oppdeling (bare når den trengs): {"id":"d1","type":"del_opp","tittel":"Del opp i N steg","status":"ny",
"steg":[{"t": kort tittel,"w": valgfritt notat,"m": minutter,"c": sted,"forslag":[to forslag i samme format, id s1f1, s1f2 osv.]}]}
– 2–4 steg, én handling hver, venting er ikke et steg.
KNAPPETEKST (Tor 18.12.2026): si hva som skjer når han trykker, med vanlige ord – verb + ting («Skriv spørsmålene»,
«Purr Pål», «Åpne Make», «Finn nummeret»). Aldri bilder eller påfunn («huskelapp», «dytt», «skubb»). De to knappene
deler rundt 24 tegn til sammen, så er den ene kort, kan den andre være lengre. Går det ikke å si det klart så kort:
skriv heller lengre og tydelig – klar tekst er viktigere enn kort.
Regler om Tor: små biter, aldri en vegg; korte titler uten fyllord, aldri «…». Kontekst om ham står under.
Svar BARE med JSON: {"forslag": [ ... ]}`;

async function forbered(taskId: string): Promise<void> {
  const [t] = await sql`select id, t, w, p, c, m, frist, created_at, src, docs, note from public.tasks where id = ${taskId} and not done and not coalesce(dropped, false)`;
  if (!t) return;
  const koblet = await sql`select e.dato, e.fra_navn, e.fra, e.til, e.emne, left(e.tekst, 2500) tekst from public.tasks_epost k
    join innsamling.epost e on e.message_id = k.message_id where k.task_id = ${taskId} order by e.dato desc limit 4`.catch(() => []);
  const ord = [...new Set(`${t.t} ${t.w ?? ""}`.toLowerCase().match(/[a-zæøå]{5,}/g) ?? [])].sort((a, b) => b.length - a.length).slice(0, 4);
  const mønstre = ord.map((o) => `%${o}%`);
  const rundt = ord.length ? await sql`select dato, fra_navn, fra, til, emne, left(regexp_replace(tekst, '\\s+', ' ', 'g'), 700) tekst
    from innsamling.epost where dato > now() - interval '120 days'
    and (emne ilike any(${mønstre}::text[]) or tekst ilike any(${mønstre}::text[]))
    order by dato desc limit 6`.catch(() => []) : [];
  const [fakta] = await sql`select left(tekst, 8000) tekst from public.config where id = 'fakta'`;
  const [laert] = await sql`select tekst from public.config where id = 'gjoreliste-laert'`;
  const [tor] = await sql`select left(tekst, 3500) tekst from public.ctx where id = 'tor-slik-fungerer-jeg'`;
  const idag = new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Oslo" });
  const bruker = [
    `I dag: ${idag}.`,
    `OPPGAVEN: ${JSON.stringify({ t: t.t, w: t.w, prosjekt: t.p, sted: t.c, minutter: t.m, frist: t.frist, laget: t.created_at, kilde: t.src, dokumenter: t.docs, note: t.note })}`,
    koblet.length ? `E-POSTENE TIL OPPGAVEN:\n${koblet.map((e) => JSON.stringify(e)).join("\n")}` : "",
    rundt.length ? `ANDRE E-POSTER SOM KAN HØRE TIL (søk på ${ord.join(", ")}):\n${rundt.map((e) => JSON.stringify(e)).join("\n")}` : "",
    `DET CLAUDE HAR LÆRT OM GJØRELISTA: ${laert?.tekst ?? ""}`,
    `SLIK FUNGERER TOR: ${tor?.tekst ?? ""}`,
    `FAKTA OM TOR: ${fakta?.tekst ?? ""}`,
  ].filter(Boolean).join("\n\n");
  const start = Date.now();
  const r = await kiFetch("gjoreliste-forbered", "https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "x-api-key": Deno.env.get("ANTHROPIC_API_KEY") ?? "", "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({ model: OPUS, max_tokens: 3500, system: FORBERED, messages: [{ role: "user", content: bruker }] }),
    signal: AbortSignal.timeout(120000),
  });
  const j = await r.json();
  const u = j.usage ?? {};
  const kost = ((u.input_tokens ?? 0) * 4 + (u.output_tokens ?? 0) * 20) / 1e6;
  const sekunder = Math.round((Date.now() - start) / 100) / 10;
  if (!r.ok) {
    await sql`insert into public.gjoreliste_si (task_id, tekst, modell, status, feil, lukket, sekunder, klar_at)
      values (${taskId}, '(forbered)', ${OPUS}, 'feil', ${`Claude svarte ${r.status}: ${JSON.stringify(j).slice(0, 200)}`}, true, ${sekunder}, now())`;
    return;
  }
  // deno-lint-ignore no-explicit-any
  const ut = (j.content ?? []).filter((b: any) => b.type === "text").map((b: any) => b.text).join("");
  // deno-lint-ignore no-explicit-any
  const forslag = (lesJson(ut).forslag ?? []).filter((f: any) => f && f.tittel).slice(0, 3);
  if (forslag.length) {
    // Bare der morgenkjøringen ikke allerede har lagt nye forslag (de vinner)
    await sql`update public.tasks set forslag = ${sql.json(forslag)} where id = ${taskId}
      and not exists (select 1 from jsonb_array_elements(coalesce(forslag, '[]'::jsonb)) f where coalesce(f->>'status', 'ny') = 'ny')`;
  }
  await sql`insert into public.gjoreliste_si (task_id, tekst, modell, status, valg, lukket, sekunder, kost_usd, klar_at)
    values (${taskId}, '(forbered)', ${OPUS}, 'klar', ${sql.json(forslag)}, true, ${sekunder}, ${kost}, now())`;
}

async function forberedKjede(ider: string[], nokkel: string) {
  if (!ider.length) return;
  try { await forbered(ider[0]); } catch (e) {
    await sql`insert into public.gjoreliste_si (task_id, tekst, modell, status, feil, lukket, klar_at)
      values (${ider[0]}, '(forbered)', ${OPUS}, 'feil', ${String(e instanceof Error ? e.message : e).slice(0, 300)}, true, now())`.catch(() => {});
  }
  const rest = ider.slice(1);
  if (rest.length) {
    await fetch(`${Deno.env.get("SUPABASE_URL")}/functions/v1/gjoreliste-si`, {
      method: "POST", headers: { "Content-Type": "application/json", "x-innsamler": nokkel },
      body: JSON.stringify({ modus: "forbered", ider: rest }),
    }).catch(() => {});
  }
}

// Selve jobben, i bakgrunnen. Feil lagres på raden (status feil), så appen kan vise den med «Prøv igjen».
async function jobb(id: string, taskId: string, tekst: string, modell: string, forrigeId: string | null) {
  try {
    let forrigeTekst = "";
    if (forrigeId) {
      const [f] = await sql`select tekst, valg, bortsveipet, valgte from public.gjoreliste_si where id = ${forrigeId}`;
      // deno-lint-ignore no-explicit-any
      if (f) forrigeTekst = `FORRIGE RUNDE: Tor skrev «${f.tekst}». Du foreslo: ${JSON.stringify((f.valg ?? []).map((v: any) => v.tittel))}. Han sveipet bort nr. ${JSON.stringify(f.bortsveipet ?? [])} og valgte nr. ${JSON.stringify(f.valgte ?? [])} (0 = første). Nå forteller han mer – bruk det, og ikke foreslå det samme på nytt.`;
    }

    const [t] = await sql`select id, t, w, p, c, m, imp, hast, frist, created_at, src, docs, forslag, kjede_id, steg, steg_av, note from public.tasks where id = ${taskId}`;
    if (!t) throw new Error("Fant ikke oppgaven");
    const steg = t.kjede_id ? await sql`select steg, t, done from public.tasks where kjede_id = ${t.kjede_id} order by steg` : [];
    const mor = t.kjede_id ? (await sql`select t, w from public.tasks where id = ${t.kjede_id}`)[0] : null;
    // E-postene som hører til oppgaven, og de nyeste som nevner de viktigste ordene (siste 90 dager)
    const koblet = await sql`select e.dato, e.fra_navn, e.til, e.emne, left(e.tekst, 3000) tekst from public.tasks_epost k
      join innsamling.epost e on e.message_id = k.message_id where k.task_id = ${taskId} order by e.dato desc limit 4`;
    const ord = [...new Set(`${t.t} ${tekst}`.toLowerCase().match(/[a-zæøå]{5,}/g) ?? [])].sort((a, b) => b.length - a.length).slice(0, 4);
    const mønstre = ord.map((o) => `%${o}%`);
    const rundt = ord.length ? await sql`select dato, fra_navn, til, emne, left(regexp_replace(tekst, '\\s+', ' ', 'g'), 700) tekst
      from innsamling.epost where dato > now() - interval '90 days'
      and (emne ilike any(${mønstre}::text[]) or tekst ilike any(${mønstre}::text[]))
      order by dato desc limit 6`.catch(() => []) : [];
    // Kladden Haiku laget på forhånd (Tor 22.12.2026, config «kladder-forhand»): skjult til han selv spør, og det har han gjort her
    const [kladd] = await sql`select innsamling.ferdig_utkast(${taskId}) u`.catch(() => []);
    const [fakta] = await sql`select left(tekst, 8000) tekst from public.config where id = 'fakta'`;
    const [laert] = await sql`select tekst from public.config where id = 'gjoreliste-laert'`;
    const [tor] = await sql`select left(tekst, 3500) tekst from public.ctx where id = 'tor-slik-fungerer-jeg'`;
    const idag = new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Oslo" });

    const bruker = [
      `I dag: ${idag}.`,
      `TOR SKRIVER OM OPPGAVEN: «${tekst}»`,
      forrigeTekst,
      `OPPGAVEN: ${JSON.stringify({ t: t.t, w: t.w, prosjekt: t.p, sted: t.c, minutter: t.m, frist: t.frist, laget: t.created_at, kilde: t.src, dokumenter: t.docs, forslag: t.forslag, note: t.note })}`,
      mor ? `DEN ER STEG ${t.steg} AV ${t.steg_av} I: ${JSON.stringify(mor)}. Stegene: ${JSON.stringify(steg)}` : "",
      koblet.length ? `E-POSTENE TIL OPPGAVEN:\n${koblet.map((e) => JSON.stringify(e)).join("\n")}` : "",
      rundt.length ? `ANDRE E-POSTER SOM KAN HØRE TIL (søk på ${ord.join(", ")}):\n${rundt.map((e) => JSON.stringify(e)).join("\n")}` : "",
      kladd?.u ? `FERDIG SVARKLADD (passer det Tor skriver til å svare på e-posten, bruk til, emne og tekst herfra i et forslag av typen epost, rettet etter det han sier; ellers se bort fra den): ${JSON.stringify(kladd.u)}` : "",
      `DET CLAUDE HAR LÆRT OM GJØRELISTA: ${laert?.tekst ?? ""}`,
      `SLIK FUNGERER TOR: ${tor?.tekst ?? ""}`,
      `FAKTA OM TOR: ${fakta?.tekst ?? ""}`,
    ].filter(Boolean).join("\n\n");

    const start = Date.now();
    const kall = (thinking: unknown) => kiFetch("gjoreliste-si", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "x-api-key": Deno.env.get("ANTHROPIC_API_KEY") ?? "", "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({ model: modell, max_tokens: 3000, ...(thinking ? { thinking } : {}), system: SYSTEM, messages: [{ role: "user", content: bruker }] }),
      signal: AbortSignal.timeout(90000),
    });
    // Opus 5.5 godtar ikke «between_tools» (400, 21.12.2026) – uten tenke-innstilling med en gang, ikke først et kall som feiler
    let r = await kall(null);
    let j = await r.json();
    if (r.status === 400 && JSON.stringify(j).includes("thinking")) { r = await kall(null); j = await r.json(); }
    if (!r.ok) throw new Error(`Claude svarte ${r.status}: ${JSON.stringify(j).slice(0, 200)}`);
    const sekunder = Math.round((Date.now() - start) / 100) / 10;
    // deno-lint-ignore no-explicit-any
    const ut = (j.content ?? []).filter((b: any) => b.type === "text").map((b: any) => b.text).join("");
    const u = j.usage ?? {};
    const [pi, pu] = PRIS[modell];
    const kost = ((u.input_tokens ?? 0) * pi + (u.output_tokens ?? 0) * pu) / 1e6;
    const valg = (lesJson(ut).valg ?? []).slice(0, 3);
    await sql`update public.gjoreliste_si set status = 'klar', valg = ${sql.json(valg)}, sekunder = ${sekunder},
      kost_usd = ${kost}, klar_at = now() where id = ${id}`;
  } catch (e) {
    await sql`update public.gjoreliste_si set status = 'feil', feil = ${String(e instanceof Error ? e.message : e).slice(0, 300)}, klar_at = now() where id = ${id}`.catch(() => {});
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    // Bare Tor (eller test fra databasen med innsamler-nøkkelen)
    let ok = false;
    const test = req.headers.get("x-innsamler");
    if (test) {
      const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel'`;
      ok = !!n && test === n.decrypted_secret;
    } else {
      const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
        global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
      });
      const { data } = await bruker.rpc("is_owner");
      ok = data === true;
    }
    if (!ok) return svar(403, { feil: "Bare for Tor" });

    const inn = await req.json();
    if (inn.modus === "forbered") {
      const ider = (Array.isArray(inn.ider) ? inn.ider : []).map(String).slice(0, 80);
      const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel'`;
      bakgrunn(forberedKjede(ider, n?.decrypted_secret ?? ""));
      return svar(200, { status: "jobber", antall: ider.length });
    }
    const taskId = String(inn.task_id ?? ""), tekst = String(inn.tekst ?? "").trim().slice(0, 2000);
    if (!taskId || !tekst) return svar(400, { feil: "Mangler oppgave eller tekst" });
    const modell = inn.modell === "sonnet" ? SONNET : OPUS;
    const forrigeId = typeof inn.forrige === "string" && /^[0-9a-f-]{36}$/.test(inn.forrige) ? inn.forrige : null;
    const [rad] = await sql`insert into public.gjoreliste_si (task_id, tekst, modell, status, forrige)
      values (${taskId}, ${tekst}, ${modell}, 'jobber', ${forrigeId}) returning id`;
    bakgrunn(jobb(rad.id, taskId, tekst, modell, forrigeId));
    return svar(200, { id: rad.id, status: "jobber" });
  } catch (e) {
    return svar(500, { feil: String(e instanceof Error ? e.message : e).slice(0, 300) });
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
