// Regnskap-mottak – tar imot bilag som Claude finner i meldinger (Beeper: Messenger, WhatsApp, Signal …)
// eller i kasserer-e-posten under den daglige gjennomgangen, og legger dem klare for Regnskap-appen.
// Ingenting går til Fiken herfra: Tor ser bilaget under banklinja i appen og trykker «Hent» selv.
//
//   POST /regnskap-mottak  (multipart: fil + felt)  header x-regnskap-nokkel = vault «regnskap_mottak»
//     felt: kilde (beeper/epost), chat, chat_id, melding_id, indeks, avsender, dato (ISO), tekst, belop, beskrivelse
// Fila lagres i Storage-bøtta «regnskap» under meldinger/…, raden i public.regnskap_meldingsbilag.
//
// Fra appen (Tors innlogging, samme regel som is_owner()):
//   POST /regnskap-mottak/fil        { id }  – fila (til forhåndsvisning)
//   POST /regnskap-mottak/til-fiken  { id }  – legger fila i Fiken-innboksen (Tor har trykket «Hent»)
//   POST /regnskap-mottak/epost-sok  { belop, dato, navn, navnene, tekst }  – søker i HELE kasserer-postkassen; beløpet sjekkes selv (analyse.ts) og kontekst legges ved
//        0.19: samlet = antall vedlegg som TIL SAMMEN er banklinja (også i euro o.l. omregnet med Norges Banks kurs), forklaring = hvordan
//   POST /regnskap-mottak/kurs-epost { fra }  – e-post om kursene (studieutvalget, hotell, deltakerlister) fra hele postkassen (0.43)
//   POST /regnskap-mottak/epost-fil  { uid, indeks }        – et vedlegg (forhåndsvisning); uid fra e-postindeksen (alle postkassene), indeks −1 = e-posten som PDF
//   POST /regnskap-mottak/epost-til-fiken { uid, indeks }   – vedlegget til Fiken-innboksen
import { tokenKrav } from "../_felles/tilgang.ts";
import postgres from "npm:postgres@3.4.5";
import { createClient } from "npm:@supabase/supabase-js@2";
import PostalMime from "npm:postal-mime@2.4.4";
import { extractText, getDocumentProxy } from "npm:unpdf@2.2.3";
import { analyser, belopIListe, dokumentTotal, hovedbelop, norgesBankKurs, samletSum, type Kjent, type Valuta } from "./analyse.ts";
import { delNokkel, postkasse, epostSomPdf, dec, enc, type Imap, type Svar } from "../_felles/postkasse.ts";
import { fikenFeiltekst } from "../_felles/fiken-feil.ts";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2 });
const lager = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } })
  .storage.from("regnskap");

const SUPA = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const FIKEN = "https://api.fiken.no/api/v2/companies/lokomotivpersonalets-forening-oslo";
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "content-type, authorization, apikey", "Access-Control-Allow-Methods": "POST, OPTIONS" };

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

async function hentFil(id: number) {
  const [b] = await sql`select * from public.regnskap_meldingsbilag where id = ${id}`;
  if (!b?.sti) throw new Error("Fant ikke bilaget");
  const { data, error } = await lager.download(b.sti);
  if (error) throw error;
  return { b, bytes: new Uint8Array(await data.arrayBuffer()) };
}


// ---------------- Kasserer-postkassen (Gmail via IMAP, samme innlogging som Brev/innsamleren) ----------------
async function kassererPostkasse(): Promise<Imap> { return (await postkasse(sql, 0)).imap; }

function belopTekster(b: number): string[] {
  const v = Math.abs(Math.round(b * 100)) / 100;
  const h = Math.trunc(v), o = String(Math.round((v - h) * 100)).padStart(2, "0");
  const tusen = String(h).replace(/\B(?=(\d{3})+(?!\d))/g, " ");
  const ut = [`${h},${o}`, `${h}.${o}`];
  if (h >= 1000) ut.push(`${tusen},${o}`, `${tusen.replace(/ /g, ".")},${o}`);
  if (o === "00") ut.push(`${h},-`, `kr ${h}`, `${h} kr`);
  return [...new Set(ut)];
}
const gDato = (d: Date) => `${d.getUTCFullYear()}/${d.getUTCMonth() + 1}/${d.getUTCDate()}`;

