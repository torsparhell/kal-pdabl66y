// Regnskap – e-postindeksen (Tor 10.12.2026: «se gjennom alle bilagene først og så grupper de korrekt med en gang.
// Cache resultatet, ikke søk det opp linje for linje. Gjør dette for alle vedlegg og bilag alltid»).
//
//   POST /regnskap-epostindeks  {kursdatoer: true} – leser hvilke dager kurskostnadene gjelder (regnskap_kurs_gjelder)
//   POST /regnskap-epostindeks  {}   – Tors innlogging, eller header x-regnskap-nokkel = vault «regnskap_mottak» (pg_cron)
// Leser e-post i ALLE postkassene (public.regnskap_epost_konto, Tor 11.12.2026) rundt datoene til de ikke-førte banklinjene
// (begge fortegn), nyeste først. Hver e-post leses ÉN gang: vedleggene lagres med fil-hash og beløp i
// public.regnskap_epost_lest/_vedlegg, og selve e-postteksten som indeks −1 når den har et beløp (kvitteringer uten vedlegg).
// uid = nr * 10 000 000 000 + IMAP-uid (kasserer = 0). Så kjøres
// public.regnskap_bilag_finn(), som samkjører alle banklinjene med alle vedleggene i SQL og lagrer forslagene.
// Bilder leses på telefonen (Vision, gratis) – se rpc regnskap_epost_bilder_ulest.
// Postkassene ligger i ./postkasse.ts (kopi i ../mottak). Beløpslesingen er kopiert fra ../mottak/analyse.ts – hold dem like.
import { tokenKrav } from "../_felles/tilgang.ts";
import postgres from "npm:postgres@3.4.5";
import PostalMime from "npm:postal-mime@2.4.4";
import { extractText, getDocumentProxy } from "npm:unpdf@2.2.3";
import { NOKKEL, postkasse, epostTekst, sokTreff, dec, enc, type Imap } from "../_felles/postkasse.ts";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2 });
const SUPA = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "content-type, authorization, apikey, x-regnskap-nokkel", "Access-Control-Allow-Methods": "POST, OPTIONS" };

async function erTor(req: Request) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) return false;
  const r = await fetch(`${SUPA}/auth/v1/user`, { signal: AbortSignal.timeout(10000), headers: { Authorization: `Bearer ${jwt}`, apikey: req.headers.get("apikey") ?? SERVICE } });
  if (!r.ok) return false;
  const u = await r.json();
  return await sql.begin(async (t) => {
    await t`select set_config('request.jwt.claims', ${JSON.stringify({ ...tokenKrav(jwt), sub: u.id, app_metadata: u.app_metadata ?? {} })}, true)`;
    const [x] = await t`select public.is_owner() as ok`;
    return x?.ok === true;
  });
}

/** Nøkkelsammenligning i konstant tid. Avviser alltid når hemmeligheten (eller nøkkelen) er tom. */
function likNokkel(gitt: string, hemmelig: string): boolean {
  if (!gitt || !hemmelig) return false;
  const a = enc.encode(gitt), b = enc.encode(hemmelig);
  let ulik = a.length ^ b.length;
  for (let i = 0; i < b.length; i++) ulik |= (a[i] ?? 0) ^ b[i];
  return ulik === 0;
}

/** Fiken-nøkkelen sendes bare til Fikens egen https-adresse (som fiken() i ../index.ts). */
function erFikenAdresse(url: string): boolean {
  try { const u = new URL(url); return u.protocol === "https:" && u.hostname === "api.fiken.no" && !u.username && !u.password && (u.port === "" || u.port === "443"); }
  catch { return false; }
}

const gDato =(d: Date) => `${d.getUTCFullYear()}/${d.getUTCMonth() + 1}/${d.getUTCDate()}`;

async function pdfTekst(bytes: ArrayBuffer): Promise<string> {
  try {
    const { text } = await extractText(await getDocumentProxy(new Uint8Array(bytes)), { mergePages: true });
    return String(text ?? "").slice(0, 20000);
  } catch { return ""; }
}

