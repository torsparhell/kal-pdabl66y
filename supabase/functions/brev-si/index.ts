// brev-si (Tor 18.12.2026): «✦ Hva gjør vi med denne?» i Brev for Windows. Ett klikk sender e-posten hit. Claude (Opus)
// leser e-posten, samtalen, gjørelista, Regnskap (banklinjer og Vipps), kalenderen, hintene Tor har lagret før og det
// den har lært om ham – og svarer med valg Tor klikker seg gjennom uten tastatur:
//   les       – én–to setninger om hva e-posten egentlig gjelder
//   grunnlag  – korte merker med det valgene bygger på (så Tor ser om Claude har misforstått)
//   valg      – 2–4 valg. type: utkast | arkiver | i_morgen | gjoremal | neste (et nytt nivå med 2–4 valg)
//   hint      – 4–6 retninger Tor kan krysse av og lagre til i morgen (morgenkjøringen bruker dem)
// Ingenting sendes eller endres herfra: utkast åpner i skrivevinduet og Tor trykker Send selv. Alt logges i brev_si.
// Inn: { epost: {fra, til, emne, dato, tekst, message_id}, tale?: string, unnta?: string[], modell?: "opus"|"sonnet"|"haiku" }
// Ut:  { id, les, grunnlag, valg, hint, sekunder, kost_usd, ferdig_fra_for? }
// HAIKU PÅ FORHÅND (Tor 18.12.2026: «når jeg trykker Haiku så er forslaget der allerede»): databasen
// (innsamling.brev_si_forhand, cron hvert 2. minutt) sender hver ny e-post som e-post live ikke har sortert bort på
// faste regler, hit med { forhand: true, epost_id }. Svaret lagres i brev_si med forhand = true. Trykker Tor Haiku
// uten å si noe, får han det lagrede svaret med en gang – så lenge det er under 14 dager gammelt og ingen nyere
// e-post har kommet i samtalen (14 dager fra 22.12.2026, før ett døgn). Ellers spørres Haiku som før. Opus og Sonnet påvirkes ikke.
// Kladdene er skjulte til Tor ber om dem (Tor 22.12.2026, config «kladder-forhand»): «Lag utkastet» og «Claude foreslår» henter dem
// med innsamling.ferdig_utkast. innsamling.rydd_forhand sletter dem når saken er ferdig eller etter 14 dager.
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

