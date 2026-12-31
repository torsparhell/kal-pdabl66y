// Regnskap – KI-forslag til konto og beskrivelse for alle åpne banklinjer (Tor 11.12.2026:
// «Tror du vi spiser avispapir?» – Klassekampen ble foreslått på 7710 Servering interne møter).
//
//   POST /regnskap-kikonto  {}   – Tors innlogging (knappen «Kjør nå» i Superføring), eller header x-regnskap-nokkel = vault «regnskap_mottak»
//   Databasen: select public.regnskap_ki_konto_kjor('<kilde>');
// Henter grunnlaget (public.regnskap_ki_konto_grunnlag: banklinjene, bilaget koblet til hver,
// leverandørhistorikken i Fiken og kontoplanen), spør Claude i bolker og lagrer svaret i
// public.regnskap_ki_konto. Appen bruker forslaget før det den har lært på telefonen.
// Hver kjøring logges i public.regnskap_ki_kjoring (flisa viser «for N min siden»).
// Nøkkelen ligger i hemmeligheten ANTHROPIC_API_KEY. Bruker Claude-kreditter (Tor sa ja 11.12.2026).
// Deployes med Supabase-koblingen (verify_jwt = false, sjekker selv at det er Tor).
import { tokenKrav } from "../_felles/tilgang.ts";
import postgres from "npm:postgres@3.4.5";

// KI-sperre (Tor 17.12.2026: «sett på noen sperrer … så du ikke raser av gårde med alle credittene mine»):
// spør databasen (ki_kvote) før hvert Claude-kall. Over grensa per time/døgn (tabellen ki_grense) blir kallet ikke
// sendt, og funksjonen får svar 429 som en vanlig feil. Svarer ikke databasen, går kallet som før.
async function kiFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kvote`, {
      method: "POST", signal: AbortSignal.timeout(10000), headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_funksjon: funksjon }),
    });
    if (r.ok && (await r.json()) === false) {
      return new Response(JSON.stringify({ type: "error", error: { type: "ki_sperre", message: `KI-sperra: ${funksjon} har brukt opp kvoten for Claude-kall (ki_grense)` } }),
        { status: 429, headers: { "Content-Type": "application/json" } });
    }
  } catch { /* sperra skal ikke stoppe alt når databasen ikke svarer */ }
  return skyggeFetch(funksjon, url, init);
}


const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2 });
const SUPA = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const MODELL = "claude-sonnet-5-5";
const BOLK = 30;
/** Bolker som sendes til Claude samtidig (gjennomgang 21.12.2026: alle samtidig ga 429 ved mange nye linjer) */
const SAMTIDIG = 2;
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "content-type, authorization, apikey, x-regnskap-nokkel", "Access-Control-Allow-Methods": "POST, OPTIONS" };

async function erTor(req: Request) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) return false;
  if (jwt === SERVICE) return true;
  const r = await fetch(`${SUPA}/auth/v1/user`, { signal: AbortSignal.timeout(10000), headers: { Authorization: `Bearer ${jwt}`, apikey: req.headers.get("apikey") ?? SERVICE } });
  if (!r.ok) return false;
  const u = await r.json();
  return await sql.begin(async (t) => {
    await t`select set_config('request.jwt.claims', ${JSON.stringify({ ...tokenKrav(jwt), sub: u.id, app_metadata: u.app_metadata ?? {} })}, true)`;
    const [x] = await t`select public.is_owner() as ok`;
    return x?.ok === true;
  });
}

const REGLER = `Du er regnskapsfører for Lokomotivpersonalets Forening Oslo (fagforening, frivillig, ikke mva-pliktig).
Foreslå riktig konto og en kort, logisk beskrivelse for hver banklinje. Bruk ALLTID kontoen ut fra hva kjøpet faktisk er
(innholdet i bilaget, leverandøren, korttekst), og historikken for samme leverandør når den passer.
Faste mønstre i foreningen:
- Aviser, tidsskrifter, abonnement på aviser (Klassekampen, Aftenposten, Dagsavisen, LO Media-blader) → 6840.
- Mat/servering til styremøter, FU og andre interne møter (Foodora, Mr. Bowl, Banh Mi XO, restauranter) → 7710. ALDRI for aviser eller varer som ikke er mat.
- INTERNT MØTE (Tor 11.12.2026): sier du at noe gjelder et internt møte, SKAL du si hvilket møte og hvilken dato, hentet fra
  listen "moter" (foreningens møter). Beskrivelse: «Servering <møte> <dato>», f.eks. «Servering styremøte 3.12.2026»;
  hvorfor: «<Møte> <dato>, dagen etter kjøpet» o.l. Møtet kan være fra dagen FØR kjøpet til 2 dager ETTER kjøpet (mat og
  drikke kjøpes ofte dagen før møtet). Finnes det ikke et slikt møte i listen: ikke påstå internt møte – skriv at du ikke
  fant noe møte, og sett "sikker": false.