// ---- Beløpslesing (kopi fra ../mottak/analyse.ts) ----
function belopIListe(tekst: string): number[] {
  const t = tekst.replace(/[\u00a0\u202f]/g, " ");
  const ut: number[] = [];
  const desimal = /(?<![\d.,])(\d{1,3}(?:[ .]\d{3})+|\d+)[,.](\d{2})(?![\d])(?![.,]\d)/g;
  for (const m of t.matchAll(desimal)) ut.push(Number(m[1].replace(/[ .]/g, "")) * 100 + Number(m[2]));
  for (const m of t.matchAll(/(?<![\d.,])(\d{1,3}(?:[ .]\d{3})+|\d+),-/g)) ut.push(Number(m[1].replace(/[ .]/g, "")) * 100);
  for (const m of t.matchAll(/\b(?:kr|nok)\.?\s*(\d{1,3}(?:[ .]\d{3})+|\d+)(?![\d,.])/gi)) ut.push(Number(m[1].replace(/[ .]/g, "")) * 100);
  return ut;
}

/** Hovedbeløpet i en faktura/kvittering (det som skal betales), i øre. Tom liste når vi ikke finner noe sikkert. */
function hovedbelop(tekst: string): number[] {
  const t = tekst.replace(/[\u00a0\u202f]/g, " ");
  const ord = /(å\s*betale|beløp\s*å\s*betale|sum\s*å\s*betale|fakturabeløp|totalbeløp|totalt?\s*(?:inkl\.?\s*mva)?|sum\s*inkl\.?\s*mva|beløp|amount\s*due|total)\s*[:]?\s*(?:kr\.?|nok)?\s*[:]?\s*((?:\d{1,3}(?:[ .]\d{3})+|\d+)[,.]\d{2})(?![\d])/gi;
  const ut: number[] = [];
  for (const m of t.matchAll(ord)) ut.push(...belopIListe(m[2]));
  return [...new Set(ut)].filter((b) => b > 0);
}

type Valuta = "NOK" | "EUR" | "USD" | "SEK" | "DKK" | "GBP";
type DokTotal = { ore: number; valuta: Valuta };

const VALUTATEGN: [RegExp, Valuta][] = [
  [/€|\bEUR\b|\beuro?\b/i, "EUR"], [/US\$|\bUSD\b|\$/, "USD"], [/£|\bGBP\b/, "GBP"],
  [/\bSEK\b/, "SEK"], [/\bDKK\b/, "DKK"],
];

/** Valuta som står rett ved et beløp (ca. 12 tegn før eller etter), ellers dokumentets valuta. */
function valutaVed(t: string, start: number, slutt: number, dokument: Valuta): Valuta {
  const rundt = t.slice(Math.max(0, start - 12), Math.min(t.length, slutt + 12));
  if (/\b(kr|nok)\b|,-/i.test(rundt)) return "NOK";
  for (const [re, v] of VALUTATEGN) if (re.test(rundt)) return v;
  return dokument;
}

/** Valutaen et dokument mest sannsynlig er i (flest valutatreff vinner, kroner når ingenting annet står). */
function dokumentValuta(tekst: string): Valuta {
  const tell = new Map<Valuta, number>();
  tell.set("NOK", (tekst.match(/\b(kr|nok)\b/gi) ?? []).length);
  for (const [re, v] of VALUTATEGN) tell.set(v, (tekst.match(new RegExp(re.source, "gi")) ?? []).length);
  let best: Valuta = "NOK", n = 0;
  for (const [v, k] of tell) if (k > n) { best = v; n = k; }
  return best;
}

/** Totalen i ett dokument (det som er betalt/skal betales), med valuta. null når vi ikke finner en sikker total. */
function dokumentTotal(tekst: string): DokTotal | null {
  const t = tekst.replace(/[\u00a0\u202f]/g, " ");
  const dok = dokumentValuta(t);
  const ord = /(å\s*betale|beløp\s*å\s*betale|sum\s*å\s*betale|fakturabeløp|totalbeløp|totalt?|sum\s*inkl\.?\s*mva|invoice\s*amount|amount\s*paid|grand\s*total|beløp)\s*:?\s*(?:\((?:eur|usd|nok|sek|dkk|gbp)\))?\s*(?:kr\.?|nok|eur|usd|sek|dkk|gbp|€|\$|£)?\s*((?:\d{1,3}(?:[ .,]\d{3})+|\d+)[,.]\d{2})(?!\d)\s*(?:kr|nok|eur|usd|sek|dkk|gbp|€|\$|£)?/gi;
  const funn: DokTotal[] = [];
  for (const m of t.matchAll(ord)) {
    const ore = belopTilOre(m[2]);
    if (ore > 0) funn.push({ ore, valuta: valutaVed(t, m.index!, m.index! + m[0].length, dok) });
  }
  if (!funn.length) return null;
  // Største totalen (forbi «Sub Total» og mva) i den valutaen som er mest brukt i dokumentet
  const iDok = funn.filter((f) => f.valuta === dok);
  const kandidater = iDok.length ? iDok : funn;
  return kandidater.reduce((a, b) => (b.ore > a.ore ? b : a));
}

