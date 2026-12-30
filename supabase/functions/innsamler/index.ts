// Edge-funksjonen «innsamler» i Supabase-prosjektet gjoreliste (Tor 2.12.2026).
// Henter e-post (alle kontoene i Brev), Google-kalendere og RSS inn i skjemaet «innsamling»,
// så den daglige Claude-gjennomgangen kan lese alt med SQL – uten Chrome og uten credits.
//
// Innlogging til kontoene: de samme som Brev bruker for Ekte push (public.brev_push_kontoer + Vault).
// Slås Ekte push av for en konto i Brev, forsvinner den også herfra.
// Gmail-kontoene leses fra «All e-post» (også arkivert), andre fra INBOX og Sendt.
//
//   POST /innsamler            { deler?: ["epost","kalender","rss"] | ["rydd"] }  – starter en runde i bakgrunnen
//   POST /innsamler/til-mote   { vedlegg_id? | epost_id?, rolle? }            – sender et vedlegg/en e-post til Møter-appen
// Supabase gir hver kjøring bare 2 s CPU, så arbeidet gjøres i en kjede av korte kjøringer som starter hverandre:
//   start (RSS + kalendere) → epost (gjentas til alt er hentet) → tekst (PDF/Word, én fil per ledd) → ferdig.
// Header: x-innsamler = vault «innsamler_nokkel» (pg_cron og SQL-funksjonene i innsamling-skjemaet sender den).
// Kilden her er fasit: en push til main legger den ut (supabase/edge-kart.json). Lagt inn fra v4 12.12.2026.
import postgres from "npm:postgres@3.4.5";
import PostalMime from "npm:postal-mime@2.4.4";
import { createClient } from "npm:@supabase/supabase-js@2";
import { finn, type Hendelse } from "./digitalt.ts";

// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
/** +01:00 om vinteren, +02:00 om sommeren – forskyvningen i Oslo ved midnatt den datoen */
function osloForskyvning(dato: string): string {
  try {
    const m = new Intl.DateTimeFormat("en-US", { timeZone: "Europe/Oslo", timeZoneName: "longOffset" })
      .format(new Date(dato + "T00:00:00Z")).match(/GMT([+-]\d{2}:\d{2})/);
    return m ? m[1] : "+01:00";
  } catch { return "+01:00"; }
}
/** Tidsgrense på lesing fra IMAP (feiljakt 13.12.2026): en server som sluttet å svare, holdt funksjonen til Supabase drepte den */
function medFrist<T>(p: Promise<T>, ms: number, hva: string, vedTidsavbrudd?: () => void): Promise<T> {
  let t: number | undefined;
  const frist = new Promise<never>((_, nei) => {
    t = setTimeout(() => {
      try { vedTidsavbrudd?.(); } catch { /* */ }
      nei(new Error(`${hva}: fikk ikke svar på ${Math.round(ms / 1000)} s`));
    }, ms);
  });
  return Promise.race([p, frist]).finally(() => clearTimeout(t));
}
const _fetch = globalThis.fetch;
// deno-lint-ignore no-explicit-any
const fetch = (inn: any, init: RequestInit = {}) => _fetch(inn, { signal: AbortSignal.timeout(60000), ...init });

function encodeBase64(b: Uint8Array): string {
  let s = "";
  for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode(...b.subarray(i, i + 0x8000));
  return btoa(s);
}

const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";
const URL_ = Deno.env.get("SUPABASE_URL")!;
const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 3, idle_timeout: 20 });

// Det som sier hvem Tor er (verv, organisasjoner, politikk), ligger i databasen (config «ledetekst-privat»), ikke i denne
// offentlige koden (Tor 13.12.2026, gjennomgang 21.12.2026). Leses én gang når funksjonen starter. Mangler raden, brukes nøytral tekst.
const PRIVAT: Record<string, string> = await (async () => {
  try {
    const [r] = await sql`select tekst from public.config where id = 'ledetekst-privat'`;
    return JSON.parse(r?.tekst ?? "{}");
  } catch { return {}; }
})();
const P = (k: string, ellers = "") => PRIVAT[k] ?? ellers;
const lager = createClient(URL_, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } }).storage.from("innsamling");

const FORSTE_DAGER = 30;            // første gang: hent e-post fra de siste 30 dagene
const MAKS_PER_MAPPE = 120;         // maks e-poster per mappe per søk
const MAKS_RÅ = 20 * 1024 * 1024;   // større e-poster lagres bare med overskrifter
const MAKS_VEDLEGG = 15 * 1024 * 1024;

// deno-lint-ignore no-explicit-any
declare const EdgeRuntime: any;
const bakgrunn = (p: Promise<unknown>) => { try { EdgeRuntime.waitUntil(p); } catch { /* lokalt */ } };

async function logg(del: string, melding: string) {
  try { await sql`insert into innsamling.logg (del, melding) values (${del}, ${melding.slice(0, 2000)})`; } catch { /* */ }
}

// ---------------- IMAP ----------------
type Svar = { tekst: string; lit: Uint8Array[] };
const dec = new TextDecoder("utf-8", { fatal: false });
const enc = new TextEncoder();
const q = (s: string) => '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';

class Imap {
  private conn!: Deno.TlsConn;
  private buf = new Uint8Array(0);
  private tag = 0;

  async koble(host: string, port: number) {
    this.conn = await medFrist(Deno.connectTls({ hostname: host, port }), 20000, `IMAP ${host}`);
    await this.linje();
  }
  private async fyll(): Promise<boolean> {
    const chunk = new Uint8Array(65536);
    const n = await medFrist(this.conn.read(chunk), 30000, "IMAP", () => this.conn.close());
    if (n === null) return false;
    if (!this.buf.length) this.buf = chunk.subarray(0, n);
    else {
      const ny = new Uint8Array(this.buf.length + n);
      ny.set(this.buf); ny.set(chunk.subarray(0, n), this.buf.length);
      this.buf = ny;
    }
    return true;
  }
  private async linje(): Promise<string> {
    while (true) {
      const i = this.buf.indexOf(10);
      if (i >= 0) {
        const l = dec.decode(this.buf.subarray(0, i)).replace(/\r$/, "");
        this.buf = this.buf.subarray(i + 1);
        return l;
      }
      if (!(await this.fyll())) throw new Error("IMAP-forbindelsen ble brutt");
    }
  }
  private async bytes(n: number): Promise<Uint8Array> {
    const ut = new Uint8Array(n);
    let pos = Math.min(n, this.buf.length);
    ut.set(this.buf.subarray(0, pos));
    this.buf = this.buf.subarray(pos);
    while (pos < n) {
      const r = await medFrist(this.conn.read(ut.subarray(pos)), 30000, "IMAP", () => this.conn.close());
      if (r === null) throw new Error("IMAP-forbindelsen ble brutt");
      pos += r;
    }
    return ut;
  }
  async cmd(kommando: string, skjul = false): Promise<Svar[]> {
    const t = "A" + (++this.tag);
    await this.conn.write(enc.encode(`${t} ${kommando}\r\n`));
    const svar: Svar[] = [];
    while (true) {
      let l = await this.linje();
      if (l.startsWith(t + " ")) {
        if (!/^\S+ OK/i.test(l)) throw new Error(skjul ? "Innloggingen ble avvist" : l.slice(t.length + 1, 200));
        return svar;
      }
      if (l.startsWith("+")) { await this.conn.write(enc.encode("\r\n")); continue; } // f.eks. XOAUTH2-feil
      const s: Svar = { tekst: "", lit: [] };
      while (true) {
        const m = l.match(/\{(\d+)\}$/);
        if (!m) { s.tekst += l; break; }
        s.tekst += l.slice(0, -m[0].length) + `\u0000${s.lit.length}\u0000`;
        s.lit.push(await this.bytes(Number(m[1])));
        l = await this.linje();
      }
      svar.push(s);
    }
  }
  async ut() { try { await this.cmd("LOGOUT"); } catch { /* */ } try { this.conn.close(); } catch { /* */ } }
}

function søk(svar: Svar[]): number[] {
  return svar.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? []);
}

async function mappeMedFlagg(imap: Imap, flagg: string): Promise<string | null> {
  const liste = await imap.cmd('LIST "" "*"');
  for (const s of liste) {
    const m = s.tekst.match(/^\* LIST \(([^)]*)\) (?:"[^"]*"|NIL) (.+)$/i);
    if (!m || !new RegExp(`\\\\${flagg}\\b`, "i").test(m[1])) continue;
    let navn = m[2].trim();
    if (navn.startsWith("\u0000")) navn = dec.decode(s.lit[Number(navn.split("\u0000")[1])]);
    return navn.replace(/^"(.*)"$/, "$1").replace(/\\(.)/g, "$1");
  }
  return null;
}