- ARRANGEMENTER OG KURS (Tor 11.12.2026): listen "arrangementer" er foreningens Nettside Kalender (kurs, årsfest, quiz,
  curling, Holmenkollstafetten, medlemsmøter …). Mat/drikke kjøpt med kort samme dag som et arrangement for medlemmer hører
  til det arrangementet → 6861 Arrangementer, beskrivelse «<arrangement> <dato>», f.eks. «Holmenkollstafetten 2026 9.5.2026».
  Kurs → 6864. Kortkjøp: datoen står i kortteksten («VARER 09.05 …») – bruk den, ikke bankdatoen. Mat kjøpt etter at et kurs
  eller møte er ferdig hører ikke til det. Fakturaer (uten kortdato) kan komme inntil en måned etter.
- Programvare og abonnement (Google Workspace, Make, Fiken) → 6553. Data/telefon-utstyr → 6551.
- Kurs (lønnskurs, listekurs, forbundskurs: hotell, lunsj, middag, snacks) → 6864. Jernbanekonferansen → 6863. Arrangementer for medlemmer → 6861.
- Bank- og kortgebyr, Vipps-gebyr → 7770.
- Innbetalinger fra Vipps (OVERFØRT Utb. … VIPPS MOBILEPAY) → 3908. Kontingent fra Norsk Lokomotivførerforbund → 3910.
- Overføringer til klubber (kontingentandel) og bevilgninger → 7700 (feriehjem 7701). Overføringer til Verneutvalget er bevilgninger → 7700, også når de gjelder juleavslutning eller møter (Tor 12.12.2026).
- Overføring mellom foreningens egne bankkontoer (avsender/mottaker er Lokomotivpersonalets Forening Oslo selv, f.eks. fra driftskontoen
  til kortkontoen) er IKKE en kostnad eller inntekt, og føres som overføring i Fiken. Utelat slike linjer helt fra svaret.
  Aldri 7799 for dem (KI-sjekk 11.12.2026: 50 000 fra driftskontoen 17.8 ble foreslått på 7799).
