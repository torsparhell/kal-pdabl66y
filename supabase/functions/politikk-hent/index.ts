// Edge-funksjonen «politikk-hent» (Tor 20.12.2026): henter artikkelteksten for lenker Tor lagrer i Politikk-fanen i Møter
// (public.politikk_kilder), så timesjekken ikke trenger nettilgang. Startes av politikk_hent_tikk() (trigger ved ny lenke,
// og cron hvert 5. minutt som reserve). Bare http(s) til offentlige adresser; bare rader der Tor selv har lagt inn lenken
// (kjøringene kan ikke skrive lenke-kolonnen). Betalingsmur: lagrer det som er åpent og sier det i hent_feil.
import { createClient } from "npm:@supabase/supabase-js@2";
import { Readability } from "npm:@mozilla/readability@0.5.0";
import { parseHTML } from "npm:linkedom@0.18.5";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const svar = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });

function trygg(u: URL): boolean {
  if (!/^https?:$/.test(u.protocol)) return false;
  const h = u.hostname.toLowerCase();
  if (h === "localhost" || h.endsWith(".local") || h.endsWith(".internal") || !h.includes(".")) return false;
  if (/^(\d+\.){3}\d+$/.test(h) || h.includes(":")) return false;   // ingen rene IP-adresser
  return true;
}

// Gjennomgang 21.12.2026: et vanlig domenenavn kan peke til en intern adresse. Slå opp navnet og nekt private,
// lokale og reserverte adresser før hvert kall (også etter omdirigering).
function privatIp(ip: string): boolean {
  const v4 = ip.match(/^(\d+)\.(\d+)\.(\d+)\.(\d+)$/);
  if (v4) {
    const [a, b] = [Number(v4[1]), Number(v4[2])];
    return a === 0 || a === 10 || a === 127 || a >= 224 || (a === 100 && b >= 64 && b <= 127) || (a === 169 && b === 254)
      || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) || (a === 198 && (b === 18 || b === 19));
  }
  const l = ip.toLowerCase();
  return l === "::1" || l === "::" || l.startsWith("fc") || l.startsWith("fd") || l.startsWith("fe80") || l.startsWith("::ffff:");
}

async function offentlig(u: URL): Promise<boolean> {
  const navn = u.hostname;
  const ips: string[] = [];
  for (const t of ["A", "AAAA"] as const) {
    try { ips.push(...await Deno.resolveDns(navn, t)); } catch { /* ingen slike poster */ }
  }
  return ips.length > 0 && !ips.some(privatIp);
}

/** Datoen artikkelen ble publisert, i norsk tid. Nettsidene oppgir ofte UTC, og da ble en sak fra rett etter midnatt datert dagen
 *  før (ved nyttår: året før). En dato som ikke finnes, blir null. */
export function norskDato(v: string | null): string | null {
  const t = String(v ?? "").trim();
  if (/T\d{2}:\d{2}.*(Z|[+-]\d{2}:?\d{2})$/i.test(t)) {
    const d = new Date(t);
    return isNaN(d.getTime()) ? null : d.toLocaleDateString("sv-SE", { timeZone: "Europe/Oslo" });
  }
  const dag = /^\d{4}-\d{2}-\d{2}/.exec(t)?.[0];
  if (!dag) return null;
  const d = new Date(dag + "T00:00:00Z");
  return !isNaN(d.getTime()) && d.toISOString().startsWith(dag) ? dag : null;
}

