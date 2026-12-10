// Regnskap – e-postindeksen (Tor 10.12.2026: «se gjennom alle bilagene først og så grupper de korrekt med en gang.
// Cache resultatet, ikke søk det opp linje for linje. Gjør dette for alle vedlegg og bilag alltid»).
//
//   POST /regnskap-epostindeks  {}   – Tors innlogging, eller header x-regnskap-nokkel = vault «regnskap_mottak» (pg_cron)
// Leser e-post med vedlegg der beløpet til en ikke-ført utbetaling står (noen få samlede Gmail-søk), nyeste først. Hver
// e-post leses ÉN gang: vedleggene lagres med fil-hash og beløp i public.regnskap_epost_lest/_vedlegg. Så kjøres
// public.regnskap_bilag_finn(), som samkjører alle banklinjene med alle vedleggene i SQL og lagrer forslagene.
// Bilder leses på telefonen (Vision, gratis) – se rpc regnskap_epost_bilder_ulest.
// Imap, kassererPostkasse og beløpslesingen er kopiert fra ../mottak (index.ts og analyse.ts) – hold dem like.
import postgres from "npm:postgres@3.4.5";
import PostalMime from "npm:postal-mime@2.4.4";
import { extractText, getDocumentProxy } from "npm:unpdf@2.2.3";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2 });
const SUPA = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "content-type, authorization, apikey, x-regnskap-nokkel", "Access-Control-Allow-Methods": "POST, OPTIONS" };

async function erTor(req: Request) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) return false;
  const r = await fetch(`${SUPA}/auth/v1/user`, { headers: { Authorization: `Bearer ${jwt}`, apikey: req.headers.get("apikey") ?? SERVICE } });
  if (!r.ok) return false;
  const u = await r.json();
  return await sql.begin(async (t) => {
    await t`select set_config('request.jwt.claims', ${JSON.stringify({ sub: u.id, app_metadata: u.app_metadata ?? {} })}, true)`;
    const [x] = await t`select public.is_owner() as ok`;
    return x?.ok === true;
  });
}