- Bruk 7798/7799 bare når ingenting annet passer.
Beskrivelsen: type + hva + når, f.eks. «Klassekampen abonnement november 2026», «Servering styremøte 3.12.2026».
Aldri e-postemner som «Epost-emne: Kvitteringer: …» i beskrivelsen.
Sett "sikker": false når du må gjette.
Svar KUN med JSON: {"forslag":[{"id":<linje-id>,"konto":"6840","beskrivelse":"…","hvorfor":"én kort setning på norsk"}]}`;

function forsteObjekt(t: string): string | null {
  const start = t.indexOf("{");
  if (start < 0) return null;
  let dybde = 0, iStreng = false, escape = false;
  for (let i = start; i < t.length; i++) {
    const c = t[i];
    if (iStreng) {
      if (escape) escape = false;
      else if (c === "\\") escape = true;
      else if (c === '"') iStreng = false;
      continue;
    }
    if (c === '"') iStreng = true;
    else if (c === "{") dybde++;
    else if (c === "}" && --dybde === 0) return t.slice(start, i + 1);
  }
  return null;
}

async function spor(nokkel: string, linjer: unknown[], historikk: unknown, kontoer: unknown, moter: unknown, arrangementer: unknown) {
  const r = await kiFetch("regnskap-kikonto", "https://api.anthropic.com/v1/messages", {
    method: "POST",
    signal: AbortSignal.timeout(120000),   // uten tidsgrense ble kjøringen stående uten «ferdig» når svaret uteble
    headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({
      model: MODELL, max_tokens: 8000, system: REGLER,
      // Kontoplan, historikk, møter og arrangementer er like i alle bolkene: de står først og mellomlagres hos Claude,
      // så bare banklinjene betales fullt for hver bolk (gjennomgang 21.12.2026, gk-regnskap-3-06)
      messages: [{ role: "user", content: [
        { type: "text", text: JSON.stringify({ kontoplan: kontoer, historikk, moter, arrangementer }), cache_control: { type: "ephemeral" } },
        { type: "text", text: JSON.stringify({ banklinjer: linjer }) },
      ] }],
    }),
  });
  if (!r.ok) throw new Error(`Claude ${r.status}: ${(await r.text()).slice(0, 300)}`);
  const j = await r.json();
  const tekst = (j.content ?? []).map((c: { text?: string }) => c.text ?? "").join("");
  // Første hele JSON-objekt (Claude kan skrive tekst etter det – 11.12.2026 feilet parsingen av den grunn)
  const json = forsteObjekt(tekst);
  if (!json) throw new Error("Claude svarte uten JSON");
  return (JSON.parse(json).forslag ?? []) as { id: number; konto: string; beskrivelse?: string; hvorfor?: string; sikker?: boolean }[];
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const svar = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "content-type": "application/json" } });
  const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'regnskap_mottak'`;
  const medNokkel = likNokkel(req.headers.get("x-regnskap-nokkel") ?? "", n?.decrypted_secret ?? "");
  if (!medNokkel && !(await erTor(req))) return svar({ feil: "Ikke innlogget" }, 401);
  const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
  if (!nokkel) return svar({ feil: "Mangler ANTHROPIC_API_KEY" }, 500);
  const body = await req.json().catch(() => ({}));
  const kilde = body?.kilde ?? "app";
  // Tor 13.12.2026: KI-sjekken skal bare jobbe med det som er nytt. bare_nye = bare linjer uten forslag fra før.
  const bareNye = body?.bare_nye === true || kilde === "app";  // «Kjør nå» i appen: bare nye linjer
  const [{ id }] = await sql`insert into public.regnskap_ki_kjoring (kilde) values (${kilde}) returning id`;
  try {
    const [{ g }] = await sql`select public.regnskap_ki_konto_grunnlag() as g`;
    let linjer = g.linjer as { id: number }[];
    if (bareNye) {
      // Også linjer KI har sett uten å foreslå konto (feiljakt 2026-12-13-regnskap-ki-aldri-ny) – ellers ble de sendt hver gang
      const har = new Set((await sql`select linje_id::text as linje_id from public.regnskap_ki_konto
        union select linje_id from public.regnskap_ki_sett`).map((r) => String(r.linje_id)));
      linjer = linjer.filter((l) => !har.has(String(l.id)));
      if (linjer.length === 0) {
        await sql`update public.regnskap_ki_kjoring set ferdig = now(), linjer = 0 where id = ${id}`;
        return svar({ ok: true, linjer: 0 });
      }
    }
    // Foreningens møter (Møter-appen), så et «internt møte» alltid kan navngis med dato (Tor 11.12.2026)
    const moter = await sql`select coalesce(nullif(tittel, ''), organ) as mote, organ,
        to_char(start at time zone 'Europe/Oslo', 'DD.MM.YYYY') as dato
      from public.mote_moter where organ ilike '%Osloforeningen%' and start > now() - interval '16 months'
      order by start`;
    // Nettside Kalender (fylles av Regnskap-appen og Claude): kurs og arrangementer for medlemmene
    const arrangementer = await sql`select tittel, to_char(start, 'DD.MM.YYYY') as fra, to_char(slutt, 'DD.MM.YYYY') as til
      from public.regnskap_nettside_hendelser where start > now() - interval '16 months' and start <= now() order by start`;
    const gyldige = new Set((g.kontoer as { kode: string }[]).map((k) => k.kode));
    const bolker: unknown[][] = [];
    for (let i = 0; i < linjer.length; i += BOLK) bolker.push(linjer.slice(i, i + BOLK));
    // To bolker om gangen (ikke alle samtidig – mange nye linjer ga mange samtidige kall og 429), og hver bolk lagres
    // når den er ferdig: feiler én, er svarene fra de andre (alt betalt) likevel tatt vare på (gjennomgang 21.12.2026)
    let lagret = 0;
    const feil: string[] = [];
    const lagreBolk = async (bolk: { id: number }[], svarene: Awaited<ReturnType<typeof spor>>) => {
      const ids = new Set(bolk.map((l) => String(l.id)));
      for (const f of svarene) {
        if (!ids.has(String(f.id)) || !gyldige.has(String(f.konto))) continue;
        await sql`insert into public.regnskap_ki_konto (linje_id, konto, beskrivelse, hvorfor, sikker, laget)
          values (${f.id}, ${String(f.konto)}, ${f.beskrivelse ?? null}, ${f.hvorfor ?? null}, ${f.sikker !== false}, now())
          on conflict (linje_id) do update set konto = excluded.konto, beskrivelse = excluded.beskrivelse,
            hvorfor = excluded.hvorfor, sikker = excluded.sikker, laget = now()`;
        lagret++;
      }
      // Husk linjene som ble sendt, også dem KI utelot, så «Bare nye» ikke sender dem igjen
      const sendt = bolk.map((l) => String(l.id));
      if (sendt.length) await sql`insert into public.regnskap_ki_sett (linje_id) select unnest(${sendt}::text[]) on conflict (linje_id) do update set sett = now()`;
    };
    // Etter 100 s startes ingen flere bolker (yt-regnskap-09). Linjene som er igjen, er ikke merket som sett, så neste
    // kjøring («bare nye») tar dem.
    const start = Date.now();
    let igjen = 0;
    for (let i = 0; i < bolker.length; i += SAMTIDIG) {
      if (Date.now() - start > 100_000) { igjen = bolker.slice(i).reduce((s, b) => s + b.length, 0); break; }
      const runde = bolker.slice(i, i + SAMTIDIG) as { id: number }[][];
      const utfall = await Promise.allSettled(runde.map((b) => spor(nokkel, b, g.historikk, g.kontoer, moter, arrangementer)));
      for (let k = 0; k < runde.length; k++) {
        const s = utfall[k];
        if (s.status === "fulfilled") await lagreBolk(runde[k], s.value);
        else feil.push(String((s.reason as Error)?.message ?? s.reason).slice(0, 200));
      }
    }
    if (feil.length) {
      const f = `${feil.length} av ${bolker.length} bolker feilet (de andre er lagret): ${feil[0]}`.slice(0, 500);
      await sql`update public.regnskap_ki_kjoring set ferdig = now(), linjer = ${lagret}, feil = ${f} where id = ${id}`;
      return svar({ ok: lagret > 0, linjer: lagret, feil: f, ...(igjen ? { igjen } : {}) }, lagret > 0 ? 200 : 500);
    }
    await sql`update public.regnskap_ki_kjoring set ferdig = now(), linjer = ${lagret} where id = ${id}`;
    return svar({ ok: true, linjer: lagret, ...(igjen ? { igjen } : {}) });
  } catch (e) {
    const feil = String((e as Error).message ?? e).slice(0, 500);
    await sql`update public.regnskap_ki_kjoring set ferdig = now(), feil = ${feil} where id = ${id}`;
    return svar({ feil }, 500);
  }
});

/** Avviser tom nøkkel og sammenligner i konstant tid (som i epostindeks). */
function likNokkel(gitt: string, hemmelig: string): boolean {
  if (!gitt || !hemmelig) return false;
  const te = new TextEncoder();
  const a = te.encode(gitt), b = te.encode(hemmelig);
  let ulik = a.length ^ b.length;
  for (let i = 0; i < b.length; i++) ulik |= (a[i] ?? 0) ^ b[i];
  return ulik === 0;
}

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
