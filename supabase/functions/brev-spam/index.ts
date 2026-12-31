// Brev: spamfilter for e-post som bare ligger hos Sparhell.no (Tor 3.12.2026).
//
// Webhotellet sender kopi av alt til tor på sparhell.no videre til Gmail TorSparhell. Google legger svindel i
// Søppelpost eller tar ikke imot den i det hele tatt. Det siste merker verken Tor eller Brev, så svindelen
// blir liggende som «Bare i Sparhell.no». Denne funksjonen sjekker e-post i sparhell-innboksen som er minst
// 5 minutter gammel:
//   1. Finnes kopien i Gmail (innboks, arkiv eller papirkurv)? → vanlig e-post, ingenting gjøres.
//   2. Ligger kopien i Gmails Søppelpost? → Googles dom gjelder: sparhell-kopien flyttes til Søppelpost.
//   3. Finnes den ikke i Gmail? → Claude Haiku vurderer avsender, lenker og tekst. Spam med sikkerhet
//      ≥ 80 flyttes til Søppelpost hos sparhell og vises aldri i innboksen.
// Hver natt (?kontroll=1) ser Claude Sonnet grundigere på Haikus dommer fra siste døgn: feil spam flyttes
// tilbake til innboksen, og spam Haiku slapp gjennom flyttes til Søppelpost. Fra 10.12.2026 ser Sonnet også
// på e-post Google la i Søppelpost (google_spam): er den ekte med sikkerhet ≥ 80 %, flyttes både sparhell- og
// Gmail-kopien til innboksen, og avsenderen legges på Ikke spam-lista (Tor 10.12.2026).
// Alt føres i tabellen brev_spam_logg (dom, grunn, tokenbruk), så kostnad og treffsikkerhet kan vurderes.
// «Ikke spam» (Tor 7.12.2026): avsendere i tabellen brev_ikke_spam (adresse, eller hele domenet for
// offentlige avsendere som stortinget.no) flyttes aldri til Søppelpost her, og e-post fra dem hentes
// tilbake fra Søppelpost i ALLE kontoene ca. hvert 10. minutt (redd). Om natta ser nattsjekken på
// Søppelpost i alle kontoene: svar i en samtale Tor har, eller e-post fra noen Tor har skrevet til,
// flyttes til innboksen og avsenderen legges på lista. Ingen KI brukes til dette.
// Kalles av cron (brev-spam hvert 2. minutt, brev-spam-kontroll om natta) med samme nøkkel som brev-push.
// Claude-nøkkelen ligger i hemmeligheten ANTHROPIC_API_KEY. Aldri i appen.
import { createClient } from "npm:@supabase/supabase-js@2";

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


const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";
const HAIKU = "claude-haiku-5-5";
const SONNET = "claude-sonnet-5-5";
const GRENSE = 80;          // Haiku: så sikker må den være før e-posten flyttes
const KONTROLL_GRENSE = 90; // Sonnet: så sikker må den være for å flytte noe Haiku slapp gjennom
const GOOGLE_ANGRE_GRENSE = 80; // Sonnet: så sikker (%) må den være på at Google-spam er ekte før den hentes tilbake
const VENT_MIN = 5;         // minutter Gmail-kopien får på seg før vi regner e-posten som «bare i sparhell»
const MAKS_PER_RUNDE = 15;

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

type Svar = { tekst: string; literaler: string[]; rå: Uint8Array[] };

/** Nettkall som henger (treg server, forbindelse som brytes uten å lukkes) skal ikke holde hele runden
 *  og låsen: etter fristen kastes en feil, og kontoen feiler for seg selv (gj-b36-07) */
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

class Imap {
  private conn!: Deno.TlsConn;
  private buf = new Uint8Array(0);
  private tag = 0;
  private dec = new TextDecoder("utf-8", { fatal: false });
  private enc = new TextEncoder();
  kapabiliteter = "";

  async koble(host: string, port: number) {
    this.conn = await medFrist(Deno.connectTls({ hostname: host, port }), 20000, `IMAP ${host}`);
    await this.linje(); // hilsen
  }

  private async fyll(): Promise<boolean> {
    const chunk = new Uint8Array(16384);
    const n = await medFrist(this.conn.read(chunk), 30000, "IMAP", () => this.conn.close());
    if (n === null) return false;
    const ny = new Uint8Array(this.buf.length + n);
    ny.set(this.buf);
    ny.set(chunk.subarray(0, n), this.buf.length);
    this.buf = ny;
    return true;
  }

  private async linje(): Promise<string> {
    while (true) {
      const i = this.buf.indexOf(10);
      if (i >= 0) {
        const l = this.dec.decode(this.buf.subarray(0, i)).replace(/\r$/, "");
        this.buf = this.buf.subarray(i + 1);
        return l;
      }
      if (!(await this.fyll())) throw new Error("IMAP-forbindelsen ble brutt");
    }
  }

  private async bytes(n: number): Promise<Uint8Array> {
    if (this.buf.length >= n) {
      const b = this.buf.slice(0, n);
      this.buf = this.buf.subarray(n);
      return b;
    }
    // Stor e-post: les rett inn i ett ferdig stort felt. Før ble hele bufferet kopiert på nytt for hver 16 kB
    // (fyll), så 20 MB ga over tusen kopier av stadig større felt (feiljakt yt-supabase-5).
    const ut = new Uint8Array(n);
    ut.set(this.buf);
    let har = this.buf.length;
    this.buf = new Uint8Array(0);
    const bit = new Uint8Array(65536);
    while (har < n) {
      const lest = await medFrist(this.conn.read(bit), 30000, "IMAP", () => this.conn.close());
      if (lest === null) throw new Error("IMAP-forbindelsen ble brutt");
      const ta = Math.min(lest, n - har);
      ut.set(bit.subarray(0, ta), har);
      har += ta;
      if (ta < lest) this.buf = bit.slice(ta, lest);
    }
    return ut;
  }

  /** APPEND med hele e-posten som bytes (uendret), uten flagg = ulest. */
  async append(mappe: string, data: Uint8Array, dato?: string, lest = false) {
    const t = "A" + (++this.tag);
    await this.conn.write(this.enc.encode(`${t} APPEND ${q(mappe)}${lest ? " (\\Seen)" : ""}${dato ? ` "${dato}"` : ""} {${data.length}}\r\n`));
    const første = await this.linje();
    if (!første.startsWith("+")) throw new Error("APPEND avvist: " + første.slice(0, 200));
    // ALT skrives: conn.write tar bare 64 kB om gangen over TLS, så e-post med vedlegg ble kuttet og kom aldri til Gmail
    // (kontroll 22.12.2026, samme feil som i brev-push)
    for (let i = 0; i < data.length;) {
      const n = await medFrist(this.conn.write(data.subarray(i)), 30000, "IMAP", () => this.conn.close());
      if (!n) throw new Error("IMAP-forbindelsen ble brutt");
      i += n;
    }
    await this.conn.write(this.enc.encode("\r\n"));
    while (true) {
      const l = await this.linje();
      if (l.startsWith(t + " ")) {
        if (!/^\S+ OK/i.test(l)) throw new Error("APPEND: " + l.slice(t.length + 1, 200));
        return;
      }
    }
  }

