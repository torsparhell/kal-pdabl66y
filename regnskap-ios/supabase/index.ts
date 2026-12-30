// Regnskap – Edge-funksjonen bak iPhone-appen Regnskap (foreningens Fiken på mobilen).
// Lesing av oversikten skjer med RPC-en public.regnskap_data() direkte fra appen.
// Her ligger det som trenger Fiken-nøkkelen eller filer:
//   dokument        – bilaget i Fiken-innboksen (PDF/bilde)
//   vedlegg         – et e-postvedlegg fra innsamlingen
//   send_til_innboks – laster et e-postvedlegg opp i Fiken-innboksen
//   bokfor_kjop     – bokfører et kjøp med bilaget (og fjerner bilaget fra Fiken-innboksen). Stopper når regningen er registrert fra før.
//                     likevel_kjop: kjøpet Tor så i banneret da han trykket «Registrer likevel» (bare når det er nummeret som er likt)
//   betaling_sjekk  – er samme regning registrert på et annet kjøp? Kalles før utbetaling (dublett.ts)
//   lag_faktura     – lager en ferdig faktura (ikke sendt)
//   send_faktura    – sender en faktura til kunden
//   ny_kontakt      – ny leverandør eller kunde
//   kjop_linjer     – linje-id-ene i et kjøp (til viderefakturering)
//   last_opp        – fil fra appen (base64) til Fiken-innboksen
//   vedlegg_kjop    – legger et bilag (innboksdokument eller fil fra appen) ved et kjøp som alt er registrert
//   slett_innboks   – fjerner et brukt bilag fra Fiken-innboksen
//   finn_faktura    – nyeste faktura til en kunde med et gitt beløp (fakturanummer og API-id)
//   saldo           – saldoen på en konto i Fiken på en dato (til kontroll mot banksaldo)
//   krediter        – kreditnota for hele fakturaen (Oversikt → ubetalt faktura)
//   omfor           – fri postering (internt bilag) mellom to kontoer, f.eks. Vipps-salg 3908 → Arrangementer 6861.
//                     Med vipps_arrangement legges Vipps-bilaget for hvert arrangement ved (laget her, se vippsBilag)
//                     kjop_id (kontoflytting av et kjøp) og nokler (Vipps) reserveres i databasen, så det aldri føres to ganger
//   vipps_bilag     – Vipps-bilaget for ett arrangement som PDF (fra public.regnskap_vipps_del)
//   vipps_legg_ved  – legger Vipps-bilaget ved en postering som alt er ført (dato + arrangement)
// Ingenting skjer uten at Tor har trykket på knappen i appen (og bekreftet der det ikke kan angres).
// Nøkkelen ligger i Vault (fiken_api_token) og hentes med fiken.token(). Ingen hemmeligheter i koden.
import postgres from "npm:postgres@3.4.5";
import { PDFDocument, StandardFonts, rgb } from "npm:pdf-lib@1.17.1";
import * as XLSX from "npm:@e965/xlsx@0.20.3";
import { dublettTekst, finnDublett, finnStopp, type Kjop, type NyRegning } from "./dublett.ts";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 4 });
/** Egen forbindelse for hver lås (feiljakt 2026-12-23-regnskap-laas-pool): låsen holdes mens Fiken svarer (opptil 60 s per kall). Tok den
 *  plass i `sql`, kunne fire låste kall samtidig bruke opp alle plassene og vente på hverandre. */
const laasForbindelse = () => postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 1 });
const SUPA = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const FIKEN = "https://api.fiken.no/api/v2/companies/lokomotivpersonalets-forening-oslo";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "content-type, authorization, apikey",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (d: unknown, status = 200) =>
  new Response(JSON.stringify(d), { status, headers: { ...cors, "content-type": "application/json; charset=utf-8" } });
class Feil extends Error { constructor(m: string, public status = 400, public mer?: Record<string, unknown>) { super(m); } }
/** Dagens dato i norsk tid (ÅÅÅÅ-MM-DD). toISOString() er UTC og ga gårsdagens dato mellom midnatt og kl. 01/02 (feiljakt gj-b35-10). */
const osloDato = (d = new Date()) => d.toLocaleDateString("sv-SE", { timeZone: "Europe/Oslo" });

// ---------- tilgang: samme regel som is_owner() i databasen ----------
/** (Samme som _felles/tilgang.ts; denne funksjonen legges ut uten _felles.) Kravene (aal, amr, session_id) i en innlogging som /auth/v1/user ALT har godtatt. is_owner() trenger dem for å se om
 *  innloggingen er bekreftet med kode eller passkey (tofaktor, Tor 29.12.2026). Bruk den aldri på en nøkkel som ikke er sjekket. */
function tokenKrav(jwt: string): Record<string, unknown> {
  const del = (jwt.split(".")[1] ?? "").replace(/-/g, "+").replace(/_/g, "/");
  try {
    const k = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(del), (c) => c.charCodeAt(0))));
    return { aal: k.aal, amr: k.amr, session_id: k.session_id };
  } catch { return {}; }
}
const godkjent = new Map<string, number>();
async function sjekkTilgang(req: Request) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) throw new Feil("Ikke logget inn", 401);
  if ((godkjent.get(jwt) ?? 0) > Date.now()) return;
  const r = await fetch(`${SUPA}/auth/v1/user`, {
    signal: AbortSignal.timeout(10000),
    headers: { Authorization: `Bearer ${jwt}`, apikey: req.headers.get("apikey") ?? SERVICE },
  });
  if (!r.ok) throw new Feil("Ikke logget inn", 401);
  const u = await r.json();
  const ok = await sql.begin(async (t) => {
    await t`select set_config('request.jwt.claims', ${JSON.stringify({ ...tokenKrav(jwt), sub: u.id, app_metadata: u.app_metadata ?? {} })}, true)`;
    const [x] = await t`select public.is_owner() as ok`;
    return x?.ok === true;
  });
  if (!ok) throw new Feil("Ikke tilgang", 403);
  godkjent.set(jwt, Date.now() + 5 * 60 * 1000);
}

// ---------- Fiken ----------
let token: string | null = null;
async function fikenToken() {
  if (!token) {
    const [r] = await sql`select fiken.token() as t`;
    token = r?.t ?? null;
    if (!token) throw new Feil("Fiken-nøkkelen mangler i Vault", 500);
  }
  return token;
}
function erFikenAdresse(url: string): boolean {
  try { const u = new URL(url); return u.protocol === "https:" && u.hostname === "api.fiken.no" && !u.username && !u.password && (u.port === "" || u.port === "443"); }
  catch { return false; }
}
// Fikens feilsvar på norsk – kopi av _felles/fiken-feil.ts (denne funksjonen legges ut fra en annen mappe og kan ikke
// importere derfra). Hold dem like.
/** Kjente meldinger fra Fiken, oversatt. Mønsteret testes mot Fikens tekst. */
const KJENTE: [RegExp, string][] = [
  [/email-address for the recipient is required/i, "kunden har ingen e-postadresse i Fiken"],
  [/already (been )?(settled|paid)/i, "den er alt betalt"],
  [/\bnot found\b|\bdoes not exist\b/i, "fant den ikke i Fiken"],
  [/account.*(locked|closed)|period.*(locked|closed)|låst/i, "perioden eller kontoen er låst i Fiken"],
  [/duplicate|already exists/i, "den finnes alt i Fiken"],
  [/invalid.*date|date.*invalid/i, "datoen ble ikke godtatt"],
  [/invalid.*account|account.*invalid/i, "kontoen ble ikke godtatt"],
  // Hele ord: «vat» står også inne i «private» og «activate» (feiljakt 2026-12-22-fe-regnskap-09)
  [/\b(vat|mva)\b/i, "mva-koden ble ikke godtatt"],
  [/file.*(type|format)|unsupported media/i, "Fiken godtar ikke filtypen"],
  [/too large/i, "fila er for stor for Fiken"],
];

/** Hva statuskoden betyr, på norsk */
function statusTekst(status: number): string {
  if (status === 400 || status === 422) return "Fiken avviste forespørselen";
  if (status === 401 || status === 403) return "Fiken godtok ikke innloggingen";
  if (status === 404) return "fant ikke det i Fiken";
  if (status === 409) return "Fiken sier det alt er gjort";
  if (status === 429) return "Fiken ba oss vente litt";
  if (status >= 500) return "Fiken hadde en feil på sin side – sjekk i Fiken om det ble gjort";
  return "Fiken avviste forespørselen";
}