async function sendtMappe(imap: Imap): Promise<string | null> {
  const liste = await imap.cmd('LIST "" "*"');
  let reserve: string | null = null;
  for (const s of liste) {
    const m = s.tekst.match(/^\* LIST \(([^)]*)\) (?:"[^"]*"|NIL) (.+)$/i);
    if (!m) continue;
    let navn = m[2].trim();
    if (navn.startsWith("\u0000")) navn = dec.decode(s.lit[Number(navn.split("\u0000")[1])]);
    navn = navn.replace(/^"(.*)"$/, "$1").replace(/\\(.)/g, "$1");
    if (/\\Sent/i.test(m[1])) return navn;
    if (/^(INBOX[./])?(Sent|Sendt|Sent Items|Sent Messages|Sendte elementer)$/i.test(navn)) reserve = navn;
  }
  return reserve;
}

const MND = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const imapDato = (d: Date) => `${d.getUTCDate()}-${MND[d.getUTCMonth()]}-${d.getUTCFullYear()}`;

async function googleTilgang(refresh: string): Promise<string> {
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: refresh, grant_type: "refresh_token" }),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error("Google-innloggingen må fornyes i Brev (" + (j.error ?? r.status) + ")");
  return j.access_token;
}

// ---------------- Tekst ----------------
const tegn = (n: number) => n > 0 && n <= 0x10ffff && !(n >= 0xd800 && n <= 0xdfff) ? String.fromCodePoint(n) : "";
/** Postgres godtar ikke tegnet NUL i tekst: ett slikt tegn i en e-post eller PDF gjorde at hele e-posten ikke ble lagret, og
 *  etter tre forsøk ble den hoppet over (feiljakt 2026-12-22-ko-edge-6) */
const utenNull = <T>(s: T): T => (typeof s === "string" ? s.replaceAll("\u0000", "") : s) as T;
function htmlTilTekst(h: string): string {
  return h.replace(/<(script|style|head)[\s\S]*?<\/\1>/gi, "")
    .replace(/<br\s*\/?>/gi, "\n").replace(/<\/(p|div|tr|li|h[1-6]|table|blockquote)>/gi, "\n")
    .replace(/<li[^>]*>/gi, "- ").replace(/<\/t[dh]>/gi, "  ")
    .replace(/<a [^>]*href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/gi, (_, u, t) => {
      const tt = t.replace(/<[^>]+>/g, "").trim();
      return tt && !u.startsWith("mailto:") && tt !== u ? `${tt} (${u})` : tt || u;
    })
    .replace(/<[^>]+>/g, "")
    .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'").replace(/&#(\d+);/g, (_, n) => tegn(Number(n))).replace(/&#x([0-9a-f]+);/gi, (_, n) => tegn(parseInt(n, 16)))
    .replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
}

const VIKTIGE_LENKER = /(docs\.google|drive\.google|forms\.gle|sheets\.google|dropbox|onedrive|sharepoint|1drv\.ms|zoom\.us|teams\.microsoft|teams\.live|meet\.google|whereby|wetransfer|fiken\.no)/i;
// Organisasjonsdomenene Tor bruker står i config ledetekst-privat (viktige_domener), ikke her (gjennomgang 21.12.2026)
const VIKTIGE_DOMENER = P("viktige_domener") ? new RegExp(`\\b(${P("viktige_domener")})\\.no\\b`, "i") : null;
function lenker(tekst: string, html: string): string[] {
  const alle = [...(html.match(/href="(https?:\/\/[^"]+)"/gi) ?? []).map((h) => h.slice(6, -1)),
    ...(tekst.match(/https?:\/\/[^\s<>()"']+/g) ?? [])];
  return [...new Set(alle.map((u) => u.replace(/&amp;/g, "&")).filter((u) => VIKTIGE_LENKER.test(u) || !!VIKTIGE_DOMENER?.test(u)))].slice(0, 30);
}

const LAGRE_TYPER = /\.(pdf|docx?|xlsx?|pptx?|odt|ods|odp|rtf|txt|csv|md|ics|eml|htm|html)$/i;
async function tekstFraFil(bytes: Uint8Array, mime: string, navn: string): Promise<string> {
  const n = navn.toLowerCase();
  try {
    if (mime.includes("pdf") || n.endsWith(".pdf")) {
      const { extractText, getDocumentProxy } = await import("npm:unpdf@0.12.1");
      const pdf = await getDocumentProxy(bytes);
      const { text } = await extractText(pdf, { mergePages: false });
      return (text as string[]).map((s, i) => `\n\n<!-- side ${i + 1} -->\n\n${s}`).join("").trim();
    }
    if (mime.includes("wordprocessingml") || n.endsWith(".docx")) {
      const mammoth = (await import("npm:mammoth@1.12.3")).default;
      const { Buffer } = await import("node:buffer");
      const r = await mammoth.extractRawText({ buffer: Buffer.from(bytes) });
      return r.value.trim();
    }
    if (mime.includes("html") || n.endsWith(".html") || n.endsWith(".htm")) return htmlTilTekst(dec.decode(bytes));
    if (mime.startsWith("text/") || /\.(txt|csv|md|ics)$/.test(n)) return dec.decode(bytes);
  } catch (e) {
    return `[kunne ikke lese teksten: ${(e as Error).message}]`;
  }
  return "";
}

const trygtNavn = (s: string) => s.replace(/[æÆ]/g, "ae").replace(/[øØ]/g, "o").replace(/[åÅ]/g, "a")
  .normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^A-Za-z0-9._ -]/g, "_").slice(-100) || "fil";

// ---------------- E-post ----------------
type Konto = { konto_id: string; epost: string; type: "imap" | "gmail"; imap_host: string; imap_port: number; brukernavn: string; hemmelighet: string | null };

async function lagreEpost(k: Konto, mappe: string, rolle: string, uid: number, meta: string, rå: Uint8Array | null, størrelse: number, hode: Uint8Array | null) {
  const id = `${k.konto_id}:${mappe}:${uid}`;
  const flagg = meta.match(/FLAGS \(([^)]*)\)/i)?.[1] ?? "";
  const gmTråd = meta.match(/X-GM-THRID (\d+)/i)?.[1] ?? null;
  // Gmail «All e-post»: merkelappene sier om e-posten er sendt og om den ligger i innboksen
  const etiketter = meta.match(/X-GM-LABELS \(([^)]*)\)/i)?.[1] ?? null;
  let iInnboks = rolle === "innboks";
  if (rolle === "alle") {
    rolle = /\\{1,2}Sent\b/.test(etiketter ?? "") ? "sendt" : "innboks";
    iInnboks = /\\{1,2}Inbox\b/.test(etiketter ?? "");
  }
  // deno-lint-ignore no-explicit-any
  const e: any = await PostalMime.parse(rå ?? hode ?? new Uint8Array());
  for (const k of ["html", "text", "subject", "messageId", "inReplyTo", "references"]) e[k] = utenNull(e[k]);
  for (const p of [e.from, ...(e.to ?? []), ...(e.cc ?? [])]) if (p) { p.name = utenNull(p.name); p.address = utenNull(p.address); }
  const html = e.html ?? "";
  let tekst = (e.text && e.text.trim().length > 20 ? e.text : htmlTilTekst(html)) ?? "";
  if (!rå) tekst = `[E-posten er for stor (${Math.round(størrelse / 1048576)} MB) – bare overskriftene er hentet. Åpne den i Gmail.]`;
  const adr = (l?: { name?: string; address?: string }[]) => (l ?? []).map((a) => a.name ? `${a.name} <${a.address ?? ""}>` : a.address ?? "").join(", ");
  const refs = String(e.references ?? "").split(/\s+/).filter(Boolean);
  const dato = e.date ? new Date(e.date) : null;
  const vedlegg = (e.attachments ?? []) as { filename?: string; mimeType?: string; content: ArrayBuffer; disposition?: string; related?: boolean }[];
  const lagres = vedlegg.filter((v) => {
    const navn = v.filename ?? "";
    const str = v.content?.byteLength ?? 0;
    if (str > MAKS_VEDLEGG || str === 0) return false;
    if (LAGRE_TYPER.test(navn)) return true;
    // bilder bare når de er ekte vedlegg (skannede referater o.l.), ikke logoer i signaturen
    return /^image\//.test(v.mimeType ?? "") && v.disposition === "attachment" && !v.related && str > 150_000;
  });

  await sql`
    insert into innsamling.epost (id, konto_id, konto, mappe, rolle, uid, message_id, trad, in_reply_to, dato, fra_navn, fra, til, kopi,
      emne, tekst, lenker, vedlegg_antall, storrelse, ulest, i_innboks, etiketter)
    values (${id}, ${k.konto_id}, ${k.epost}, ${mappe}, ${rolle}, ${uid}, ${e.messageId ?? null}, ${gmTråd ?? refs[0] ?? e.messageId ?? null},
      ${e.inReplyTo ?? null}, ${dato && !isNaN(dato.getTime()) ? dato : null}, ${e.from?.name ?? null}, ${e.from?.address ?? null},
      ${adr(e.to)}, ${adr(e.cc)}, ${e.subject ?? null}, ${tekst.slice(0, 60000)}, ${lenker(tekst, html)}, ${vedlegg.length},
      ${størrelse}, ${!/\\Seen/i.test(flagg)}, ${iInnboks}, ${etiketter})
    on conflict (id) do update set tekst = excluded.tekst, lenker = excluded.lenker, vedlegg_antall = excluded.vedlegg_antall,
      ulest = excluded.ulest, emne = excluded.emne, i_innboks = excluded.i_innboks, etiketter = excluded.etiketter`;

  await sql`delete from innsamling.vedlegg where epost_id = ${id} and mote_dokument is null`;
  for (const v of lagres) {
    const bytes = new Uint8Array(v.content);
    const navn = utenNull(v.filename) || "vedlegg";
    const mime = v.mimeType ?? "";
    const sti = `${k.konto_id}/${trygtNavn(mappe)}-${uid}/${crypto.randomUUID().slice(0, 8)}-${trygtNavn(navn)}`;
    const { error } = await lager.upload(sti, bytes, { contentType: mime || "application/octet-stream", upsert: true });
    // Tung tekstuthenting (PDF/Word) gjøres i egne porsjoner, én fil om gangen (CPU-grensen er 2 s per kjøring)
    const tung = /pdf|wordprocessingml/.test(mime) || /\.(pdf|docx)$/i.test(navn);
    const lett = !tung && (/^text\/|html/.test(mime) || /\.(txt|csv|md|ics|html?)$/i.test(navn));
    const tekstV = lett ? utenNull(await tekstFraFil(bytes, mime, navn)) : "";
    await sql`insert into innsamling.vedlegg (epost_id, filnavn, mime, storrelse, sti, tekst, tekst_status)
      values (${id}, ${navn}, ${mime || null}, ${bytes.length}, ${error ? null : sti}, ${tekstV.slice(0, 120000) || null},
        ${tung && !error ? "venter" : lett ? "ok" : "ingen"})`;
  }
  return rå?.length ?? 0;
}