async function pdfTekst(bytes: ArrayBuffer): Promise<string> {
  try {
    const { text } = await extractText(await getDocumentProxy(new Uint8Array(bytes)), { mergePages: true });
    return String(text ?? "").slice(0, 20000);
  } catch { return ""; }
}

// 0.11: Gmail-søket er bare grovsortering. Hvert treff sjekkes nøyaktig (analyse.ts): hovedbeløpet i e-posten/PDF-en
// må være likt banklinja. E-poster funnet på beløp som ikke stemmer, tas ut. E-poster fra personen vises med «Annet beløp».
// 0.21 (Tor 6.12.2026: «Din logikk burde se både e-posten jeg mottok, sendte og vedleggene lagt sammen i den kontekst»,
// om en utbetaling «OPPGAVE Til: <navn>» der Fiken bare sier «Til Ukjent»):
//  • Navnene hentes også fra bankteksten («OPPGAVE Til: …») – Fiken sier ofte «Ukjent», og pengene kan gå til
//    en annen konto enn personen saken gjelder (f.eks. til et familiemedlems konto).
//  • Personsøket går 150 dager bakover og 60 fram, med UTF-8 (ø og å i navn).
//  • E-post du har SENDT til Fikens bilagsadresse er med, og slås sammen med e-posten du mottok: vedleggene ligger da
//    alt i Fiken-innboksen og kan velges der, i stedet for å legges inn på nytt.
//  • Hvert vedlegg får sine beløp med (lest = PDF/XML). Bilder leser appen selv på telefonen og legger sammen der.
function navnFra(inn: { navn?: string; navnene?: string[]; tekst?: string }): string[] {
  const ut: string[] = [];
  const til = String(inn.tekst ?? "").match(/\b(?:Til|Fra):\s*([\p{L}][\p{L}\-' ]{2,60})/u)?.[1]?.trim();
  for (const n of [til, ...(inn.navnene ?? []), inn.navn]) {
    const r = String(n ?? "").replace(/^\s*(oppgave\s*)?(til|fra)\s*:?\s*/i, "").replace(/[^\p{L}\- ]/gu, " ").replace(/\s+/g, " ").trim();
    if (r.length < 3 || /^(ukjent|overføring|oppgave)$/i.test(r) || /^klubb\b/i.test(r)) continue;
    if (!ut.some((x) => x.toLowerCase() === r.toLowerCase())) ut.push(r);
  }
  return ut.slice(0, 3);
}

/** «Fra: Ola Nordmann <…>» og «Dato: 15. oktober 2026 kl. 11:44» i en videresendt e-post */
function videresendtHode(tekst: string): { fra: string | null; dato: string | null } {
  const blokk = tekst.split(/-{4,}\s*(?:Videresendt e-post|Videresendt melding|Forwarded message)\s*-{4,}/i)[1];
  if (!blokk) return { fra: null, dato: null };
  const fra = blokk.match(/(?:^|\n)\s*(?:Fra|From):\s*\*?([^<\n*]+?)\s*(?:<|\n)/)?.[1]?.trim() ?? null;
  const dato = blokk.match(/(?:^|\n)\s*(?:Dato|Date|Sendt|Sent):\s*([^\n]+)/)?.[1]?.trim() ?? null;
  return { fra, dato };
}

async function epostSok(inn: { belop: number; dato: string; navn?: string; navnene?: string[]; tekst?: string }) {
  const d = new Date(inn.dato + "T12:00:00Z");
  const fra = (dager: number) => gDato(new Date(d.getTime() + dager * 864e5));
  const belop = belopTekster(Number(inn.belop)).map((t) => `"${t}"`).join(" OR ");
  const navnene = navnFra(inn);
  // [søk, personen det gjelder (null = beløpet), maks treff]
  const sok: [string, string | null, number][] = [[`{${belop}} after:${fra(-150)} before:${fra(60)}`, null, 14]];
  for (const helt of navnene) {
    const deler = helt.split(" ");
    const forst = deler[0], sist = deler[deler.length - 1];
    // Fra personen (fornavn som avsender, eller hele navnet hvor som helst – også i e-post du videresendte)
    const hvem = deler.length >= 2 ? `(from:${forst} OR "${forst} ${sist}" OR "${helt}")` : `from:${forst}`;
    sok.push([`${hvem} (has:attachment OR kvittering OR utlegg OR refusjon OR faktura OR reiseregning OR invoice OR receipt) after:${fra(-150)} before:${fra(60)}`, helt, 8]);
    // Det du har sendt til Fikens bilagsadresse om personen
    if (deler.length >= 2) sok.push([`to:bilag.fiken.no ("${forst} ${sist}" OR "${helt}" OR ${sist}) after:${fra(-150)} before:${fra(60)}`, helt, 5]);
  }
  const kurser = new Map<Valuta, Promise<number | null>>();
  const kurs = (v: Valuta) => { if (!kurser.has(v)) kurser.set(v, norgesBankKurs(v, inn.dato)); return kurser.get(v)!; };
  const kjente = (await sql`select monster, hvem, gjelder from public.regnskap_kjente_adresser`) as unknown as Kjent[];
  const imap = await kassererPostkasse();
  try {
    const funnet = new Map<number, string | null>(); // uid -> personen den ble funnet på (null = beløpet)
    for (const [q, person, maks] of sok) {
      let r: Svar[];
      try { r = await imap.cmd("UID SEARCH CHARSET UTF-8 X-GM-RAW", false, enc.encode(q)); } catch { continue; }
      const uids = r.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? []);
      for (const u of uids.sort((a, b) => b - a).slice(0, maks)) if (!funnet.has(u)) funnet.set(u, person);
    }
    const ut = [];
    let pdfer = 0;
    // Samlet tidsgrense (gjennomgang 21.12.2026, gk-regnskap-3-17): appen får det som er funnet innen ca. 40 s i stedet
    // for tidsavbrudd fra Edge-grensen. Sist i lista ligger de eldste treffene, som sjeldnest er de riktige.
    const frist = Date.now() + 40_000;
    for (const [uid, person] of funnet.entries()) {
      if (Date.now() > frist) break;
      const meta = await imap.cmd(`UID FETCH ${uid} (RFC822.SIZE)`);
      const str = Number(meta.map((s) => s.tekst).join(" ").match(/RFC822\.SIZE (\d+)/i)?.[1] ?? 0);
      const del = str > 8_000_000 ? "BODY.PEEK[HEADER]" : "BODY.PEEK[]";
      const f = await imap.cmd(`UID FETCH ${uid} (${del})`);
      const raw = f.find((s) => s.lit.length)?.lit[0];
      if (!raw) continue;
      // deno-lint-ignore no-explicit-any
      const e: any = await PostalMime.parse(raw);
      const tekst = String(e.text ?? (e.html ?? "").replace(/<br\s*\/?>|<\/(p|div|tr)>/gi, "\n").replace(/<[^>]+>/g, " "))
        .replace(/[ \t]+/g, " ").replace(/\n\s*\n+/g, "\n").trim();
      type A = { filename?: string; mimeType?: string; content: ArrayBuffer; related?: boolean };
      const alleVedlegg: A[] = e.attachments ?? [];
      const vedlegg = alleVedlegg.map((a, i) =>
        ({ indeks: i, filnavn: a.filename ?? `vedlegg-${i + 1}`, mime: a.mimeType ?? "", storrelse: a.content?.byteLength ?? 0, related: !!a.related }))
        .filter((a) => (/pdf|image\//i.test(a.mime) || /\.(pdf|jpe?g|png|xml)$/i.test(a.filnavn))
          // Tor 11.12.2026: bare små innebygde bilder (logoer) hoppes over – Gmail merker videresendte PDF-er som related
          && !(a.related && a.storrelse < 60000 && !/pdf|xml/i.test(a.mime) && !/\.(pdf|xml)$/i.test(a.filnavn)));
      // Tekst fra PDF-er og EHF-XML (maks 16 PDF-er per søk, under 3 MB, for å holde oss innenfor CPU-grensen)
      const vedleggTekst: string[] = [];
      const perVedlegg = new Map<number, { lest: boolean; belop: number[] }>();
      for (const v of vedlegg) {
        const a = alleVedlegg[v.indeks];
        let t: string | null = null;
        if (/xml/i.test(v.mime) || /\.xml$/i.test(v.filnavn)) t = dec.decode(a.content).replace(/<[^>]+>/g, " ").slice(0, 20000);
        else if ((/pdf/i.test(v.mime) || /\.pdf$/i.test(v.filnavn)) && v.storrelse < 3_000_000 && pdfer < 16) { pdfer++; t = await pdfTekst(a.content); }
        if (t !== null) vedleggTekst.push(t);
        // Beløpene i vedlegget (totalen først), så appen kan legge dem sammen med bildene den leser selv
        const tot = t ? dokumentTotal(t) : null;
        const kand = t ? [...(tot && tot.valuta === "NOK" ? [tot.ore] : []), ...hovedbelop(t), ...[...new Set(belopIListe(t))].sort((x, y) => y - x)] : [];
        perVedlegg.set(v.indeks, { lest: !!t && t.trim().length > 20, belop: [...new Set(kand)].slice(0, 6).map((o) => o / 100) });
      }
      const til = [...(e.to ?? []), ...(e.cc ?? [])].map((t: { name?: string; address?: string }) => ({ navn: t.name ?? "", adresse: t.address ?? "" }));
      const a = analyser({ mal: Number(inn.belop), emne: e.subject ?? "", tekst, vedleggTekst, fra: e.from?.address ?? "", fraNavn: e.from?.name ?? "", til, kjente });
      // 0.19: alle vedleggene sammen (kroner eller utenlandsk valuta omregnet) – én rad for hele e-posten
      const samlet = vedleggTekst.length ? await samletSum(Number(inn.belop), vedleggTekst, kurs) : null;
      if (samlet?.treff) { a.treff = true; a.hoved = null; }
      // Funnet på beløp, men beløpet stemmer ikke: ikke vis den (det var dette som ga «Samme beløp» på en strømregning)
      if (person === null && !a.treff) continue;
      const tilFiken = til.some((t) => /bilag\.fiken\.no$/i.test(t.adresse));
      const vs = videresendtHode(tekst);
      ut.push({ uid, dato: e.date ?? null, fra_navn: e.from?.name ?? null, fra: e.from?.address ?? null, emne: e.subject ?? null,
        tekst: tekst.slice(0, 3000), belop_treff: a.treff, sjekket: a.sjekket, annet_belop: a.hoved, kontekst: a.kontekst,
        samlet: samlet?.treff ? samlet.antall : null, forklaring: samlet?.forklaring ?? null,
        stor: str > 8_000_000, person, til_fiken: tilFiken, opprinnelig_fra: vs.fra, opprinnelig_dato: vs.dato,
        vedlegg: vedlegg.map(({ indeks, filnavn, mime }) => ({ indeks, filnavn, mime, ...(perVedlegg.get(indeks) ?? { lest: false, belop: [] }) })) });
      if (ut.length >= 10) break;
    }
    // Mottatt e-post + det du videresendte til Fiken = én rad. Videresendingen beholdes: den sier at vedleggene
    // alt ligger i Fiken-innboksen. Datoen og avsenderen fra den mottatte e-posten tas med.
    const nokkel = (x: { emne: string | null }) => String(x.emne ?? "").replace(/^((fwd?|vs|sv|re|videresendt)\s*:\s*)+/i, "").trim().toLowerCase();
    // deno-lint-ignore no-explicit-any
    const slatt: any[] = [];
    for (const x of ut) {
      const i = slatt.findIndex((y) => nokkel(y).length > 3 && nokkel(y) === nokkel(x) && y.til_fiken !== x.til_fiken && y.vedlegg.length === x.vedlegg.length);
      if (i < 0) { slatt.push(x); continue; }
      const [sendt, mottatt] = x.til_fiken ? [x, slatt[i]] : [slatt[i], x];
      sendt.opprinnelig_fra ??= mottatt.fra_navn ?? mottatt.fra;
      sendt.opprinnelig_dato = mottatt.dato ?? sendt.opprinnelig_dato;
      sendt.mottatt_uid = mottatt.uid;
      sendt.person ??= mottatt.person;
      if (!sendt.belop_treff && mottatt.belop_treff) Object.assign(sendt, { belop_treff: true, samlet: mottatt.samlet, forklaring: mottatt.forklaring, annet_belop: null });
      slatt[i] = sendt;
    }
    slatt.sort((x, y) => Number(y.belop_treff) - Number(x.belop_treff) || Number(!!y.person) - Number(!!x.person) || Number(y.til_fiken) - Number(x.til_fiken));
    return { epost: slatt, navn: navnene };
  } finally { await imap.ut(); }
}

// Kurs-e-post fra HELE kasserer-postkassen (Tor 8.12.2026: innsamleren har bare e-post fra 2.11.2026).
// Studieutvalgets e-poster om kursene (deltakerlister, hotell, mat) – appen ser om noen skulle ha hotell.
async function kursEpost(inn: { fra?: string }) {
  const fra = inn.fra && /^\d{4}-\d{2}-\d{2}$/.test(inn.fra) ? new Date(inn.fra + "T00:00:00Z") : new Date(Date.now() - 550 * 864e5);
  const q = `(from:studieutvalg OR from:odin OR from:grenne OR to:studieutvalg OR subject:kurs) (kurs OR kurset OR deltakerliste OR hotell OR overnatting) after:${gDato(fra)}`;
  const imap = await kassererPostkasse();
  try {
    const r = await imap.cmd("UID SEARCH CHARSET UTF-8 X-GM-RAW", false, enc.encode(q));
    const uids = r.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? [])
      .sort((a, b) => b - a).slice(0, 80);
    const ut = [];
    // Samlet frist (ytelse 2026-12-22-yt-regnskap-09): appen venter 120 s. Etter 60 s svares det med e-postene som er hentet
    // (de nyeste først) og «ufullstendig», så appen prøver igjen om en time i stedet for å huske svaret i 12.
    const start = Date.now();
    let ufullstendig = false;
    // Størrelsene i én kommando, ikke én per e-post
    const storrelse = new Map<number, number>();
    if (uids.length) {
      for (const s of await imap.cmd(`UID FETCH ${uids.join(",")} (UID RFC822.SIZE)`)) {
        const u = s.tekst.match(/\bUID (\d+)/i)?.[1], n = s.tekst.match(/RFC822\.SIZE (\d+)/i)?.[1];
        if (u && n) storrelse.set(Number(u), Number(n));
      }
    }
    for (const uid of uids) {
      if (Date.now() - start > 60_000) { ufullstendig = true; break; }
      const str = storrelse.get(uid) ?? 0;
      // Store e-poster: bare hodet og starten av innholdet (vedleggene trengs ikke her)
      const f = await imap.cmd(`UID FETCH ${uid} (${str > 1_500_000 ? "BODY.PEEK[HEADER]" : "BODY.PEEK[]"})`);
      const raw = f.find((s) => s.lit.length)?.lit[0];
      if (!raw) continue;
      // deno-lint-ignore no-explicit-any
      const e: any = await PostalMime.parse(raw);
      const tekst = String(e.text ?? (e.html ?? "").replace(/<br\s*\/?>|<\/(p|div|tr)>/gi, "\n").replace(/<[^>]+>/g, " "))
        .replace(/[ \t]+/g, " ").replace(/\n\s*\n+/g, "\n").trim();
      const dato = e.date ? new Date(e.date) : null;
      ut.push({ id: `gmail-${uid}`, dato: dato && !isNaN(dato.getTime()) ? dato.toISOString() : "", fra: e.from?.name || e.from?.address || null,
                emne: e.subject ?? null, tekst: tekst.slice(0, 4000) });
    }
    return { epost: ut.filter((x) => x.dato), ...(ufullstendig ? { ufullstendig: true } : {}) };
  } finally { await imap.ut(); }
}

// uid = nr * 10 000 000 000 + IMAP-uid (postkasse nr i regnskap_epost_konto, kasserer = 0). indeks −1 = selve e-posten som PDF.
async function epostVedlegg(nokkel: number, indeks: number) {
  const { nr, uid } = delNokkel(Number(nokkel));
  const { imap } = await postkasse(sql, nr);
  try {
    const f = await imap.cmd(`UID FETCH ${Number(uid)} (BODY.PEEK[])`);
    const raw = f.find((s) => s.lit.length)?.lit[0];
    if (!raw) throw new Error("Fant ikke e-posten");
    // deno-lint-ignore no-explicit-any
    const e: any = await PostalMime.parse(raw);
    const beskrivelse = [e.from?.name ?? e.from?.address, e.subject].filter(Boolean).join(" – ");
    if (Number(indeks) === -1) {
      const navn = `E-post ${String(e.subject ?? "uten emne").replace(/[\\/:*?"<>|]/g, " ").slice(0, 80).trim()}.pdf`;
      return { bytes: await epostSomPdf(e), mime: "application/pdf", filnavn: navn, beskrivelse };
    }
    const a = (e.attachments ?? [])[Number(indeks ?? 0)];
    if (!a) throw new Error("Fant ikke vedlegget");
    return { bytes: new Uint8Array(a.content), mime: a.mimeType || "application/octet-stream", filnavn: a.filename || "vedlegg", beskrivelse };
  } finally { await imap.ut(); }
}

/** Fiken leser filnavn og tekstfelt i opplastingen som Latin-1 («møte» → «mÃ¸te»), så vi sender vanlige tegn.
 *  Samme regel som fikenTrygg i regnskap/index.ts (feiljakt 12.12, K2). */
function fikenTrygg(t: string): string {
  const bytt: Record<string, string> = { "æ": "ae", "Æ": "Ae", "ø": "o", "Ø": "O", "å": "a", "Å": "A",
    "·": "-", "–": "-", "—": "-", "/": "-", "«": '"', "»": '"' };
  return [...t].map((c) => bytt[c] ?? c).join("").normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .replace(/[^\x20-\x7e]/g, "").replace(/  +/g, " ").trim();
}

/** Feil med HTTP-kode til appen: 502 «Fiken svarte …» (4xx = avvist, 5xx = uvisst), 504 = tidsavbrudd (uvisst).
 *  Før svarte alt 500, og appen kunne ikke skille en avvisning fra et kall som kanskje gikk gjennom. */
class SvarFeil extends Error { constructor(m: string, public status: number) { super(m); } }
const uvisst = (e: unknown) => e instanceof SvarFeil && (e.status === 504 || (e.status === 502 && /^Fiken svarte 5/.test(e.message)));

async function tilFikenInnboks(bytes: Uint8Array, mime: string, navn: string, beskrivelse: string) {
  const [t] = await sql`select fiken.token() as t`;
  const n = fikenTrygg(navn) || "bilag";
  const fd = new FormData();
  fd.append("name", n); fd.append("description", fikenTrygg(beskrivelse).slice(0, 200)); fd.append("filename", n);
  fd.append("file", new Blob([bytes], { type: mime }), n);
  let r: Response;
  try { r = await fetch(`${FIKEN}/inbox`, { method: "POST", signal: AbortSignal.timeout(60000), headers: { Authorization: `Bearer ${t.t}` }, body: fd }); }
  catch { throw new SvarFeil("Uvisst om bilaget kom fram i Fiken-innboksen (Fiken svarte ikke). Sjekk innboksen i Fiken før du henter igjen.", 504); }
  if (!r.ok) throw new SvarFeil(fikenFeiltekst(r.status, await r.text(), "regnskap-mottak"), 502);
  try { await sql`select fiken.kjor()`; } catch { /* synken tar den neste gang */ }
}

const trygt = (s: string) => s.replace(/[æÆ]/g, "ae").replace(/[øØ]/g, "o").replace(/[åÅ]/g, "a")
  .normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^A-Za-z0-9._ -]/g, "_").slice(-80) || "fil";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  const handling = new URL(req.url).pathname.split("/").filter(Boolean).pop();
  if (handling === "epost-sok" || handling === "epost-fil" || handling === "epost-til-fiken" || handling === "kurs-epost") {
    try {
      if (!(await erTor(req))) return Response.json({ feil: "Ikke tilgang" }, { status: 403, headers: cors });
      const inn = await req.json().catch(() => ({}));
      if (handling === "epost-sok") return Response.json(await epostSok(inn), { headers: cors });
      if (handling === "kurs-epost") return Response.json(await kursEpost(inn), { headers: cors });
      // auto: appen henter bilaget selv når banklinja åpnes. Merket ligger på serveren, så iPhone og Mac ikke legger samme
      // vedlegg i Fiken-innboksen hver sin gang (feiljakt 2026-12-22-ko-regnskap-17). Trykker Tor selv, sendes det som før.
      const uid = Number(inn.uid), indeks = Number(inn.indeks ?? 0);
      const auto = handling === "epost-til-fiken" && inn.auto === true;
      if (auto) {
        const [alt] = await sql`select filnavn from public.regnskap_epost_vedlegg where uid = ${uid} and indeks = ${indeks} and sendt_fiken is not null`;
        if (alt) return Response.json({ ok: true, filnavn: alt.filnavn, fantes: true }, { headers: cors });
      }
      const v = await epostVedlegg(uid, indeks);
      if (handling === "epost-fil") {
        return new Response(v.bytes, { headers: { ...cors, "content-type": v.mime, "x-filnavn": encodeURIComponent(v.filnavn) } });
      }
      const [tatt] = await sql`update public.regnskap_epost_vedlegg set sendt_fiken = now()
        where uid = ${uid} and indeks = ${indeks} and (${!auto} or sendt_fiken is null) returning uid`;
      if (auto && !tatt) {
        // Den andre enheten tok det mens e-posten ble hentet (finnes ikke raden i indeksen, sendes det som før)
        const [rad] = await sql`select 1 as x from public.regnskap_epost_vedlegg where uid = ${uid} and indeks = ${indeks}`;
        if (rad) return Response.json({ ok: true, filnavn: v.filnavn, fantes: true }, { headers: cors });
      }
      try { await tilFikenInnboks(v.bytes, v.mime, v.filnavn, v.beskrivelse); }
      catch (e) {
        // Avvist av Fiken: ikke sendt, ta merket bort. Uvisst: merket står, så det ikke sendes blindt på nytt.
        if (tatt && !uvisst(e)) await sql`update public.regnskap_epost_vedlegg set sendt_fiken = null where uid = ${uid} and indeks = ${indeks}`;
        throw e;
      }
      return Response.json({ ok: true, filnavn: v.filnavn }, { headers: cors });
    } catch (e) {
      return Response.json({ feil: (e as Error).message }, { status: e instanceof SvarFeil ? e.status : 500, headers: cors });
    }
  }
  if (handling === "fil" || handling === "til-fiken") {
    try {
      if (!(await erTor(req))) return Response.json({ feil: "Ikke tilgang" }, { status: 403, headers: cors });
      const inn = await req.json().catch(() => ({}));
      const { b, bytes } = await hentFil(Number(inn.id));
      if (handling === "fil") {
        return new Response(bytes, { headers: { ...cors, "content-type": b.mime || "application/octet-stream", "x-filnavn": encodeURIComponent(b.filnavn ?? "bilag") } });
      }
      // Aldri samme bilag to ganger (feiljakt gj-b36-03): bilaget merkes som sendt FØR opplastingen, i én atomisk
      // oppdatering, så et dobbelttrykk eller nytt forsøk mens det første pågår avvises. «Hent igjen» sender igjen=true.
      const forrige = b.sendt_fiken ?? null;
      const [tatt] = inn.igjen
        ? await sql`update public.regnskap_meldingsbilag set sendt_fiken = now() where id = ${b.id} returning id`
        : await sql`update public.regnskap_meldingsbilag set sendt_fiken = now() where id = ${b.id} and sendt_fiken is null returning id`;
      if (!tatt) return Response.json({ feil: "Bilaget er alt lagt i Fiken-innboksen." }, { status: 409, headers: cors });
      try {
        await tilFikenInnboks(bytes, b.mime || "application/octet-stream", b.filnavn || "bilag",
          [b.avsender, b.chat, b.beskrivelse].filter(Boolean).join(" – "));
      } catch (e) {
        // Avvist av Fiken: ikke sendt – merkingen tas bort igjen. Uvisst: merkingen står, så det ikke sendes blindt på nytt.
        if (!uvisst(e)) await sql`update public.regnskap_meldingsbilag set sendt_fiken = ${forrige} where id = ${b.id}`;
        throw e;
      }
      return Response.json({ ok: true }, { headers: cors });
    } catch (e) {
      return Response.json({ feil: (e as Error).message }, { status: e instanceof SvarFeil ? e.status : 500, headers: cors });
    }
  }
  const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'regnskap_mottak'`;
  if (!likNokkel(req.headers.get("x-regnskap-nokkel") ?? "", n?.decrypted_secret ?? "")) return new Response("nei", { status: 401 });
  try {
    const f = await req.formData();
    const fil = f.get("fil");
    if (!(fil instanceof File)) return Response.json({ feil: "Mangler fil" }, { status: 400 });
    if (fil.size > 15_000_000) return Response.json({ feil: "Fila er for stor" }, { status: 400 });
    const s = (k: string) => { const v = f.get(k); return typeof v === "string" && v.trim() ? v.trim() : null; };
    const chatId = s("chat_id") ?? "ukjent", meldingId = s("melding_id") ?? crypto.randomUUID(), indeks = Number(s("indeks") ?? 0);
    const navn = s("filnavn") ?? fil.name ?? "bilag";
    const sti = `meldinger/${trygt(chatId)}/${trygt(meldingId)}-${indeks}-${trygt(navn)}`;
    const { error } = await lager.upload(sti, new Uint8Array(await fil.arrayBuffer()), { contentType: fil.type || "application/octet-stream", upsert: true });
    if (error) throw error;
    const belop = s("belop") ? Math.abs(Number(String(s("belop")).replace(/\s/g, "").replace(",", "."))) : null;
    const [rad] = await sql`
      insert into public.regnskap_meldingsbilag (kilde, chat, chat_id, melding_id, indeks, avsender, dato, tekst, belop, beskrivelse, filnavn, mime, sti)
      values (${s("kilde") ?? "beeper"}, ${s("chat")}, ${chatId}, ${meldingId}, ${indeks}, ${s("avsender")}, ${s("dato")},
              ${s("tekst")}, ${belop !== null && !isNaN(belop) ? belop : null}, ${s("beskrivelse")}, ${navn}, ${fil.type || null}, ${sti})
      on conflict (chat_id, melding_id, indeks) do update set belop = coalesce(excluded.belop, public.regnskap_meldingsbilag.belop),
        beskrivelse = coalesce(excluded.beskrivelse, public.regnskap_meldingsbilag.beskrivelse), sti = excluded.sti
      returning id`;
    return Response.json({ ok: true, id: rad.id });
  } catch (e) {
    return Response.json({ feil: (e as Error).message }, { status: 500 });
  }
});

/** Avviser tom nøkkel og sammenligner i konstant tid (som i epostindeks). Før slapp et kall uten nøkkel inn
 *  hvis hemmeligheten i Vault skulle bli tom ("" === ""). */
function likNokkel(gitt: string, hemmelig: string): boolean {
  if (!gitt || !hemmelig) return false;
  const te = new TextEncoder();
  const a = te.encode(gitt), b = te.encode(hemmelig);
  let ulik = a.length ^ b.length;
  for (let i = 0; i < b.length; i++) ulik |= (a[i] ?? 0) ^ b[i];
  return ulik === 0;
}