/** «1 234,56», «1,234.56», «47.50» → øre */
function belopTilOre(s: string): number {
  const m = s.match(/^(.*)[,.](\d{2})$/);
  if (!m) return 0;
  return Number(m[1].replace(/[ .,]/g, "")) * 100 + Number(m[2]);
}

// ---- Beløp i selve e-postteksten (kvitteringer fra nettbutikker, TU, Temu, utbetalinger/erstatninger) ----
function kroppBelop(tekst: string): { total: number | null; belop: number[] } {
  const t = tekst.replace(/[\u00a0\u202f]/g, " ");
  const tot = dokumentTotal(t);
  const ore: number[] = [];
  if (tot && tot.valuta === "NOK") ore.push(tot.ore);
  ore.push(...hovedbelop(t));
  // «utbetales/utbetalt/erstatning/refusjon/trukket … 1 234,00» (innbetalinger til foreningen)
  for (const m of t.matchAll(/(utbetal\w*|erstatning\w*|refusjon\w*|refundert|tilbakebetal\w*|trukket|belastet|charged)[^\d\n]{0,40}((?:\d{1,3}(?:[ .]\d{3})+|\d+)(?:[,.]\d{2}|,-)|kr\.?\s*\d[\d .]*)/gi)) {
    ore.push(...belopIListe(m[2]));
  }
  if (!ore.length) {
    const alle = [...new Set(belopIListe(t))];
    if (alle.length && alle.length <= 2) ore.push(...alle);
  }
  const b = [...new Set(ore.filter((o) => o > 0))].slice(0, 6).map((o) => o / 100);
  return { total: tot && tot.valuta === "NOK" ? tot.ore / 100 : null, belop: b };
}

const IMAP_ORD = ["kvittering", "faktura", "receipt", "invoice", "ordre", "order", "bestilling", "betaling", "payment",
  "utbetaling", "erstatning", "refusjon"];
const imapEller = (ord: string[]): string => ord.length === 1 ? `SUBJECT "${ord[0]}"` : `OR SUBJECT "${ord[0]}" (${imapEller(ord.slice(1))})`;
const MND = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const imapDato = (d: Date) => `${d.getUTCDate()}-${MND[d.getUTCMonth()]}-${d.getUTCFullYear()}`;

type Jobb = { nr: number; navn: string; imap: Imap; mangler: number[]; pos: number };

