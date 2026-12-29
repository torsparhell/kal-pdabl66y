// regnskap-soknad – «Søknad om utgiftsdekning» fra en e-post til ETT kjøp i Fiken (Tor 7.12.2026).
//
// Tor: «Dette er å regne som en søknad om utgiftsdekning med alle disse linjene og hvert sitt vedlegg og alt
// henger sammen som en søknad, ett Kjøp, 1 sak til jernbanekonferanse-gruppa, 1 utbetaling.»
// Eksempel: en innleder sendte reiseregning + 4 kvitteringer 6.12.2026.
//
// Brev sender bare e-posten til Fiken («Send til Fiken») og merker den i regnskap_soknad (RPC regnskap_soknad_ny,
// Tor 7.12.2026: «i Brev skal det bare stå at det skal sendes til Fiken. Mens i Regnskap som mottar den må den
// da forstå det som ett kjøp»). Regnskap viser filene som ÉN søknad (Innboks → «Søknader om utgiftsdekning»)
// og kaller denne funksjonen. Etter registreringen fjernes de løse kopiene i Fiken-innboksen.
//
//   forslag   { message_id }  → personen, kontonummeret, én linje per utgift (med kvitteringen som hører til),
//                               kontoen (6863 Jernbanekonferansen osv.), summen og det som ikke stemmer.
//                               Bare lesing – innholdet kommer fra innsamlingen (innsamling.epost/vedlegg).
//   registrer { message_id, konto, linjer[], kontakt_id?, navn, kontonr, dato } – bare når Tor har trykket i Regnskap:
//                               leverandør (lages med kontonummeret om den mangler) → kjøpsutkast med alle
//                               linjene → alle vedleggene (skjema + kvitteringer) → kjøpet registreres, ubetalt,
//                               så det betales som ÉN utbetaling (Fiken → bank/Aritma).
//
// Deployes som én fil (index.ts) til Edge-funksjonen regnskap-soknad (verify_jwt på, og is_owner() sjekkes her).
// Fiken-nøkkelen ligger i Vault (fiken.token()). Bare Tor (is_owner()).
import { tokenKrav } from "../_felles/tilgang.ts";
import postgres from "npm:postgres@3.4.5";
import { fikenFeiltekst } from "../_felles/fiken-feil.ts";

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
class Feil extends Error { constructor(m: string, public status = 400) { super(m); } }

async function sjekkTilgang(req: Request) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) throw new Feil("Ikke logget inn", 401);
  const r = await fetch(`${SUPA}/auth/v1/user`, { signal: AbortSignal.timeout(10000), headers: { Authorization: `Bearer ${jwt}`, apikey: req.headers.get("apikey") ?? SERVICE } });
  if (!r.ok) throw new Feil("Ikke logget inn", 401);
  const u = await r.json();
  const ok = await sql.begin(async (t) => {
    await t`select set_config('request.jwt.claims', ${JSON.stringify({ ...tokenKrav(jwt), sub: u.id, app_metadata: u.app_metadata ?? {} })}, true)`;
    const [x] = await t`select public.is_owner() as ok`;
    return x?.ok === true;
  });
  if (!ok) throw new Feil("Ikke tilgang", 403);
}

let token: string | null = null;
async function fiken(sti: string, init: RequestInit = {}) {
  if (!token) { const [r] = await sql`select fiken.token() as t`; token = r?.t ?? null; }
  if (!token) throw new Feil("Fiken-nøkkelen mangler i Vault", 500);
  // Tidsgrense (feiljakt 2026-12-09-regnskap-soknad-tidsgrense): et hengende kall skal ikke la kjøpet bli laget uten at vi vet det
  const r = await fetch(sti.startsWith("http") ? sti : `${FIKEN}/${sti}`, { signal: AbortSignal.timeout(60000), ...init, headers: { ...(init.headers ?? {}), Authorization: `Bearer ${token}` } });
  if (!r.ok) {
    throw new Feil(fikenFeiltekst(r.status, await r.text(), "regnskap-soknad"), 502);
  }
  return r;
}
const idFraLocation = (r: Response) => Number((r.headers.get("location") ?? "").split("/").pop()) || null;
/** Datoen i Norge (ikke UTC – rett etter midnatt ble det dagen før) */
const osloDato = (d: Date = new Date()) => d.toLocaleDateString("sv-SE", { timeZone: "Europe/Oslo" });
const utenForstavelse = (s: string) => (s ?? "").toLowerCase().replace(/^((vs|fw|fwd|sv|re):\s*)+/, "").trim();

