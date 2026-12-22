// Postkassene til Regnskap (Tor 11.12.2026): alle kontoene i public.regnskap_epost_konto (innloggingene fra Brev,
// balanse-ok: parentesene i regex- og IMAP-tekstene er med vilje (TypeScript-parseren leser fila feilfritt, 21.12.2026)
// public.brev_push_kontoer). Nøkkelen i regnskap_epost_* er nr * NOKKEL + IMAP-uid; kasserer-kontoen har nr 0.
// Felles for regnskap-mottak, regnskap-epostindeks og regnskap-kilde (flyttet hit 21.12.2026 – før var det tre kopier,
// og kilde hadde en eldre uten tidsgrense på Google-kallet; gjennomgang gk-regnskap-3-15). Legges ved utlegging via «delt».
import { PDFDocument, StandardFonts, rgb } from "npm:pdf-lib@1.17.1";

export const NOKKEL = 10_000_000_000;
export const delNokkel = (n: number) => ({ nr: Math.floor(n / NOKKEL), uid: n % NOKKEL });

const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";
export const dec = new TextDecoder("utf-8", { fatal: false });
export const enc = new TextEncoder();
export type Svar = { tekst: string; lit: Uint8Array[] };
// Tidsgrense på tilkobling og hver lesing (ytelse 2026-12-22-yt-regnskap-09): en tjener som slutter å svare, holdt før
// funksjonen til Edge-grensen. Går fristen, lukkes forbindelsen og kallet feiler med en melding som sier hva som skjedde.
async function medFrist<T>(lover: Promise<T>, ms: number, hva: string, rydd?: () => void): Promise<T> {
  let klokke: number | undefined;
  const frist = new Promise<never>((_, avvis) => {
    klokke = setTimeout(() => { try { rydd?.(); } catch { /* alt lukket */ } avvis(new Error(hva)); }, ms);
  });
  try { return await Promise.race([lover, frist]); } finally { clearTimeout(klokke); }
}
export class Imap {
  private conn!: Deno.TlsConn;
  private buf = new Uint8Array(0);
  private tag = 0;
  async koble(host: string, port: number) {
    const kobling = Deno.connectTls({ hostname: host, port });
    // Kommer forbindelsen etter at fristen er gått, lukkes den i stedet for å bli hengende
    this.conn = await medFrist(kobling, 20000, "IMAP-tjeneren svarte ikke på tilkoblingen innen 20 sekunder",
      () => { kobling.then((c) => { try { c.close(); } catch { /* alt lukket */ } }).catch(() => {}); });
    await this.linje();
  }
  private les(til: Uint8Array) {
    return medFrist(this.conn.read(til), 30000, "IMAP-tjeneren sluttet å svare (30 sekunder uten data)",
      () => this.conn.close());
  }
  private async fyll() {
    const c = new Uint8Array(65536);
    const n = await this.les(c);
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
    while (pos < n) { const r = await this.les(ut.subarray(pos)); if (r === null) throw new Error("IMAP-forbindelsen ble brutt"); pos += r; }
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

// Linjeskift og andre kontrolltegn fjernes: verdien kan komme fra et e-posthode (kodet «=0D=0A» blir ekte linjeskift
// når hodet dekodes), og et linjeskift her ville blitt en ny IMAP-kommando i Tors innloggede økt (gjennomgang 12.12.2026)
const q = (s: string) => '"' + s.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
export const sokTreff = (r: Svar[]) =>
  r.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? []);

/** Logger inn i postkasse nr (regnskap_epost_konto) og åpner «All Mail» (Gmail) eller INBOX, skrivebeskyttet. */
// deno-lint-ignore no-explicit-any
export async function postkasse(sql: any, nr: number): Promise<{ imap: Imap; gmail: boolean; navn: string }> {
  const [k] = await sql`select r.navn, k.type, k.brukernavn, k.imap_host, k.imap_port, s.decrypted_secret as hemmelighet
    from public.regnskap_epost_konto r join public.brev_push_kontoer k using (konto_id)
    left join vault.decrypted_secrets s on s.id = k.hemmelighet_id where r.nr = ${nr}`;
  if (!k) throw new Error(`Ukjent postkasse ${nr}`);
  if (!k.hemmelighet) throw new Error(`${k.navn}: fant ikke innloggingen (Ekte push i Brev)`);
  const gmail = k.type === "gmail";
  const imap = new Imap();
  await imap.koble(k.imap_host, k.imap_port);
  if (gmail) {
    const r = await fetch("https://oauth2.googleapis.com/token", { method: "POST", signal: AbortSignal.timeout(30000), headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: k.hemmelighet, grant_type: "refresh_token" }) });
    const j = await r.json();
    if (!j.access_token) { await imap.ut(); throw new Error(`${k.navn}: Google-innloggingen må fornyes i Brev`); }
    await imap.cmd("AUTHENTICATE XOAUTH2 " + btoa(`user=${k.brukernavn}\x01auth=Bearer ${j.access_token}\x01\x01`), true);
    const liste = await imap.cmd('LIST "" "*"');
    let alle = "[Gmail]/All Mail";
    for (const s of liste) {
      const m = s.tekst.match(/^\* LIST \(([^)]*)\) (?:"[^"]*"|NIL) (.+)$/i);
      if (m && /\\All\b/i.test(m[1])) { alle = m[2].trim().replace(/^"(.*)"$/, "$1"); break; }
    }
    await imap.cmd(`EXAMINE "${alle}"`);
  } else {
    await imap.cmd(`LOGIN ${q(k.brukernavn)} ${q(k.hemmelighet)}`, true);
    await imap.cmd("EXAMINE INBOX");
  }
  return { imap, gmail, navn: k.navn };
}