// Hver kjøring tåler bare litt arbeid (2 s CPU). Når budsjettet er brukt, starter neste ledd i kjeden.
type Budsjett = { bytes: number; antall: number; start: number; mer: boolean };
const tom = (b: Budsjett) => b.bytes > 2.5 * 1024 * 1024 || b.antall >= 12 || Date.now() - b.start > 60_000;

async function postkasse(imap: Imap, k: Konto, mappe: string, rolle: string, b: Budsjett, rapport: string[]) {
  const valg = await imap.cmd(`EXAMINE ${q(mappe)}`);
  const t = valg.map((s) => s.tekst).join("\n");
  const validitet = Number(t.match(/UIDVALIDITY (\d+)/i)?.[1] ?? 0);
  const [tilstand] = await sql`select * from innsamling.postkasser where konto_id = ${k.konto_id} and mappe = ${mappe}`;
  let siste: number | null = tilstand?.siste_uid ?? null;
  let uids: number[];
  if (siste === null || Number(tilstand?.uidvalidity) !== validitet) {
    if (tilstand) await sql`delete from innsamling.epost where konto_id = ${k.konto_id} and mappe = ${mappe}`;
    siste = 0;
    uids = søk(await imap.cmd(`UID SEARCH SINCE ${imapDato(new Date(Date.now() - FORSTE_DAGER * 864e5))}`));
  } else {
    // Ikke «UID SEARCH UID n:*»: Gmail svarer da bare med den nyeste. Søk på dato og filtrer selv.
    uids = søk(await imap.cmd(`UID SEARCH SINCE ${imapDato(new Date(Date.now() - FORSTE_DAGER * 864e5))}`)).filter((u) => u > siste!);
  }
  uids.sort((a, b) => a - b);
  const gmail = k.type === "gmail";
  let n = 0;
  for (const uid of uids.slice(0, MAKS_PER_MAPPE)) {
    if (tom(b)) { b.mer = true; break; }
    const meta = await imap.cmd(`UID FETCH ${uid} (UID FLAGS RFC822.SIZE${gmail ? " X-GM-THRID X-GM-LABELS" : ""})`);
    const m = meta.find((s) => new RegExp(`UID ${uid}\\b`).test(s.tekst))?.tekst ?? "";
    const str = Number(m.match(/RFC822\.SIZE (\d+)/i)?.[1] ?? 0);
    try {
      if (str <= MAKS_RÅ) {
        const full = await imap.cmd(`UID FETCH ${uid} (BODY.PEEK[])`);
        const lit = full.find((s) => s.lit.length)?.lit[0] ?? null;
        b.bytes += await lagreEpost(k, mappe, rolle, uid, m, lit, str, null);
      } else {
        const hode = await imap.cmd(`UID FETCH ${uid} (BODY.PEEK[HEADER])`);
        await lagreEpost(k, mappe, rolle, uid, m, null, str, hode.find((s) => s.lit.length)?.lit[0] ?? null);
      }
    } catch (e) {
      await logg("epost", `${k.epost} ${mappe} uid ${uid}: ${(e as Error).message}`);
      // Feilen gjelder forbindelsen, ikke e-posten: ikke gå forbi den (siste_uid settes under) – prøv igjen neste runde
      if (/brutt|fikk ikke svar|connection|socket|timed? ?out/i.test((e as Error).message)) throw e;
      // Andre feil (database, rare tegn): prøv samme e-post de neste rundene; først etter tre mislykte forsøk
      // siste døgn hoppes den over, og da står det i loggen (gjennomgang 21.12.2026).
      const [{ n: forsok }] = await sql`select count(*)::int n from innsamling.logg where del = 'epost'
        and melding like ${`${k.epost} ${mappe} uid ${uid}:%`} and tid > now() - interval '1 day'`.catch(() => [{ n: 99 }]);
      if (forsok < 3) break;
      await logg("epost", `${k.epost} ${mappe} uid ${uid}: hoppet over etter ${forsok} forsøk`);
    }
    siste = uid; n++; b.antall++;
    await sql`insert into innsamling.postkasser (konto_id, mappe, rolle, uidvalidity, siste_uid) values (${k.konto_id}, ${mappe}, ${rolle}, ${validitet}, ${siste})
      on conflict (konto_id, mappe) do update set siste_uid = excluded.siste_uid, uidvalidity = excluded.uidvalidity`;
  }
  if (uids.length > MAKS_PER_MAPPE) b.mer = true;
  let uleste: number | null = null;
  if (rolle === "alle") {
    const alle = søk(await imap.cmd('UID SEARCH X-GM-RAW "in:inbox newer_than:60d"'));
    const ul = søk(await imap.cmd('UID SEARCH X-GM-RAW "in:inbox is:unread newer_than:60d"'));
    uleste = søk(await imap.cmd('UID SEARCH X-GM-RAW "in:inbox is:unread"')).length;
    await sql`update innsamling.epost set ulest = (uid = any(${sql.array(ul)}::bigint[])), i_innboks = (uid = any(${sql.array(alle)}::bigint[]))
      -- Også e-post Tor har sendt (rolle «sendt»): sender han til seg selv (kalenderinvitasjoner), havner den i innboksen,
      -- og når han arkiverte den, ble merket aldri fjernet (18.12.2026: 23 «i innboksen» som var arkivert).
      where konto_id = ${k.konto_id} and mappe = ${mappe} and dato > now() - interval '60 days'
        and (ulest is distinct from (uid = any(${sql.array(ul)}::bigint[])) or i_innboks is distinct from (uid = any(${sql.array(alle)}::bigint[])))`;
  } else if (rolle === "innboks") {
    // Uleste og hva som fortsatt ligger i innboksen (de siste 60 dagene)
    const fra = imapDato(new Date(Date.now() - 60 * 864e5));
    const alle = søk(await imap.cmd(`UID SEARCH SINCE ${fra}`));
    const ul = søk(await imap.cmd(`UID SEARCH UNSEEN SINCE ${fra}`));
    uleste = søk(await imap.cmd("UID SEARCH UNSEEN")).length;
    // Før: bare UID-er fra den laveste som fortsatt lå i innboksen ble oppdatert, så e-post som var arkivert
    // under den (og alt når innboksen var tom) sto som «i innboksen» og ulest for alltid (Tor 18.12.2026:
    // Jernbanekonferansen så ut til å ha tre e-poster i innboksen som lå i arkivet). Nå: alt fra de siste
    // 58 dagene (litt innenfor søket på 60, siden dato er avsenderens dato og SINCE serverens).
    await sql`update innsamling.epost set ulest = (uid = any(${sql.array(ul)}::bigint[])), i_innboks = (uid = any(${sql.array(alle)}::bigint[]))
      where konto_id = ${k.konto_id} and mappe = ${mappe} and dato > now() - interval '58 days'
        and (ulest is distinct from (uid = any(${sql.array(ul)}::bigint[])) or i_innboks is distinct from (uid = any(${sql.array(alle)}::bigint[])))`;
  }
  await sql`insert into innsamling.postkasser (konto_id, mappe, rolle, uidvalidity, siste_uid, uleste, sist_ok, feil)
    values (${k.konto_id}, ${mappe}, ${rolle}, ${validitet}, ${siste}, ${uleste}, now(), null)
    on conflict (konto_id, mappe) do update set siste_uid = excluded.siste_uid, uidvalidity = excluded.uidvalidity,
      uleste = coalesce(excluded.uleste, innsamling.postkasser.uleste), sist_ok = now(), feil = null`;
  if (n) rapport.push(`${k.epost} ${mappe}: ${n} nye`);
}