/** Leser én e-post og lagrer vedleggene (og selve teksten som indeks −1) med beløp. Gir antall PDF-er som ble lest. */
async function lesEn(j: Jobb, uid: number): Promise<number> {
  const nokkel = j.nr * NOKKEL + uid;
  const meta = await j.imap.cmd(`UID FETCH ${uid} (RFC822.SIZE)`);
  const str = Number(meta.map((s) => s.tekst).join(" ").match(/RFC822\.SIZE (\d+)/i)?.[1] ?? 0);
  if (str > 15_000_000) {
    await sql`insert into public.regnskap_epost_lest (uid, konto, imap_uid, feil) values (${nokkel}, ${j.nr}, ${uid}, 'for stor') on conflict do nothing`;
    return 0;
  }
  const fx = await j.imap.cmd(`UID FETCH ${uid} (BODY.PEEK[])`);
  const raw = fx.find((s) => s.lit.length)?.lit[0];
  if (!raw) {
    await sql`insert into public.regnskap_epost_lest (uid, konto, imap_uid, feil) values (${nokkel}, ${j.nr}, ${uid}, 'tom') on conflict do nothing`;
    return 0;
  }
  // deno-lint-ignore no-explicit-any
  const e: any = await PostalMime.parse(raw);
  const til = [...(e.to ?? []), ...(e.cc ?? [])].map((t: { address?: string }) => t.address ?? "");
  const tilFiken = til.some((a: string) => /bilag\.fiken\.no$/i.test(a));
  const dato = e.date ? new Date(e.date) : null;
  type A = { filename?: string; mimeType?: string; content: ArrayBuffer; related?: boolean };
  const alle: A[] = e.attachments ?? [];
  type Rad = { indeks: number; navn: string; mime: string; stor: number; sha: string | null; total: number | null; belop: number[] | null; lest: boolean };
  const rader: Rad[] = [];
  let pdfer = 0;
  for (let i = 0; i < alle.length; i++) {
    const a = alle[i];
    const navn = a.filename ?? `vedlegg-${i + 1}`, mime = a.mimeType ?? "", stor = a.content?.byteLength ?? 0;
    const erPdf = /pdf/i.test(mime) || /\.pdf$/i.test(navn), erXml = /xml/i.test(mime) || /\.xml$/i.test(navn);
    const erBilde = /image\//i.test(mime) || /\.(jpe?g|png|heic)$/i.test(navn);
    // Tor 11.12.2026: bare små innebygde BILDER (logoer) hoppes over. PDF/XML tas alltid – Gmail-videresending av en skannet
    // PDF (skanner → videresendt i flere ledd → kasserer) ga et lite vedlegg merket related, og det ble aldri lagret.
    if (!(erPdf || erXml || erBilde) || (erBilde && a.related && stor < 60000)) continue;
    const sha = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", a.content))).map((b) => b.toString(16).padStart(2, "0")).join("");
    let t: string | null = null;
    if (erXml) t = dec.decode(a.content).replace(/<[^>]+>/g, " ").slice(0, 20000);
    else if (erPdf && stor < 3_000_000) { pdfer++; t = await pdfTekst(a.content); }
    const tot = t ? dokumentTotal(t) : null;
    const kand = t ? [...(tot && tot.valuta === "NOK" ? [tot.ore] : []), ...hovedbelop(t), ...[...new Set(belopIListe(t))].sort((x, y) => y - x)] : [];
    const belop = [...new Set(kand)].slice(0, 6).map((o) => o / 100);
    rader.push({ indeks: i, navn, mime, stor, sha, total: tot && tot.valuta === "NOK" ? tot.ore / 100 : null,
                 belop: belop.length ? belop : null, lest: !erBilde });
  }
  // Selve e-posten som bilag (indeks −1) når teksten har et beløp – vises og sendes til Fiken som PDF
  if (!tilFiken) {
    const tekst = epostTekst(e);
    const k = tekst ? kroppBelop(tekst) : { total: null, belop: [] };
    if (k.belop.length) {
      rader.push({ indeks: -1, navn: `E-post – ${String(e.subject ?? "uten emne").slice(0, 80)}.pdf`, mime: "message/text",
                   stor: tekst.length, sha: null, total: k.total, belop: k.belop, lest: true });
    }
  }
  await sql.begin(async (t) => {
    await t`insert into public.regnskap_epost_lest (uid, konto, imap_uid, dato, fra, fra_navn, emne, til_fiken)
      values (${nokkel}, ${j.nr}, ${uid}, ${dato && !isNaN(dato.getTime()) ? dato.toISOString() : null}, ${e.from?.address ?? null},
              ${e.from?.name ?? null}, ${e.subject ?? null}, ${tilFiken}) on conflict (uid) do nothing`;
    for (const v of rader) {
      await t`insert into public.regnskap_epost_vedlegg (uid, indeks, filnavn, mime, storrelse, sha256, total, belop, lest)
        values (${nokkel}, ${v.indeks}, ${v.navn}, ${v.mime}, ${v.stor}, ${v.sha}, ${v.total}, ${v.belop}, ${v.lest})
        on conflict (uid, indeks) do nothing`;
    }
  });
  return pdfer;
}