// ---- Selve e-postteksten (kvitteringer som står i e-posten, ikke som vedlegg) ----
function avHtml(h: string): string {
  return h.replace(/<(style|script|head)[\s\S]*?<\/\1>/gi, " ")
    .replace(/<br\s*\/?>|<\/(p|div|tr|li|h\d|table)>/gi, "\n").replace(/<\/t[dh]>/gi, "  ").replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/gi, " ").replace(/&amp;/gi, "&").replace(/&lt;/gi, "<").replace(/&gt;/gi, ">").replace(/&quot;/gi, '"')
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n))).replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/[ \t ]+/g, " ").replace(/ *\n */g, "\n").replace(/\n{3,}/g, "\n\n").trim();
}
// deno-lint-ignore no-explicit-any
export function epostTekst(e: any): string {
  // Nettbutikker sender ofte en kort tekstdel («se e-posten i nettleseren») – bruk HTML-delen når den har mer innhold
  const tekst = e.text ? String(e.text).trim() : "", html = e.html ? avHtml(String(e.html)) : "";
  const t = html.length > tekst.length * 1.5 || !tekst ? html : tekst;
  return t.replace(/\r/g, "").slice(0, 30000);
}

const LOVLIG = /[\x20-\x7e\xa0-\xff€–—‘’“”•…‰]/;
const renskriv = (s: string) => [...s.replace(/\t/g, "  ")].map((c) => (LOVLIG.test(c) ? c : c === "\n" ? c : "?")).join("");

/** E-posten som en enkel PDF (avsender, mottaker, dato, emne og teksten) – til forhåndsvisning og Fiken. */
// deno-lint-ignore no-explicit-any
export async function epostSomPdf(e: any): Promise<Uint8Array> {
  const doc = await PDFDocument.create();
  const f = await doc.embedFont(StandardFonts.Helvetica), fb = await doc.embedFont(StandardFonts.HelveticaBold);
  const B = 595, H = 842, M = 50, S = 10, L = 13.5;
  let side = doc.addPage([B, H]), y = H - M;
  const skriv = (tekst: string, font = f) => {
    for (const avsnitt of renskriv(tekst).split("\n")) {
      let linje = "";
      const ord = avsnitt.split(/(\s+)/);
      const ut = (l: string) => {
        if (y < M) { side = doc.addPage([B, H]); y = H - M; }
        side.drawText(l, { x: M, y, size: S, font, color: rgb(0, 0, 0) }); y -= L;
      };
      for (const w of ord) {
        if (font.widthOfTextAtSize(linje + w, S) > B - 2 * M && linje.trim()) { ut(linje.trimEnd()); linje = w.trimStart(); }
        else linje += w;
        while (font.widthOfTextAtSize(linje, S) > B - 2 * M) { // ett veldig langt ord (lenker)
          let n = linje.length; while (n > 1 && font.widthOfTextAtSize(linje.slice(0, n), S) > B - 2 * M) n--;
          ut(linje.slice(0, n)); linje = linje.slice(n);
        }
      }
      ut(linje.trimEnd());
    }
  };
  const fra = [e.from?.name, e.from?.address ? `<${e.from.address}>` : ""].filter(Boolean).join(" ");
  const til = (e.to ?? []).map((t: { name?: string; address?: string }) => t.address ?? t.name ?? "").join(", ");
  const d = e.date ? new Date(e.date) : null;
  const dato = d && !isNaN(d.getTime()) ? d.toLocaleString("nb-NO", { timeZone: "Europe/Oslo" }) : "";
  skriv(`Fra: ${fra}`, fb); skriv(`Til: ${til}`); skriv(`Dato: ${dato}`); skriv(`Emne: ${e.subject ?? ""}`, fb);
  y -= L / 2;
  skriv(epostTekst(e));
  return await doc.save();
}