async function epostKonto(k: Konto, b: Budsjett, rapport: string[]) {
  const imap = new Imap();
  try {
    if (!k.hemmelighet) throw new Error("Mangler innlogging – slå Ekte push på for kontoen i Brev");
    await imap.koble(k.imap_host, k.imap_port);
    if (k.type === "gmail") {
      const tilgang = await googleTilgang(k.hemmelighet);
      await imap.cmd("AUTHENTICATE XOAUTH2 " + btoa(`user=${k.brukernavn}\x01auth=Bearer ${tilgang}\x01\x01`), true);
    } else {
      await imap.cmd(`LOGIN ${q(k.brukernavn)} ${q(k.hemmelighet)}`, true);
    }
    // Gmail: «All e-post» (innboks, arkivert og sendt). Andre: INBOX og Sendt.
    const alleMappe = k.type === "gmail" ? await mappeMedFlagg(imap, "All") : null;
    const sendt = alleMappe ? null : await sendtMappe(imap);
    const mapper = alleMappe ? [[alleMappe, "alle"]] : [["INBOX", "innboks"], ...(sendt ? [[sendt, "sendt"]] : [])];
    for (const [mappe, rolle] of mapper) {
      try {
        await postkasse(imap, k, mappe, rolle, b, rapport);
      } catch (e) {
        const f = (e as Error).message.slice(0, 300);
        rapport.push(`${k.epost} ${mappe}: FEIL ${f}`);
        await sql`insert into innsamling.postkasser (konto_id, mappe, rolle, feil) values (${k.konto_id}, ${mappe}, ${rolle}, ${f})
          on conflict (konto_id, mappe) do update set feil = excluded.feil`;
      }
    }
    // Rader for mapper kontoen ikke bruker, og som aldri har lyktes, er spøkelser fra en feil før mappevalget (20.12.2026:
    // én tidsavbrudd 18.12 la en «INBOX»-rad på kasserer-kontoen, som bare leser «All e-post» – feilen sto i helse for alltid).
    await sql`delete from innsamling.postkasser where konto_id = ${k.konto_id} and sist_ok is null
      and mappe <> all(${sql.array(mapper.map(([m]) => m))}::text[])`;
  } catch (e) {
    const f = (e as Error).message.slice(0, 300);
    rapport.push(`${k.epost}: FEIL ${f}`);
    // Feilen kom før mappene ble valgt (tilkobling eller innlogging): merk mappene kontoen faktisk har.
    // Bare når kontoen ikke har noen ennå (første runde), lages en rad – ellers ble det en mappe kontoen aldri bruker.
    const merket = await sql`update innsamling.postkasser set feil = ${f} where konto_id = ${k.konto_id} returning mappe`;
    if (!merket.length) {
      await sql`insert into innsamling.postkasser (konto_id, mappe, rolle, feil) values (${k.konto_id}, 'INBOX', 'innboks', ${f})
        on conflict (konto_id, mappe) do update set feil = excluded.feil`;
    }
  } finally {
    await imap.ut();
  }
}

// ---------------- Google Drive (Tor 20.12.2026) ----------------
// Dokumenter som er endret siden sist, med tekst og kommentarer, til innsamling.drive. Kalenderdelen av den daglige
// gjennomgangen (som nå går på API-kreditten uten Drive-koblingen) leser derfra. Høyst én gang i timen per konto,
// høyst 15 filer per runde. Bruker Brevs Google-innlogging (drive.readonly).
const DRIVE_EKSPORT: Record<string, string> = {
  "application/vnd.google-apps.document": "text/plain",
  "application/vnd.google-apps.spreadsheet": "text/csv",
  "application/vnd.google-apps.presentation": "text/plain",
};
// naa = true: hent uansett (kalenderkjøringen ber om ferske dokumenter rett før den starter, 20.12.2026)
// Lagrer ett Drive-dokument (tekst + kommentarer) i innsamling.drive. Uendret dokument (samme endret) skrives ikke på nytt.
// deno-lint-ignore no-explicit-any
async function driveKommentarer(h: Record<string, string>, id: string): Promise<any[] | null> {
  const kr = await (await fetch(`https://www.googleapis.com/drive/v3/files/${id}/comments?pageSize=100&fields=comments(author(displayName),content,createdTime,modifiedTime,resolved,quotedFileContent(value),replies(author(displayName),content,createdTime))`, { headers: h })).json();
  return kr.error ? null : (kr.comments ?? []);
}

// En ny kommentar endrer ikke datoen på selve dokumentet, så den ble aldri hentet før noen endret teksten (feiljakt
// 2026-12-22-ko-edge-11). Derfor spørres det for seg om nye kommentarer siden sist på dokumentene som er i bruk (endret siste
// 60 dager, eller faste), høyst 60 per konto. Bare et dokument som har fått noe nytt, skrives og blir ubehandlet igjen.
async function driveNyeKommentarer(k: Konto, h: Record<string, string>, siden: Date): Promise<number> {
  const dok = await sql`select id from innsamling.drive where konto_id = ${k.konto_id} and mime like 'application/vnd.google-apps.%'
    and mime <> 'application/vnd.google-apps.form' and (fast or endret > now() - interval '60 days') order by endret desc limit 60`;
  let n = 0;
  for (let i = 0; i < dok.length; i += 6) {
    await Promise.all(dok.slice(i, i + 6).map(async (d) => {
      const u = new URL(`https://www.googleapis.com/drive/v3/files/${d.id}/comments`);
      u.searchParams.set("startModifiedTime", siden.toISOString());
      u.searchParams.set("pageSize", "1"); u.searchParams.set("fields", "comments(id)");
      const r = await fetch(u, { headers: h });
      if (!r.ok) { await r.body?.cancel(); if (r.status === 429 || r.status >= 500) throw new Error(`Drive svarte ${r.status} på kommentarene`); return; }
      if (!((await r.json()).comments ?? []).length) return;
      const alle = await driveKommentarer(h, d.id);
      if (alle === null) return;
      const ny = await sql`update innsamling.drive set kommentarer = ${JSON.stringify(alle)}::text::jsonb, hentet_at = now(), behandlet_at = null
        where id = ${d.id} and kommentarer is distinct from ${JSON.stringify(alle)}::text::jsonb returning id`;
      n += ny.length;
    }));
  }
  return n;
}