  /** Sender en kommando og returnerer de utaggede svarene. Kaster ved NO/BAD. */
  async cmd(kommando: string, skjul = false): Promise<Svar[]> {
    const t = "A" + (++this.tag);
    await this.conn.write(this.enc.encode(`${t} ${kommando}\r\n`));
    const svar: Svar[] = [];
    while (true) {
      let l = await this.linje();
      if (l.startsWith(t + " ")) {
        if (!/^\S+ OK/i.test(l)) throw new Error(skjul ? "Innloggingen ble avvist" : l.slice(t.length + 1, 200));
        return svar;
      }
      const s: Svar = { tekst: "", literaler: [], rå: [] };
      while (true) {
        const m = l.match(/\{(\d+)\}$/);
        if (!m) { s.tekst += l; break; }
        s.tekst += l.slice(0, -m[0].length) + `\u0000${s.literaler.length}\u0000`;
        const b = await this.bytes(Number(m[1]));
        s.rå.push(b);
        s.literaler.push(this.dec.decode(b));
        l = await this.linje();
      }
      if (s.tekst.startsWith("+")) continue;
      svar.push(s);
    }
  }


  async logout() { try { await this.cmd("LOGOUT"); } catch { /* */ } try { this.conn.close(); } catch { /* */ } }
}

// Linjeskift og andre kontrolltegn fjernes: verdien kan komme fra et e-posthode (kodet «=0D=0A» blir ekte linjeskift
// når hodet dekodes), og et linjeskift her ville blitt en ny IMAP-kommando i Tors innloggede økt (gjennomgang 12.12.2026)
const q = (s: string) => '"' + s.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';

// ---------- Overskrifter ----------
function dekodOrd(s: string): string {
  return s.replace(/(=\?[^?]+\?[bqBQ]\?[^?]*\?=)\s+(?==\?)/g, "$1").replace(/=\?([^?]+)\?([bqBQ])\?([^?]*)\?=/g, (_, cs, enc, tekst) => {
    try {
      let bytes: Uint8Array;
      if (enc.toUpperCase() === "B") bytes = Uint8Array.from(atob(tekst), (c) => c.charCodeAt(0));
      else {
        const t = tekst.replace(/_/g, " ");
        const arr: number[] = [];
        for (let i = 0; i < t.length; i++) {
          if (t[i] === "=" && /^[0-9A-Fa-f]{2}$/.test(t.slice(i + 1, i + 3))) { arr.push(parseInt(t.slice(i + 1, i + 3), 16)); i += 2; }
          else arr.push(t.charCodeAt(i));
        }
        bytes = new Uint8Array(arr);
      }
      return new TextDecoder(cs.toLowerCase() === "latin1" ? "iso-8859-1" : cs).decode(bytes);
    } catch { return tekst; }
  });
}

function overskrifter(rå: string): Record<string, string> {
  const ut: Record<string, string> = {};
  for (const l of rå.replace(/\r?\n[ \t]+/g, " ").split(/\r?\n/)) {
    const i = l.indexOf(":");
    if (i > 0) ut[l.slice(0, i).trim().toLowerCase()] = dekodOrd(l.slice(i + 1).trim()).replace(/[\u0000-\u001f\u007f]/g, " ");
  }
  return ut;
}

function tilBytes(s: string, cte: string): Uint8Array {
  const enc = new TextEncoder();
  if (/base64/i.test(cte)) {
    let b = s.replace(/[^A-Za-z0-9+/=]/g, "");
    b = b.slice(0, b.length - (b.length % 4));
    try { return Uint8Array.from(atob(b), (c) => c.charCodeAt(0)); } catch { return new Uint8Array(); }
  }
  if (/quoted-printable/i.test(cte)) {
    const t = s.replace(/=\r?\n/g, "");
    const ut: number[] = [];
    for (let i = 0; i < t.length; i++) {
      if (t[i] === "=" && /^[0-9A-Fa-f]{2}$/.test(t.slice(i + 1, i + 3))) { ut.push(parseInt(t.slice(i + 1, i + 3), 16)); i += 2; }
      else ut.push(...enc.encode(t[i]));
    }
    return new Uint8Array(ut);
  }
  return enc.encode(s);
}

function delTekst(rå: string, ct: string, cte: string): { tekst: string; html: boolean } | null {
  if (/multipart\//i.test(ct)) {
    const grense = ct.match(/boundary="?([^";]+)"?/i)?.[1];
    if (!grense) return null;
    let reserve: { tekst: string; html: boolean } | null = null;
    for (const del of rå.split("--" + grense).slice(1)) {
      const i = del.search(/\r?\n\r?\n/);
      if (i < 0) continue;
      const h = overskrifter(del.slice(0, i));
      const funnet = delTekst(del.slice(i).replace(/^\r?\n\r?\n/, ""), h["content-type"] ?? "text/plain", h["content-transfer-encoding"] ?? "");
      if (funnet && !funnet.html) return funnet;
      reserve ??= funnet;
    }
    return reserve;
  }
  const html = /text\/html/i.test(ct);
  if (!html && !/text\/plain/i.test(ct)) return null;
  const tegnsett = ct.match(/charset="?([^";\s]+)"?/i)?.[1] ?? "utf-8";
  let tekst: string;
  try { tekst = new TextDecoder(tegnsett, { fatal: false }).decode(tilBytes(rå, cte)); }
  catch { tekst = new TextDecoder().decode(tilBytes(rå, cte)); }
  return { tekst, html };
}




// ---------- Google ----------
// Tilgangsnøkkelen varer en time, og funksjonen kjører hvert minutt eller annethvert: den mellomlagres i minnet (aldri i logg
// eller database) til 5 minutter før den går ut, høyst 45 minutter (feiljakt yt-supabase-6). Ny innlogging = ny nøkkel.
const googleLager = new Map<string, { nokkel: string; til: number }>();
async function googleTilgang(refresh: string): Promise<string> {
  const lagret = googleLager.get(refresh);
  if (lagret && lagret.til > Date.now()) return lagret.nokkel;
  const r = await fetch("https://oauth2.googleapis.com/token", {
    signal: AbortSignal.timeout(20000),
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: refresh, grant_type: "refresh_token" }),
  });
  const j = await r.json();
  if (!j.access_token) { googleLager.delete(refresh); throw new Error("Google-innloggingen må fornyes i Brev (" + (j.error ?? r.status) + ")"); }
  const varer = Math.min(45 * 60, Math.max(0, Number(j.expires_in ?? 0) - 300));
  if (varer > 0) googleLager.set(refresh, { nokkel: j.access_token, til: Date.now() + varer * 1000 });
  return j.access_token;
}