// Søket kan finjusteres uten ny deploy: config-raden «regnskap-epostsok» (Gmail-søk, lages hver time av
// public.regnskap_epostsok_lag() ut fra datoene på de ikke-førte banklinjene, begge fortegn).
// Tor 11.12.2026: ALLE postkassene (regnskap_epost_konto), også e-post uten vedlegg (teksten lagres som indeks −1).
// Feilsøking: { vis: <uid fra indeksen> } gir teksten indeksen leser i den e-posten og beløpene den fant
async function vis(nokkel: number) {
  const nr = Math.floor(nokkel / NOKKEL), uid = nokkel % NOKKEL;
  const { imap } = await postkasse(sql, nr);
  try {
    const fx = await imap.cmd(`UID FETCH ${uid} (BODY.PEEK[])`);
    const raw = fx.find((s) => s.lit.length)?.lit[0];
    if (!raw) return { feil: "fant ikke e-posten" };
    // deno-lint-ignore no-explicit-any
    const e: any = await PostalMime.parse(raw);
    const tekst = epostTekst(e);
    const vedlegg = (e.attachments ?? []).map((a: { filename?: string; mimeType?: string; related?: boolean; disposition?: string; contentId?: string; content?: ArrayBuffer }) =>
      ({ navn: a.filename, mime: a.mimeType, related: a.related ?? false, disposition: a.disposition, cid: a.contentId, stor: a.content?.byteLength ?? 0 }));
    return { emne: e.subject, vedlegg, tekst_lengde: String(e.text ?? "").length, html_lengde: String(e.html ?? "").length, belop: kroppBelop(tekst), tekst: tekst.slice(0, 3000) };
  } finally { await imap.ut(); }
}

// ---- Kursdatoer (Tor 12.12.2026: «Datoene må jo matche eller være tydelige at de ikke er det!») ----
// For hver kurskostnad i Fiken (konto 6864 / «kurs» på 68xx): hvilke dager gjelder den? Leses fra PDF-vedleggene
// («Listekurs 7-8 oktober», hotellets «Stay 06.10.2026 - 08.10.2026»), filnavnene («Bompenger 7-8 okt») og teksten
// i Fiken. Lagres i public.regnskap_kurs_gjelder (én gang per kjøp), og appen viser rødt når datoene ikke matcher kurset.
// Het «MND» som lista på linje 152 – to const med samme navn, så funksjonen kunne ikke legges ut (feiljakt 13.12.2026)
const MND_NR: Record<string, number> = { jan: 1, feb: 2, mar: 3, apr: 4, mai: 5, jun: 6, jul: 7, aug: 8, sep: 9, okt: 10, nov: 11, des: 12 };
const MND_RE = "(jan(?:uar)?|feb(?:ruar)?|mars?|apr(?:il)?|mai|juni?|juli?|aug(?:ust)?|sep(?:tember)?|okt(?:ober)?|nov(?:ember)?|des(?:ember)?)\\.?(?![a-zæøå])";
type Span = { fra: string; til: string };
const iso = (y: number, m: number, d: number) => `${y}-${String(m).padStart(2, "0")}-${String(d).padStart(2, "0")}`;

/** Året til en måned skrevet uten år, ut fra kjøpet: inntil to måneder fram i tid, ellers bakover. Kjøpt i november/desember for et
 *  kurs i januar/februar er neste år (feiljakt 2026-12-22-ko-regnskap-30), og kjøpt i oktober for et kurs i desember er samme år –
 *  det ble året før (feiljakt 2026-12-22-ko4-regnskap-5). Samme regel som KursAar i appen. */
const aarFor = (mm: number, aar: number, kjopMnd: number) => {
  const fram = (mm - kjopMnd + 12) % 12;
  return fram <= 2 ? (mm < kjopMnd ? aar + 1 : aar) : (mm > kjopMnd ? aar - 1 : aar);
};
/** Finnes datoen? «2026-17-12» i et filnavn eller «30.2» i en tekst ga ellers en ugyldig dato som databasen avviste, og da
 *  stoppet lesingen av alle kjøpene, hver gang (feiljakt 2026-12-22-ko4-regnskap-6). */
const finnesDato = (s: string) => {
  const d = new Date(s + "T12:00:00Z");
  return !isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
};