/** «Fiken svarte 400 – Fiken avviste forespørselen: kunden har ingen e-postadresse i Fiken» */
function fikenFeiltekst(status: number, ra: string, sted = "regnskap"): string {
  let melding = ra;
  try {
    const j = JSON.parse(ra);
    melding = j.error_description ?? j.message ?? j.errors?.map?.((e: { message?: string }) => e.message ?? e).join("; ") ?? ra;
  } catch { /* ikke JSON */ }
  if (/^\s*</.test(String(melding))) melding = "";   // HTML-side
  console.error(`[${sted}] Fiken ${status}: ${String(melding).slice(0, 500)}`);
  const kjent = KJENTE.find(([m]) => m.test(String(melding)))?.[1];
  // Ingen kjent oversettelse: vis Fikens egen melding kort i parentes, så forklaringen ikke bare er en gjetning
  let egen = "";
  if (!kjent) {
    const m = String(melding ?? "").replace(/\s+/g, " ").trim();
    egen = m.length <= 120 ? m : m.slice(0, 120).replace(/\s+\S*$/, "");
  }
  return `Fiken svarte ${status} – ${statusTekst(status)}${kjent ? ": " + kjent : ""}${egen ? ` (Fiken: «${egen}»)` : ""}.`;
}

async function fiken(sti: string, init: RequestInit = {}) {
  const tok = await fikenToken();
  const url = sti.startsWith("http") ? sti : `${FIKEN}/${sti}`;
  // Nøkkelen sendes bare til Fikens egen https-adresse – aldri til en adresse fra data (feiljakt 2026-12-12-gj-49)
  if (!erFikenAdresse(url)) throw new Feil("Adressen er ikke Fikens", 400);
  // Tidsgrense, så appen får en klar feil i stedet for å henge (feiljakt gj-b35-11)
  const r = await fetch(url, { signal: AbortSignal.timeout(60000), ...init, headers: { ...(init.headers ?? {}), Authorization: `Bearer ${tok}` } });
  if (!r.ok) throw new Feil(fikenFeiltekst(r.status, await r.text()), 502);
  return r;
}
const idFraLocation = (r: Response) => (r.headers.get("location") ?? "").split("/").pop() ?? null;
/** Synken etter et vellykket skrivekall. Feiler den, er føringen i Fiken likevel gjort – før ga det 500, som appen
 *  tolket som «uvisst» og fristet til et nytt trykk (feiljakt 12.12, funn 10). Synken tar det neste gang. */
// Tor 14.12.2026: «øyeblikkelig, ingen ventetid». Før ventet nye data fra Fiken på cron-jobben som leser svarene
// én gang i minuttet, og koblede gjøremål ble krysset av først da. Nå leses svarene her i bakgrunnen etter noen
// sekunder (samme lås som cron-jobben, så de ikke leser samtidig). Svaret til appen venter ikke på dette.
const lesNa = async () => {
  for (const vent of [3000, 4000, 6000]) {
    await new Promise((r) => setTimeout(r, vent));
    try { await sql`select fiken.les() where pg_try_advisory_xact_lock(hashtext('fiken.les'))`; } catch { /* cron tar det */ }
  }
};
const synk = async () => {
  try { await sql`select fiken.kjor()`; } catch { /* synken tar den neste gang */ }
  try { (globalThis as any).EdgeRuntime?.waitUntil(lesNa()); } catch { /* cron tar det */ }
};

// ---------- filer ----------
async function hentDokument(documentId: number) {
  const [d] = await sql`select data->>'documentUrl' as url, filnavn, navn from fiken.innboks where document_id = ${documentId}`;
  if (!d?.url) throw new Feil("Fant ikke bilaget i Fiken-innboksen", 404);
  const r = await fiken(d.url);
  return { bytes: new Uint8Array(await r.arrayBuffer()), type: r.headers.get("content-type") ?? "application/octet-stream",
           filnavn: (d.filnavn || d.navn || `bilag-${documentId}`) as string };
}
async function hentVedlegg(id: number) {
  const [v] = await sql`select sti, filnavn, mime, epost_id from innsamling.vedlegg where id = ${id}`;
  if (!v?.sti) throw new Feil("Fant ikke vedlegget", 404);
  const r = await fetch(`${SUPA}/storage/v1/object/innsamling/${v.sti}`, {
    signal: AbortSignal.timeout(30000),
    headers: { Authorization: `Bearer ${SERVICE}`, apikey: SERVICE },
  });
  if (!r.ok) throw new Feil("Kunne ikke hente vedlegget fra lageret", 502);
  return { bytes: new Uint8Array(await r.arrayBuffer()), type: (v.mime as string) || "application/octet-stream",
           filnavn: v.filnavn as string, epostId: v.epost_id as string };
}
/** Fiken leser filnavn og tekstfelt i opplastingen som Latin-1 («møte» → «mÃ¸te»), så vi sender vanlige tegn.
 *  Samme regel som String.fikenTrygg i appen (Hjelpere.swift). */
function fikenTrygg(t: string): string {
  const bytt: Record<string, string> = { "æ": "ae", "Æ": "Ae", "ø": "o", "Ø": "O", "å": "a", "Å": "A",
    "·": "-", "–": "-", "—": "-", "/": "-", "«": '"', "»": '"' };
  return [...t].map((c) => bytt[c] ?? c).join("").normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .replace(/[^\x20-\x7e]/g, "").replace(/  +/g, " ").trim();
}

async function lastOpp(sti: string, fil: { bytes: Uint8Array; type: string; filnavn: string }, felt: Record<string, string> = {}) {
  const fd = new FormData();
  const navn = fikenTrygg(fil.filnavn) || "bilag";
  for (const [k, v] of Object.entries(felt)) fd.append(k, k === "attachToSale" || k === "attachToPayment" ? v : fikenTrygg(v));
  fd.append("filename", navn);
  fd.append("file", new Blob([fil.bytes], { type: fil.type }), navn);
  return await fiken(sti, { method: "POST", body: fd });
}

// ---------- beløp ----------
const SATS: Record<string, number> = { HIGH: 0.25, MEDIUM: 0.15, LOW: 0.12, RAW_FISH: 0.1111 };
const ore = (kr: number) => Math.round(kr * 100);
function nettoFraBrutto(brutto: number, mva: string) {
  const s = SATS[mva] ?? 0;
  return Math.round(brutto / (1 + s));
}

// ---------- handlinger ----------
// Alt her skjer bare når Tor har sett forslaget i appen og trykket «Bokfør», «Lag faktura» eller «Send».

const sha256 = async (b: Uint8Array) =>
  [...new Uint8Array(await crypto.subtle.digest("SHA-256", b as Uint8Array<ArrayBuffer>))].map((x) => x.toString(16).padStart(2, "0")).join("");

/** Alle kjøpene vi kjenner: kopien i databasen, og Fikens egen liste NÅ for de siste månedene – så et kjøp laget rett i Fiken eller på
 *  en annen enhet for et minutt siden også er med, og et som er slettet i Fiken ikke er det. Svarer ikke Fiken, kastes feilen. */
async function alleKjop(dato: string): Promise<(Kjop & { vedlegg: { uuid: string; url: string }[] })[]> {
  const fra = new Date(Math.min(Date.parse(dato + "T12:00:00Z") || Date.now(), Date.now()) - 100 * 86400000).toISOString().slice(0, 10);
  const levende: any[] = [];
  for (let side = 0; side < 30; side++) {
    const r = await fiken(`purchases?pageSize=100&dateGe=${fra}&page=${side}`);
    const del = (await r.json()) as any[];
    levende.push(...del.filter((k) => !k.deleted));
    const sider = Number(r.headers.get("fiken-api-page-count") ?? NaN);
    if (del.length < 100 || (isFinite(sider) && side + 1 >= sider)) break;
  }
  const naa = new Set(levende.map((k) => Number(k.purchaseId)));
  const kopi = await sql`select data from fiken.kjop where borte_sett is null and dato < ${fra}::date`;
  const hasher = new Map((await sql`select uuid, sha256 from fiken.kjop_vedlegg_hash where sha256 not like 'FEIL%'`).map((h) => [String(h.uuid), String(h.sha256)]));
  return [...levende, ...kopi.map((r) => r.data).filter((k: any) => !naa.has(Number(k.purchaseId)))].map((k: any) => somKjop(k, hasher));
}
/** Et kjøp slik Fiken gir det, i formen dublettsjekken bruker */
function somKjop(k: any, hasher: Map<string, string>): Kjop & { vedlegg: { uuid: string; url: string }[] } {
  const vedlegg = ((k.purchaseAttachments ?? []) as any[]).map((a) => ({ uuid: String(a.uuid ?? ""), url: String(a.downloadUrl ?? ""), navn: String(a.filename ?? "") }));
  return {
    id: Number(k.purchaseId), kontakt: Number(k.supplier?.contactId) || null, leverandor: k.supplier?.name ?? null, nr: k.identifier ?? null,
    belop: ((k.lines ?? []) as any[]).reduce((s, l) => s + Number(l.netPrice ?? 0) + Number(l.vat ?? 0), 0) / 100, dato: String(k.date ?? ""),
    filer: vedlegg.map((v) => v.navn), sha: vedlegg.map((v) => hasher.get(v.uuid) ?? "").filter(Boolean),
    betalt: !!k.paid || (k.payments ?? []).length > 0, vedlegg: vedlegg.filter((v) => !hasher.has(v.uuid) && erFikenAdresse(v.url)),
  };
}