// ---------- Hjelpere ----------
type Konto = { konto_id: string; etikett: string; type: "imap" | "gmail"; imap_host: string; imap_port: number;
  brukernavn: string; hemmelighet: string | null };

async function logginn(k: Konto): Promise<Imap> {
  if (!k.hemmelighet) throw new Error(`${k.etikett}: mangler innlogging`);
  const imap = new Imap();
  await imap.koble(k.imap_host, k.imap_port);
  if (k.type === "gmail") {
    const tilgang = await googleTilgang(k.hemmelighet);
    await imap.cmd("AUTHENTICATE XOAUTH2 " + btoa(`user=${k.brukernavn}\x01auth=Bearer ${tilgang}\x01\x01`), true);
  } else {
    await imap.cmd(`LOGIN ${q(k.brukernavn)} ${q(k.hemmelighet)}`, true);
  }
  return imap;
}

/** Spesialmappe (\Junk, \All, \Trash) med reserve på vanlige navn */
async function mappe(imap: Imap, attr: RegExp, navnRe: RegExp): Promise<string | null> {
  const liste = await imap.cmd('LIST "" "*"');
  let reserve: string | null = null;
  for (const s of liste) {
    const m = s.tekst.match(/^\* LIST \(([^)]*)\) (?:"[^"]*"|NIL) (.+)$/i);
    if (!m) continue;
    let navn = m[2].trim();
    if (navn.startsWith("\u0000")) navn = s.literaler[Number(navn.split("\u0000")[1])];
    navn = navn.replace(/^"(.*)"$/, "$1").replace(/\\(.)/g, "$1");
    if (attr.test(m[1])) return navn;
    if (!reserve && navnRe.test(navn)) reserve = navn;
  }
  return reserve;
}
const søppelRe = /^(INBOX[./])?(Junk|Spam|Søppelpost|Junk E-mail|\[Gmail\]\/Spam)$/i;

async function søk(imap: Imap, mid: string): Promise<number[]> {
  const svar = await imap.cmd(`UID SEARCH HEADER Message-ID ${q(mid)}`);
  return svar.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? []);
}

const imapDato = (d: Date) => `${d.getUTCDate()}-${["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"][d.getUTCMonth()]}-${d.getUTCFullYear()}`;