// deno-lint-ignore no-explicit-any
async function driveLagre(k: Konto, h: Record<string, string>, f: any, fast: boolean) {
  let tekst: string | null = null;
  const eksport = DRIVE_EKSPORT[f.mimeType];
  if (eksport) {
    const r = await fetch(`https://www.googleapis.com/drive/v3/files/${f.id}/export?mimeType=${encodeURIComponent(eksport)}`, { headers: h });
    tekst = r.ok ? utenNull(await r.text()).slice(0, 100000) : null;
    if (!r.ok) {
      await r.body?.cancel();
      // Forbigående feil: ikke lagre dokumentet uten tekst – da ble det aldri hentet igjen før noen endret det
      if (r.status === 429 || r.status >= 500) throw new Error(`Drive svarte ${r.status} på eksporten`);
    }
  }
  const kommentarer = await driveKommentarer(h, f.id);
  await sql`insert into innsamling.drive (id, konto_id, konto, navn, mime, endret, endret_av, endret_av_meg, eier, lenke, tekst, kommentarer, hentet_at)
    values (${f.id}, ${k.konto_id}, ${k.epost}, ${f.name}, ${f.mimeType}, ${f.modifiedTime}, ${f.lastModifyingUser?.displayName ?? null},
      ${f.lastModifyingUser?.me ?? null}, ${f.owners?.[0]?.displayName ?? null}, ${f.webViewLink ?? null}, ${tekst},
      ${kommentarer === null ? null : JSON.stringify(kommentarer)}::text::jsonb, now())
    on conflict (id) do update set konto_id = excluded.konto_id, konto = excluded.konto, navn = excluded.navn, mime = excluded.mime,
      endret = excluded.endret, endret_av = excluded.endret_av, endret_av_meg = excluded.endret_av_meg, eier = excluded.eier,
      lenke = excluded.lenke, tekst = excluded.tekst, kommentarer = excluded.kommentarer, hentet_at = now(), behandlet_at = null
    where innsamling.drive.endret is distinct from excluded.endret`;
  if (fast) await sql`update innsamling.drive set fast = true where id = ${f.id} and not fast`;
}

const DRIVE_MAKS = 15;   // filer per konto og runde
/** Filene i lista som ikke er lagret, eller som er endret siden de ble lagret */
export function driveNye<T extends { id: string; modifiedTime: string }>(filer: T[], kjente: { id: string; endret: Date | string | null }[]): T[] {
  const sist = new Map(kjente.map((k) => [k.id, k.endret ? new Date(k.endret).getTime() : NaN]));
  return filer.filter((f) => sist.get(f.id) !== new Date(f.modifiedTime).getTime());
}

async function drive(kontoer: Konto[], rapport: string[], naa = false) {
  for (const k of kontoer.filter((x) => x.type === "gmail" && x.hemmelighet)) {
    const [st] = await sql`select sist_forsok, sist_ok from innsamling.drive_kontoer where konto_id = ${k.konto_id}`;
    if (!naa && st?.sist_forsok && Date.now() - new Date(st.sist_forsok).getTime() < 50 * 60e3) continue;
    await sql`insert into innsamling.drive_kontoer (konto_id, epost, sist_forsok) values (${k.konto_id}, ${k.epost}, now())
      on conflict (konto_id) do update set sist_forsok = now(), epost = excluded.epost`;
    try {
      const token = await googleTilgang(k.hemmelighet!);
      const h = { authorization: `Bearer ${token}` };
      const [m] = await sql`select max(endret) siste from innsamling.drive where konto_id = ${k.konto_id}`;
      const fra = m?.siste ? new Date(new Date(m.siste).getTime() - 5 * 60e3) : new Date(Date.now() - 14 * 864e5);
      const u = new URL("https://www.googleapis.com/drive/v3/files");
      u.searchParams.set("q", `modifiedTime > '${fra.toISOString()}' and trashed = false and mimeType != 'application/vnd.google-apps.folder'`);
      u.searchParams.set("orderBy", "modifiedTime");
      u.searchParams.set("pageSize", "100");
      u.searchParams.set("includeItemsFromAllDrives", "true");
      u.searchParams.set("supportsAllDrives", "true");
      u.searchParams.set("fields", "nextPageToken,files(id,name,mimeType,modifiedTime,webViewLink,owners(displayName),lastModifyingUser(displayName,me))");
      // Bla til det er funnet 15 nye eller endrede. Før ble bare de 15 første etter forrige dato hentet, og var alle dem lagret
      // fra før (delte filer den andre kontoen har hentet, eller mange endret samtidig), kom kontoen aldri videre
      // (feiljakt 2026-12-22-ko-edge-5).
      // deno-lint-ignore no-explicit-any
      const nye: any[] = [];
      for (let side = 0; side < 10 && nye.length < DRIVE_MAKS; side++) {
        const liste = await (await fetch(u, { headers: h })).json();
        if (liste.error) throw new Error(`Drive: ${liste.error.message}`);
        const filer = (liste.files ?? []) as { id: string; modifiedTime: string }[];
        const kjente = await sql`select id, endret from innsamling.drive where id = any(${filer.map((f) => f.id)}::text[])`;
        nye.push(...driveNye(filer, kjente as unknown as { id: string; endret: Date }[]));
        if (!liste.nextPageToken) break;
        u.searchParams.set("pageToken", liste.nextPageToken);
      }
      let n = 0;
      for (const f of nye.slice(0, DRIVE_MAKS)) {
        await driveLagre(k, h, f, false);
        n++;
      }
      // FASTE DOKUMENTER (Tor 20.12.2026: kalenderdelen skal alltid ha årshjulet og handlingsplanen, også når de ikke
      // er endret på lenge): hentes uansett, men bare når de mangler tekst eller er endret siden sist. Kontoen som ikke
      // har tilgang (404/403) hopper over dem stille – den andre kontoen tar dem.
      await sql`update innsamling.drive set fast = true where not fast and id in (select id from innsamling.drive_faste)`;
      const faste = await sql`select f.id, d.endret, d.tekst is not null har_tekst from innsamling.drive_faste f
        left join innsamling.drive d on d.id = f.id`;
      for (const fx of faste) {
        const r = await fetch(`https://www.googleapis.com/drive/v3/files/${fx.id}?supportsAllDrives=true&fields=id,name,mimeType,modifiedTime,webViewLink,owners(displayName),lastModifyingUser(displayName,me)`, { headers: h });
        if (!r.ok) { await r.body?.cancel(); continue; }
        const f = await r.json();
        if (fx.har_tekst && fx.endret && new Date(fx.endret).getTime() === new Date(f.modifiedTime).getTime()) continue;
        await driveLagre(k, h, f, true);
        n++;
      }
      // Fra forrige runde som gikk bra (med litt overlapp), så en runde som feilet, ikke gir hull
      const kommentert = await driveNyeKommentarer(k, h, st?.sist_ok ? new Date(new Date(st.sist_ok).getTime() - 10 * 60e3) : new Date(Date.now() - 60 * 864e5));
      if (kommentert) rapport.push(`drive ${k.epost}: nye kommentarer i ${kommentert}`);
      await sql`update innsamling.drive_kontoer set sist_ok = now(), feil = null where konto_id = ${k.konto_id}`;
      if (n) rapport.push(`drive ${k.epost}: ${n} endret`);
    } catch (e) {
      const f = (e as Error).message.slice(0, 300);
      rapport.push(`drive ${k.epost}: FEIL ${f}`);
      await sql`update innsamling.drive_kontoer set feil = ${f} where konto_id = ${k.konto_id}`;
    }
  }
}

// ---------------- Kalender ----------------
// deno-lint-ignore no-explicit-any
function motelenke(e: any): string | null {
  if (e.hangoutLink) return e.hangoutLink;
  const v = (e.conferenceData?.entryPoints ?? []).find((p: { entryPointType: string }) => p.entryPointType === "video");
  if (v?.uri) return v.uri;
  const m = `${e.location ?? ""} ${e.description ?? ""}`.match(/https?:\/\/[^\s"<>]*(zoom\.us|teams\.microsoft|teams\.live|meet\.google|whereby)[^\s"<>]*/i);
  return m?.[0] ?? null;
}