/** Samme regning registrert fra før (dublett.ts)? Kjøp fra samme leverandør med samme beløp som er så nye at innholdet i vedlegget ikke
 *  er lest ennå, leses nå (høyst fem). */
async function registrertFraFor(ny: NyRegning, dato: string, likevel: number | null): Promise<ReturnType<typeof finnStopp>> {
  const alle = await alleKjop(dato);
  const stopp = finnStopp(ny, alle, likevel);
  if ((stopp && !stopp.likevel) || !ny.sha.length) return stopp;
  // Bare nummeret er likt, eller ingenting: les vedleggene som ikke er lest, før Tor får «Registrer likevel». Er det samme fil, er det samme regning.
  const nr = alle.filter((k) => finnDublett(ny, [k])).sort((a, b) => b.id - a.id).slice(0, 3);
  const belop = alle.filter((k) => k.kontakt === ny.kontakt && Math.abs(k.belop - ny.belop) < 0.005 && !nr.includes(k)).slice(-5);
  const lest = [...nr, ...belop].filter((k) => k.vedlegg.length);
  for (const k of lest) await lesInnhold(k);
  return lest.length ? finnStopp(ny, alle, likevel) : stopp;
}

/** Leser innholdet i vedlegg som ikke er lest ennå (høyst tre per kjøp). Går det ikke, er nummeret alt sjekket. */
async function lesInnhold(k: Kjop & { vedlegg: { url: string }[] }) {
  for (const v of k.vedlegg.slice(0, 3)) {
    try { k.sha.push(await sha256(new Uint8Array(await (await fiken(v.url)).arrayBuffer()))); } catch { /* nummeret er alt sjekket */ }
  }
}

async function finnMedInnhold(ny: NyRegning, alle: Awaited<ReturnType<typeof alleKjop>>, unntatt: number | null): Promise<Kjop | null> {
  const kjent = finnDublett(ny, alle, unntatt);
  if (kjent || !ny.sha.length) return kjent;
  const ulest = alle.filter((k) => k.id !== unntatt && k.vedlegg.length && k.kontakt === ny.kontakt && Math.abs(k.belop - ny.belop) < 0.005).slice(-5);
  for (const k of ulest) await lesInnhold(k);
  return finnDublett(ny, ulest, unntatt);
}

/** Før en utbetaling: er det samme registrert på et annet kjøp i Fiken? (kalles når Fikens side for kjøpet åpnes) */
async function betalingSjekk(b: any) {
  const id = Number(b.kjop_id);
  if (!id) throw new Feil("Mangler kjøp");
  let alle = await alleKjop(osloDato());
  let denne = alle.find((k) => k.id === id);
  if (!denne) {
    // Kjøpet er datert før de siste månedene (en gammel regning registrert nå) og står ikke i kopien ennå. Før ble det da svart «ingen
    // fra før» uten at noe var sjekket. Nå hentes kjøpet selv, og de andre kjøpene fra datoen det har (sluttkontroll 22.12.2026).
    // Finnes det ikke i Fiken, kastes feilen, og appen legger ingenting til utbetaling.
    const k = await (await fiken(`purchases/${id}`)).json();
    if (Number(k?.purchaseId) !== id || k.deleted) throw new Feil("Fant ikke kjøpet i Fiken", 404);
    denne = somKjop(k, new Map());
    alle = /^\d{4}-\d{2}-\d{2}$/.test(denne.dato) ? await alleKjop(denne.dato) : alle;
  }
  await lesInnhold(denne);
  const d = await finnMedInnhold(denne, alle, id);
  return { ok: true, dublett: d ? { id: d.id, betalt: d.betalt } : null, melding: d ? dublettTekst(d) : null };
}

/** Én om gangen per nøkkel, på tvers av enheter. Låsen ligger i databasen og slippes når forbindelsen lukkes, også om funksjonen dør –
 *  som i regnskap-soknad. */
async function medLas<T>(nokkel: string, opptatt: string, jobb: () => Promise<T>): Promise<T> {
  const f = laasForbindelse();
  try {
    const [l] = await f`select pg_try_advisory_lock(hashtext(${nokkel})) as ok`;
    if (!l?.ok) throw new Feil(opptatt, 409);
    try { return await jobb(); }
    finally { try { await f`select pg_advisory_unlock(hashtext(${nokkel}))`; } catch { /* slippes når forbindelsen lukkes */ } }
  } finally { await f.end({ timeout: 5 }).catch(() => {}); }
}

/** Bokfører et kjøp. Én registrering om gangen per leverandør, så to enheter (eller et nytt trykk mens serveren jobber) ikke begge
 *  finner «ingen fra før». */
function bokforKjopLast(b: any) {
  return medLas(`regnskap-bokfor-kjop:${Number(b.kontakt_id) || "kontant"}`, "Et kjøp fra samme leverandør registreres akkurat nå. Vent litt og prøv igjen.", () => bokforKjop(b));
}

/** Bokfører et kjøp (leverandørfaktura eller kontantkjøp) med bilaget som vedlegg.
 *  Kom bilaget fra Fiken-innboksen, fjernes det derfra etterpå – slik Fiken selv gjør når et bilag brukes. */