// Det som sier hvem Tor er (verv, organisasjoner, politikk), ligger i databasen (config «ledetekst-privat»), ikke i denne
// offentlige koden (Tor 13.12.2026, gjennomgang 21.12.2026). Leses én gang når funksjonen starter. Mangler raden, brukes nøytral tekst.
const PRIVAT: Record<string, string> = await (async () => {
  try {
    const [r] = await sql`select tekst from public.config where id = 'ledetekst-privat'`;
    return JSON.parse(r?.tekst ?? "{}");
  } catch { return {}; }
})();
const P = (k: string, ellers = "") => PRIVAT[k] ?? ellers;
// Opus som standard; Tor kan velge Sonnet eller Haiku i den lille delen av knappen (18.12.2026)
const MODELLER: Record<string, string> = { opus: "claude-opus-5-5", sonnet: "claude-sonnet-5-5", haiku: "claude-haiku-5-5" };
const PRIS: Record<string, [number, number]> = { "claude-opus-5-5": [4, 20], "claude-sonnet-5-5": [2, 10], "claude-haiku-5-5": [0.1, 0.5] };
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-innsamler" };
const svar = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const SYSTEM = `Du er Tors sekretær i e-postappen hans Brev (norsk bokmål). ${P("brevsi_om_tor", "Tor har verv i en fagforening.")}
Han har trykket «Hva gjør vi med denne?» på én e-post. Han bruker mus, ikke tastatur: han klikker seg gjennom valgene dine.
Les e-posten, samtalen og konteksten, forstå hva som egentlig trengs, og gi ham ferdige veier å klikke.

Svar ALLTID ved å kalle verktøyet «valg» (aldri som tekst), med feltene under:
{"les": "1–2 korte setninger: hva e-posten gjelder og hva som trengs (det viktigste først)",
 "grunnlag": ["2–5 korte merker (høyst 5 ord) med det du bygger på, f.eks. «Din e-post 16:38», «Regnskap: 175 kr mangler»"],
 "valg": [2–4 valg],
 "hint": ["4–6 korte retninger (høyst 8 ord) Tor kan krysse av for å forberede i morgen"]}

Valg: {"tittel": høyst 5 ord, verb først, "beskrivelse": én kort linje i klartekst, "type": ...} der type er:
- "utkast": {"tekst": hele e-postteksten, "svar_alle": true|false}. Tittelen SKAL starte med «Utkast:» (f.eks. «Utkast: send detaljene»),
  for utkastet åpner i skrivevinduet og Tor sender selv. Skriv kort og vennlig som Tor: «Hei <fornavn>,» først, avslutt med «Hilsen Tor».
  Ingen signatur, telefon eller tittel – Brev legger den til. Ingen «Håper alt står bra til» og ingen «gjerne» når han krever noe han har rett på.
  Til ledelsen eller arbeidsgiveren (også Christian i CN om frikjøp): si minst mulig, kort og saklig, ingen smisking. Om frikjøp: bare
  dagene han ber om, aldri egne beregninger (timer, prosent) eller forbehold.
- "arkiver": {} – når ingenting mer trengs.
- "i_morgen": {"hint": én linje om hva som skal skje} – la e-posten ligge og forbered den til i morgen (ikke alt må gjøres nå).
- "gjoremal": {"t": kort tittel uten fyllord, "w": «HVA DU GJØR: …» og korte punkter} – når noe må gjøres senere og ikke er et svar.
- "neste": {"neste": {"les": én linje, "valg": [2–4 valg uten nytt "neste"]}} – når valget trenger et steg til (tone, hvem, hva først).
  Bruk det til å la Tor velge uten å skrive, f.eks. «Svar» → «Kort og saklig» / «Med en unnskyldning» / «Vent til mandag».

Regler:
- Ulike veier, ikke varianter av det samme. Det beste først. Minst ett valg som ikke krever at noe gjøres nå.
- Finn aldri på beløp, datoer, adresser, kontonumre eller betalinger. Står det ikke i konteksten, si det («fant ingen betaling»).
- Har du sjekket noe (Regnskap, kalender, gjørelista), si hva du fant i les eller beskrivelse.
- Har Tor sagt noe («TOR SIER»), følg det foran alt annet.
- Hintene er retninger for morgendagen og gjøremålsforslagene, f.eks. «Purr i januar hvis ikke betalt», «Samle svarene i ett gjøremål».
- Aldri «…» i titler. Korte titler. Ikke rødt eller stressende språk.
- Dette er ikke valgene han har sett før (står under UNNTA, hvis noen) – gi nye.`;

// Fast skjema (18.12.2026: Opus skrev JSON som ikke kunne leses – verktøyet tvinger gyldig JSON)
const VALG_SKJEMA = {
  type: "object",
  properties: {
    tittel: { type: "string" }, beskrivelse: { type: "string" },
    type: { type: "string", enum: ["utkast", "arkiver", "i_morgen", "gjoremal", "neste"] },
    tekst: { type: "string" }, svar_alle: { type: "boolean" }, hint: { type: "string" },
    t: { type: "string" }, w: { type: "string" },
    neste: { type: "object", properties: { les: { type: "string" }, valg: { type: "array", items: { type: "object" } } } },
  },
  required: ["tittel", "type"],
};
const VERKTOY = {
  name: "valg",
  description: "Svaret til Tor: hva e-posten gjelder, grunnlaget, valgene og retningene til i morgen.",
  input_schema: {
    type: "object",
    properties: {
      les: { type: "string" },
      grunnlag: { type: "array", items: { type: "string" } },
      valg: { type: "array", items: VALG_SKJEMA },
      hint: { type: "array", items: { type: "string" } },
    },
    required: ["les", "valg", "hint"],
  },
};