async function hent(lenke: string) {
  let u = new URL(lenke);
  for (let i = 0; i < 5; i++) {
    if (!trygg(u) || !(await offentlig(u))) throw new Error("adressen er ikke tillatt");
    const r = await fetch(u, { redirect: "manual", signal: AbortSignal.timeout(20000),
      headers: { "user-agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", "accept-language": "nb-NO,nb;q=0.9,no;q=0.8,en;q=0.5" } });
    if (r.status >= 300 && r.status < 400 && r.headers.get("location")) { await r.body?.cancel(); u = new URL(r.headers.get("location")!, u); continue; }
    if (!r.ok) { await r.body?.cancel(); throw new Error(`nettsiden svarte ${r.status}`); }
    const type = r.headers.get("content-type") ?? "";
    if (!/html|xml|text/.test(type)) { await r.body?.cancel(); throw new Error(`ikke en nettside (${type.slice(0, 40)})`); }
    const html = (await r.text()).slice(0, 3_000_000);
    // deno-lint-ignore no-explicit-any
    const { document } = parseHTML(html) as any;
    const meta = (n: string) => document.querySelector(`meta[property="${n}"], meta[name="${n}"]`)?.getAttribute("content") ?? null;
    const art = new Readability(document).parse();
    const tekst = (art?.textContent ?? "").replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
    return {
      tekst, tittel: art?.title || meta("og:title"), ingress: art?.excerpt || meta("og:description") || meta("description"),
      forfatter: art?.byline || meta("author"), medium: art?.siteName || meta("og:site_name"),
      publisert: norskDato(meta("article:published_time")),
      mur: /betal|abonn|logg inn for å lese|subscribe|paywall|pluss-artikkel/i.test(html.slice(0, 400000)) && tekst.length < 2500,
    };
  }
  throw new Error("for mange videresendinger");
}

Deno.serve(async (req) => {
  const { data: ok } = await db.rpc("claude_proxy_sjekk", { p_nokkel: (req.headers.get("x-planlagt") ?? "").trim() });
  if (ok !== true) return svar({ feil: "nei" }, 401);
  const { data: rader } = await db.from("politikk_kilder").select("id, lenke, tittel, ingress, forfatter, medium, publisert, hent_forsok")
    .not("lenke", "is", null).or("tekst_full.is.null,tekst_full.eq.").lt("hent_forsok", 3).order("opprettet").limit(5);
  const ut: unknown[] = [];
  for (const r of rader ?? []) {
    try {
      const a = await hent(r.lenke);
      const patch: Record<string, unknown> = { tekst_full: a.tekst.replaceAll("\u0000", "").slice(0, 100000) || null, hentet_at: new Date().toISOString(),
        hent_forsok: (r.hent_forsok ?? 0) + 1, hent_feil: a.mur ? "Betalingsmur: bare den åpne delen ble hentet" : (a.tekst.length < 300 ? "Fant lite tekst på siden" : null) };
      // Tittelen er påkrevd i tabellen, så appen lagrer ofte lenken eller et domene som tittel: erstatt den da.
      const plassholder = (v: unknown) => !v || /^https?:|^[\w.-]+\.[a-z]{2,}(\/|$)/i.test(String(v).trim()) || String(v).trim() === r.lenke;
      for (const k of ["tittel", "ingress", "forfatter", "medium", "publisert"] as const) {
        if (a[k] && (k === "tittel" ? plassholder(r[k]) : !r[k])) patch[k] = String(a[k]).slice(0, 2000);
      }
      if (patch.publisert && !/^\d{4}-\d{2}-\d{2}$/.test(String(patch.publisert))) delete patch.publisert;
      if (!patch.tekst_full) patch.tekst_full = "";  // tom streng = forsøkt, ingenting å hente
      const { error } = await db.from("politikk_kilder").update(patch).eq("id", r.id);
      if (error) throw new Error("ble ikke lagret: " + error.message);   // ellers telte ikke forsøket, og siden ble hentet hvert 5. minutt for alltid
      ut.push({ id: r.id, tegn: a.tekst.length, mur: a.mur });
    } catch (e) {
      await db.from("politikk_kilder").update({ hent_forsok: (r.hent_forsok ?? 0) + 1, hent_feil: String((e as Error).message).slice(0, 300) }).eq("id", r.id);
      ut.push({ id: r.id, feil: (e as Error).message });
    }
  }
  return svar({ hentet: ut });
});