async function bokforKjop(b: any) {
  if (!b.kontakt_id && !b.kontant) throw new Feil("Velg leverandør");
  if (!Array.isArray(b.linjer) || b.linjer.length === 0) throw new Feil("Mangler linjer");
  if (!b.dato) throw new Feil("Mangler dato");
  const lines = b.linjer.map((l: any) => {
    const gross = ore(Number(l.belop));
    const mva = l.mva || "NONE";
    const net = nettoFraBrutto(gross, mva);
    return { description: l.tekst ?? "", account: String(l.konto), vatType: mva, netPrice: net, vat: gross - net };
  });
  const betalt = !!b.kontant || !!b.betalt;
  const body: Record<string, unknown> = {
    date: b.dato,
    kind: b.kontant ? "cash_purchase" : "supplier",
    paid: betalt,
    currency: "NOK",
    lines,
  };
  if (!b.kontant) body.dueDate = b.forfall ?? b.dato;
  if (b.kontakt_id) body.supplierId = Number(b.kontakt_id);
  if (b.fakturanr) body.identifier = String(b.fakturanr);
  if (b.kid) body.kid = String(b.kid).replace(/\s/g, "");
  if (betalt) {
    if (!b.betalt_fra) throw new Feil("Velg konto det ble betalt fra");
    body.paymentAccount = String(b.betalt_fra);
    body.paymentDate = b.betalt_dato ?? b.dato;
  }
  // Hent bilaget før vi bokfører, så vi ikke bokfører uten vedlegg hvis filen ikke kan hentes
  const fil = b.document_id ? await hentDokument(Number(b.document_id))
            : b.vedlegg_id ? await hentVedlegg(Number(b.vedlegg_id)) : null;
  // Samme regning registrert fra før – i appen, i Brev eller rett i Fiken? Da lages ikke et kjøp til (feiljakt 2026-12-22-ko4-regnskap-7)
  if (b.kontakt_id) {
    const [k] = await sql`select navn from fiken.kontakter where contact_id = ${Number(b.kontakt_id)}`;
    let finnes: ReturnType<typeof finnStopp>;
    try {
      finnes = await registrertFraFor({
        kontakt: Number(b.kontakt_id), leverandor: k?.navn ?? null, nr: b.fakturanr ? String(b.fakturanr) : null,
        belop: lines.reduce((s: number, l: any) => s + l.netPrice + l.vat, 0) / 100,
        filer: [fil?.filnavn ?? String(b.filnavn ?? "")].filter(Boolean),
        sha: fil ? [await sha256(fil.bytes)] : /^[0-9a-f]{64}$/.test(String(b.sha256 ?? "")) ? [String(b.sha256)] : [],
        dato: String(b.dato),
      }, String(b.dato), Number(b.likevel_kjop) || null);
    } catch (e) {
      // 424, ikke 5xx: ingenting er sendt til Fiken, så appen skal ikke si at kjøpet kan være ført
      throw new Feil(`Fikk ikke sjekket om regningen er registrert fra før. Ingenting er registrert, prøv igjen. (${(e as Error).message})`, 424);
    }
    // Er det bare nummeret som er likt (avdrag, abonnement), får appen kjøpets id og viser «Registrer likevel». Trykket sender id-en tilbake
    // som likevel_kjop, og den gjelder bare akkurat det kjøpet (Tor 22.12.2026). Betaling har ingen slik vei (betaling_sjekk).
    if (finnes) throw new Feil(dublettTekst(finnes.kjop), 409, finnes.likevel ? { likevel_kjop: finnes.kjop.id } : undefined);
  }
  const r = await fiken("purchases", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  const kjopId = idFraLocation(r);
  let vedlagt = false, merknad: string | null = null;
  if (fil && kjopId) {
    try {
      await lastOpp(`purchases/${kjopId}/attachments`, fil, { attachToSale: "true", attachToPayment: "false" });
      vedlagt = true;
    } catch (e) { merknad = `Kjøpet er bokført, men bilaget ble ikke lagt ved: ${(e as Error).message}`; }
  }
  if (vedlagt && b.document_id) {
    // Samme fil som e-postvedlegg (sha256): husk hvor innboksbilaget ble ført FØR innboksraden fjernes, så e-postkopien
    // merkes «alt ført» og ikke kommer tilbake i Innboks med «Til Fiken» (feiljakt 2026-12-22-fe-regnskap-01).
    try {
      await sql`insert into public.regnskap_festet (document_id, mal) values (${Number(b.document_id)}, ${"kjop:" + kjopId}) on conflict do nothing`;
      await sql`select public.regnskap_tvilling_folg()`;
    } catch (e) { console.error("regnskap_tvilling_folg", (e as Error).message); }
    try {
      await fiken(`inbox/${Number(b.document_id)}`, { method: "DELETE" });
      // Fjernes her med en gang (som i slettInnboks), så koblede gjøremål krysses av straks – ikke ved neste synk (Tor 14.12.2026)
      try { await sql`delete from fiken.innboks where document_id = ${Number(b.document_id)}`; } catch { /* synken tar den */ }
    }
    catch { merknad = "Kjøpet er bokført med bilaget, men bilaget ligger fortsatt i Fiken-innboksen."; }
  }
  if (vedlagt && b.vedlegg_id) {
    try {
      await sql`insert into public.regnskap_sendt(vedlegg_id, epost_id, filnavn, svar) values (${Number(b.vedlegg_id)}, null, ${fil!.filnavn}, ${"bokført som kjøp " + kjopId})
                on conflict (vedlegg_id) do update set sendt_at = now(), svar = excluded.svar`;
    } catch { /* merkingen er bare til visning – kjøpet er ført */ }
  }
  await synk();
  return { ok: true, kjop_id: kjopId, vedlagt, merknad };
}

/** Lager en ferdig faktura (via utkast + «Opprett faktura», slik Fiken gjør). Sendes ikke – det er egen handling. */
async function lagFaktura(b: any) {
  if (!b.kunde_id) throw new Feil("Velg kunde");
  if (!Array.isArray(b.linjer) || b.linjer.length === 0) throw new Feil("Mangler linjer");
  let bankkode: string | null = b.bankkonto ?? null;
  if (!bankkode) {
    // Samme bankkonto som på siste faktura (fakturaene har kontonummeret, utkastet trenger kontokoden)
    const [s] = await sql`select b.kontokode as k from fiken.salg s join fiken.bankkontoer b
                            on regexp_replace(b.kontonr, '[^0-9]', '', 'g') = regexp_replace(s.data->>'bankAccountNumber', '[^0-9]', '', 'g')
                          where s.data ? 'bankAccountNumber' order by s.utstedt desc limit 1`;
    bankkode = s?.k ?? null;
  }
  if (!bankkode) {
    const [k] = await sql`select kontokode from fiken.bankkontoer where not coalesce(inaktiv,false) and kontokode like '1920%' order by kontokode limit 1`;
    bankkode = k?.kontokode ?? null;
  }
  const body: Record<string, unknown> = {
    type: "invoice",
    issueDate: b.dato ?? osloDato(),
    daysUntilDueDate: Number(b.dager_forfall ?? 14),
    customerId: Number(b.kunde_id),
    cash: false,
    currency: "NOK",
    lines: b.linjer.map((l: any) => {
      const x: Record<string, unknown> = {
        description: l.tekst ?? "",
        quantity: Number(l.antall ?? 1),
        unitPrice: ore(Number(l.enhetspris)),
        vatType: l.mva || "NONE",
      };
      if (l.konto) x.incomeAccount = String(l.konto);
      if (l.produkt_id) x.productId = Number(l.produkt_id);
      return x;
    }),
  };
  if (bankkode) body.bankAccountCode = bankkode;
  if (b.fakturatekst) body.invoiceText = b.fakturatekst;
  if (b.deres_ref) body.yourReference = b.deres_ref;
  if (b.var_ref) body.ourReference = b.var_ref;
  const r = await fiken("invoices/drafts", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  const utkast = idFraLocation(r);
  if (!utkast) throw new Feil("Fiken ga ikke noe utkast tilbake", 502);
  let f: Response;
  try { f = await fiken(`invoices/drafts/${utkast}/createInvoice`, { method: "POST" }); }
  catch (err) {
    // Avvist (4xx): fakturaen ble ikke laget – ikke la utkastet ligge igjen. Ved tidsavbrudd/5xx røres det ikke.
    if (/svarte 4\d\d/.test((err as Error).message ?? "")) { try { await fiken(`invoices/drafts/${utkast}`, { method: "DELETE" }); } catch { /* ligger igjen */ } }
    throw err;
  }
  const fakturaId = idFraLocation(f);
  await synk();
  return { ok: true, faktura_id: fakturaId };
}

/** Lager fakturaen én gang per nøkkel (appen lager en ny for hver faktura han skriver). Kom ikke svaret fram, ser det neste
 *  forsøket etter fakturaen i Fiken og bruker den – før kunne det bli to like (2026-12-22-slutt-fiken-10).
 *  Reservasjonen ligger i regnskap_omfort. Eldre apper sender ingen nøkkel og går som før. */
async function lagFakturaEnGang(b: any) {
  const n = String(b.nokkel ?? "").trim().slice(0, 80);
  if (!n) return await lagFaktura(b);
  const nokkel = "faktura:" + n;
  return await medLas("regnskap-" + nokkel, "Fakturaen lages akkurat nå. Vent litt og prøv igjen.", async () => {
    const [f] = await sql`select status, fiken_id, to_char(oppdatert at time zone 'Europe/Oslo', 'YYYY-MM-DD') as dag from public.regnskap_omfort where nokkel = ${nokkel}`;
    const ferdig = (id: string | null) => sql`update public.regnskap_omfort set status = 'fort', fiken_id = ${id}, oppdatert = now() where nokkel = ${nokkel}`;
    if (f?.status === "fort") return { ok: true, faktura_id: f.fiken_id, fantes: true };
    if (f) {
      const id = await fakturaFraForrigeForsok(b, String(f.dag));
      if (id) { await ferdig(id); await synk(); return { ok: true, faktura_id: id, fantes: true }; }
    } else await sql`insert into public.regnskap_omfort (nokkel) values (${nokkel})`;
    let svar: Awaited<ReturnType<typeof lagFaktura>>;
    try { svar = await lagFaktura(b); }
    catch (err) {
      // Avvist: ikke laget, reservasjonen bort. Ellers er det uvisst, og neste forsøk ser etter i Fiken først.
      if ((err as Feil)?.status === 400 || /svarte 4\d\d/.test((err as Error)?.message ?? "")) await sql`delete from public.regnskap_omfort where nokkel = ${nokkel}`;
      throw err;
    }
    // Fakturaen er laget: feiler bare merkingen, finner neste forsøk den i Fiken
    try { await ferdig(svar.faktura_id); } catch (e) { console.error("faktura-merking", (e as Error).message); }
    return svar;
  });
}

/** Fakturaen forrige forsøk laget: samme kunde, dato og sum, laget i Fiken samme dag eller senere, og ikke en annen nøkkels.
 *  Svarer ikke Fiken på oppslaget, stopper forsøket – aldri en ny faktura uten å ha sett etter. */
async function fakturaFraForrigeForsok(b: any, siden: string): Promise<string | null> {
  const dato = String(b.dato ?? osloDato());
  const sum = (b.linjer as any[]).reduce((s, l) => s + Math.round(ore(Number(l.enhetspris)) * Number(l.antall ?? 1)), 0);
  const liste = (await (await fiken(`invoices?customerId=${Number(b.kunde_id)}&pageSize=100&issueDateGe=${dato}`)).json()) as any[];
  const like = liste.filter((f) => f.issueDate === dato && String(f.createdDate ?? "") >= siden && Math.abs(Number(f.net ?? 0) - sum) <= 1)
    .sort((a, c) => Number(c.invoiceNumber) - Number(a.invoiceNumber)).map((f) => String(f.invoiceId));
  if (!like.length) return null;
  const andres = await sql`select fiken_id from public.regnskap_omfort where nokkel like 'faktura:%' and fiken_id = any(${like})`;
  return like.find((id) => !andres.some((a) => String(a.fiken_id) === id)) ?? null;
}

/** Sender en faktura til kunden (e-post/EHF, Fiken velger). */
async function sendFaktura(b: any) {
  if (!b.faktura_id) throw new Feil("Mangler faktura");
  // metode «email» brukes til påminnelser, så meldingen kommer fram (EHF har ingen melding)
  const metode = ["email", "ehf", "efaktura", "sms", "auto"].includes(b.metode) ? b.metode : "auto";
  const body: Record<string, unknown> = { invoiceId: Number(b.faktura_id), method: [metode], includeDocumentAttachments: true };
  if (b.epost) body.recipientEmail = String(b.epost);
  if (b.melding) body.message = String(b.melding);
  // Aldri samme faktura to ganger etter tidsavbrudd eller dobbelttrykk (feiljakt 12.12, funn 6) – som send i regnskap-faktura.
  // Påminnelser (med melding) sendes med vilje på nytt.
  if (!b.melding) {
    const f = await (await fiken(`invoices/${Number(b.faktura_id)}`)).json();
    if ((f.dispatches ?? []).length > 0 || f.sentManually) throw new Feil(f.invoiceNumber ? `Faktura ${f.invoiceNumber} er alt sendt` : "Fakturaen er alt sendt", 409);
  }
  await fiken("invoices/send", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  return { ok: true };
}

async function sendTilInnboks(b: any) {
  const id = Number(b.vedlegg_id);
  const fil = await hentVedlegg(id);
  // Reserver raden FØR opplastingen (feiljakt gj-b35-12): to nesten samtidige kall (dobbelttrykk, nytt forsøk etter
  // tidsavbrudd) passerte før begge sjekken og la vedlegget to ganger i Fiken-innboksen.
  const reservert = await sql`insert into public.regnskap_sendt(vedlegg_id, epost_id, filnavn, svar)
            values (${id}, ${fil.epostId}, ${fil.filnavn}, 'sender') on conflict (vedlegg_id) do nothing returning 1`;
  // «sending uvisst» (feiljakt 2026-12-13-regnskap-sender-skjult): forrige forsøk fikk tidsavbrudd og fila finnes ikke
  // i Fiken-innboksen – ta over raden og send på nytt.
  const overtatt = reservert.length ? [] : await sql`update public.regnskap_sendt set svar = 'sender', sendt_at = now()
            where vedlegg_id = ${id} and svar = 'sending uvisst' returning 1`;
  if (overtatt.length) reservert.push(...overtatt);
  if (!reservert.length && !b.igjen) throw new Feil("Vedlegget er allerede sendt til Fiken", 409);
  const [e] = await sql`select emne, fra_navn from innsamling.epost where id = ${fil.epostId}`;
  try {
    await lastOpp("inbox", fil, { name: fil.filnavn, description: [e?.fra_navn, e?.emne].filter(Boolean).join(" – ").slice(0, 200) });
  } catch (err) {
    // Avvist av Fiken (4xx): ikke sendt – fjern reservasjonen så Tor kan prøve igjen. Ved tidsavbrudd/5xx er det
    // uvisst om fila kom fram, så reservasjonen blir stående (heller sjekke innboksen enn å få den to ganger).
    if (reservert.length && /svarte 4\d\d/.test((err as Error)?.message ?? "")) {
      try { await sql`delete from public.regnskap_sendt where vedlegg_id = ${id} and svar = 'sender'`; } catch { /* blir stående */ }
    }
    throw err;
  }
  await sql`insert into public.regnskap_sendt(vedlegg_id, epost_id, filnavn, svar) values (${id}, ${fil.epostId}, ${fil.filnavn}, 'sendt til innboksen')
            on conflict (vedlegg_id) do update set sendt_at = now(), svar = excluded.svar`;
  await synk();
  return { ok: true };
}

/** Ny leverandør eller kunde i Fiken */
async function nyKontakt(b: any) {
  if (!b.navn) throw new Feil("Mangler navn");
  const body: Record<string, unknown> = { name: String(b.navn), customer: !!b.kunde, supplier: !!b.leverandor };
  const org = String(b.orgnr ?? "").replace(/\D/g, "");
  if (org.length === 9) body.organizationNumber = org;
  if (b.epost) body.email = String(b.epost);
  // Nytt forsøk etter et tidsavbrudd: ble kontakten laget i dag, brukes den – ellers ble det to like (feiljakt 2026-12-22-ko4-regnskap-4)
  const idag = osloDato();
  for (let side = 0; side < 20; side++) {
    const del = (await (await fiken(`contacts?pageSize=100&page=${side}`)).json()) as any[];
    const lik = del.find((k) => String(k.createdDate ?? "") === idag && !k.inactive && String(k.name ?? "").trim().toLowerCase() === String(b.navn).trim().toLowerCase()
      && String(k.organizationNumber ?? "").replace(/\D/g, "") === (org.length === 9 ? org : "") && !!k.customer === !!b.kunde && !!k.supplier === !!b.leverandor);
    if (lik) return { ok: true, id: Number(lik.contactId), fantes: true };
    if (del.length < 100) break;
  }
  const r = await fiken("contacts", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  const id = Number(idFraLocation(r));
  if (!id) throw new Feil("Fiken ga ingen kontakt tilbake", 502);
  await sql`insert into fiken.kontakter(contact_id, navn, orgnr, epost, kunde, leverandor, inaktiv)
            values (${id}, ${String(b.navn)}, ${org || null}, ${b.epost ?? null}, ${!!b.kunde}, ${!!b.leverandor}, false)
            on conflict (contact_id) do nothing`;
  return { ok: true, id };
}

/** Linje-id-ene i et bokført kjøp (trengs for viderefakturering via Fiken-nettsiden) */
async function kjopLinjer(b: any) {
  const r = await fiken(`purchases/${Number(b.kjop_id)}`);
  const k = await r.json();
  return { ok: true, linjer: (k.lines ?? []).map((l: any) => ({ id: l.lineId, belop: ((l.netPrice ?? 0) + (l.vat ?? 0)) / 100, tekst: l.description })) };
}

/** Laster opp en fil appen har laget (f.eks. kontingentarket som PDF) til Fiken-innboksen */
async function lastOppFil(b: any) {
  if (!b.navn || !b.base64) throw new Feil("Mangler fil");
  const bytes = Uint8Array.from(atob(String(b.base64)), (c) => c.charCodeAt(0));
  if (bytes.length > 15_000_000) throw new Feil("Filen er for stor");
  await lastOpp("inbox", { bytes, type: String(b.type || "application/pdf"), filnavn: String(b.navn) },
                { name: String(b.navn), description: String(b.beskrivelse ?? "").slice(0, 200) });
  return { ok: true };
}

/** Legger et bilag ved et registrert kjøp (kontingent: samme ark ved alle klubbene).
 *  Bilaget er enten et dokument i Fiken-innboksen (document_id) eller en fil fra appen (base64).
 *  Innboksdokumentet slettes ikke her – appen ber om det med slett_innboks når alle klubbene har fått det. */
async function vedleggKjop(b: any) {
  const kjop = Number(b.kjop_id);
  // 0.81: bilag_id = ført postering som ikke er et kjøp (innbetaling, fri føring) → journalEntries/{id}/attachments
  const bilagId = Number(b.bilag_id);
  if (!kjop && !bilagId) throw new Feil("Mangler kjøp");
  // Et innboksbilag festes bare én gang på samme kjøp. Merket ligger på serveren (før bare på telefonen), så et
  // tidsavbrudd eller den andre enheten ikke fester det en gang til (feiljakt 13.12.2026, tabellen regnskap_festet).
  const dok = Number(b.document_id) || 0;
  const mal = bilagId ? `bilag:${bilagId}` : `kjop:${kjop}`;
  if (dok) {
    const [f] = await sql`select 1 as x from public.regnskap_festet where document_id = ${dok} and mal = ${mal}`;
    if (f) return { ok: true, fantes: true };
  }
  let fil: { bytes: Uint8Array; type: string; filnavn: string };
  if (b.document_id) fil = await hentDokument(Number(b.document_id));
  else if (b.base64 && b.navn) {
    fil = { bytes: Uint8Array.from(atob(String(b.base64)), (c) => c.charCodeAt(0)), type: String(b.type || "application/pdf"), filnavn: String(b.navn) };
  } else throw new Feil("Mangler bilag");
  if (fil.bytes.length > 15_000_000) throw new Feil("Filen er for stor");
  if (/\.(xlsx|xlsm|xls|ods)$/i.test(fil.filnavn)) fil = await regnearkTilPdf(fil);
  if (bilagId) await lastOpp(`journalEntries/${bilagId}/attachments`, fil);
  else await lastOpp(`purchases/${kjop}/attachments`, fil, { attachToSale: "true", attachToPayment: "false" });
  if (dok) {
    try { await sql`insert into public.regnskap_festet (document_id, mal) values (${dok}, ${mal}) on conflict do nothing`; }
    catch (e) { console.error("regnskap_festet", (e as Error).message); }
    // E-postkopien av samme fil følger med (feiljakt 2026-12-22-fe-regnskap-01)
    try { await sql`select public.regnskap_tvilling_folg()`; } catch (e) { console.error("regnskap_tvilling_folg", (e as Error).message); }
  }
  return { ok: true };
}

/** Fiken godtar bare PDF, bilder og CSV som bilag (Tor 8.12.2026: «Bompenger 7-8 okt.xlsx» ble avvist).
 *  Regneark gjøres om til en PDF med en enkel tabell per ark, så innholdet kan leses i Fiken. */
async function regnearkTilPdf(fil: { bytes: Uint8Array; type: string; filnavn: string }) {
  const bok = XLSX.read(fil.bytes, { type: "array", cellDates: true });
  const pdf = await PDFDocument.create();
  const font = await pdf.embedFont(StandardFonts.Helvetica);
  const fet = await pdf.embedFont(StandardFonts.HelveticaBold);
  const trygg = (t: string) => [...t].map((c) => (c.charCodeAt(0) < 256 && c.charCodeAt(0) >= 32) ? c : (c === "–" || c === "—" ? "-" : "?")).join("");
  const B = 595, H = 842, M = 40, str = 9, linje = 13;
  let side = pdf.addPage([B, H]); let y = H - M;
  const ny = () => { side = pdf.addPage([B, H]); y = H - M; };
  // Lang tekst brytes over flere linjer i stedet for å kuttes stille (gjennomgang 21.12.2026, gk-regnskap-3-13)
  const bryt = (t: string, f: typeof font, s: number, maks: number): string[] => {
    const ut: string[] = []; let l = "";
    for (const ord of t.split(/\s+/)) {
      let o = ord;
      // Ett ord som er bredere enn plassen deles der det må
      while (f.widthOfTextAtSize(o, s) > maks && o.length > 1) {
        if (l) { ut.push(l); l = ""; }
        let n = o.length; while (n > 1 && f.widthOfTextAtSize(o.slice(0, n), s) > maks) n--;
        ut.push(o.slice(0, n)); o = o.slice(n);
      }
      const prøv = l ? `${l} ${o}` : o;
      if (f.widthOfTextAtSize(prøv, s) > maks && l) { ut.push(l); l = o; } else l = prøv;
    }
    if (l) ut.push(l);
    return ut.length ? ut : [""];
  };
  const skriv = (t: string, f = font, s = str) => {
    for (const del of bryt(trygg(t), f, s, B - 2 * M)) {
      if (y < M) ny();
      side.drawText(del, { x: M, y, size: s, font: f, color: rgb(0, 0, 0) });
      y -= s === str ? linje : s + 6;
    }
  };
  skriv(fil.filnavn, fet, 13);
  for (const navn of bok.SheetNames) {
    const rader: unknown[][] = XLSX.utils.sheet_to_json(bok.Sheets[navn], { header: 1, raw: false, blankrows: false });
    if (!rader.length) continue;
    y -= 4; skriv(navn, fet, 11);
    const kol = Math.max(...rader.map((r) => r.length));
    const bredde = (B - 2 * M) / Math.max(kol, 1);
    for (const r of rader) {
      // Cellene brytes over flere linjer i stedet for å kuttes; raden blir så høy som den høyeste cellen
      const celler = Array.from({ length: kol }, (_, i) => bryt(trygg(String(r[i] ?? "")), font, str, Math.max(bredde - 4, 8)));
      const hoyde = Math.max(...celler.map((c) => c.length));
      if (y - (hoyde - 1) * linje < M) ny();
      for (let i = 0; i < kol; i++) {
        celler[i].forEach((c, n) => { if (c) side.drawText(c, { x: M + i * bredde, y: y - n * linje, size: str, font, color: rgb(0, 0, 0) }); });
      }
      y -= hoyde * linje;
    }
  }
  return { bytes: await pdf.save(), type: "application/pdf", filnavn: fil.filnavn.replace(/\.[^.]+$/, "") + ".pdf" };
}

async function slettInnboks(b: any) {
  const id = Number(b.document_id);
  if (!id) throw new Feil("Mangler dokument");
  // 404 = bilaget er alt borte fra Fiken-innboksen. Da fjernes raden her likevel – før sto den igjen i appen,
  // og hvert nytt trykk på Fest la vedlegget på kjøpet én gang til (Tor 11.12.2026: OnRail og NLF ×3)
  try { await fiken(`inbox/${id}`, { method: "DELETE" }); }
  catch (e) { if (!String((e as Error)?.message ?? e).includes("svarte 404")) throw e; }
  // fiken.kjor() henter ikke innboksen på nytt, så raden fjernes her – ellers står bilaget igjen i appen (Tor 8.12.2026)
  await sql`delete from fiken.innboks where document_id = ${id}`;
  await synk();
  return { ok: true };
}

/** Krediterer hele fakturaen (kreditnota i Fiken). Appen spør Tor først. */
async function krediter(b: any) {
  if (!b.faktura_id) throw new Feil("Mangler faktura");
  // Aldri to kreditnotaer for samme faktura – et nytt trykk etter et svar som ikke kom fram, eller den andre enheten
  // (sluttkontroll 22.12.2026). Svarer ikke Fiken på oppslaget, lages ingenting.
  const f = await (await fiken(`invoices/${Number(b.faktura_id)}`)).json();
  if (((f?.associatedCreditNotes ?? []) as unknown[]).length > 0) {
    throw new Feil(f.invoiceNumber ? `Faktura ${f.invoiceNumber} er alt kreditert` : "Fakturaen er alt kreditert", 409);
  }
  const body = {
    issueDate: osloDato(),
    invoiceId: Number(b.faktura_id),
    creditNoteText: String(b.tekst ?? "").slice(0, 500) || undefined,
  };
  const r = await fiken("creditNotes/full", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  await synk();
  return { ok: true, kreditnota_id: idFraLocation(r) };
}

/** Finner fakturaen appen nettopp laget via Fiken-nettsiden (nyeste til kunden med samme beløp) */
async function finnFaktura(b: any) {
  const kunde = Number(b.kunde_id), belop = ore(Number(b.belop));
  const r = await fiken(`invoices?customerId=${kunde}&pageSize=100&issueDateGe=${osloDato(new Date(Date.now() - 3 * 86400000))}`);
  const liste = (await r.json()) as any[];
  const treff = liste.filter((f) => Math.abs(Number(f.gross ?? 0) - belop) <= 1).sort((a, c) => Number(c.invoiceNumber) - Number(a.invoiceNumber))[0];
  if (!treff) throw new Feil("Fant ikke fakturaen i Fiken", 404);
  await synk();
  return { ok: true, fakturanr: treff.invoiceNumber, faktura_id: treff.invoiceId };
}

/** Saldoen på en konto (f.eks. 1920:10001) i Fiken ved slutten av en dato, i kroner */
async function saldo(b: any) {
  const kode = String(b.kontokode ?? "");
  const dato = String(b.dato ?? "");
  if (!/^\d{4}(:\d+)?$/.test(kode) || !/^\d{4}-\d{2}-\d{2}$/.test(dato)) throw new Feil("Mangler konto eller dato");
  const r = await fiken(`accountBalances/${encodeURIComponent(kode)}?date=${dato}`);
  const j = await r.json();
  return { ok: true, konto: j.code, navn: j.name, saldo: Number(j.balance ?? 0) / 100 };
}

/** Fri postering (internt bilag) mellom resultatkontoer, uten bank. Vipps-bilaget legges ved når vipps_arrangement er med.
 *  Brukes for Vipps (Tor 6.12.2026): inntekten føres som Vipps-salg (3908) og overføres til
 *  Arrangementer (6861) med arrangementet i teksten, så kostnaden der blir netto. */
async function omfor(b: any) {
  const dato = String(b.dato ?? "");
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dato)) throw new Feil("Mangler dato");
  // Én linje (debet/kredit/belop/tekst) eller flere (linjer: [...]) – f.eks. en Vipps-utbetaling som gjelder flere arrangementer
  const rå: any[] = Array.isArray(b.linjer) ? b.linjer : [b];
  const linjer = rå.map((l) => ({
    fra: String(l.debet ?? ""), til: String(l.kredit ?? ""), belop: ore(Number(l.belop)), tekst: String(l.tekst ?? "").trim().slice(0, 200),
  })).filter((l) => l.belop !== 0);
  if (!linjer.length) throw new Feil("Mangler beløp");
  for (const l of linjer) {
    if (!/^\d{4}$/.test(l.fra) || !/^\d{4}$/.test(l.til)) throw new Feil("Mangler kontoene");
    if (!(l.belop > 0)) throw new Feil("Beløpet må være positivt");
    if (!l.tekst) throw new Feil("Mangler tekst");
  }
  const tekst = String(b.tekst ?? linjer[0].tekst).trim().slice(0, 200);
  const body = {
    description: tekst,
    open: false,
    journalEntries: linjer.map((l) => ({ description: l.tekst, date: dato, lines: [{ amount: l.belop, debitAccount: l.fra, creditAccount: l.til }] })),
  };
  // Reserveres i databasen FØR føringen, så samme flytting eller overføring aldri føres to ganger – fra to enheter, eller på nytt
  // etter at appen ble lukket mens Fiken svarte (feiljakt 2026-12-22-ko-regnskap-56). Eldre apper sender ingen nøkkel og går som før.
  const kjop = Number(b.kjop_id) || 0;
  const nokler: string[] = Array.isArray(b.nokler) ? [...new Set<string>(b.nokler.map((n: unknown) => String(n)).filter(Boolean))] : [];
  if (kjop && linjer.length !== 1) throw new Feil("En kontoflytting har én linje");
  const lost = kjop ? await reserverFlytting(kjop, linjer[0].til, linjer[0].fra, String(b.navn ?? "").trim() || null, dato) : null;
  if (nokler.length && await reserverOmforing(nokler)) return { ok: true, fantes: true, bilag: [], bilag_feil: [] };
  let r: Response;
  try {
    r = await fiken("generalJournalEntries", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  } catch (err) {
    // Avvist av Fiken (4xx): ikke ført, reservasjonen tas bort. Ellers er det uvisst, og den blir stående.
    const avvist = /^Fiken svarte 4\d\d/.test((err as Error)?.message ?? "");
    try {
      if (lost) await lost(avvist ? "avvist" : "uvisst");
      if (nokler.length && avvist) await sql`delete from public.regnskap_omfort where nokkel = any(${nokler}) and status = 'forer'`;
      else if (nokler.length) await sql`update public.regnskap_omfort set status = 'uvisst', oppdatert = now() where nokkel = any(${nokler})`;
    } catch (e) { console.error("omfor-reservasjon", (e as Error).message); }
    throw err;
  }
  const id = idFraLocation(r);
  // Føringen er gjort: feiler bare merkingen, blir den stående som «føres» og regnes som uvisst – aldri ført på nytt av seg selv
  try {
    if (lost) await lost("fort");
    if (nokler.length) await sql`update public.regnskap_omfort set status = 'fort', fiken_id = ${id}, oppdatert = now() where nokkel = any(${nokler})`;
  } catch (e) { console.error("omfor-merking", (e as Error).message); }
  // Vipps (Tor 7.12.2026): ett bilag per arrangement, lagt ved den interne posteringen
  const arr: string[] = Array.isArray(b.vipps_arrangement) ? b.vipps_arrangement.map(String) : [];
  // Posteringen er alt laget: en feil i vedleggsdelen skal ikke se ut som om hele føringen feilet
  // (da kunne den bli ført en gang til for hånd). Appen viser bilag_feil.
  let v: { bilag: string[]; bilag_feil: string[] };
  try { v = await vippsLeggVed(dato, arr, r.headers.get("location")); }
  catch (e) { v = { bilag: [], bilag_feil: arr.map((a) => `${a}: ${(e as Error).message}`) }; }
  return { ok: true, id, ...v };
}

/** Reserverer flyttingen av et kjøp fra én konto til en annen. Kontoen appen flytter fra, må være den kjøpet står på nå
 *  (regnskap_konto_flyttet) – ellers har den andre enheten flyttet det. Svarer med en funksjon som avslutter reservasjonen. */
async function reserverFlytting(kjop: number, fra: string, til: string, navn: string | null, dato: string) {
  const forrige = await sql.begin(async (t) => {
    await t`select pg_advisory_xact_lock(hashtext(${"regnskap-konto-flytt:" + kjop}))`;
    const [f] = await t`select kode, navn, dato::text as dato, fra, status, oppdatert > now() - interval '3 minutes' as nylig
                          from public.regnskap_konto_flyttet where kjop_id = ${kjop}`;
    if (f?.status === "forer" && f.nylig) throw new Feil("kjøpet flyttes akkurat nå, kanskje fra en annen enhet. Vent litt og åpne det på nytt.", 409);
    if (f && f.kode !== fra) throw new Feil(`kjøpet er alt flyttet til ${f.kode}. Lukk det og åpne det på nytt.`, 409);
    await t`insert into public.regnskap_konto_flyttet (kjop_id, kode, navn, dato, fra, status) values (${kjop}, ${til}, ${navn}, ${dato}, ${fra}, 'forer')
            on conflict (kjop_id) do update set kode = excluded.kode, navn = excluded.navn, dato = excluded.dato, fra = excluded.fra, status = 'forer', oppdatert = now()`;
    return f ?? null;
  });
  return async (utfall: "fort" | "uvisst" | "avvist") => {
    if (utfall !== "avvist") {
      await sql`update public.regnskap_konto_flyttet set status = ${utfall}, oppdatert = now() where kjop_id = ${kjop} and kode = ${til}`;
    } else if (forrige) {
      await sql`update public.regnskap_konto_flyttet set kode = ${forrige.kode}, navn = ${forrige.navn}, dato = ${forrige.dato}, fra = ${forrige.fra},
                  status = ${forrige.status === "forer" ? "uvisst" : forrige.status}, oppdatert = now() where kjop_id = ${kjop} and status = 'forer'`;
    } else {
      await sql`delete from public.regnskap_konto_flyttet where kjop_id = ${kjop} and status = 'forer'`;
    }
  };
}

/** Reserverer nøklene til en overføring. Sant når den alt er ført (ingenting mer å gjøre). */
async function reserverOmforing(nokler: string[]): Promise<boolean> {
  return await sql.begin(async (t) => {
    await t`select pg_advisory_xact_lock(hashtext('regnskap-omfort'))`;
    const finnes = await t`select nokkel, status, oppdatert > now() - interval '3 minutes' as nylig from public.regnskap_omfort where nokkel = any(${nokler})`;
    if (finnes.length === nokler.length && finnes.every((f) => f.status === "fort")) return true;
    if (finnes.some((f) => f.status === "forer" && f.nylig)) throw new Feil("overføringen føres akkurat nå. Vent litt og prøv igjen.", 409);
    // 504: appen sier «uvisst» og ber Tor se etter i Fiken, som ved tidsavbrudd
    if (finnes.some((f) => f.status !== "fort")) throw new Feil("Det er uvisst om overføringen ble ført sist. Se etter den i Fiken.", 504);
    if (finnes.length) throw new Feil("en del av overføringen er alt ført. Se etter den i Fiken.", 409);
    await t`insert into public.regnskap_omfort (nokkel) select unnest(${nokler}::text[])`;
    return false;
  });
}

/** Bilag legges ved et bilag (journalEntries/{id}/attachments) – generalJournalEntries har ingen attachments
 *  (Tor 8.12.2026: «Fiken svarte 404» på Quizkveld). Finner bilagene fra Location, ellers samme dato og tekst. */
async function vippsLeggVed(dato: string, arr: string[], location: string | null = null) {
  const vedlagt: string[] = [], feil: string[] = [];
  if (!arr.length) return { bilag: vedlagt, bilag_feil: feil };
  type Bilag = { id: number; tekst: string };
  let bilag: Bilag[] = [];
  const samle = (j: any) => {
    const liste = Array.isArray(j) ? j : [j, ...(j?.journalEntries ?? []), ...(j?.entries ?? [])];
    for (const e of liste) if (e?.journalEntryId) bilag.push({ id: Number(e.journalEntryId), tekst: String(e.description ?? "") });
  };
  // Reserven «første bilag» brukes bare når bilagene kom fra Location (samme føring) – fra datosøket kan første
  // postering høre til et annet arrangement (feiljakt 12.12, K1 / 2026-12-09-regnskap-vipps-feil-postering)
  let fraLocation = false;
  if (location) { try { samle(await (await fiken(location)).json()); fraLocation = bilag.length > 0; } catch { /* prøver dato under */ } }
  if (!bilag.length) {
    const j = await (await fiken(`journalEntries?date=${dato}&pageSize=100`)).json();
    // Bare samme dato, Vipps i teksten og uten vedlegg fra før (ikke legg ved to ganger)
    samle((Array.isArray(j) ? j : []).filter((e: any) => String(e?.date ?? "") === dato &&
      /overført fra Vipps-salg/i.test(String(e?.description ?? "")) && !(e?.attachments?.length)));
  }
  for (const a of arr) {
    try {
      const mål = bilag.find((x) => x.tekst.includes(a)) ?? (fraLocation ? bilag[0] : undefined);
      if (!mål) throw new Feil("fant ikke posteringen i Fiken – legg Vipps-bilaget ved selv", 404);
      const fil = await vippsBilag(a);
      await lastOpp(`journalEntries/${mål.id}/attachments`, fil);
      vedlagt.push(fil.filnavn);
    } catch (e) { feil.push(`${a}: ${(e as Error).message}`); }
  }
  return { bilag: vedlagt, bilag_feil: feil };
}

// ---------- Vipps-bilag (ett per arrangement, Tor 7.12.2026) ----------
// Lages fra public.regnskap_vipps_del (Vipps sin oppgjørsrapport, delt på arrangement). Standardskrift (WinAnsi):
// æøå, «», – og · går, men ikke minustegnet (−), så vi bruker bindestrek.
const krTekst = (x: number) => (x < 0 ? "-" : "") + Math.abs(x).toFixed(2).replace(/\B(?=(\d{3})+(?!\d))/g, " ").replace(".", ",");
const OM_ARR: Record<string, string> = {
  "Kurs for nye tillitsvalgte 19.–21.5.2026": "Kurs for nye tillitsvalgte i regi av forbundet (NLF), 19.–21. mai 2026. Vipps-salg under kurset 19. og 20. mai.",
  "Kasserer- og sekretærkurs 27.–28.5.2026": "Kasserer- og sekretærkurs i regi av forbundet (NLF), 27.–28. mai 2026. Vipps-salg under kurset 27. mai.",
};
async function vippsBilag(arrangement: string) {
  const deler = await sql`
    select d.utbetalingsnr, v.vippsnr, v.utbetalt::text as utbetalt, d.brutto::float8 as brutto, d.gebyr::float8 as gebyr,
           d.netto::float8 as netto, v.netto::float8 as hele, d.brutto_foring
    from public.regnskap_vipps_del d join public.regnskap_vipps v using (utbetalingsnr)
    where d.arrangement = ${arrangement} order by v.utbetalt, d.utbetalingsnr`;
  if (!deler.length) throw new Feil("Fant ikke arrangementet i Vipps-oppgjøret", 404);
  const pdf = await PDFDocument.create();
  pdf.setTitle(`Vipps-bilag ${arrangement}`); pdf.setAuthor("Lokomotivpersonalets Forening Oslo");
  const f = await pdf.embedFont(StandardFonts.Helvetica), fb = await pdf.embedFont(StandardFonts.HelveticaBold);
  const B = 595.28, H = 841.89, M = 45;
  let side = pdf.addPage([B, H]), y = H - M;
  const ny = () => { side = pdf.addPage([B, H]); y = H - M; };
  const skriv = (t: string, str = 9.5, font = f, farge = rgb(0, 0, 0)) => {
    const ord = t.split(" "); let linje = "";
    for (const o of ord) {
      const prøv = linje ? `${linje} ${o}` : o;
      if (font.widthOfTextAtSize(prøv, str) > B - 2 * M && linje) { if (y < M + 20) ny(); side.drawText(linje, { x: M, y, size: str, font, color: farge }); y -= str * 1.35; linje = o; }
      else linje = prøv;
    }
    if (linje) { if (y < M + 20) ny(); side.drawText(linje, { x: M, y, size: str, font, color: farge }); y -= str * 1.35; }
  };
  const sum = (k: "brutto" | "gebyr" | "netto") => deler.reduce((a: number, d: any) => a + Number(d[k]), 0);
  skriv(`Vipps-bilag: ${arrangement}`, 15, fb); y -= 4;
  // Perioden er utbetalingene bilaget gjelder – før sto en fast periode fra da rapporten ble hentet første gang (gjennomgang 21.12.2026)
  const datoer = deler.map((d: any) => String(d.utbetalt ?? "").slice(0, 10)).filter(Boolean).sort();
  const norsk = (iso: string) => { const [å, m, d] = iso.split("-").map(Number); return `${d}.${m}.${å}`; };
  const periode = datoer.length ? (datoer[0] === datoer[datoer.length - 1] ? norsk(datoer[0]) : `${norsk(datoer[0])}–${norsk(datoer[datoer.length - 1])}`) : "";
  skriv(`Lokomotivpersonalets Forening Oslo, org.nr. 997 107 543. Internt bilag laget av kasserer fra Vipps sin oppgjørsrapport (Vipps-portalen${periode ? ", utbetalinger " + periode : ""}).`);
  if (OM_ARR[arrangement]) skriv(OM_ARR[arrangement]);
  const steder = [...new Set(deler.map((d: any) => Number(d.vippsnr)))].sort();
  skriv("Salgssted: " + steder.map((n) => n === 565897 ? "Vippsnummer 565897 «Osloforeningen» (salg på stedet)" : `Vipps på nettsiden, ${n} (billettsalg/påmelding)`).join("; ") + ".");
  y -= 6;
  skriv(`Brutto (solgt) ${krTekst(sum("brutto"))}   ·   Vipps-gebyr ${krTekst(-sum("gebyr"))}   ·   Netto (inn på banken) ${krTekst(sum("netto"))}`, 11, fb);
  y -= 6; skriv("Slik føres det", 11, fb);
  if (deler.some((d: any) => d.brutto_foring)) skriv("Nettbutikken: banklinja føres som Vipps-salg (3908). Internt bilag: brutto overføres fra 3908 til 6861 Arrangementer med arrangementet i teksten, og gebyret føres på 7770 Bank- og kortgebyr.");
  if (deler.some((d: any) => !d.brutto_foring)) skriv("Vippsnummeret (565897): banklinja føres som Vipps-salg (3908). Internt bilag: netto overføres fra 3908 til 6861 Arrangementer med arrangementet i teksten.");
  y -= 6; skriv(`Utbetalinger fra Vipps (${deler.length})`, 11, fb);
  skriv("Én rad per banklinje fra Vipps Mobilepay AS («Utb. <nr>»). * = utbetalingen gjelder også et annet arrangement: hele bankbeløpet står i siste kolonne, dette arrangementets del i de andre.", 8.5);
  y -= 2;
  // Kolonnene: tre tekstkolonner fra venstre, fire beløp høyrestilt
  const venstre = [M, M + 62, M + 120], hoyre = [M + 300, M + 370, M + 440, B - M];
  const rad = (c: string[], font = f) => {
    if (y < M + 20) ny();
    c.forEach((t, i) => {
      const x = i < 3 ? venstre[i] : hoyre[i - 3] - font.widthOfTextAtSize(t, 8.5);
      side.drawText(t, { x, y, size: 8.5, font });
    });
    y -= 12;
  };
  rad(["Utb.nr", "Vippsnr", "I banken", "Brutto", "Gebyr", "Netto", "Hele linja"], fb);
  for (const d of deler) {
    const delt = Math.abs(Number(d.netto) - Number(d.hele)) > 0.004;
    rad([String(d.utbetalingsnr), String(d.vippsnr), String(d.utbetalt), krTekst(Number(d.brutto)), krTekst(-Number(d.gebyr)), krTekst(Number(d.netto)), krTekst(Number(d.hele)) + (delt ? " *" : "")]);
  }
  rad(["Sum", "", "", krTekst(sum("brutto")), krTekst(-sum("gebyr")), krTekst(sum("netto")), ""], fb);
  const filnavn = `Vipps-bilag ${arrangement}.pdf`;
  return { bytes: await pdf.save(), type: "application/pdf", filnavn };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  try {
    await sjekkTilgang(req);
    const handling = new URL(req.url).pathname.split("/").filter(Boolean).pop();
    const b = req.method === "POST" ? await req.json().catch(() => ({})) : {};
    switch (handling) {
      case "dokument": {
        const f = await hentDokument(Number(b.document_id));
        return new Response(f.bytes, { headers: { ...cors, "content-type": f.type, "x-filnavn": encodeURIComponent(f.filnavn) } });
      }
      case "vedlegg": {
        const f = await hentVedlegg(Number(b.id));
        return new Response(f.bytes, { headers: { ...cors, "content-type": f.type, "x-filnavn": encodeURIComponent(f.filnavn) } });
      }
      case "send_til_innboks": return json(await sendTilInnboks(b));
      case "bokfor_kjop": return json(await bokforKjopLast(b));
      case "lag_faktura": return json(await lagFakturaEnGang(b));
      case "betaling_sjekk": return json(await betalingSjekk(b));
      case "send_faktura": return json(await sendFaktura(b));
      case "ny_kontakt": return json(await nyKontakt(b));
      case "kjop_linjer": return json(await kjopLinjer(b));
      case "last_opp": return json(await lastOppFil(b));
      case "vedlegg_kjop": return json(await vedleggKjop(b));
      case "slett_innboks": return json(await slettInnboks(b));
      case "finn_faktura": return json(await finnFaktura(b));
      case "saldo": return json(await saldo(b));
      case "krediter": return json(await medLas("regnskap-krediter:" + Number(b.faktura_id), "Fakturaen krediteres akkurat nå. Vent litt og åpne den på nytt.", () => krediter(b)));
      case "omfor": return json(await omfor(b));
      case "vipps_legg_ved": return json(await vippsLeggVed(String(b.dato ?? ""), (Array.isArray(b.arrangement) ? b.arrangement : [b.arrangement]).map(String)));
      case "vipps_bilag": {
        const f = await vippsBilag(String(b.arrangement ?? ""));
        return new Response(f.bytes, { headers: { ...cors, "content-type": f.type, "x-filnavn": encodeURIComponent(f.filnavn) } });
      }
      case "oppdater": { await sql`select fiken.kjor()`; return json({ ok: true }); }
      default: throw new Feil("Ukjent handling", 404);
    }
  } catch (e) {
    const f = e instanceof Feil ? e : new Feil((e as Error).message ?? "Ukjent feil", 500);
    return json({ feil: f.message, ...f.mer }, f.status);
  }
});