/** «7-8 okt», «7.–8. oktober 2026», «14. okt» → dager. aar = kjøpets år (måned etter kjøpet = året før). */
function tekstSpenn(t: string, aar: number, kjopMnd: number): Span[] {
  const ut: Span[] = [];
  const re = new RegExp(`(?<![\\d-])(\\d{1,2})\\.?\\s*(?:[–-]\\s*(\\d{1,2})\\.?)?\\s*${MND_RE}(?:\\s*(20\\d\\d))?`, "gi");
  for (const m of t.matchAll(re)) {
    const fra = Number(m[1]), til = m[2] ? Number(m[2]) : fra, mm = MND_NR[m[3].toLowerCase().slice(0, 3)];
    if (!mm || fra < 1 || til > 31 || til < fra) continue;
    const y = m[4] ? Number(m[4]) : aarFor(mm, aar, kjopMnd);
    ut.push({ fra: iso(y, mm, fra), til: iso(y, mm, til) });
  }
  return ut;
}

/** Hotellets opphold: «Stay 07.10.2026 - 08.10.2026» (og andre «dd.mm.åååå - dd.mm.åååå») */
function oppholdSpenn(t: string): Span[] {
  const ut: Span[] = [];
  for (const m of t.matchAll(/(\d{2})\.(\d{2})\.(20\d\d)\s*[-–]\s*(\d{2})\.(\d{2})\.(20\d\d)/g)) {
    ut.push({ fra: iso(+m[3], +m[2], +m[1]), til: iso(+m[6], +m[5], +m[4]) });
  }
  return ut;
}

/** «2026-10-14 Navn …» (filnavn) og «Lønnskurs 21.10 lunsj» (tekst i Fiken) */
function isoOgPunktum(t: string, aar: number, kjopMnd: number, punktum: boolean): Span[] {
  const ut: Span[] = [];
  for (const m of t.matchAll(/(20\d\d)-(\d\d)-(\d\d)/g)) ut.push({ fra: iso(+m[1], +m[2], +m[3]), til: iso(+m[1], +m[2], +m[3]) });
  if (punktum) {
    for (const m of t.matchAll(/(?<![\d.,])(\d{1,2})\.(\d{1,2})(?![\d,]|\.\d)/g)) {
      const d = +m[1], mm = +m[2];
      if (d < 1 || d > 31 || mm < 1 || mm > 12) continue;
      const y = aarFor(mm, aar, kjopMnd);
      ut.push({ fra: iso(y, mm, d), til: iso(y, mm, d) });
    }
  }
  return ut;
}

function samlet(alle: Span[]): Span | null {
  const s = alle.filter((x) => finnesDato(x.fra) && finnesDato(x.til) && x.fra <= x.til);
  if (!s.length) return null;
  return { fra: s.map((x) => x.fra).sort()[0], til: s.map((x) => x.til).sort().reverse()[0] };
}