/** «(digitalt)» bak tittelen, ett sted for alle appene (digitalt.ts). Stopper aldri selve innsamlingen. */
async function digitalt(k: { id: string; navn: string; rolle: string }, token: string, hendelser: Hendelse[], rapport: string[]) {
  try {
    const [c] = await sql`select tekst from public.config where id = 'digitalt-merking'`;
    const o = c ? JSON.parse(c.tekst) : {};
    // Engangsjobb (Tor 30.12.2026 kl. 14.59): tar «(digitalt)» ut av møtene som står i "fjern", og bare dem. Fjernes når den er kjørt
    for (const id of (o.fjern?.[k.id] ?? []) as string[]) {
      const adr = `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(k.id)}/events/${encodeURIComponent(id)}`, h = { authorization: `Bearer ${token}`, "content-type": "application/json" };
      const e = await (await fetch(adr, { headers: h })).json(), t = String(e.summary ?? "");
      if (!/\s*\(digitalt\)\s*$/i.test(t)) { await logg("digitalt-fjern", `${k.navn} ${id}: urørt «${t}» ${e.error?.message ?? ""}`); continue; }
      const r = await fetch(adr + "?sendUpdates=none", { method: "PATCH", headers: h, body: JSON.stringify({ summary: t.replace(/\s*\(digitalt\)\s*$/i, "") }) });
      const j = await r.json().catch(() => ({}));
      await logg("digitalt-fjern", `${k.navn} ${id}: ${r.status} «${t}» → «${j.summary ?? j.error?.message ?? ""}»`);
    }
    if (!o.paa || !(o.kalendere ?? []).includes(k.id) || !["owner", "writer"].includes(k.rolle)) return;
    const avgjort = new Set<string>((await sql`select nokkel from innsamling.digitalt where kalender_id = ${k.id} and utfall <> 'prov'`).map((r) => r.nokkel as string));
    let n = 0;
    if (o.paa === "prov") {   // har innloggingen skrivetilgang? Et møte som ikke finnes: 404 er ja, 403 er nei. Ingenting endres
      const r = await fetch(`https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(k.id)}/events/finnesikke0prove?sendUpdates=none`, {
        method: "PATCH", headers: { authorization: `Bearer ${token}`, "content-type": "application/json" }, body: "{}",
      });
      const j = await r.json().catch(() => ({}));
      await logg("digitalt-prov", `${k.navn}: ${r.status} ${j?.error?.message ?? ""}`);
    }
    for (const f of finn(hendelser, avgjort)) {
      let utfall = f.ny === null ? "fantes" : o.paa === true ? "merket" : "prov", feil: string | null = null;
      if (utfall === "merket") {
        if (n++ >= 10) break;   // resten tas neste runde
        const r = await fetch(`https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(k.id)}/events/${encodeURIComponent(f.nokkel)}?sendUpdates=none`, {
          method: "PATCH", headers: { authorization: `Bearer ${token}`, "content-type": "application/json" }, body: JSON.stringify({ summary: f.ny }),
        });
        const svar = await r.json().catch(() => ({}));
        if (r.status === 429 || r.status >= 500) throw new Error(`Google svarte ${r.status}`);   // prøves igjen neste runde
        if (!r.ok) { utfall = "feil"; feil = `${r.status} ${svar?.error?.message ?? ""}`.slice(0, 300); rapport.push(`digitalt ${k.navn}: FEIL ${feil}`); }
        else {
          rapport.push(`digitalt ${k.navn}: merket 1`);
          await sql`select public.kalender_logg_egen(${k.id}, ${k.navn}, ${f.nokkel}, 'endret', 'server', ${f.ny}, ${svar.start?.dateTime ?? null}, ${svar.end?.dateTime ?? null})`;
        }
      }
      await sql`insert into innsamling.digitalt (kalender_id, nokkel, tittel_for, tittel_etter, utfall, feil) values (${k.id}, ${f.nokkel}, ${f.for_}, ${f.ny}, ${utfall}, ${feil})
        on conflict (kalender_id, nokkel) do update set tittel_for = excluded.tittel_for, tittel_etter = excluded.tittel_etter, utfall = excluded.utfall, feil = excluded.feil, tid = now()
        where innsamling.digitalt.utfall is distinct from excluded.utfall`;
    }
  } catch (e) { rapport.push(`digitalt ${k.navn}: FEIL ${(e as Error).message.slice(0, 200)}`); }
}

async function kalendere(kontoer: Konto[], rapport: string[]) {
  const start = new Date();
  const fra = new Date(Date.now() - 14 * 864e5).toISOString();
  const til = new Date(Date.now() + 120 * 864e5).toISOString();
  const sett = new Set<string>();
  for (const k of kontoer.filter((x) => x.type === "gmail" && x.hemmelighet)) {
    let token: string;
    try { token = await googleTilgang(k.hemmelighet!); } catch (e) { rapport.push(`kalender ${k.epost}: FEIL ${(e as Error).message}`); continue; }
    const cl = await (await fetch("https://www.googleapis.com/calendar/v3/users/me/calendarList?maxResults=250", { headers: { authorization: `Bearer ${token}` } })).json();
    if (cl.error) { rapport.push(`kalender ${k.epost}: FEIL ${cl.error.message}`); continue; }
    for (const c of cl.items ?? []) {
      if (sett.has(c.id) || c.hidden) continue;
      sett.add(c.id);
      try {
        // deno-lint-ignore no-explicit-any
        const rader: any[] = [], raa: Hendelse[] = [];
        let side: string | undefined;
        do {
          const u = new URL(`https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(c.id)}/events`);
          u.searchParams.set("timeMin", fra); u.searchParams.set("timeMax", til); u.searchParams.set("singleEvents", "true");
          u.searchParams.set("maxResults", "2500"); u.searchParams.set("showDeleted", "false");
          if (side) u.searchParams.set("pageToken", side);
          const ev = await (await fetch(u, { headers: { authorization: `Bearer ${token}` } })).json();
          if (ev.error) throw new Error(ev.error.message);
          raa.push(...(ev.items ?? []));
          for (const e of ev.items ?? []) {
            const heldag = !!e.start?.date;
            // Heldagshendelser: midnatt i Oslo, også om sommeren (før sto +01:00 fast, så de lå én time feil april–oktober)
            const s = e.start?.dateTime ?? (e.start?.date ? `${e.start.date}T00:00:00${osloForskyvning(e.start.date)}` : null);
            const sl = e.end?.dateTime ?? (e.end?.date ? `${e.end.date}T00:00:00${osloForskyvning(e.end.date)}` : null);
            const meg = (e.attendees ?? []).find((a: { self?: boolean }) => a.self);
            rader.push({
              id: `${c.id}|${e.id}`, kalender_id: c.id, kalender: c.summaryOverride ?? c.summary, event_id: e.id, ical_uid: e.iCalUID ?? null,
              tittel: e.summary ?? "(uten tittel)", sted: e.location ?? null, beskrivelse: e.description ? htmlTilTekst(e.description).slice(0, 8000) : null,
              start: s, slutt: sl, heldag, arrangor: e.organizer?.displayName ?? e.organizer?.email ?? null,
              deltakere: e.attendees ? JSON.stringify(e.attendees.map((a: { displayName?: string; email?: string; responseStatus?: string }) =>
                ({ navn: a.displayName ?? null, epost: a.email, svar: a.responseStatus }))) : null,
              mitt_svar: meg?.responseStatus ?? null, lenke: e.htmlLink ?? null, motelenke: motelenke(e),
              status: e.status ?? null, oppdatert: e.updated ?? null, slettet: e.status === "cancelled",
            });
          }
          side = ev.nextPageToken;
        } while (side);
        for (let i = 0; i < rader.length; i += 200) {
          const del = rader.slice(i, i + 200);
          await sql`
            insert into innsamling.hendelser ${(sql as any)(del, "id", "kalender_id", "kalender", "event_id", "ical_uid", "tittel", "sted", "beskrivelse",
              "start", "slutt", "heldag", "arrangor", "deltakere", "mitt_svar", "lenke", "motelenke", "status", "oppdatert", "slettet")}
            on conflict (id) do update set
              kalender = excluded.kalender, tittel = excluded.tittel, sted = excluded.sted, beskrivelse = excluded.beskrivelse,
              start = excluded.start, slutt = excluded.slutt, heldag = excluded.heldag, arrangor = excluded.arrangor,
              deltakere = excluded.deltakere, mitt_svar = excluded.mitt_svar, lenke = excluded.lenke, motelenke = excluded.motelenke,
              status = excluded.status, oppdatert = excluded.oppdatert, slettet = excluded.slettet, sett_at = now(),
              endret_at = case when (innsamling.hendelser.tittel, innsamling.hendelser.sted, innsamling.hendelser.start, innsamling.hendelser.slutt,
                  innsamling.hendelser.slettet, innsamling.hendelser.mitt_svar, innsamling.hendelser.beskrivelse)
                is distinct from (excluded.tittel, excluded.sted, excluded.start, excluded.slutt, excluded.slettet, excluded.mitt_svar, excluded.beskrivelse)
                then now() else innsamling.hendelser.endret_at end
            -- Disk IO (20.12.2026): skriv bare rader som faktisk er endret. Før ble alle hendelsene skrevet
            -- på nytt hver runde bare for å oppdatere sett_at (670 000 oppdateringer på 575 rader).
            where (innsamling.hendelser.kalender, innsamling.hendelser.tittel, innsamling.hendelser.sted, innsamling.hendelser.beskrivelse,
                   innsamling.hendelser.start, innsamling.hendelser.slutt, innsamling.hendelser.heldag, innsamling.hendelser.arrangor,
                   innsamling.hendelser.deltakere, innsamling.hendelser.mitt_svar, innsamling.hendelser.lenke, innsamling.hendelser.motelenke,
                   innsamling.hendelser.status, innsamling.hendelser.oppdatert, innsamling.hendelser.slettet)
              is distinct from (excluded.kalender, excluded.tittel, excluded.sted, excluded.beskrivelse, excluded.start, excluded.slutt,
                   excluded.heldag, excluded.arrangor, excluded.deltakere, excluded.mitt_svar, excluded.lenke, excluded.motelenke,
                   excluded.status, excluded.oppdatert, excluded.slettet)`;
        }
        // Det som ikke lenger finnes i vinduet, er slettet. Avgjøres av id-lista fra Google i denne runden,
        // ikke av sett_at (som ikke lenger skrives for uendrede rader).
        const sette = rader.map((r) => r.id as string);
        await sql`update innsamling.hendelser set slettet = true, endret_at = now()
          where kalender_id = ${c.id} and not slettet and start between ${fra} and ${til} and not (id = any(${sette}::text[]))`;
        await sql`insert into innsamling.kalendere (kalender_id, navn, konto, tilgang, farge, sist_ok, feil)
          values (${c.id}, ${c.summaryOverride ?? c.summary}, ${k.epost}, ${c.accessRole}, ${c.backgroundColor ?? null}, now(), null)
          on conflict (kalender_id) do update set navn = excluded.navn, konto = excluded.konto, tilgang = excluded.tilgang, farge = excluded.farge, sist_ok = now(), feil = null`;
        await digitalt({ id: c.id, navn: c.summaryOverride ?? c.summary, rolle: c.accessRole }, token, raa, rapport);
      } catch (e) {
        const f = (e as Error).message.slice(0, 300);
        rapport.push(`kalender ${c.summary}: FEIL ${f}`);
        await sql`insert into innsamling.kalendere (kalender_id, navn, konto, feil) values (${c.id}, ${c.summary}, ${k.epost}, ${f})
          on conflict (kalender_id) do update set feil = excluded.feil`;
      }
    }
  }
}