function rentTekst(rå: string, ct: string, cte: string): { tekst: string; lenker: string[] } {
  const del = delTekst(rå, ct || "text/plain", cte);
  if (!del) return { tekst: "", lenker: [] };
  let t = del.tekst;
  const lenker = new Set<string>();
  for (const m of t.matchAll(/https?:\/\/([^\/\s"'<>)]+)/gi)) lenker.add(m[1].toLowerCase());
  if (del.html) {
    t = t.replace(/<(style|script|head)[\s\S]*?<\/\1>/gi, " ")
      .replace(/<br\s*\/?>|<\/(p|div|tr|li|h\d)>/gi, "\n").replace(/<[^>]+>/g, " ")
      .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
      .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)));
  }
  t = t.replace(/[ \t]+/g, " ").replace(/\n\s*\n+/g, "\n").trim();
  return { tekst: t.slice(0, 3000), lenker: [...lenker].slice(0, 25) };
}

type Hentet = { h: Record<string, string>; råHode: string; tekst: string; lenker: string[] };
async function hent(imap: Imap, uid: number): Promise<Hentet | null> {
  const svar = await imap.cmd(`UID FETCH ${uid} (BODY.PEEK[HEADER] BODY.PEEK[TEXT]<0.60000>)`);
  const s = svar.find((x) => x.literaler.length >= 1);
  if (!s) return null;
  const råHode = s.literaler[0] ?? "";
  const h = overskrifter(råHode);
  const { tekst, lenker } = rentTekst(s.literaler[1] ?? "", h["content-type"] ?? "text/plain", h["content-transfer-encoding"] ?? "");
  return { h, råHode, tekst, lenker };
}

/** Hele e-posten som bytes, og datoen den kom (INTERNALDATE), til kopiering til Gmail. */
async function hentRå(imap: Imap, uid: number): Promise<{ data: Uint8Array; dato: string } | null> {
  const svar = await imap.cmd(`UID FETCH ${uid} (INTERNALDATE BODY.PEEK[])`);
  const s = svar.find((x) => x.rå.length >= 1);
  if (!s) return null;
  return { data: s.rå[0], dato: s.tekst.match(/INTERNALDATE "([^"]+)"/i)?.[1] ?? "" };
}

/** Videresendingen fra webhotellet kommer aldri fram til Gmail for noen avsendere (alle fra DNB Regnskap,
 *  Apple-relé, nettskjema – trolig avvist av Google fordi de ikke består autentiseringen etter videresending,
 *  og avvisningen går tilbake til avsenderen, ikke til Tor). Ekte e-post som bare ligger hos sparhell kopieres
 *  derfor rett inn i innboksen til Gmail TorSparhell, ulest og med opprinnelig dato (Tor 11.12.2026). */
async function tilGmail(gi: Imap, sp: Imap, uid: number, mid: string, logg: string[], arkivert = false) {
  const r = await hentRå(sp, uid);
  if (!r) return;
  // Arkivert hos sparhell (Tor har alt sett den): legg den i Alle e-poster som lest, ikke i innboksen
  const alle = arkivert ? (await mappe(gi, /\\All/i, /^\[Gmail\]\/All Mail$/i)) : null;
  await gi.append(alle ?? "INBOX", r.data, r.dato || undefined, !!alle);
  await db.from("brev_spam_logg").update({ til_gmail: new Date().toISOString() }).eq("message_id", mid);
  logg.push(`kopiert til Gmail: ${mid.slice(0, 60)}`);
}

// ---------- Claude ----------
const SYSTEM = `Du vurderer om én e-post er spam eller svindel. Mottakeren er en privatperson i Norge som også har verv i en fagforening og lager egne apper. Han får e-post fra kolleger, fagforeningen, regnskap og leverandører, Apple og GitHub, banker og butikker han bruker, og nyhetsbrev han har meldt seg på.

E-posten kom fram til hans eget webhotell, men kopien som sendes videre til Gmail kom aldri fram der. Det skjer ofte med svindel, men ekte e-post kan også bli borte slik, så det alene er ikke bevis.

Spam er: svindel og phishing (avsendernavnet utgir seg for et kjent firma eller en tjeneste, men adressen, svar-til eller lenkene hører ikke til firmaet; falske varsler om konto, betaling, lagringsplass, pakker, BankID, skatt), uønsket reklame fra ukjente, og ondsinnede vedlegg eller lenker.
Ikke spam er: ekte nyhetsbrev, kvitteringer, varsler og masete reklame fra ekte avsendere (domenet passer med firmaet), og e-post fra personer.

Se særlig på om avsenderdomenet, Return-Path, DKIM-domenet og lenkene passer med den avsenderen e-posten utgir seg for å være. Gi sikkerhet 0–100 for at e-posten er spam. Er du i tvil, sett lav sikkerhet – det er mye verre å gjemme bort ekte e-post enn å slippe gjennom én spam.`;

const VERKTOY = {
  name: "dom",
  description: "Dommen over e-posten",
  input_schema: {
    type: "object",
    properties: {
      spam: { type: "boolean", description: "true hvis spam eller svindel" },
      sikkerhet: { type: "integer", description: "0–100: hvor sikker du er på at det er spam" },
      grunn: { type: "string", description: "Kort begrunnelse på norsk, én setning" },
    },
    required: ["spam", "sikkerhet", "grunn"],
  },
};

type Dom = { spam: boolean; sikkerhet: number; grunn: string; inn: number; ut: number };
async function vurder(modell: string, e: Hentet): Promise<Dom> {
  const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
  if (!nokkel) throw new Error("ANTHROPIC_API_KEY mangler");
  const dkim = [...e.råHode.matchAll(/DKIM-Signature:[\s\S]*?\bd=([^;\s]+)/gi)].map((m) => m[1]).join(", ");
  const melding = `Fra: ${e.h["from"] ?? ""}
Svar til: ${e.h["reply-to"] ?? "(samme)"}
Return-Path: ${e.h["return-path"] ?? ""}
DKIM-domene: ${dkim || "(ingen)"}
Til: ${e.h["to"] ?? ""}
Emne: ${e.h["subject"] ?? ""}
Dato: ${e.h["date"] ?? ""}
Webhotellets spamfilter (SpamAssassin, grense 5): ${e.h["x-spam-status"] ?? "(ukjent)"}
Domener i lenkene: ${e.lenker.join(", ") || "(ingen)"}

Teksten (forkortet):
${e.tekst || "(tom)"}`;
  const r = await kiFetch("brev-spam", "https://api.anthropic.com/v1/messages", {
    signal: AbortSignal.timeout(60000),
    method: "POST",
    headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({
      // Sonnet 5.5 tillater ikke tvunget verktøyvalg, så den får «auto» og beskjed i systemteksten
      model: modell, max_tokens: modell === HAIKU ? 300 : 2000, system: SYSTEM + "\n\nSvar alltid ved å bruke verktøyet «dom».", tools: [VERKTOY],
      tool_choice: modell === HAIKU ? { type: "tool", name: "dom" } : { type: "auto" },
      messages: [{ role: "user", content: melding }],
    }),
  });
  if (!r.ok) throw new Error(`Claude svarte ${r.status}: ${(await r.text()).slice(0, 200)}`);
  const j = await r.json();
  const bruk = (j.content ?? []).find((c: { type: string }) => c.type === "tool_use");
  if (!bruk) throw new Error("Claude ga ingen dom");
  return { spam: !!bruk.input.spam, sikkerhet: Number(bruk.input.sikkerhet) || 0, grunn: String(bruk.input.grunn ?? "").slice(0, 300),
    inn: j.usage?.input_tokens ?? 0, ut: j.usage?.output_tokens ?? 0 };
}

async function flytt(imap: Imap, uid: number, til: string, sett: boolean) {
  await imap.cmd(`UID STORE ${uid} ${sett ? "+" : "-"}FLAGS.SILENT (\\Seen)`);
  try { await imap.cmd(`UID MOVE ${uid} ${q(til)}`); }
  catch {
    await imap.cmd(`UID COPY ${uid} ${q(til)}`);
    await imap.cmd(`UID STORE ${uid} +FLAGS.SILENT (\\Deleted)`);
    try { await imap.cmd(`UID EXPUNGE ${uid}`); } catch { /* serveren mangler UIDPLUS */ }
  }
}

// ---------- Ikke spam (Tor 7.12.2026) ----------
type Hvit = { adresse: string; type: "adresse" | "domene" };
async function hvitliste(): Promise<Hvit[]> {
  const { data } = await db.from("brev_ikke_spam").select("adresse, type");
  return (data ?? []) as Hvit[];
}
/** Bare adressen fra en From-linje («Navn <a@b.no>» → a@b.no) */
function avsender(fra: string): string {
  return (fra.match(/<([^>]+)>/)?.[1] ?? fra).trim().toLowerCase();
}
function erHvit(fra: string, liste: Hvit[]): boolean {
  const a = avsender(fra);
  const domene = a.split("@").pop() ?? "";
  return liste.some((h) => h.type === "domene" ? (domene === h.adresse || domene.endsWith("." + h.adresse)) : a === h.adresse);
}
const tall = (svar: Svar[]) => svar.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? []);

/** Henter e-post fra avsendere på lista tilbake fra Søppelpost i alle kontoene (ulest). */
async function redd(kontoer: Konto[], liste: Hvit[], logg: string[]) {
  if (!liste.length) return;
  const fra = imapDato(new Date(Date.now() - 14 * 86400000));
  for (const k of kontoer) {
    let imap: Imap | null = null;
    try {
      imap = await logginn(k);
      const søppel = await mappe(imap, /\\Junk/i, søppelRe);
      if (!søppel) continue;
      await imap.cmd(`SELECT ${q(søppel)}`);
      for (const h of liste) {
        const uids = tall(await imap.cmd(`UID SEARCH SINCE ${fra} FROM ${q(h.adresse)}`));
        if (!uids.length) continue;
        // FROM er et deltreff: sjekk at avsenderen faktisk stemmer før noe flyttes
        const svar = await imap.cmd(`UID FETCH ${uids.join(",")} (UID BODY.PEEK[HEADER.FIELDS (AUTHENTICATION-RESULTS FROM SUBJECT MESSAGE-ID)])`);
        let n = 0;
        for (const s of svar) {
          const uid = Number(s.tekst.match(/UID (\d+)/i)?.[1] ?? 0);
          const hode = overskrifter(s.literaler[0] ?? "");
          if (!uid || !erHvit(hode["from"] ?? "", [h])) continue;
          // Later som den er fra en avsender på lista: mottakerserveren sier at DMARC feilet, og domenet selv ber om at
          // slik e-post avvises. Den blir liggende i Søppelpost (feiljakt 13.12.2026). Alt annet reddes som før.
          if (forfalsket(s.literaler[0] ?? "")) {
            logg.push(`ikke reddet, avsenderen er forfalsket (${k.etikett}): ${(hode["subject"] ?? "").slice(0, 60)}`);
            continue;
          }
          await flytt(imap, uid, "INBOX", false);
          n++;
          logg.push(`reddet (${k.etikett}): ${(hode["subject"] ?? "").slice(0, 60)}`);
          const mid = (hode["message-id"] ?? "").trim();
          if (mid) await db.from("brev_spam_logg").update({ angret: true, kontroll_grunn: "Ikke spam-lista (Tor)" }).eq("message_id", mid);
        }
        if (n) {
          const { data: r } = await db.from("brev_ikke_spam").select("antall_reddet").eq("adresse", h.adresse).single();
          await db.from("brev_ikke_spam").update({ sist_reddet: new Date().toISOString(),
            antall_reddet: ((r as { antall_reddet: number } | null)?.antall_reddet ?? 0) + n }).eq("adresse", h.adresse);
        }
      }
    } catch (err) {
      logg.push(`redd feilet (${k.etikett}): ${String((err as Error)?.message ?? err).slice(0, 200)}`);
    } finally {
      await imap?.logout();
    }
  }
}