async function kursDatoer(): Promise<{ lest: number; funnet: number }> {
  const [tok] = await sql`select decrypted_secret as t from vault.decrypted_secrets where name = 'fiken_api_token'`;
  const rader = await sql`
    select k.purchase_id, k.dato::text as dato, coalesce(k.beskrivelse, '') as beskrivelse,
           coalesce((select string_agg(l->>'description', ' | ') from jsonb_array_elements(k.data->'lines') l), '') as linjer,
           coalesce(k.data->'purchaseAttachments', '[]'::jsonb) as vedlegg
      from fiken.kjop k
     where k.dato > current_date - 400
       and exists (select 1 from jsonb_array_elements(k.data->'lines') l
                    where l->>'account' = '6864' or (l->>'account' like '68%' and l->>'description' ilike '%kurs%'))
       and not exists (select 1 from public.regnskap_kurs_gjelder g where g.purchase_id = k.purchase_id)
     order by k.dato desc limit 25`;
  let funnet = 0, lest = 0;
  // Samlet tak (yt-regnskap-09): etter 90 s stopper den. Kjøp som ikke er lest ferdig, lagres ikke, så neste kjøring tar dem.
  const start = Date.now();
  kjop: for (const r of rader) {
    const aar = Number(String(r.dato).slice(0, 4)), kjopMnd = Number(String(r.dato).slice(5, 7));
    let spenn: Span | null = null, kilde = "", kursRef: string | null = null, refKilde = "";
    // 1) PDF-ene: kursnavn med dager først («Listekurs 7-8 oktober 2026»), så hotellets opphold
    for (const v of (r.vedlegg as any[])) {
      const navn = String(v.filename ?? "");
      if (spenn) break;
      if (Date.now() - start > 90_000) break kjop;
      if (!/\.pdf$/i.test(navn) || !v.downloadUrl || !erFikenAdresse(String(v.downloadUrl))) continue;
      try {
        const f = await fetch(v.downloadUrl, { headers: { Authorization: `Bearer ${tok.t}` }, signal: AbortSignal.timeout(30000) });
        if (!f.ok) continue;
        const t = await pdfTekst(await f.arrayBuffer());
        const kurs = [...t.matchAll(/kurs[^\n]{0,40}/gi)].flatMap((m) => tekstSpenn(m[0], aar, kjopMnd));
        const k = samlet(kurs), o = samlet(oppholdSpenn(t));
        // Datoer skrevet med måned i dokumentet («Take Away 09. September») – Tor 13.12.2026: fakturaen fra
        // Thaitec var datert 14.9, men gjaldt kurset 9.9. Fakturadato og forfall står med tall og fanges ikke her.
        const d0 = samlet(tekstSpenn(t, aar, kjopMnd));
        // Mange spredte datoer i dokumentet sier ingenting om kursdagen – bare et kort spenn (høyst en uke) brukes
        const d = d0 && (Date.parse(d0.til) - Date.parse(d0.fra)) / 86400000 <= 7 ? d0 : null;
        // Kurset nevnt uten dager («Kunde bestillingsreferanse: Pensjonskurs høst 2026», Tor 18.12.2026):
        // appen kobler det til kursdagene i fakturateksten
        if (!kursRef) {
          const m = t.match(/\b([a-zæøå-]*kurs)\b[ \t]*(høst|vår|januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember)?[ \t]*(20\d\d)?/i);
          if (m && m[1].length > 4) { kursRef = [m[1], m[2], m[3]].filter(Boolean).join(" "); refKilde = `«${navn}»: «${kursRef}» i dokumentet`; }
        }
        if (k) { spenn = k; kilde = `«${navn}»: kursnavnet i dokumentet`; }
        else if (o) { spenn = o; kilde = `«${navn}»: oppholdet på hotellfakturaen`; }
        else if (d) { spenn = d; kilde = `«${navn}»: datoen i dokumentet`; }
      } catch { /* prøv neste */ }
    }
    // 2) Filnavn og teksten i Fiken
    if (!spenn) {
      for (const v of (r.vedlegg as any[])) {
        const navn = String(v.filename ?? "");
        // «fiken-bilag-2026-10-10-<ms>.jpg» er dagen bildet ble lastet opp, ikke dagen kvitteringen gjelder
        // (Tor 13.12.2026: Rema-kvitteringen 08.10.26 fikk 10.10)
        if (/^fiken-bilag-/i.test(navn)) continue;
        const s = samlet([...tekstSpenn(navn, aar, kjopMnd), ...oppholdSpenn(navn), ...isoOgPunktum(navn, aar, kjopMnd, false)]);
        if (s) { spenn = s; kilde = `filnavnet «${navn}»`; break; }
      }
    }
    if (!spenn) {
      const t = `${r.beskrivelse} | ${r.linjer}`;
      const s = samlet([...tekstSpenn(t, aar, kjopMnd), ...isoOgPunktum(t, aar, kjopMnd, true)]);
      if (s) { spenn = s; kilde = `teksten i Fiken «${r.beskrivelse || r.linjer}»`; }
    }
    if (spenn) funnet++;
    lest++;
    await sql`insert into public.regnskap_kurs_gjelder (purchase_id, fra, til, kilde, kurs_ref)
              values (${r.purchase_id}, ${spenn?.fra ?? null}, ${spenn?.til ?? null},
                      ${spenn ? kilde : kursRef ? refKilde : "ingen dato funnet"}, ${spenn ? null : kursRef})
              on conflict (purchase_id) do nothing`;
  }
  return { lest, funnet };
}

