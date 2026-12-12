// Midlertidig feilsøking (Tor 2.12.2026): hvilke gamle e-poster ligger blant de nyeste i innboksene? Bare overskrifter.
import { createClient } from "npm:@supabase/supabase-js@2";
const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
async function tilgang(refresh: string): Promise<string> {
  const r = await fetch("https://oauth2.googleapis.com/token", { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: refresh, grant_type: "refresh_token" }) });
  const j = await r.json(); if (!j.access_token) throw new Error("token"); return j.access_token;
}
type Svar = { tekst: string; literaler: Uint8Array[] };
class Imap {
  private conn!: Deno.TlsConn; private buf = new Uint8Array(0); private tag = 0;
  private dec = new TextDecoder("utf-8", { fatal: false }); private enc = new TextEncoder();
  async koble(host: string, port: number) { this.conn = await Deno.connectTls({ hostname: host, port }); await this.linje(); }
  private async fyll() { const c = new Uint8Array(65536); const n = await this.conn.read(c); if (n === null) return false;
    const ny = new Uint8Array(this.buf.length + n); ny.set(this.buf); ny.set(c.subarray(0, n), this.buf.length); this.buf = ny; return true; }
  private async linje() { while (true) { const i = this.buf.indexOf(10); if (i >= 0) { const l = this.dec.decode(this.buf.subarray(0, i)).replace(/\r$/, ""); this.buf = this.buf.subarray(i + 1); return l; }
    if (!(await this.fyll())) throw new Error("brutt"); } }
  private async bytes(n: number) { while (this.buf.length < n) if (!(await this.fyll())) throw new Error("brutt"); const s = this.buf.slice(0, n); this.buf = this.buf.subarray(n); return s; }
  async cmd(k: string): Promise<Svar[]> {
    const t = "A" + (++this.tag); await this.conn.write(this.enc.encode(`${t} ${k}\r\n`)); const svar: Svar[] = [];
    while (true) { let l = await this.linje(); if (l.startsWith(t + " ")) { if (!/^\S+ OK/i.test(l)) throw new Error(l.slice(0, 200)); return svar; }
      const s: Svar = { tekst: "", literaler: [] };
      while (true) { const m = l.match(/\{(\d+)\}$/); if (!m) { s.tekst += l; break; } s.tekst += l.slice(0, -m[0].length) + "\u0000"; s.literaler.push(await this.bytes(Number(m[1]))); l = await this.linje(); }
      svar.push(s); }
  }
  async logout() { try { await this.cmd("LOGOUT"); } catch { /* */ } try { this.conn.close(); } catch { /* */ } }
}
const q = (s: string) => '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';

Deno.serve(async (req) => {
  const nøkkel = (req.headers.get("x-brev-push") ?? "").trim();
  const { data, error } = await db.rpc("brev_push_hent", { p_nokkel: nøkkel });
  if (error) return new Response("nei", { status: 401 });
  const ut: any[] = [];
  await Promise.all((data.kontoer as any[]).map(async (k) => {
    const imap = new Imap();
    try {
      await imap.koble(k.imap_host, k.imap_port);
      if (k.type === "gmail") { const t = await tilgang(k.hemmelighet); await imap.cmd("AUTHENTICATE XOAUTH2 " + btoa(`user=${k.brukernavn}\x01auth=Bearer ${t}\x01\x01`)); }
      else await imap.cmd(`LOGIN ${q(k.brukernavn)} ${q(k.hemmelighet)}`);
      const sel = (await imap.cmd("SELECT INBOX")).map((x) => x.tekst).join(" ");
      const exists = Number(sel.match(/(\d+) EXISTS/)?.[1] ?? 0);
      const gamle = (await imap.cmd("UID SEARCH BEFORE 1-Jan-2015")).map((x) => x.tekst).join(" ").match(/\* SEARCH(.*)/)?.[1].trim().split(/\s+/).filter(Boolean) ?? [];
      const fra = Math.max(1, exists - 59);
      const f = exists ? await imap.cmd(`FETCH ${fra}:* (UID INTERNALDATE BODY.PEEK[HEADER.FIELDS (DATE SUBJECT)])`) : [];
      const nyeste = f.map((x) => {
        const h = new TextDecoder().decode(x.literaler[0] ?? new Uint8Array());
        return { uid: x.tekst.match(/UID (\d+)/)?.[1], mottatt: x.tekst.match(/INTERNALDATE "([^"]+)"/)?.[1], dato: h.match(/^date:\s*(.*)$/im)?.[1]?.slice(0, 30), emne: h.match(/^subject:\s*(.*)$/im)?.[1]?.slice(0, 50) };
      }).filter((x) => /20(0\d|1[0-4])/.test(x.dato ?? ""));
      ut.push({ konto: k.etikett, iInnboks: exists, gamleIInnboks: gamle.length, gamleBlantDe60Nyeste: nyeste });
    } catch (e) { ut.push({ konto: k.etikett, feil: String(e).slice(0, 200) }); }
    finally { await imap.logout(); }
  }));
  return new Response(JSON.stringify(ut), { headers: { "content-type": "application/json" } });
});