/** Sier mottakerserveren (øverste Authentication-Results) at DMARC feilet for et domene som ber om avvisning
 *  eller karantene? Da er From forfalsket. Mangler linja, eller er domenets policy «none», vet vi det ikke. */
function forfalsket(råHode: string): boolean {
  const linjer = råHode.replace(/\r?\n[ \t]+/g, " ").split(/\r?\n/);
  const ar = linjer.find((l) => /^authentication-results\s*:/i.test(l))?.toLowerCase();
  return !!ar && /dmarc=fail\s*\(p=(reject|quarantine)/.test(ar);   // balanse-ok (parentesen står i et regulært uttrykk)
}

/** Er avsenderen bekreftet av mottakerserveren? Leser den øverste Authentication-Results-linja (den
 *  mottakerserveren selv la på; lenger ned kan avsenderen ha skrevet hva som helst) og krever DMARC pass,
 *  eller DKIM pass for From-domenet. Uten det kan From være forfalsket, og da skal avsenderen (eller et
 *  helt offentlig domene) aldri havne på Ikke spam-lista av seg selv (gj-24). */
function ekteAvsender(råHode: string, fra: string): boolean {
  const linjer = råHode.replace(/\r?\n[ \t]+/g, " ").split(/\r?\n/);
  const ar = linjer.find((l) => /^authentication-results\s*:/i.test(l))?.toLowerCase();
  if (!ar) return false;
  const domene = avsender(fra).split("@").pop() ?? "";
  if (!domene) return false;
  const passer = (d: string) => d.includes(".") && (d === domene || domene.endsWith("." + d) || d.endsWith("." + domene));
  const dmarc = ar.match(/dmarc=pass[^;]*header\.from=([a-z0-9.-]+)/);
  if (dmarc && passer(dmarc[1])) return true;
  if (/dmarc=pass/.test(ar) && !/header\.from=/.test(ar)) return true;
  for (const m of ar.matchAll(/dkim=pass[^;]*header\.(?:d|i)=@?([a-z0-9.-]+)/g)) if (passer(m[1])) return true;
  return false;
}

/** Nattsjekken: e-post i Søppelpost som er svar i en samtale Tor har, eller fra noen Tor har skrevet til,
 *  flyttes til innboksen, og avsenderen legges på Ikke spam-lista (offentlige domener som hele domenet). */
const tryggeDomener = ["stortinget.no", "regjeringen.no", "dep.no", "kommune.no", "fylkeskommune.no", "nav.no",
  "skatteetaten.no", "politiet.no", "domstol.no", "lo.no", "banenor.no", "jernbanedirektoratet.no",
  "statsforvalteren.no", "udir.no", "helsenorge.no", "brreg.no", "altinn.no"];
function regel(a: string): Hvit {
  const domene = a.split("@").pop() ?? "";
  const trygt = tryggeDomener.find((d) => domene === d || domene.endsWith("." + d));
  return trygt ? { adresse: trygt, type: "domene" } : { adresse: a, type: "adresse" };
}
async function nattsjekk(kontoer: Konto[], logg: string[]) {
  const fra = imapDato(new Date(Date.now() - 3 * 86400000));
  for (const k of kontoer) {
    let imap: Imap | null = null;
    try {
      imap = await logginn(k);
      const søppel = await mappe(imap, /\\Junk/i, søppelRe);
      const sendt = await mappe(imap, /\\Sent/i, /^(INBOX[./])?(Sent|Sendt|Sent Items|Sent Messages|Sendte elementer|\[Gmail\]\/Sent Mail)$/i);
      const alle = (await mappe(imap, /\\All/i, /^\[Gmail\]\/All Mail$/i)) ?? "INBOX";
      if (!søppel) continue;
      await imap.cmd(`EXAMINE ${q(søppel)}`);
      const uids = tall(await imap.cmd(`UID SEARCH SINCE ${fra}`)).slice(-60);   // de nyeste, så kjøringen ikke tar for lang tid
      if (!uids.length) continue;
      const svar = await imap.cmd(`UID FETCH ${uids.join(",")} (UID BODY.PEEK[HEADER.FIELDS (FROM SUBJECT MESSAGE-ID IN-REPLY-TO REFERENCES AUTHENTICATION-RESULTS)])`);
      const kandidater: { uid: number; fra: string; emne: string; grunn: string; ekte: boolean }[] = [];
      for (const s of svar) {
        const uid = Number(s.tekst.match(/UID (\d+)/i)?.[1] ?? 0);
        const h = overskrifter(s.literaler[0] ?? "");
        const a = avsender(h["from"] ?? "");
        if (!uid || !a.includes("@")) continue;
        let grunn = "";
        // 1. Svar i en samtale Tor har: e-posten det svares på ligger i kontoen (ikke i Søppelpost)
        const forrige = [...new Set(`${h["in-reply-to"] ?? ""} ${h["references"] ?? ""}`.match(/<[^>]+>/g) ?? [])].slice(-5);
        if (forrige.length) {
          await imap.cmd(`EXAMINE ${q(alle)}`);
          for (const mid of forrige) if ((await søk(imap, mid)).length) { grunn = "svar i en samtale du har"; break; }
        }
        // 2. Noen Tor har skrevet til
        if (!grunn && sendt) {
          await imap.cmd(`EXAMINE ${q(sendt)}`);
          if (tall(await imap.cmd(`UID SEARCH TO ${q(a)}`)).length) grunn = "du har skrevet til avsenderen før";
        }
        if (grunn) kandidater.push({ uid, fra: a, emne: h["subject"] ?? "", grunn, ekte: ekteAvsender(s.literaler[0] ?? "", h["from"] ?? "") });
      }
      if (!kandidater.length) continue;
      await imap.cmd(`SELECT ${q(søppel)}`);
      for (const c of kandidater) {
        await flytt(imap, c.uid, "INBOX", false);
        // Bare en bekreftet avsender kommer på lista; ellers hentes bare denne ene e-posten tilbake (gj-24)
        if (c.ekte) {
          const r = regel(c.fra);
          await db.from("brev_ikke_spam").upsert({ adresse: r.adresse, type: r.type, kilde: "nattsjekk" }, { onConflict: "adresse", ignoreDuplicates: true });
        }
        logg.push(`nattsjekk (${k.etikett}): ${c.emne.slice(0, 60)} – ${c.grunn}${c.ekte ? "" : " (avsender ikke bekreftet, ikke lagt på lista)"}`);
      }
    } catch (err) {
      logg.push(`nattsjekk feilet (${k.etikett}): ${String((err as Error)?.message ?? err).slice(0, 200)}`);
    } finally {
      await imap?.logout();
    }
  }
}

// ---------- Første sjekk (hvert 2. minutt) ----------
async function førsteSjekk(kontoer: Konto[], logg: string[]) {
  const sp = kontoer.find((k) => k.type === "imap" && /sparhell/i.test(k.brukernavn));
  if (!sp) { logg.push("fant ikke sparhell-kontoen"); return; }
  const gmails = kontoer.filter((k) => k.type === "gmail");
  const imap = await logginn(sp);
  const gmailTilkoblinger: { k: Konto; imap: Imap }[] = [];
  try {
    await imap.cmd("SELECT INBOX");
    const fra = new Date(Date.now() - 2 * 86400000);
    const uids = (await imap.cmd(`UID SEARCH SINCE ${imapDato(fra)}`))
      .flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? []);
    if (!uids.length) return;
    const svar = await imap.cmd(`UID FETCH ${uids.join(",")} (UID INTERNALDATE BODY.PEEK[HEADER.FIELDS (MESSAGE-ID FROM SUBJECT)])`);
    const grense = Date.now() - VENT_MIN * 60000;
    const alle: { uid: number; mid: string; fra: string; emne: string; mottatt: Date }[] = [];
    for (const s of svar) {
      const uid = Number(s.tekst.match(/UID (\d+)/i)?.[1] ?? 0);
      const mottatt = new Date(s.tekst.match(/INTERNALDATE "([^"]+)"/i)?.[1] ?? "");
      const h = overskrifter(s.literaler[0] ?? "");
      const mid = (h["message-id"] ?? "").trim();
      if (!uid || !mid || isNaN(+mottatt) || +mottatt > grense) continue;
      alle.push({ uid, mid, fra: h["from"] ?? "", emne: h["subject"] ?? "", mottatt });
    }
    if (!alle.length) return;
    // Gamle plassholdere (kjøring som døde) tas på nytt
    await db.from("brev_spam_logg").delete().eq("kilde", "venter").lt("opprettet", new Date(Date.now() - 15 * 60000).toISOString());
    // I biter på 50: med mange e-poster ble adressen for lang, spørringen feilet stille, og bare gamle
    // (kjente) e-poster ble valgt – nye ble aldri vurdert (gj-b36-02)
    const kjent = new Set<string>();
    for (let i = 0; i < alle.length; i += 50) {
      const { data: kjente, error } = await db.from("brev_spam_logg").select("message_id")
        .in("message_id", alle.slice(i, i + 50).map((a) => a.mid));
      if (error) throw new Error(`Spamloggen svarte ikke: ${error.message}`);
      for (const r of (kjente ?? []) as { message_id: string }[]) kjent.add(r.message_id);
    }
    const nye = alle.filter((a) => !kjent.has(a.mid)).slice(0, MAKS_PER_RUNDE);
    if (!nye.length) return;

    // Plassholder per e-post: hindrer at to kjøringer vurderer den samme
    const mine: typeof nye = [];
    for (const a of nye) {
      const { data } = await db.from("brev_spam_logg").upsert({ message_id: a.mid, fra: a.fra.slice(0, 300), emne: a.emne.slice(0, 300),
        mottatt: a.mottatt.toISOString(), kilde: "venter" }, { onConflict: "message_id", ignoreDuplicates: true }).select("id");
      if (data && data.length) mine.push(a);
    }
    if (!mine.length) return;

    // Hvor ligger kopien i Gmail?
    const iGmailSpam = new Set<string>(), iGmail = new Set<string>();
    try {
      for (const g of gmails) {
        // Én ekstra Gmail-konto som ikke får logget inn, skal ikke stoppe hele filteret (før ventet alt til neste
        // runde, for alltid). Hovedkontoen må fortsatt svare – uten den vet vi ikke hvor kopien ligger.
        let gi: Imap;
        try { gi = await logginn(g); }
        catch (err) {
          if (/torsparhell/i.test(g.brukernavn)) throw err;
          logg.push(`Gmail-konto hoppet over (${g.etikett}): ${String((err as Error)?.message ?? err).slice(0, 120)}`);
          continue;
        }
        gmailTilkoblinger.push({ k: g, imap: gi });
        const søppel = await mappe(gi, /\\Junk/i, søppelRe);
        const alleMapper = [await mappe(gi, /\\All/i, /^\[Gmail\]\/All Mail$/i), await mappe(gi, /\\Trash/i, /^\[Gmail\]\/Trash$/i)]
          .filter((x): x is string => !!x);
        if (søppel) {
          await gi.cmd(`EXAMINE ${q(søppel)}`);
          for (const a of mine) if ((await søk(gi, a.mid)).length) iGmailSpam.add(a.mid);
        }
        for (const m of alleMapper) {
          await gi.cmd(`EXAMINE ${q(m)}`);
          for (const a of mine) if (!iGmailSpam.has(a.mid) && (await søk(gi, a.mid)).length) iGmail.add(a.mid);
        }
      }
    } catch (err) {
      // Uten Gmail kan vi ikke vite om e-posten bare ligger hos sparhell: prøv igjen neste runde
      await db.from("brev_spam_logg").delete().eq("kilde", "venter").in("message_id", mine.map((a) => a.mid));
      logg.push(`Gmail-sjekken feilet: ${String((err as Error)?.message ?? err).slice(0, 200)}`);
      return;
    }

    const søppelSp = (await mappe(imap, /\\Junk/i, søppelRe)) ?? "INBOX.Junk";
    await imap.cmd("SELECT INBOX");
    const liste = await hvitliste();
    const hoved = gmailTilkoblinger.find((g) => /torsparhell/i.test(g.k.brukernavn))?.imap ?? null;
    for (const a of mine) {
      try {
        // Avsender på Ikke spam-lista: blir i innboksen, uansett hva Google eller Haiku mener
        if (erHvit(a.fra, liste)) {
          await db.from("brev_spam_logg").update({ kilde: "ikke_spam", dom: "ok", grunn: "Ikke spam-lista (Tor)" }).eq("message_id", a.mid);
          if (!iGmail.has(a.mid) && !iGmailSpam.has(a.mid) && hoved) {
            try { await tilGmail(hoved, imap, a.uid, a.mid, logg); await imap.cmd("SELECT INBOX"); }
            catch (err) { logg.push(`Gmail-kopi feilet: ${String((err as Error)?.message ?? err).slice(0, 200)}`); }
          }
          continue;
        }
        if (iGmailSpam.has(a.mid)) {
          await flytt(imap, a.uid, søppelSp, true);
          await db.from("brev_spam_logg").update({ kilde: "google_spam", dom: "spam", sikkerhet: 100, flyttet: true,
            grunn: "Google la Gmail-kopien i Søppelpost" }).eq("message_id", a.mid);
          logg.push(`google_spam: ${a.emne.slice(0, 60)}`);
          continue;
        }
        if (iGmail.has(a.mid)) {
          await db.from("brev_spam_logg").update({ kilde: "gmail", dom: "ok" }).eq("message_id", a.mid);
          continue;
        }
        const e = await hent(imap, a.uid);
        if (!e) { await db.from("brev_spam_logg").delete().eq("message_id", a.mid); continue; }
        const d = await vurder(HAIKU, e);
        const spam = d.spam && d.sikkerhet >= GRENSE;
        if (spam) await flytt(imap, a.uid, søppelSp, true);
        await db.from("brev_spam_logg").update({ kilde: "haiku", dom: spam ? "spam" : "ok", sikkerhet: d.spam ? d.sikkerhet : 100 - d.sikkerhet,
          grunn: d.grunn, modell: HAIKU, tokens_inn: d.inn, tokens_ut: d.ut, flyttet: spam }).eq("message_id", a.mid);
        logg.push(`haiku ${spam ? "SPAM" : "ok"} (${d.sikkerhet}): ${a.emne.slice(0, 60)}`);
        if (!spam && hoved) {
          try { await tilGmail(hoved, imap, a.uid, a.mid, logg); await imap.cmd("SELECT INBOX"); }
          catch (err) { logg.push(`Gmail-kopi feilet: ${String((err as Error)?.message ?? err).slice(0, 200)}`); }
        }
      } catch (err) {
        const melding = String((err as Error)?.message ?? err).slice(0, 300);
        await db.from("brev_spam_logg").delete().eq("message_id", a.mid);   // prøv igjen neste runde
        logg.push(`feil (${a.emne.slice(0, 40)}): ${melding}`);
      }
    }
  } finally {
    await imap.logout();
    for (const g of gmailTilkoblinger) await g.imap.logout();
  }
}