async function epostIndekser(inn: { tell?: boolean; sok?: string; kontoer?: number[] } = {}) {
  const linjer = await sql`select dato::date as dato from public.regnskap_banklinjer
    where not coalesce(ignorert, false) and belop <> 0 and coalesce(tekst,'') !~* 'vipps'`;
  const fra = linjer.length ? new Date(Math.min(...linjer.map((l) => new Date(l.dato).getTime())) - 30 * 864e5) : new Date(Date.now() - 90 * 864e5);
  const [k] = await sql`select tekst from public.config where id = 'regnskap-epostsok'`;
  const mal = (inn.sok ?? k?.tekst ?? `-in:sent has:attachment after:{fra}`).replaceAll("{fra}", gDato(fra));
  const kontoer = await sql`select nr, navn from public.regnskap_epost_konto where aktiv order by nr`;
  const kjente = new Set((await sql`select uid from public.regnskap_epost_lest`).map((x) => Number(x.uid)));
  const start = Date.now();
  const jobber: Jobb[] = [], feil: string[] = [];
  try {
    for (const ko of kontoer) {
      if (inn.kontoer && !inn.kontoer.includes(ko.nr)) continue;
      try {
        const { imap, gmail, navn } = await postkasse(sql, ko.nr);
        const j: Jobb = { nr: ko.nr, navn, imap, mangler: [], pos: 0 };
        jobber.push(j);
        const r = gmail
          ? await imap.cmd("UID SEARCH CHARSET UTF-8 X-GM-RAW", false, enc.encode(mal))
          : await imap.cmd(`UID SEARCH SINCE ${imapDato(fra)} ${imapEller(IMAP_ORD)}`);
        j.mangler = [...new Set(sokTreff(r))].filter((u) => !kjente.has(ko.nr * NOKKEL + u)).sort((a, b) => b - a);
      } catch (e) { feil.push(`${ko.navn}: ${(e as Error).message}`); }
    }
    const perKonto = Object.fromEntries(jobber.map((j) => [j.navn, j.mangler.length]));
    if (inn.tell) return { mangler: perKonto, feil };
    // Nyeste først, én e-post fra hver postkasse om gangen, til tida eller PDF-kvoten er brukt opp
    let lest = 0, pdfer = 0, fortsatt = true;
    while (fortsatt && Date.now() - start < 60_000 && pdfer < 10) {
      fortsatt = false;
      for (const j of jobber) {
        if (j.pos >= j.mangler.length || Date.now() - start >= 60_000 || pdfer >= 10) continue;
        fortsatt = true;
        const uid = j.mangler[j.pos++];
        try { pdfer += await lesEn(j, uid); lest++; }
        catch (e) {
          feil.push(`${j.navn} ${uid}: ${(e as Error).message}`.slice(0, 200));
          if (/brutt/i.test((e as Error).message)) j.pos = j.mangler.length; // forbindelsen er død – neste kjøring
        }
      }
    }
    const igjen = jobber.reduce((s, j) => s + j.mangler.length - j.pos, 0);
    // Tor 13.12.2026: koblingen (regnskap_koble, 1–25 s) kjøres bare når noe nytt ble lest og alt er lest –
    // før gikk den hver runde (opptil 15 per oppdatering i appen) og kvalte databasen så appens kall fikk tidsavbrudd.
    // Ellers holder det å telle; jobben går uansett kl. :33 og :48.
    const [n] = lest > 0 && igjen === 0
      ? await sql`select public.regnskap_bilag_finn() as n`
      : await sql`select count(*)::int as n from public.regnskap_kobling where kilde = 'gmail'`;
    return { lest, igjen, forslag: n.n, per_konto: perKonto, feil: feil.slice(0, 10) };
  } finally { for (const j of jobber) await j.imap.ut(); }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  try {
    const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'regnskap_mottak'`;
    const medNokkel = likNokkel(req.headers.get("x-regnskap-nokkel") ?? "", n?.decrypted_secret ?? "");
    const tor = !medNokkel && await erTor(req);
    if (!medNokkel && !tor) return Response.json({ feil: "Ikke tilgang" }, { status: 403, headers: cors });
    const inn = await req.json().catch(() => ({}));
    if (inn.kursdatoer) return Response.json(await kursDatoer(), { headers: cors });
    // Nøkkelen (pg_cron) gir bare den vanlige kjøringen – ikke lesing av en e-post (vis), eget søk, valgte postkasser
    // eller telling. Det krever Tors innlogging (feiljakt 2026-12-12-gj-49).
    if (!tor) return Response.json(await epostIndekser({}), { headers: cors });
    if (inn.vis) return Response.json(await vis(Number(inn.vis)), { headers: cors });
    return Response.json(await epostIndekser(inn), { headers: cors });
  } catch (e) {
    return Response.json({ feil: (e as Error).message }, { status: 500, headers: cors });
  }
});