// ---------------- RSS ----------------
const RSS_RESERVE: Record<string, string[]> = {
  frifagbevegelse: ["https://frifagbevegelse.no/rss", "https://frifagbevegelse.no/service/rss",
    "https://www.frifagbevegelse.no/rss/rss-frifagbevegelse/index.xml", "https://frifagbevegelse.no/?lab_viewport=rss"],
};
// Bare faste nettsteder (beredskap 22.12.2026): adressene står i databasen, og en adresse kan bære tekst ut. Ny kilde = ny linje her.
const RSS_VERTER = new Set(["frifagbevegelse.no", "www.frifagbevegelse.no"]);
const rssTillatt = (u: string) => {
  try { const a = new URL(u); return a.protocol === "https:" && RSS_VERTER.has(a.hostname) && a.search.length < 60 && a.pathname.length < 100; }
  catch { return false; }
};
const tagg = (x: string, t: string) => {
  const m = x.match(new RegExp(`<${t}[^>]*>([\\s\\S]*?)<\\/${t}>`, "i"));
  return m ? m[1].replace(/^<!\[CDATA\[([\s\S]*)\]\]>$/, "$1").trim() : "";
};
async function rss(rapport: string[]) {
  const kilder = await sql`select * from innsamling.rss_kilder where aktiv`;
  for (const kilde of kilder) {
    const urler = [kilde.url, ...(RSS_RESERVE[kilde.id] ?? [])].filter((u, i, a) => u && a.indexOf(u) === i);
    let ok = false, sisteFeil = "";
    for (const url of urler) {
      if (!rssTillatt(url)) { sisteFeil = "adressen er ikke på lista over faste nettsteder"; continue; }
      try {
        const r = await fetch(url, { headers: { "user-agent": "Mozilla/5.0 (innsamler)", accept: "application/rss+xml, application/xml, text/xml" } });
        const x = await r.text();
        if (!r.ok || !/<(item|entry)[\s>]/i.test(x)) { sisteFeil = `${url}: ${r.status} uten saker`; continue; }
        const filter = kilde.filter ? new RegExp(kilde.filter, "i") : null;
        const saker = (x.match(/<(item|entry)[\s>][\s\S]*?<\/\1>/gi) ?? []).map((it) => {
          const lenke = tagg(it, "link") || it.match(/<link[^>]*href="([^"]+)"/i)?.[1] || "";
          const tittel = htmlTilTekst(tagg(it, "title"));
          const sammendrag = htmlTilTekst(tagg(it, "description") || tagg(it, "summary") || tagg(it, "content")).slice(0, 2000);
          const pub = tagg(it, "pubDate") || tagg(it, "published") || tagg(it, "updated") || tagg(it, "dc:date");
          const d = pub ? new Date(pub) : null;
          return { id: `${kilde.id}|${tagg(it, "guid") || lenke}`, kilde: kilde.id, tittel, lenke, sammendrag,
            publisert: d && !isNaN(d.getTime()) ? d : null, treff: !!filter && filter.test(`${tittel} ${sammendrag}`) };
        });
        if (saker.length) {
          await sql`insert into innsamling.rss ${(sql as any)(saker, "id", "kilde", "tittel", "lenke", "sammendrag", "publisert", "treff")}
            on conflict (id) do nothing`;
        }
        await sql`update innsamling.rss_kilder set url = ${url}, sist_ok = now(), feil = null where id = ${kilde.id}`;
        ok = true;
        break;
      } catch (e) { sisteFeil = `${url}: ${(e as Error).message}`; }
    }
    if (!ok) {
      rapport.push(`rss ${kilde.id}: FEIL ${sisteFeil}`);
      await sql`update innsamling.rss_kilder set feil = ${sisteFeil.slice(0, 300)} where id = ${kilde.id}`;
    }
  }
}

// ---------------- Rydding ----------------
async function rydd(rapport: string[]) {
  // Vedleggsfiler eldre enn 90 dager og e-post eldre enn 180 dager
  const gamle = await sql`select v.id, v.sti from innsamling.vedlegg v join innsamling.epost e on e.id = v.epost_id
    where v.sti is not null and coalesce(e.dato, e.hentet_at) < now() - interval '90 days' limit 500`;
  if (gamle.length) {
    const { error: slettefeil } = await lager.remove(gamle.map((g) => g.sti));
    if (slettefeil) throw slettefeil;   // ellers ble sti nullet og fila lå igjen for alltid
    await sql`update innsamling.vedlegg set sti = null where id = any(${sql.array(gamle.map((g) => g.id))}::bigint[])`;
  }
  const slettet = await sql`delete from innsamling.epost where coalesce(dato, hentet_at) < now() - interval '180 days'
    and not exists (select 1 from innsamling.vedlegg v where v.epost_id = innsamling.epost.id and v.sti is not null)`;
  await sql`delete from innsamling.hendelser where slutt < now() - interval '60 days'`;
  await sql`delete from innsamling.rss where publisert < now() - interval '60 days'`;
  await sql`delete from innsamling.logg where tid < now() - interval '14 days'`;
  await sql`delete from innsamling.drive where endret < now() - interval '90 days' and not fast`;
  rapport.push(`rydd: ${gamle.length} vedleggsfiler, ${slettet.count} e-poster`);
}

// ---------------- Tekst fra PDF/Word, én fil per kjøring ----------------
async function enTekst(rapport: string[]): Promise<boolean> {
  // Filer som tok knekken på en kjøring (over CPU-grensen) gis opp
  await sql`update innsamling.vedlegg set tekst_status = 'for tung' where tekst_status = 'prøver' and tekst_forsok < now() - interval '3 minutes'`;
  const [v] = await sql`select id, sti, mime, filnavn, storrelse from innsamling.vedlegg where tekst_status = 'venter' order by id desc limit 1`;
  if (!v) return false;
  if (v.storrelse > 4 * 1024 * 1024) {
    await sql`update innsamling.vedlegg set tekst_status = 'for stor' where id = ${v.id}`;
    return true;
  }
  await sql`update innsamling.vedlegg set tekst_status = 'prøver', tekst_forsok = now() where id = ${v.id}`;
  const { data, error } = await lager.download(v.sti);
  if (error) { await sql`update innsamling.vedlegg set tekst_status = 'feil' where id = ${v.id}`; return true; }
  const t = utenNull(await tekstFraFil(new Uint8Array(await data.arrayBuffer()), v.mime ?? "", v.filnavn ?? ""));
  const ok = t && !t.startsWith("[kunne ikke");
  await sql`update innsamling.vedlegg set tekst = ${t.slice(0, 120000) || null}, tekst_status = ${ok ? "ok" : t ? "feil" : "tom (skannet?)"} where id = ${v.id}`;
  rapport.push(`tekst: ${v.filnavn}`);
  return true;
}