// ---------- beløp ----------
const kroner = (ore: number) => {
  const h = Math.trunc(ore / 100), o = String(ore % 100).padStart(2, "0");
  return `${String(h).replace(/\B(?=(\d{3})+(?!\d))/g, " ")},${o} kr`;
};
const BELOP = /(?<![\d])(\d{1,3}(?:[ .,\u00a0\u202f]\d{3})+|\d+)(?:([.,])(\d{2}))?(?![\d])/g;
/** Alle beløp på en linje, i øre. «1,089.00», «1 089,00», «2184,05», «kr 236» */
function belopPaLinje(linje: string): number[] {
  const ut: number[] = [];
  for (const m of linje.replace(/[\u00a0\u202f]/g, " ").matchAll(BELOP)) {
    const heltall = m[1].replace(/[ .,]/g, "");
    if (heltall.length > 7) continue;            // telefon- og kontonumre
    if (!m[3] && !/(kr|nok)\s*$/i.test(linje.slice(0, m.index!)) && !/^\s*(kr|nok|,-)/i.test(linje.slice(m.index! + m[0].length))) continue;
    ut.push(Number(heltall) * 100 + Number(m[3] ?? 0));
  }
  return ut;
}
/** Måter et beløp kan stå skrevet på i en kvittering */
function skrivemater(ore: number): RegExp {
  const kr = Math.floor(ore / 100), d = String(ore % 100).padStart(2, "0");
  const tusen = (sep: string) => String(kr).replace(/\B(?=(\d{3})+(?!\d))/g, sep);
  const former = new Set<string>();
  for (const sep of ["", " ", ".", ","]) for (const des of [",", "."]) if (sep !== des) former.add(`${tusen(sep)}${des}${d}`);
  if (d === "00") { former.add(String(kr)); former.add(tusen(" ")); }
  const alt = [...former].map((f) => f.replace(/[.]/g, "\\.").replace(/ /g, "[ \\u00a0\\u202f]")).join("|");
  return new RegExp(`(?<![\\d.,])(?:${alt})(?![\\d]|[.,]\\d)`);
}
const DATO = /\b(\d{1,2})\.?\s*(jan|feb|mar|apr|mai|may|jun|jul|aug|sep|okt|oct|nov|des|dec)[a-z]*\.?\s*(\d{4})?|\b\d{1,2}\.\d{1,2}\.(\d{2,4})?\b|\b\d{4}-\d{2}-\d{2}\b/i;
const SUMORD = /\b(totalt?|sum|refusjon|å utbetale|til utbetaling|forskuttert|godkjent|saldo)\b/i;

type Vedlegg = { id: number; filnavn: string; mime: string; tekst: string | null; storrelse: number };
type Linje = { tekst: string; dato: string | null; belop: number; vedlegg_id: number | null; vedlegg_navn: string | null };

const erSkjema = (v: Vedlegg) =>
  /reiseregning|utlegg|refusjon|utgiftsdekning|reiseoppgj|skjema/i.test(v.filnavn) ||
  /\b(reiseregning|refusjon|utgiftsdekning|reiseoppgjør)\b/i.test((v.tekst ?? "").slice(0, 600));

/** Linjene i skjemaet: hver linje med et beløp som ikke er en sum */
function skjemaLinjer(tekst: string): { linjer: { tekst: string; dato: string | null; belop: number }[]; total: number | null } {
  const linjer: { tekst: string; dato: string | null; belop: number }[] = [];
  let total: number | null = null;
  for (const raa of tekst.split(/\n/)) {
    const l = raa.trim();
    // Uten datoen: «Taxi 236,00 7.10.2026» ble lest som 7,10 kr når datoen sto etter beløpet (test 22.12.2026)
    const b = belopPaLinje(l.replace(DATO, " "));
    if (!b.length) continue;
    if (SUMORD.test(l)) { if (/refusjon|å utbetale|til utbetaling|totalt?/i.test(l)) total = Math.max(total ?? 0, ...b); continue; }
    const dato = l.match(DATO)?.[0] ?? null;
    if (!dato) continue;                          // utgiftslinjer har dato; overskrifter og kontonummer har ikke
    const t = l.replace(DATO, "").replace(/\(?\s*(kr|nok)?\s*[\d .,\u00a0]+\s*(kr|nok)?\s*\)?\s*$/i, "").replace(/\s+/g, " ").trim();
    linjer.push({ tekst: t || "Utgift", dato, belop: b[b.length - 1] });
  }
  return { linjer, total };
}

function kontoFor(alt: string): string {
  if (/jernbanekonferans/i.test(alt)) return "6863";
  if (/lønnskurs|listekurs|forbundskurs/i.test(alt)) return "6864";
  if (/arrangementskomit/i.test(alt)) return "6865";
  if (/medlemsmøte|kurs\b/i.test(alt)) return "6868";
  return "7140";
}
const KONTOVALG = ["6863", "6864", "6861", "6868", "6865", "7140", "7130"];