const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";
const dec = new TextDecoder("utf-8", { fatal: false });
const enc = new TextEncoder();
type Svar = { tekst: string; lit: Uint8Array[] };
class Imap {
  private conn!: Deno.TlsConn;
  private buf = new Uint8Array(0);
  private tag = 0;
  async koble(host: string, port: number) { this.conn = await Deno.connectTls({ hostname: host, port }); await this.linje(); }
  private async fyll() {
    const c = new Uint8Array(65536);
    const n = await this.conn.read(c);
    if (n === null) return false;
    const ny = new Uint8Array(this.buf.length + n); ny.set(this.buf); ny.set(c.subarray(0, n), this.buf.length); this.buf = ny;
    return true;
  }
  private async linje(): Promise<string> {
    while (true) {
      const i = this.buf.indexOf(10);
      if (i >= 0) { const l = dec.decode(this.buf.subarray(0, i)).replace(/\r$/, ""); this.buf = this.buf.subarray(i + 1); return l; }
      if (!(await this.fyll())) throw new Error("IMAP-forbindelsen ble brutt");
    }
  }
  private async bytes(n: number) {
    const ut = new Uint8Array(n);
    let pos = Math.min(n, this.buf.length);
    ut.set(this.buf.subarray(0, pos)); this.buf = this.buf.subarray(pos);
    while (pos < n) { const r = await this.conn.read(ut.subarray(pos)); if (r === null) throw new Error("IMAP-forbindelsen ble brutt"); pos += r; }
    return ut;
  }
  async cmd(k: string, skjul = false, literal?: Uint8Array): Promise<Svar[]> {
    const t = "A" + (++this.tag);
    // Med literal: «… {n}», vent på «+», send bytene (UTF-8-søk, f.eks. navn med ø og å)
    await this.conn.write(enc.encode(literal ? `${t} ${k} {${literal.length}}\r\n` : `${t} ${k}\r\n`));
    const svar: Svar[] = [];
    while (true) {
      let l = await this.linje();
      if (l.startsWith(t + " ")) { if (!/^\S+ OK/i.test(l)) throw new Error(skjul ? "Innloggingen ble avvist" : l.slice(t.length + 1, 200)); return svar; }
      if (l.startsWith("+")) {
        if (literal) { const b = literal; literal = undefined; await this.conn.write(b); }
        await this.conn.write(enc.encode("\r\n")); continue;
      }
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

async function kassererPostkasse(): Promise<Imap> {
  const [k] = await sql`select k.brukernavn, k.imap_host, k.imap_port, s.decrypted_secret as hemmelighet
    from public.brev_push_kontoer k left join vault.decrypted_secrets s on s.id = k.hemmelighet_id where k.epost like 'kasserer' || chr(64) || '%' limit 1`;
  if (!k?.hemmelighet) throw new Error("Fant ikke innloggingen til kasserer-e-posten (Ekte push i Brev)");
  const r = await fetch("https://oauth2.googleapis.com/token", { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: k.hemmelighet, grant_type: "refresh_token" }) });
  const j = await r.json();
  if (!j.access_token) throw new Error("Google-innloggingen for kasserer-e-posten må fornyes i Brev");
  const imap = new Imap();
  await imap.koble(k.imap_host, k.imap_port);
  await imap.cmd("AUTHENTICATE XOAUTH2 " + btoa(`user=${k.brukernavn}\x01auth=Bearer ${j.access_token}\x01\x01`), true);
  const liste = await imap.cmd('LIST "" "*"');
  let alle = "[Gmail]/All Mail";
  for (const s of liste) {
    const m = s.tekst.match(/^\* LIST \(([^)]*)\) (?:"[^"]*"|NIL) (.+)$/i);
    if (m && /\\All\b/i.test(m[1])) { alle = m[2].trim().replace(/^"(.*)"$/, "$1"); break; }
  }
  await imap.cmd(`EXAMINE "${alle}"`);
  return imap;
}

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


// Søket kan finjusteres uten ny deploy: config-raden «regnskap-epostsok» (tekst = Gmail-søk, {fra} = dato).
async function epostIndekser(inn: { tell?: boolean; sok?: string } = {}) {
  // Bare e-post der et av beløpene på de ikke-førte utbetalingene står (Gmail søker også i PDF-ene), alle linjene
  // samlet i noen få søk – ikke hele postkassen (9 600 e-poster med vedlegg siden november 2025).
  const linjer = await sql`select dato::date as dato, abs(belop)::float8 as b from public.regnskap_banklinjer
    where not coalesce(ignorert, false) and belop < 0`;
  const fra = linjer.length ? new Date(Math.min(...linjer.map((l) => new Date(l.dato).getTime())) - 75 * 864e5) : new Date(Date.now() - 90 * 864e5);
  const belopene = [...new Set(linjer.map((l) => Number(l.b)))];
  const imap = await kassererPostkasse();
  let lest = 0, igjen = 0;
  try {
    const uids: number[] = [];
    const [k] = await sql`select tekst from public.config where id = 'regnskap-epostsok'`;
    const mal = inn.sok ?? k?.tekst ?? null;
    if (mal) {
      const r = await imap.cmd("UID SEARCH CHARSET UTF-8 X-GM-RAW", false, enc.encode(mal.replaceAll("{fra}", gDato(fra))));
      uids.push(...r.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? []));
    }
    for (let i = 0; !mal && i < belopene.length; i += 8) {
      const del = belopene.slice(i, i + 8).flatMap(belopTekster).map((t) => `"${t}"`).join(" OR ");
      let r: Svar[];
      try { r = await imap.cmd("UID SEARCH CHARSET UTF-8 X-GM-RAW", false, enc.encode(`has:attachment {${del}} after:${gDato(fra)}`)); } catch { continue; }
      uids.push(...r.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? []));
    }
    const kjente = new Set((await sql`select uid from public.regnskap_epost_lest`).map((x) => Number(x.uid)));
    const mangler = [...new Set(uids)].filter((u) => !kjente.has(u)).sort((a, b) => b - a);
    if (inn.tell) return { treff: new Set(uids).size, mangler: mangler.length };
    const start = Date.now();
    let pdfer = 0;
    for (const uid of mangler) {
      if (Date.now() - start > 40_000 || pdfer >= 6) break;
      const meta = await imap.cmd(`UID FETCH ${uid} (RFC822.SIZE)`);
      const str = Number(meta.map((s) => s.tekst).join(" ").match(/RFC822\.SIZE (\d+)/i)?.[1] ?? 0);
      if (str > 15_000_000) {
        await sql`insert into public.regnskap_epost_lest (uid, feil) values (${uid}, 'for stor') on conflict do nothing`;
        lest++; continue;
      }
      const fx = await imap.cmd(`UID FETCH ${uid} (BODY.PEEK[])`);
      const raw = fx.find((s) => s.lit.length)?.lit[0];
      if (!raw) continue;
      // deno-lint-ignore no-explicit-any
      const e: any = await PostalMime.parse(raw);
      const til = [...(e.to ?? []), ...(e.cc ?? [])].map((t: { address?: string }) => t.address ?? "");
      const tilFiken = til.some((a: string) => /bilag\.fiken\.no$/i.test(a));
      const dato = e.date ? new Date(e.date) : null;
      type A = { filename?: string; mimeType?: string; content: ArrayBuffer; related?: boolean };
      const alle: A[] = e.attachments ?? [];
      const rader = [];
      for (let i = 0; i < alle.length; i++) {
        const a = alle[i];
        const navn = a.filename ?? `vedlegg-${i + 1}`, mime = a.mimeType ?? "", stor = a.content?.byteLength ?? 0;
        const erPdf = /pdf/i.test(mime) || /\.pdf$/i.test(navn), erXml = /xml/i.test(mime) || /\.xml$/i.test(navn);
        const erBilde = /image\//i.test(mime) || /\.(jpe?g|png|heic)$/i.test(navn);
        if (!(erPdf || erXml || erBilde) || (a.related && stor < 60000)) continue;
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
      await sql.begin(async (t) => {
        await t`insert into public.regnskap_epost_lest (uid, dato, fra, fra_navn, emne, til_fiken)
          values (${uid}, ${dato && !isNaN(dato.getTime()) ? dato.toISOString() : null}, ${e.from?.address ?? null}, ${e.from?.name ?? null},
                  ${e.subject ?? null}, ${tilFiken}) on conflict (uid) do nothing`;
        for (const v of rader) {
          await t`insert into public.regnskap_epost_vedlegg (uid, indeks, filnavn, mime, storrelse, sha256, total, belop, lest)
            values (${uid}, ${v.indeks}, ${v.navn}, ${v.mime}, ${v.stor}, ${v.sha}, ${v.total}, ${v.belop}, ${v.lest})
            on conflict (uid, indeks) do nothing`;
        }
      });
      lest++;
    }
    igjen = mangler.length - lest;
  } finally { await imap.ut(); }
  const [n] = await sql`select public.regnskap_bilag_finn() as n`;
  return { lest, igjen, forslag: n.n };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  try {
    const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'regnskap_mottak'`;
    const medNokkel = !!n && (req.headers.get("x-regnskap-nokkel") ?? "") === n.decrypted_secret;
    if (!medNokkel && !(await erTor(req))) return Response.json({ feil: "Ikke tilgang" }, { status: 403, headers: cors });
    const inn = await req.json().catch(() => ({}));
    return Response.json(await epostIndekser(inn), { headers: cors });
  } catch (e) {
    return Response.json({ feil: (e as Error).message }, { status: 500, headers: cors });
  }
});