// ---------- Kontroll med Sonnet (hver natt) ----------
/** Flytter Gmail-kopien(e) med denne Message-ID-en fra Søppelpost til innboksen (Googles feil, Tor 10.12.2026). */
async function tilbakeIGmail(kontoer: Konto[], mid: string, logg: string[]) {
  for (const g of kontoer.filter((k) => k.type === "gmail")) {
    let gi: Imap | null = null;
    try {
      gi = await logginn(g);
      const søppel = await mappe(gi, /\\Junk/i, søppelRe);
      if (!søppel) continue;
      await gi.cmd(`SELECT ${q(søppel)}`);
      for (const uid of await søk(gi, mid)) await flytt(gi, uid, "INBOX", false);
    } catch (err) {
      logg.push(`Gmail-tilbakeflytting feilet (${g.etikett}): ${String((err as Error)?.message ?? err).slice(0, 200)}`);
    } finally {
      await gi?.logout();
    }
  }
}

async function kontroll(kontoer: Konto[], logg: string[]) {
  const sp = kontoer.find((k) => k.type === "imap" && /sparhell/i.test(k.brukernavn));
  if (!sp) return;
  // Haikus dommer, og fra 10.12.2026 også Googles: uka 3.–10.12 var 7 av 8 Google-spam ekte e-post
  const { data: rader } = await db.from("brev_spam_logg").select("message_id, dom, emne, fra, kilde")
    .in("kilde", ["haiku", "google_spam"]).is("kontrollert", null).neq("angret", true)
    .gt("opprettet", new Date(Date.now() - 7 * 86400000).toISOString()).limit(40);
  if (!rader?.length) { logg.push("ingenting å kontrollere"); return; }
  const liste = await hvitliste();
  const imap = await logginn(sp);
  try {
    const søppelSp = (await mappe(imap, /\\Junk/i, søppelRe)) ?? "INBOX.Junk";
    for (const r of rader as { message_id: string; dom: string; emne: string; fra: string; kilde: string }[]) {
      try {
        const google = r.kilde === "google_spam";
        if (google && erHvit(r.fra ?? "", liste)) {   // redd tar seg av den, ingen grunn til å spørre Sonnet
          await db.from("brev_spam_logg").update({ kontrollert: new Date().toISOString(), kontroll_grunn: "Ikke spam-lista (Tor)" }).eq("message_id", r.message_id);
          continue;
        }
        const fraMappe = r.dom === "spam" ? søppelSp : "INBOX";
        await imap.cmd(`SELECT ${q(fraMappe)}`);
        const uid = (await søk(imap, r.message_id)).pop();
        if (!uid) {   // Tor har flyttet, arkivert eller slettet den selv
          await db.from("brev_spam_logg").update({ kontrollert: new Date().toISOString(), kontroll_grunn: "ikke funnet (flyttet av Tor?)" }).eq("message_id", r.message_id);
          continue;
        }
        const e = await hent(imap, uid);
        if (!e) continue;
        const d = await vurder(SONNET, e);
        let angret = false, flyttet: boolean | undefined;
        if (google) {
          // Google har allerede sagt spam, så Sonnet må være sikker på at den er ekte før den hentes tilbake
          if (!d.spam && d.sikkerhet <= 100 - GOOGLE_ANGRE_GRENSE) {
            await flytt(imap, uid, "INBOX", false);
            await tilbakeIGmail(kontoer, r.message_id, logg);
            const a = regel(avsender(r.fra ?? ""));
            // Bare når mottakerserveren har bekreftet avsenderen (gj-24)
            if ((a.adresse.includes("@") || a.type === "domene") && ekteAvsender(e.råHode, e.h["from"] ?? r.fra ?? ""))
              await db.from("brev_ikke_spam").upsert({ adresse: a.adresse, type: a.type, kilde: "sonnet" }, { onConflict: "adresse", ignoreDuplicates: true });
            angret = true;
            logg.push(`ANGRET GOOGLE: ${r.emne?.slice(0, 60)}`);
          }
        } else if (r.dom === "spam" && !d.spam) {
          await flytt(imap, uid, "INBOX", false);   // tilbake, ulest
          angret = true;
          logg.push(`ANGRET: ${r.emne?.slice(0, 60)}`);
        } else if (r.dom === "ok" && d.spam && d.sikkerhet >= KONTROLL_GRENSE) {
          await flytt(imap, uid, søppelSp, true);
          flyttet = true;
          logg.push(`sonnet fant spam: ${r.emne?.slice(0, 60)}`);
        }
        await db.from("brev_spam_logg").update({
          kontroll_dom: d.spam ? "spam" : "ok", kontroll_grunn: `${d.sikkerhet}: ${d.grunn}`, kontroll_modell: SONNET,
          kontroll_tokens_inn: d.inn, kontroll_tokens_ut: d.ut, kontrollert: new Date().toISOString(), angret,
          ...(flyttet ? { flyttet: true } : {}),
        }).eq("message_id", r.message_id);
      } catch (err) {
        logg.push(`kontroll feilet (${r.emne?.slice(0, 40)}): ${String((err as Error)?.message ?? err).slice(0, 200)}`);
      }
    }
  } finally {
    await imap.logout();
  }
}