// ---------------- Runde (kjede av korte kjøringer) ----------------
// fase «start»: RSS og kalendere → «epost» (gjentas til alt er hentet) → «tekst» (én fil per ledd) → ferdig.
const MAKS_LEDD = 60;

async function videre(inn: Record<string, unknown>) {
  const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel'`;
  await fetch(`${URL_}/functions/v1/innsamler`, {
    method: "POST", headers: { "content-type": "application/json", "x-innsamler": n.decrypted_secret }, body: JSON.stringify(inn),
  }).then((r) => r.body?.cancel()).catch((e) => logg("kjede", (e as Error).message));
}

async function runde(inn: { deler?: string[]; fase?: string; kjede?: string; ledd?: number }) {
  const deler = inn.deler ?? ["epost", "kalender", "rss"];
  const ledd = inn.ledd ?? 0;
  const kjede = inn.kjede ?? crypto.randomUUID();
  const fase = inn.fase ?? (deler.includes("rydd") && deler.length === 1 ? "rydd" : "start");
  // Lås: bare én kjede om gangen. Et ledd i samme kjede slipper gjennom; en hengt kjede slippes etter 4 min.
  const [lås] = await sql`update innsamling.status set startet = now(), ferdig = null, kjede = ${ledd}, rapport = case when ${ledd} = 0 then null else rapport end
    where id = 1 and (ferdig is not null or startet is null or startet < now() - interval '4 minutes' or kjede_id = ${kjede})
    returning id`;
  if (!lås) return;   // en runde pågår: lytteren har satt «igjen», så den tar en runde til når den er ferdig
  await sql`update innsamling.status set kjede_id = ${kjede}, igjen = case when ${ledd} = 0 then false else igjen end where id = 1`;
  const rapport: string[] = [];
  let neste: string | null = null;
  try {
    if (fase === "start") {
      if (deler.includes("rss")) await rss(rapport).catch((e) => rapport.push(`rss: FEIL ${e.message}`));
      if (deler.includes("kalender")) await kalendere(await kontoer(), rapport).catch((e) => rapport.push(`kalender: FEIL ${e.message}`));
      // Drive går med den vanlige runden (hvert 15. min), men bare én gang i timen per konto (se drive()).
      if (deler.includes("kalender") || deler.includes("drive") || deler.includes("drive-na")) await drive(await kontoer(), rapport, deler.includes("drive-na")).catch((e) => rapport.push(`drive: FEIL ${e.message}`));
      neste = deler.includes("epost") ? "epost" : "tekst";
    } else if (fase === "epost") {
      const b: Budsjett = { bytes: 0, antall: 0, start: Date.now(), mer: false };
      for (const k of await kontoer()) {
        if (tom(b)) { b.mer = true; break; }
        await epostKonto(k, b, rapport);
      }
      neste = b.mer ? "epost" : "tekst";
    } else if (fase === "tekst") {
      neste = (await enTekst(rapport)) ? "tekst" : null;
    } else if (fase === "rydd") {
      await rydd(rapport);
    }
  } catch (e) {
    rapport.push(`FEIL ${(e as Error).message}`);
  }
  if (neste && ledd + 1 >= MAKS_LEDD) { rapport.push(`stoppet etter ${MAKS_LEDD} ledd, fortsetter neste runde`); neste = null; }
  const tekst = rapport.join(" | ");
  const feil = tekst.includes("FEIL");
  await sql`update innsamling.status set
      rapport = left(concat_ws(' | ', rapport, nullif(${tekst}::text, '')), 4000),
      ferdig = case when ${neste === null} then now() else null end,
      sist_ok = case when ${neste === null} and not coalesce(rapport, '') ilike '%FEIL%' and not ${feil} then now() else sist_ok end
    where id = 1`;
  if (feil) await logg("runde", tekst);
  if (neste) { await videre({ deler, fase: neste, kjede, ledd: ledd + 1 }); return; }
  // Ferdig: e-post live tar det nye med en gang (Tor 17.12.2026), og kom det e-post mens vi jobbet, hentes den nå
  await sql`select innsamling.live_vekk()`.catch((e) => logg("live", (e as Error).message));
  const [igjen] = await sql`update innsamling.status set igjen = false where id = 1 and igjen returning id`;
  if (igjen) await videre({ deler: ["epost"] });
}

async function kontoer(): Promise<Konto[]> {
  return await sql<Konto[]>`select k.konto_id, k.epost, k.type, k.imap_host, k.imap_port, k.brukernavn, s.decrypted_secret as hemmelighet
    from public.brev_push_kontoer k left join vault.decrypted_secrets s on s.id = k.hemmelighet_id order by k.epost`;
}

// ---------------- Til Møter-appen ----------------
async function tilMote(inn: { vedlegg_id?: number; epost_id?: string; rolle?: string }) {
  const [nøkkel] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'mote_nokkel'`;
  // deno-lint-ignore no-explicit-any
  let body: Record<string, any>;
  let vid: number | null = null;
  if (inn.vedlegg_id) {
    const [v] = await sql`select v.*, e.fra, e.fra_navn, e.dato, e.emne, e.tekst as etekst, e.konto, e.message_id
      from innsamling.vedlegg v join innsamling.epost e on e.id = v.epost_id where v.id = ${inn.vedlegg_id}`;
    if (!v?.sti) throw new Error("Fant ikke vedlegget (eller fila er ryddet bort)");
    const { data, error } = await lager.download(v.sti);
    if (error) throw error;
    vid = v.id;
    body = { filnavn: v.filnavn, mime: v.mime, base64: encodeBase64(new Uint8Array(await data.arrayBuffer())),
      kilde: `e-post til ${v.konto}, Message-ID ${v.message_id ?? "?"}`, avsender: v.fra_navn ? `${v.fra_navn} <${v.fra}>` : v.fra,
      mottatt: v.dato, kontekst: `Emne: ${v.emne}\n\n${String(v.etekst ?? "").slice(0, 4000)}`, rolle: inn.rolle ?? "sakspapir",
      ...(v.tekst ? { tekst_md: v.tekst } : {}) };
  } else if (inn.epost_id) {
    const [e] = await sql`select * from innsamling.epost where id = ${inn.epost_id}`;
    if (!e) throw new Error("Fant ikke e-posten");
    const dato = e.dato ? new Date(e.dato).toLocaleDateString("nb-NO", { timeZone: "Europe/Oslo" }) : "";
    body = { filnavn: `Melding fra ${e.fra_navn || e.fra} ${dato}`, mime: "text/plain", tekst_md: `Emne: ${e.emne}\n\n${e.tekst ?? ""}`,
      kilde: `e-post til ${e.konto}, Message-ID ${e.message_id ?? "?"}`, avsender: e.fra_navn ? `${e.fra_navn} <${e.fra}>` : e.fra,
      mottatt: e.dato, rolle: inn.rolle ?? "annet" };
  } else throw new Error("Mangler vedlegg_id eller epost_id");
  const r = await fetch(`${URL_}/functions/v1/mote/last-opp`, {
    method: "POST", headers: { "content-type": "application/json", "x-mote-nokkel": nøkkel.decrypted_secret }, body: JSON.stringify(body),
  });
  const j = await r.json();
  if (!r.ok) throw new Error(`Møter svarte ${r.status}: ${JSON.stringify(j).slice(0, 300)}`);
  if (vid) await sql`update innsamling.vedlegg set mote_dokument = ${j.dokument_id}, mote_status = 'sendt' where id = ${vid}`;
  return j;
}

Deno.serve(async (req) => {
  const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel'`;
  let nokkel = req.headers.get("x-innsamler") ?? "";
  // Databasen sender en engangsbillett i stedet for nøkkelen, som ellers lå lesbar i pg_net-køen (fe-supabase-01, 22.12.2026)
  if (nokkel.startsWith("engang:")) nokkel = (await sql`select public.nettkall_billett_bruk(${nokkel}) as n`)[0]?.n ?? "";
  if (!n || nokkel !== n.decrypted_secret) return new Response("nei", { status: 401 });
  const handling = new URL(req.url).pathname.split("/").filter(Boolean).pop();
  const inn = await req.json().catch(() => ({}));
  if (handling === "til-mote") {
    try {
      return Response.json(await tilMote(inn));
    } catch (e) {
      const f = (e as Error).message;
      if (inn.vedlegg_id) await sql`update innsamling.vedlegg set mote_status = ${"feil: " + f.slice(0, 200)} where id = ${inn.vedlegg_id}`;
      await logg("til-mote", f);
      return Response.json({ feil: f }, { status: 500 });
    }
  }
  bakgrunn(runde(inn).catch((e) => logg("runde", (e as Error).message)));
  return Response.json({ ok: true }, { status: 202 });
});