// deno-lint-ignore no-explicit-any
function lesJson(t: string): any {
  const a = t.indexOf("{"), b = t.lastIndexOf("}");
  return JSON.parse(t.slice(a, b + 1));
}

function normEmne(e: string): string {
  return e.replace(/^\s*((re|sv|vs|fw|fwd|aw)\s*:\s*)+/i, "").trim();
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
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
    const forhand = inn.forhand === true && !!test;
    // deno-lint-ignore no-explicit-any
    let e: any = inn.epost ?? {};
    if (forhand) {
      const [r] = await sql`select fra_navn, fra, til, emne, dato, tekst, message_id from innsamling.epost where id = ${String(inn.epost_id ?? "")}`;
      if (!r) return svar(404, { feil: "Fant ikke e-posten" });
      e = { fra: r.fra_navn ? `${r.fra_navn} <${r.fra}>` : r.fra, til: r.til, emne: r.emne, dato: r.dato, tekst: r.tekst, message_id: r.message_id };
      inn.modell = "haiku";
    }
    const emne = String(e.emne ?? "");
    // Små bokstaver: Brev for Windows sender ID-en slik (18.12.2026: forhånds-svaret ble aldri funnet)
    const mid = String(e.message_id ?? "").replace(/[<>]/g, "").trim().toLowerCase();
    const tale = String(inn.tale ?? "").trim().slice(0, 2000);
    const MODELL = MODELLER[String(inn.modell ?? "opus")] ?? MODELLER.opus;
    const unnta: string[] = Array.isArray(inn.unnta) ? inn.unnta.map(String).slice(0, 12) : [];
    if (!emne && !e.tekst) return svar(400, { feil: "Mangler e-posten" });
    if (forhand && mid) {
      const [fins] = await sql`select 1 from public.brev_si where forhand and lower(message_id) = ${mid} limit 1`;
      if (fins) return svar(200, { finnes: true });
    }
    // Ferdig Haiku-svar fra før (bare når Tor ikke har sagt noe eller sett valg fra før)
    if (!forhand && MODELL === MODELLER.haiku && mid && !tale && unnta.length === 0) {
      const [f] = await sql`select b.id, b.svar, b.laget from public.brev_si b where b.forhand and lower(b.message_id) = ${mid}
        and b.laget > now() - interval '14 days'
        and jsonb_array_length(coalesce(b.svar->'valg', '[]'::jsonb)) > 0
        and not exists (select 1 from innsamling.epost n, innsamling.epost d
          where lower(trim(both '<>' from d.message_id)) = ${mid} and d.trad is not null and n.trad = d.trad and n.dato > b.laget)
        order by b.laget desc limit 1`.catch(() => []);
      if (f) return svar(200, { id: f.id, ...f.svar, sekunder: 0, kost_usd: 0, modell: "haiku", ferdig_fra_for: true });
    }
    // Gjenbruk konteksten fra forhånds-kjøringen når Tor har sagt noe (Tor 18.12.2026: «gjenbruk kontekst»):
    // oppslagene (samtale, gjøremål, Regnskap, kalender, fakta) hoppes over. Bare når ingen nyere e-post er kommet.
    let lagret: string | null = null;
    if (!forhand && mid && tale) {
      const [k] = await sql`select b.kontekst from public.brev_si b where b.forhand and lower(b.message_id) = ${mid}
        and b.kontekst is not null and b.laget > now() - interval '14 days'
        and not exists (select 1 from innsamling.epost n, innsamling.epost d
          where lower(trim(both '<>' from d.message_id)) = ${mid} and d.trad is not null and n.trad = d.trad and n.dato > b.laget)
        order by b.laget desc limit 1`.catch(() => []);
      lagret = k?.kontekst ?? null;
    }
    const L = <T,>(q: () => Promise<T>, tomt: T): Promise<T> => (lagret ? Promise.resolve(tomt) : q());

    // Søkeord: lange ord fra emnet og det Tor sa, og avsenderens navn
    const fraNavn = String(e.fra ?? "").replace(/<.*>/, "").replace(/"/g, "").trim();
    const ord = [...new Set(`${normEmne(emne)} ${tale}`.toLowerCase().match(/[a-zæøå0-9]{5,}/g) ?? [])]
      .sort((a, b) => b.length - a.length).slice(0, 4);
    // Navnet i signaturen også («Mvh Ola Nordmann») – visningsnavnet kan være et kallenavn (18.12.2026)
    const sig = String(e.tekst ?? "").split(/\n\s*>|\n.{0,80}skrev .{0,80}:/)[0]
      .match(/(?:mvh|hilsen|vennlig hilsen|med vennlig hilsen)[,.!\s]+([A-ZÆØÅ][a-zæøåé]+(?:[ -][A-ZÆØÅ][a-zæøåé]+){0,2})/i);
    const navn = [...new Set([...fraNavn.split(/\s+/), ...(sig ? sig[1].split(/[ -]/) : [])])]
      .filter((n) => n.length >= 3).slice(0, 4);
    const m = (l: string[]) => l.map((o) => `%${o}%`);
    const ordM = m(ord), navnM = m(navn), alleM = m([...ord, ...navn]);
    const tom = ["%__ingenting__%"];

    const [trad] = await L(async () => mid ? await sql`select trad from innsamling.epost where lower(trim(both '<>' from message_id)) = ${mid} and trad is not null limit 1` : [], [] as any);
    // De ti NYESTE i samtalen, vist eldst først – før kom de ti eldste med, så i lange samtaler manglet det siste som var
    // skrevet. Tomt emne kobler ikke lenger sammen alle e-poster uten emne (kontroll 22.12.2026)
    const samtale = await L(async () => await sql`select * from (select dato, fra_navn, til, emne, left(regexp_replace(tekst, '\\s+', ' ', 'g'), 1500) tekst
      from innsamling.epost where dato > now() - interval '120 days'
      and (${trad?.trad ?? null}::text is not null and trad = ${trad?.trad ?? null} or (${normEmne(emne)} <> '' and regexp_replace(emne, '^\\s*((re|sv|vs|fw|fwd|aw)\\s*:\\s*)+', '', 'i') = ${normEmne(emne)}))
      order by dato desc limit 10) x order by dato`.catch(() => []), [] as any);
    const gjoremal = await L(async () => await sql`select distinct t.id, t.t, left(t.w, 400) w, t.frist, t.snooze from public.tasks t
      left join public.tasks_epost k on k.task_id = t.id
      where coalesce(t.done, false) = false and coalesce(t.dropped, false) = false
      and ((${mid} <> '' and lower(trim(both '<>' from k.message_id)) = ${mid}) or (${trad?.trad ?? ""} <> '' and k.trad = ${trad?.trad ?? ""})
           or t.t ilike any(${ordM.length ? ordM : tom}::text[]) or t.w ilike any(${ordM.length ? ordM : tom}::text[]))
      limit 8`.catch(() => []), [] as any);
    const bank = await L(async () => await sql`select dato, belop, tittel, left(tekst, 200) tekst, mottaker from public.regnskap_banklinjer
      where dato > now() - interval '200 days'
      and (tittel ilike any(${alleM.length ? alleM : tom}::text[]) or tekst ilike any(${alleM.length ? alleM : tom}::text[]) or mottaker ilike any(${alleM.length ? alleM : tom}::text[]))
      order by dato desc limit 10`.catch(() => []), [] as any);
    const vipps = await L(async () => navnM.length ? await sql`select utbetalt, arrangement, brutto, left(kilder::text, 1500) kilder from public.regnskap_vipps
      where utbetalt > now() - interval '200 days' and kilder::text ilike any(${navnM}::text[]) order by utbetalt desc limit 4`.catch(() => []) : [], [] as any);
    const kalender = await L(async () => ordM.length ? await sql`select tittel, to_char(start, 'DD.MM.YYYY HH24:MI') start, sted, left(beskrivelse, 300) beskrivelse from innsamling.kalender
      where coalesce(slettet, false) = false and start between now() - interval '30 days' and now() + interval '60 days'
      and (tittel ilike any(${ordM}::text[]) or beskrivelse ilike any(${ordM}::text[])) order by innsamling.kalender.start limit 6`.catch(() => []) : [], [] as any);
    const tidligere = await L(async () => await sql`select laget, emne, hint, valgt from public.brev_si
      where hint is not null and (lower(message_id) = ${mid} or (${normEmne(emne)} <> '' and emne = ${normEmne(emne)})) order by laget desc limit 5`.catch(() => []), [] as any);
    const [laert] = await L(async () => await sql`select left(tekst, 4000) tekst from public.config where id = 'brev-laert'`, [] as any);
    const [tor] = await L(async () => await sql`select left(tekst, 3500) tekst from public.ctx where id = 'tor-slik-fungerer-jeg'`, [] as any);
    const [fakta] = await L(async () => await sql`select left(tekst, 6000) tekst from public.config where id = 'fakta'`, [] as any);
    const idag = new Date().toLocaleString("sv-SE", { timeZone: "Europe/Oslo" });

    const kontekst = lagret ?? [
      `E-POSTEN: ${JSON.stringify({ fra: e.fra, til: e.til, emne, dato: e.dato, tekst: String(e.tekst ?? "").slice(0, 10000) })}`,
      samtale.length ? `SAMTALEN (eldst først):\n${samtale.map((x) => JSON.stringify(x)).join("\n")}` : "",
      gjoremal.length ? `ÅPNE GJØREMÅL SOM KAN HØRE TIL:\n${gjoremal.map((x) => JSON.stringify(x)).join("\n")}` : "",
      `REGNSKAP – BANKLINJER (søk på ${[...ord, ...navn].join(", ") || "ingenting"}):\n${bank.length ? bank.map((x) => JSON.stringify(x)).join("\n") : "ingen treff"}`,
      vipps.length ? `REGNSKAP – VIPPS-OPPGJØR MED NAVNET:\n${vipps.map((x) => JSON.stringify(x)).join("\n")}` : `REGNSKAP – VIPPS: ingen oppgjør med navnet ${navn.join(" ")}`,
      kalender.length ? `KALENDEREN:\n${kalender.map((x) => JSON.stringify(x)).join("\n")}` : "",
      tidligere.length ? `HINT TOR HAR LAGRET FØR OM DETTE:\n${tidligere.map((x) => JSON.stringify(x)).join("\n")}` : "",
      `DET CLAUDE HAR LÆRT OM BREV: ${laert?.tekst ?? ""}`,
      `SLIK FUNGERER TOR: ${tor?.tekst ?? ""}`,
      `FAKTA OM TOR: ${fakta?.tekst ?? ""}`,
    ].filter(Boolean).join("\n\n");
    // Har Tor sagt hva han vil, holder det med ett forslag (Tor 18.12.2026) – kortere svar, raskere
    const ettValg = !!tale;
    const deler = [
      `Nå: ${idag}.`,
      forhand ? "LAGES PÅ FORHÅND: ta med et utkast bare når Tor trolig må svare. Aldri utkast i personsaker, konflikter eller til presse." : "",
      tale ? `TOR SIER: «${tale}»` : "",
      ettValg ? "TOR HAR SAGT HVA HAN VIL: gi NØYAKTIG ETT valg (det som gjør det han sa), ingen «neste»-nivå, og høyst 2 hint." : "",
      kontekst,
      unnta.length ? `UNNTA (valg han har sett): ${unnta.join(" · ")}` : "",
    ].filter(Boolean).join("\n\n");

    const start = Date.now();
    const kall = (thinking: unknown) => kiFetch(forhand ? "brev-si-forhand" : "brev-si", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "x-api-key": Deno.env.get("ANTHROPIC_API_KEY") ?? "", "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({
        model: MODELL, max_tokens: 4000, ...(thinking ? { thinking } : {}), system: SYSTEM,
        // Opus og Sonnet tar ikke tvunget verktøy (400, feiljakt fe-supabase-09): «auto», og systemteksten sier at
        // svaret alltid går gjennom «valg». Bare Haiku tvinges.
        tools: [VERKTOY], tool_choice: MODELL !== MODELLER.haiku || thinking ? { type: "auto" } : { type: "tool", name: "valg" },
        messages: [{ role: "user", content: deler }],
      }),
      signal: AbortSignal.timeout(100000),
    });
    // Haiku: tvunget verktøy uten tenking (18.12.2026: Haiku svarte med fritekst to ganger på samme e-post)
    // Opus 5.5 godtar ikke «between_tools» (400, 21.12.2026) – uten tenke-innstilling for alle modellene
    const r = await kall(null);
    const j = await r.json();
    if (!r.ok) return svar(502, { feil: `Claude svarte ${r.status}`, detaljer: JSON.stringify(j).slice(0, 300) });
    const sekunder = Math.round((Date.now() - start) / 100) / 10;
    // deno-lint-ignore no-explicit-any
    const blokk = (j.content ?? []).find((b: any) => b.type === "tool_use");
    // deno-lint-ignore no-explicit-any
    const ut = (j.content ?? []).filter((b: any) => b.type === "text").map((b: any) => b.text).join("");
    const u = j.usage ?? {};
    const kost = ((u.input_tokens ?? 0) * PRIS[MODELL][0] + (u.output_tokens ?? 0) * PRIS[MODELL][1]) / 1e6;
    // deno-lint-ignore no-explicit-any
    let s: any = blokk?.input;
    if (!s) {
      try { s = lesJson(ut); } catch {
        return svar(502, { feil: "Claude svarte ikke med valg som kunne leses. Prøv igjen.", detaljer: ut.slice(0, 300) });
      }
    }
    // Uten valg (svaret ble kuttet, eller feltet kom som tekst) er det ingenting å klikke på: si fra i stedet for å vise tomt
    if (!Array.isArray(s.valg) || !s.valg.length) {
      return svar(502, { feil: "Claude svarte uten valg. Prøv igjen.", detaljer: String(j.stop_reason ?? "") });
    }
    const liste = (v: unknown) => Array.isArray(v) ? v.map(String) : [];
    const resultat = {
      les: String(s.les ?? ""),
      grunnlag: liste(s.grunnlag).slice(0, 5),
      valg: s.valg.slice(0, ettValg ? 1 : 4),
      hint: liste(s.hint).slice(0, 6),
    };
    const [rad] = await sql`insert into public.brev_si (message_id, emne, fra, tale, modell, sekunder, kost_usd, svar, forhand, kontekst)
      values (${mid || null}, ${normEmne(emne)}, ${fraNavn}, ${tale || null}, ${MODELL}, ${sekunder}, ${kost}, ${sql.json(resultat)}, ${forhand}, ${forhand ? kontekst : null}) returning id`;
    return svar(200, { id: rad.id, ...resultat, sekunder, kost_usd: kost, modell: Object.keys(MODELLER).find((k) => MODELLER[k] === MODELL) });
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