/** Engangs etterfylling (?etterfyll=1): ekte e-post fra de siste dagene som bare ligger hos sparhell,
 *  kopieres inn i Gmail TorSparhell. */
async function etterfyll(kontoer: Konto[], dager: number, logg: string[]) {
  const sp = kontoer.find((k) => k.type === "imap" && /sparhell/i.test(k.brukernavn));
  const g = kontoer.find((k) => k.type === "gmail" && /torsparhell/i.test(k.brukernavn));
  if (!sp || !g) { logg.push("mangler sparhell eller Gmail TorSparhell"); return; }
  const { data: rader } = await db.from("brev_spam_logg").select("message_id").eq("dom", "ok").in("kilde", ["haiku", "ikke_spam"])
    .is("til_gmail", null).gt("mottatt", new Date(Date.now() - dager * 86400000).toISOString()).limit(80);
  if (!rader?.length) { logg.push("ingenting å etterfylle"); return; }
  const imap = await logginn(sp), gi = await logginn(g);
  try {
    const alle = await mappe(gi, /\\All/i, /^\[Gmail\]\/All Mail$/i);
    const søppel = await mappe(gi, /\\Junk/i, søppelRe);
    await imap.cmd("SELECT INBOX");
    for (const r of rader as { message_id: string }[]) {
      try {
        let finnes = false;
        for (const m of [alle, søppel].filter((x): x is string => !!x)) {
          await gi.cmd(`EXAMINE ${q(m)}`);
          if ((await søk(gi, r.message_id)).length) { finnes = true; break; }
        }
        if (finnes) { logg.push(`finnes alt i Gmail: ${r.message_id.slice(0, 50)}`); continue; }
        let uid = (await søk(imap, r.message_id)).pop();
        if (!uid) {   // Tor kan ha arkivert den i Brev: let i arkivet hos sparhell
          const arkiv = await mappe(imap, /\\Archive/i, /^(INBOX[./])?(Archive|Arkiv)$/i);
          if (arkiv) { await imap.cmd(`SELECT ${q(arkiv)}`); uid = (await søk(imap, r.message_id)).pop(); }
          if (!uid) { await imap.cmd("SELECT INBOX"); logg.push(`ikke funnet hos sparhell: ${r.message_id.slice(0, 50)}`); continue; }
          await tilGmail(gi, imap, uid, r.message_id, logg, true);
          await imap.cmd("SELECT INBOX");
          continue;
        }
        await tilGmail(gi, imap, uid, r.message_id, logg);
      } catch (err) {
        logg.push(`etterfylling feilet: ${String((err as Error)?.message ?? err).slice(0, 200)}`);
      }
    }
  } finally {
    await imap.logout();
    await gi.logout();
  }
}