async function finnEpost(messageId: string) {
  const id = messageId.trim().replace(/^<?/, "<").replace(/>?$/, ">");
  const [e] = await sql`select id, message_id, konto, fra, fra_navn, emne, tekst, dato from innsamling.epost
                         where message_id = ${id} order by (konto like 'kasserer%') desc, dato desc limit 1`;
  if (!e) throw new Feil("E-posten er ikke hentet inn ennå. Innsamlingen går hvert 15. minutt – prøv igjen litt senere.", 404);
  // Filene leses fra e-posten Brev FAKTISK sendte til Fiken (videresendingen), ikke fra originalen (Tor 9.12.2026):
  // originalen kan ha bilder som ligger innebygd i teksten (IMG_0189.JPG, taxikvitteringen), som innsamlingen ikke
  // lagrer som vedlegg – men Brev sender dem med. Søknaden er det som gikk til Fiken.
  // Eldre Brev-versjoner lagret ikke sendt_message_id: da finnes videresendingen på emne og tidspunkt.
  const [s] = await sql`select sendt_message_id, sendt_at from public.regnskap_soknad where message_id = ${e.message_id}`;
  let kilde: string = e.id;
  const [sendt] = s?.sendt_message_id
    ? await sql`select id from innsamling.epost where message_id = ${s.sendt_message_id} order by (konto like 'kasserer%') desc limit 1`
    : s?.sendt_at
      ? await sql`select id from innsamling.epost
                  where lower(fra) = lower(${e.konto}) and dato between ${s.sendt_at}::timestamptz - interval '10 minutes' and ${s.sendt_at}::timestamptz + interval '10 minutes'
                    and regexp_replace(lower(emne), '^((vs|fw|fwd|sv|re):\\s*)+', '') = regexp_replace(lower(${e.emne}), '^((vs|fw|fwd|sv|re):\\s*)+', '')
                    and exists (select 1 from innsamling.vedlegg v where v.epost_id = innsamling.epost.id)
                  order by abs(extract(epoch from dato - ${s.sendt_at}::timestamptz)) limit 1`
      : [];
  if (sendt?.id) kilde = sendt.id;
  const vedlegg = (await sql`select id, filnavn, coalesce(mime,'') as mime, tekst, coalesce(storrelse,0) as storrelse
                              from innsamling.vedlegg where epost_id = ${kilde} order by id`).map((v: any) => ({ ...v, id: Number(v.id) })) as unknown as Vedlegg[];
  // id er bigint – postgres.js gir den som tekst, og da kunne appen ikke lese forslaget («ikke riktig format», 8.12.2026)
  return { e, vedlegg: vedlegg.filter((v) => /pdf|image\//i.test(v.mime) || /\.(pdf|png|jpe?g|heic)$/i.test(v.filnavn)) };
}

async function forslag(b: any) {
  const { e, vedlegg } = await finnEpost(String(b.message_id ?? ""));
  const [tidligere] = await sql`select kjop_id, utkast_id, belop, registrert_at as laget from public.regnskap_soknad where message_id = ${e.message_id}`;
  const skjema = vedlegg.find(erSkjema) ?? null;
  const kvitteringer = vedlegg.filter((v) => v !== skjema);
  const advarsler: string[] = [];
  const linjer: Linje[] = [];
  const brukt = new Set<number>();
  let total: number | null = null;
  if (skjema?.tekst) {
    const s = skjemaLinjer(skjema.tekst);
    total = s.total;
    for (const l of s.linjer) {
      const k = kvitteringer.find((v) => !brukt.has(v.id) && v.tekst && skrivemater(l.belop).test(v.tekst.replace(/[\u00a0\u202f]/g, " ")));
      if (k) brukt.add(k.id);
      linjer.push({ ...l, vedlegg_id: k?.id ?? null, vedlegg_navn: k?.filnavn ?? null });
    }
    // Bilder av kvitteringer (foto, ingen tekst å lese beløpet fra): står igjen nøyaktig én linje uten kvittering
    // og nøyaktig én fil uten tekst, hører de sammen (Tor 9.12.2026: taxikvitteringen IMG_0189.JPG)
    const uten = linjer.filter((l) => !l.vedlegg_id);
    const ulest = kvitteringer.filter((v) => !brukt.has(v.id) && !(v.tekst ?? "").trim());
    if (uten.length === 1 && ulest.length === 1) {
      uten[0].vedlegg_id = ulest[0].id; uten[0].vedlegg_navn = ulest[0].filnavn; brukt.add(ulest[0].id);
      advarsler.push(`${uten[0].tekst}: satte ${ulest[0].filnavn} som kvittering (bilde – sjekk at beløpet stemmer)`);
    }
    for (const l of linjer.filter((l) => !l.vedlegg_id)) advarsler.push(`${l.tekst} (${kroner(l.belop)}) har ingen kvittering i e-posten`);
  }
  for (const k of kvitteringer.filter((v) => !brukt.has(v.id))) {
    if (skjema) advarsler.push(`${k.filnavn} passer ikke med noen linje i skjemaet`);
    else linjer.push({ tekst: k.filnavn.replace(/\.[a-z]+$/i, ""), dato: null, belop: 0, vedlegg_id: k.id, vedlegg_navn: k.filnavn });
  }
  if (!skjema) advarsler.push("Fant ikke noe reiseregnings- eller utleggsskjema – fyll inn beløpene selv");
  // Vakt (Tor 9.12.2026): filer Brev sendte til Fiken som ikke er med her, skal synes – aldri forsvinne i stillhet
  const [sk] = await sql`select filnavn from public.regnskap_soknad where message_id = ${e.message_id}`;
  for (const navn of (sk?.filnavn ?? []) as string[]) {
    if (!vedlegg.some((v) => v.filnavn === navn) && /\.(pdf|png|jpe?g|heic)$/i.test(navn)) {
      advarsler.push(`${navn} ble sendt til Fiken, men er ikke hentet inn ennå – vent til neste innsamling (hvert 15. minutt)`);
    }
  }
  const sum = linjer.reduce((s, l) => s + l.belop, 0);
  if (total != null && total !== sum) advarsler.push(`Linjene blir ${kroner(sum)}, men skjemaet sier ${kroner(total)}`);
  // Kontonummer (11 sifre) i skjemaet eller e-posten
  const alt = `${skjema?.tekst ?? ""}\n${e.tekst ?? ""}`;
  const kontonr = [...alt.matchAll(/konto(?:nummer|nr)?\.?\s*:?\s*([\d .]{11,16})/gi)]
    .map((m) => m[1].replace(/\D/g, "")).find((k) => k.length === 11) ?? null;
  if (!kontonr) advarsler.push("Fant ikke kontonummeret – det må stå på leverandøren i Fiken før utbetalingen");
  const navn = String(e.fra_navn || e.fra).trim();
  const kontakter = await sql`select contact_id, navn, data->>'bankAccountNumber' as kontonr from fiken.kontakter
                              where not coalesce(inaktiv,false) and (lower(navn) = lower(${navn}) or (${kontonr}::text is not null and data->>'bankAccountNumber' = ${kontonr}))
                              limit 1`;
  const kontoer = await sql`select kode, navn from fiken.kontoer where kode = any(${KONTOVALG})`;
  return {
    ok: true,
    navn, kontonr,
    kontakt: kontakter[0] ? { id: Number(kontakter[0].contact_id), navn: kontakter[0].navn, kontonr: kontakter[0].kontonr } : null,
    konto: kontoFor(`${e.emne} ${alt}`),
    kontoer: KONTOVALG.map((k) => ({ kode: k, navn: kontoer.find((x: any) => x.kode === k)?.navn ?? k })),
    dato: osloDato(new Date(e.dato)),
    skjema: skjema ? { id: skjema.id, navn: skjema.filnavn } : null,
    linjer, sum, total, advarsler,
    vedlegg: vedlegg.map((v) => ({ id: v.id, navn: v.filnavn })),
    registrert: tidligere ? { kjop_id: tidligere.kjop_id ? Number(tidligere.kjop_id) : null, utkast_id: tidligere.utkast_id ? Number(tidligere.utkast_id) : null,
                              belop: Number(tidligere.belop), laget: tidligere.laget } : null,
  };
}

async function hentFil(id: number) {
  const [v] = await sql`select sti, filnavn, mime from innsamling.vedlegg where id = ${id}`;
  if (!v?.sti) throw new Feil("Fant ikke vedlegget", 404);
  const r = await fetch(`${SUPA}/storage/v1/object/innsamling/${v.sti}`, { signal: AbortSignal.timeout(30000), headers: { Authorization: `Bearer ${SERVICE}`, apikey: SERVICE } });
  if (!r.ok) throw new Feil("Kunne ikke hente vedlegget fra lageret", 502);
  const bytes = new Uint8Array(await r.arrayBuffer());
  const art = filart(bytes);
  if (art) return { bytes, art, filnavn: v.filnavn as string };
  // HEIC, WebP o.l.: Fiken godtar dem ikke. Før fikk de navnet .pdf og kunne ikke åpnes (feiljakt 2026-12-22-ko-regnskap-54).
  // Lageret kan gjøre bilder om til JPEG; svaret sjekkes på innholdet, og går det ikke, stoppes det før noe er laget i Fiken.
  try {
    const j = await fetch(`${SUPA}/storage/v1/render/image/authenticated/innsamling/${v.sti}?quality=90`, { signal: AbortSignal.timeout(30000), headers: { Authorization: `Bearer ${SERVICE}`, apikey: SERVICE, Accept: "image/jpeg" } });
    const jb = new Uint8Array(await j.arrayBuffer());
    const ja = j.ok ? filart(jb) : null;
    if (ja) return { bytes: jb, art: ja, filnavn: v.filnavn as string };
  } catch { /* meldes under */ }
  throw new Feil(`Fiken godtar ikke «${v.filnavn}» (bare PDF, JPG, PNG og GIF). Ingenting er registrert.`, 422);
}
// balanse-ok: sjekken teller parenteser i regulære uttrykk; syntaksen er kjørt gjennom node
type Filart = { ext: string; type: string };
/** Hva fila er, etter innholdet – navn og mime fra e-posten kan være feil */
function filart(b: Uint8Array): Filart | null {
  const t = String.fromCharCode(...b.slice(0, 1024));
  if (b[0] === 0xff && b[1] === 0xd8) return { ext: ".jpg", type: "image/jpeg" };
  if (t.startsWith("\x89PNG")) return { ext: ".png", type: "image/png" };
  if (t.startsWith("GIF8")) return { ext: ".gif", type: "image/gif" };
  if (t.includes("%PDF-")) return { ext: ".pdf", type: "application/pdf" };
  return null;
}
/** Fiken leser filnavn i opplastingen som Latin-1 («Søknad» → «SÃ¸knad»), så vi sender vanlige tegn. Samme regel som i
 *  regnskap/index.ts (feiljakt 2026-12-22-ko-regnskap-18: søknadsbilagene var de eneste som ikke brukte den). */
function fikenTrygg(t: string): string {
  const bytt: Record<string, string> = { "æ": "ae", "Æ": "Ae", "ø": "o", "Ø": "O", "å": "a", "Å": "A",
    "·": "-", "–": "-", "—": "-", "/": "-", "«": '"', "»": '"' };
  return [...t].map((c) => bytt[c] ?? c).join("").normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .replace(/[^\x20-\x7e]/g, "").replace(/  +/g, " ").trim();
}
/** Fiken godtar bare .pdf/.png/.jpg/.jpeg/.gif i filnavnet */
function fikenFilnavn(nr: number, tittel: string, ext: string) {
  const t = fikenTrygg(tittel).replace(/[\\/:*?"<>|]/g, "-").replace(/\s+/g, " ").trim().slice(0, 80);
  return `${nr} ${t}${ext}`;
}

/** Bare ett registreringsforsøk om gangen per søknad (feiljakt 2026-12-09-regnskap-soknad-dobbel): dobbelttrykk eller
 *  nytt trykk mens serveren fortsatt jobber etter tidsavbrudd i appen skal ikke gi to kjøp. Låsen ligger i databasen
 *  (gjelder på tvers av instanser) og slippes når forbindelsen lukkes, også om funksjonen dør. */
async function registrerLast(b: any) {
  const nokkel = "regnskap-soknad:" + String(b.message_id ?? "").trim().replace(/^<?/, "<").replace(/>?$/, ">");
  const f = laasForbindelse();
  try {
    const [l] = await f`select pg_try_advisory_lock(hashtext(${nokkel})) as ok`;
    if (!l?.ok) throw new Feil("Søknaden registreres alt. Vent litt og åpne den på nytt.", 409);
    try { return await registrer(b); }
    finally { try { await f`select pg_advisory_unlock(hashtext(${nokkel}))`; } catch { /* slippes når forbindelsen lukkes */ } }
  } finally { await f.end({ timeout: 5 }).catch(() => {}); }
}

/** Leverandøren i Fiken nå: samme kontonummer, ellers samme navn (samme regel som oppslaget i databasen) */
async function leverandorIFiken(navn: string, kontonr: string): Promise<number | null> {
  const n = navn.trim().toLowerCase(), nr = kontonr.length === 11 ? kontonr : null;
  let paNavn: number | null = null;
  for (let side = 0; side < 20; side++) {
    const del = (await (await fiken(`contacts?pageSize=100&page=${side}`)).json()) as any[];
    for (const k of del) {
      if (k.inactive) continue;
      if (nr && String(k.bankAccountNumber ?? "").replace(/\D/g, "") === nr) return Number(k.contactId);
      if (paNavn === null && String(k.name ?? "").trim().toLowerCase() === n) paNavn = Number(k.contactId);
    }
    if (del.length < 100) break;
  }
  return paNavn;
}

/** Kjøpet et forsøk som ikke svarte kan ha laget: samme dato, fakturanummeret registreringen selv setter, og samme sum */
async function kjopForSoknad(dato: string, belop: number): Promise<number | null> {
  const nr = `Utgiftsdekning ${dato.split("-").reverse().join(".")}`;
  const liste = (await (await fiken(`purchases?date=${dato}&pageSize=100`)).json()) as any[];
  const treff = (Array.isArray(liste) ? liste : []).filter((k) => !k.deleted && String(k.date ?? "") === dato && String(k.identifier ?? "") === nr
    && Math.abs(((k.lines ?? []) as any[]).reduce((s, l) => s + Number(l.netPrice ?? 0) + Number(l.vat ?? 0), 0) / 100 - belop) < 0.005);
  // Flere like samme dag (to søknader med samme sum): da vet vi ikke hvilket, og stopper som før
  return treff.length === 1 ? Number(treff[0].purchaseId) || null : null;
}

async function registrer(b: any) {
  const { e, vedlegg } = await finnEpost(String(b.message_id ?? ""));
  const [tidligere] = await sql`select kjop_id from public.regnskap_soknad where message_id = ${e.message_id} and kjop_id is not null`;
  if (tidligere) throw new Feil(`Søknaden er allerede registrert i Fiken (kjøp ${tidligere.kjop_id})`, 409);
  // Et halvferdig forsøk (utkast uten kjøp) ryddes bort, så det ikke blir to utkast.
  // Er utkastet borte (404), kan forrige forsøk ha blitt et kjøp uten at svaret kom fram (feiljakt 12.12, funn 7):
  // stopp én gang og be om sjekk i Fiken. Utkastet glemmes, så neste trykk går videre (ingen ny knapp).
  const [halv] = await sql`select utkast_id, belop::float8 as belop from public.regnskap_soknad where message_id = ${e.message_id} and kjop_id is null and utkast_id is not null`;
  if (halv) {
    try { await fiken(`purchases/drafts/${halv.utkast_id}`, { method: "DELETE" }); }
    catch (err) {
      if (/svarte 404/.test((err as Error).message)) {
        // Se etter kjøpet i Fiken før utkastet glemmes: finnes det, er søknaden registrert, og neste trykk lager ikke et kjøp til
        // (sluttkontroll 22.12.2026 – før stoppet bare det første trykket, det neste registrerte søknaden en gang til)
        const d = /^\d{4}-\d{2}-\d{2}$/.test(String(b.dato)) ? String(b.dato) : osloDato();
        let funnet: number | null = null;
        try { funnet = await kjopForSoknad(d, Number(halv.belop)); } catch { /* svarer ikke Fiken, stopper vi som før */ }
        if (funnet) {
          await sql`update public.regnskap_soknad set kjop_id = ${funnet}, registrert_at = now() where message_id = ${e.message_id} and kjop_id is null`;
          throw new Feil(`Søknaden er allerede registrert i Fiken (kjøp ${funnet})`, 409);
        }
        await sql`update public.regnskap_soknad set utkast_id = null where message_id = ${e.message_id} and kjop_id is null`;
        throw new Feil("Forrige forsøk kan ha blitt registrert. Sjekk Kjøp i Fiken (Utgiftsdekning) før du registrerer igjen.", 409);
      }
      throw err;
    }
  }
  const konto = String(b.konto ?? "");
  if (!/^\d{4}$/.test(konto)) throw new Feil("Velg konto");
  const linjer = (Array.isArray(b.linjer) ? b.linjer : []).map((l: any) => ({
    tekst: String(l.tekst ?? "").trim().slice(0, 200) || "Utgift", belop: Math.round(Number(l.belop)), vedlegg_id: l.vedlegg_id ? Number(l.vedlegg_id) : null,
  })).filter((l: any) => l.belop > 0);
  if (!linjer.length) throw new Feil("Ingen linjer med beløp");
  const dato = /^\d{4}-\d{2}-\d{2}$/.test(String(b.dato)) ? String(b.dato) : osloDato();
  const idag = osloDato();

  // 0) Vedleggene hentes og sjekkes før noe lages i Fiken
  const filer = new Map<number, Awaited<ReturnType<typeof hentFil>>>();
  for (const v of vedlegg) filer.set(v.id, await hentFil(v.id));

  // 1) Leverandøren – med kontonummeret, så utbetalingen kan gå fra Fiken
  let kontakt = Number(b.kontakt_id) || null;
  const kontonr = String(b.kontonr ?? "").replace(/\D/g, "");
  if (!kontakt) {
    const navn = String(b.navn ?? e.fra_navn ?? "").trim();
    if (!navn) throw new Feil("Mangler navn på den som skal få pengene");
    // Finnes leverandøren alt (samme oppslag som forslag), brukes den – ellers ga hvert nytt forsøk en ny leverandør
    const [finnes] = await sql`select contact_id from fiken.kontakter
                               where not coalesce(inaktiv,false) and (lower(navn) = lower(${navn}) or (${kontonr.length === 11 ? kontonr : null}::text is not null and data->>'bankAccountNumber' = ${kontonr}))
                               limit 1`;
    if (finnes) kontakt = Number(finnes.contact_id);
    // Kopien i databasen hentes bare en gang i døgnet. Fikk forrige forsøk tidsavbrudd etter at Fiken hadde laget leverandøren,
    // sto den ikke der, og et nytt forsøk ga samme leverandør to ganger. Derfor spørres Fiken før en ny lages; svarer ikke
    // Fiken, stopper registreringen her og ingenting er laget (feiljakt 2026-12-22-ko4-regnskap-3)
    if (!kontakt) kontakt = await leverandorIFiken(navn, kontonr);
  }
  if (!kontakt) {
    const navn = String(b.navn ?? e.fra_navn ?? "").trim();
    const body: Record<string, unknown> = { name: navn, supplier: true, customer: false };
    if (kontonr.length === 11) body.bankAccountNumber = kontonr;
    if (e.fra) body.email = String(e.fra);
    const r = await fiken("contacts", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
    kontakt = idFraLocation(r);
    if (!kontakt) throw new Feil("Fiken ga ingen leverandør tilbake", 502);
    await sql`insert into fiken.kontakter(contact_id, navn, epost, kunde, leverandor, inaktiv, data)
              values (${kontakt}, ${navn}, ${e.fra ?? null}, false, true, false, ${sql.json({ bankAccountNumber: kontonr || null })})
              on conflict (contact_id) do nothing`;
  }

  // 2) Kjøpsutkast med alle linjene (foreningen har ikke mva)
  const utkastBody = {
    cash: false, paid: false, currency: "NOK", contactId: kontakt,
    invoiceIssueDate: dato, dueDate: idag,
    invoiceNumber: `Utgiftsdekning ${dato.split("-").reverse().join(".")}`,
    lines: linjer.map((l: any) => ({ text: l.tekst, vatType: "NONE", incomeAccount: konto, net: l.belop, gross: l.belop })),
  };
  const ru = await fiken("purchases/drafts", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(utkastBody) });
  const utkast = idFraLocation(ru);
  if (!utkast) throw new Feil("Fiken ga ikke noe utkast tilbake", 502);
  await sql`insert into public.regnskap_soknad(message_id, epost_id, emne, person, filnavn, belop, konto, utkast_id)
            values (${e.message_id}, ${e.id}, ${e.emne}, ${String(b.navn ?? e.fra_navn ?? "")}, ${vedlegg.map((v) => v.filnavn)},
                    ${linjer.reduce((s: number, l: any) => s + l.belop, 0) / 100}, ${konto}, ${utkast})
            on conflict (message_id) do update set utkast_id = excluded.utkast_id, belop = excluded.belop, konto = excluded.konto, epost_id = excluded.epost_id`;

  // 3) Vedleggene: skjemaet først, så kvitteringene i linjenes rekkefølge, nummerert så de passer med linjene
  const rekke: { id: number; tittel: string }[] = [];
  const skjema = vedlegg.find(erSkjema);
  if (skjema) rekke.push({ id: skjema.id, tittel: "Søknad – " + skjema.filnavn.replace(/\.[a-z]+$/i, "") });
  linjer.forEach((l: any) => { if (l.vedlegg_id && !rekke.some((r) => r.id === l.vedlegg_id)) rekke.push({ id: l.vedlegg_id, tittel: l.tekst }); });
  for (const v of vedlegg) if (!rekke.some((r) => r.id === v.id)) rekke.push({ id: v.id, tittel: v.filnavn.replace(/\.[a-z]+$/i, "") });
  const vedleggFeil: string[] = [];
  for (const [i, r] of rekke.entries()) {
    try {
      const f = filer.get(r.id) ?? await hentFil(r.id);
      const navn = fikenFilnavn(i + 1, r.tittel, f.art.ext);
      const fd = new FormData();
      fd.append("filename", navn);
      fd.append("file", new Blob([f.bytes], { type: f.art.type }), navn);
      await fiken(`purchases/drafts/${utkast}/attachments`, { method: "POST", body: fd });
    } catch (err) { vedleggFeil.push(`${r.tittel}: ${(err as Error).message}`); }
  }
  if (vedleggFeil.length) {
    return { ok: false, utkast_id: utkast, feil: `Utkastet ligger i Fiken, men ${vedleggFeil.length} vedlegg kom ikke med, så kjøpet er ikke registrert: ${vedleggFeil.join("; ")}` };
  }

  // 4) Registrer kjøpet (ubetalt) – betales som én utbetaling fra Fiken.
  // Bare selve registreringen står i try (feiljakt 12.12, funn 7): feiler oppryddingen etterpå, er kjøpet laget likevel.
  let kjop: number | null;
  try {
    kjop = idFraLocation(await fiken(`purchases/drafts/${utkast}/createPurchase`, { method: "POST" }));
  } catch (err) {
    const m = (err as Error).message ?? "";
    // Tidsavbrudd, brutt forbindelse eller 5xx fra Fiken: kjøpet kan være laget
    const uvisst = !(err instanceof Feil) || /svarte 5/.test(m);
    return { ok: false, utkast_id: utkast, uvisst,
             feil: uvisst ? "Uvisst om søknaden ble registrert. Sjekk Kjøp i Fiken før du prøver igjen."
                          : `Utkastet med alle vedleggene ligger i Fiken under Kjøp → Utkast, men registreringen feilet: ${m}` };
  }
  // kjop_id lagres med ett nytt forsøk – mangler den, stopper neste forsøk på det borte utkastet (404) i stedet for å lage et kjøp til
  for (let i = 0; i < 2; i++) {
    try { await sql`update public.regnskap_soknad set kjop_id = ${kjop}, registrert_at = now() where message_id = ${e.message_id}`; break; }
    catch { await new Promise((r) => setTimeout(r, 500)); }
  }
  let ryddet = 0;
  try { ryddet = await ryddInnboks(e, vedlegg); } catch { /* ligger igjen – vises i Innboks */ }
  try {
    for (const v of vedlegg) {
      await sql`insert into public.regnskap_sendt(vedlegg_id, epost_id, filnavn, svar) values (${v.id}, ${e.id}, ${v.filnavn}, ${"søknad – kjøp " + kjop})
                on conflict (vedlegg_id) do update set sendt_at = now(), svar = excluded.svar`;
    }
  } catch { /* merkingen er bare til visning */ }
  try { await sql`select fiken.kjor()`; } catch { /* synken tar den neste gang */ }
  return { ok: true, kjop_id: kjop, utkast_id: utkast, antall_vedlegg: rekke.length, ryddet };
}

/** Fjerner de løse kopiene Brev sendte til Fiken-innboksen for DENNE søknaden – aldri bilag fra andre saker
 *  (feiljakt 2026-12-09-regnskap-soknad-sletter-innboks: før ble alle ubrukte filer med samme navn slettet, f.eks. IMG_0189.JPG).
 *  Fiken-innboksen har ingen kobling til e-posten, så bilagene velges ut på dokument-id: bare de som kom inn rett etter at
 *  Brev sendte søknaden (sendt_at), ett dokument per fil søknaden selv sendte (det nærmeste i tid), og aldri ett med
 *  e-postemne fra en annen e-post. Uten sendt_at slettes ingenting (de ligger da igjen i Innboks). */
async function ryddInnboks(e: any, vedlegg: Vedlegg[]): Promise<number> {
  const [sk] = await sql`select filnavn, sendt_at, emne from public.regnskap_soknad where message_id = ${e.message_id}`;
  if (!sk?.sendt_at) return 0;
  const filer: string[] = (sk.filnavn as string[] | null)?.length ? sk.filnavn : vedlegg.map((v) => v.filnavn);
  if (!filer.length) return 0;
  const kandidater = await sql`select document_id, filnavn, navn, beskrivelse, coalesce(opprettet, forst_sett) as t from fiken.innboks
                               where ubrukt and (filnavn = any(${filer}) or navn = any(${filer}))
                                 and coalesce(opprettet, forst_sett) between ${sk.sendt_at}::timestamptz - interval '5 minutes'
                                                                         and ${sk.sendt_at}::timestamptz + interval '3 hours'`;
  const emner = [utenForstavelse(sk.emne ?? ""), utenForstavelse(e.emne ?? "")].filter(Boolean);
  const avstand = (k: any) => Math.abs(new Date(k.t).getTime() - new Date(sk.sendt_at).getTime());
  const valgt = new Set<number>();
  for (const fil of filer) {
    const k = kandidater
      .filter((k: any) => (k.filnavn === fil || k.navn === fil) && !valgt.has(Number(k.document_id)))
      .filter((k: any) => {
        const m = String(k.beskrivelse ?? "").match(/^Epost-emne:\s*(.*)$/i);
        return !m || !emner.length || emner.includes(utenForstavelse(m[1]));
      })
      .sort((a: any, b: any) => avstand(a) - avstand(b))[0];
    if (k) valgt.add(Number(k.document_id));
  }
  let ryddet = 0;
  for (const id of valgt) {
    try { await fiken(`inbox/${id}`, { method: "DELETE" }); ryddet++; } catch { /* ligger igjen – vises i Innboks */ }
  }
  return ryddet;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  try {
    await sjekkTilgang(req);
    const handling = new URL(req.url).pathname.split("/").filter(Boolean).pop();
    const b = await req.json().catch(() => ({}));
    if (handling === "forslag") return json(await forslag(b));
    if (handling === "registrer") return json(await registrerLast(b));
    throw new Feil("Ukjent handling", 404);
  } catch (e) {
    const f = e instanceof Feil ? e : new Feil((e as Error).message ?? "Ukjent feil", 500);
    return json({ feil: f.message }, f.status);
  }
});