/** Engangs: kopier som havnet i Gmail-innboksen selv om Tor alt hadde arkivert dem hos sparhell. */
async function arkiverKopier(kontoer: Konto[], mider: string[], logg: string[]) {
  const g = kontoer.find((k) => k.type === "gmail" && /torsparhell/i.test(k.brukernavn));
  if (!g) return;
  const gi = await logginn(g);
  try {
    const alle = (await mappe(gi, /\\All/i, /^\[Gmail\]\/All Mail$/i)) ?? "[Gmail]/All Mail";
    await gi.cmd("SELECT INBOX");
    for (const mid of mider) for (const uid of await søk(gi, mid)) { await flytt(gi, uid, alle, true); logg.push(`arkivert i Gmail: ${mid.slice(0, 50)}`); }
  } finally { await gi.logout(); }
}

Deno.serve(async (req) => {
  let nøkkel = (req.headers.get("x-brev-push") ?? "").trim();
  // Databasen sender en engangsbillett i stedet for nøkkelen, som ellers lå lesbar i pg_net-køen (fe-supabase-01, 22.12.2026)
  if (nøkkel.startsWith("engang:")) nøkkel = (await db.rpc("nettkall_billett_bruk", { p_billett: nøkkel })).data ?? "";
  const { data, error } = await db.rpc("brev_push_hent", { p_nokkel: nøkkel });
  // Tom nøkkel avvises her også, ikke bare i databasen (gjennomgang 12.12.2026)
  if (!nøkkel || error || !data) return new Response("nei", { status: 401 });
  const logg: string[] = [];
  try {
    const p = new URL(req.url).searchParams;
    const kontoer = data.kontoer as Konto[];
    if (p.get("arkiverkopier")) {
      const { data: r } = await db.from("brev_spam_logg").select("message_id").not("til_gmail", "is", null).lt("mottatt", "2026-12-11");
      await arkiverKopier(kontoer, (r ?? []).map((x: { message_id: string }) => x.message_id), logg);
    } else if (p.get("etterfyll")) {
      await etterfyll(kontoer, Number(p.get("etterfyll")) > 1 ? Number(p.get("etterfyll")) : 14, logg);
    } else if (p.get("kontroll")) {
      try { await kontroll(kontoer, logg); }
      catch (err) { logg.push(String((err as Error)?.message ?? err).slice(0, 300)); }
      await nattsjekk(kontoer, logg);
      await redd(kontoer, await hvitliste(), logg);
    } else {
      try { await førsteSjekk(kontoer, logg); }
      catch (err) { logg.push(String((err as Error)?.message ?? err).slice(0, 300)); }
      // Ikke spam-lista: ca. hvert 10. minutt (cron går hvert 2.), eller med ?redd=1
      if (p.get("redd") || new Date().getUTCMinutes() % 10 < 2) await redd(kontoer, await hvitliste(), logg);
    }
  } catch (err) {
    logg.push(String((err as Error)?.message ?? err).slice(0, 300));
  }
  return new Response(JSON.stringify({ logg }), { headers: { "content-type": "application/json" } });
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
