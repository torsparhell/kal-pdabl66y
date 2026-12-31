// Reglene for «handle-les»: trygg henting av nettsider og rydding i svaret fra Haiku (prøves i tester/edge/handle_les_test.ts).

export const MAKS_BYTE = 2_000_000, MAKS_TEGN = 30_000, MAKS_BILDE = 5_000_000, MAKS_VARER = 60;
const MAKS_HOPP = 5, TID_MS = 15_000;

/** En feil Tor kan få se, med svarkoden */
export class Feil extends Error { constructor(public status: number, hva: string) { super(hva); } }

/** Bare offentlige adresser. IPv6: bare vanlige globale (2000::/3), ikke tunneler som kan bære en intern IPv4. */
export function privatIp(ip: string): boolean {
  const v4 = ip.match(/^(\d+)\.(\d+)\.(\d+)\.(\d+)$/);
  if (v4) {
    const [a, b, c] = [Number(v4[1]), Number(v4[2]), Number(v4[3])];
    return a === 0 || a === 10 || a === 127 || a >= 224 || (a === 100 && b >= 64 && b <= 127) || (a === 169 && b === 254)
      || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) || (a === 192 && b === 0 && (c === 0 || c === 2))
      || (a === 198 && (b === 18 || b === 19)) || (a === 198 && b === 51 && c === 100) || (a === 203 && b === 0 && c === 113);
  }
  const [f, s = ""] = ip.toLowerCase().split(":");
  const forst = parseInt(f, 16), andre = parseInt(s || "0", 16);
  if (!(forst >= 0x2000 && forst <= 0x3fff)) return true;
  return forst === 0x2002 || (forst === 0x2001 && (andre === 0 || andre === 0xdb8));
}

/** http/https på vanlig port, et ekte domenenavn, ingen rene IP-adresser eller brukernavn. */
export function tryggUrl(u: URL): boolean {
  if (!/^https?:$/.test(u.protocol) || u.port || u.username || u.password) return false;
  const h = u.hostname.toLowerCase().replace(/\.+$/, "");
  if (!h.includes(".") || h.includes(":") || /^[\d.]+$/.test(h)) return false;
  return !/(^|\.)(localhost|local|internal|lan|home\.arpa)$/.test(h);
}

export type Nett = {
  slaaOpp: (navn: string, type: "A" | "AAAA") => Promise<string[]>;
  hent: (u: URL, init: RequestInit) => Promise<Response>;
};
const NETT: Nett = { slaaOpp: (n, t) => Deno.resolveDns(n, t), hent: (u, i) => fetch(u, i) };

async function offentlig(navn: string, nett: Nett): Promise<boolean> {
  const ips: string[] = [];
  for (const t of ["A", "AAAA"] as const) {
    try { ips.push(...await nett.slaaOpp(navn, t)); } catch { /* ingen slike poster */ }
  }
  return ips.length > 0 && !ips.some(privatIp);
}

/** Leser høyst `maks` byte og stopper strømmen. */
async function les(r: Response, maks: number): Promise<Uint8Array> {
  const leser = r.body?.getReader();
  if (!leser) return new Uint8Array();
  const biter: Uint8Array[] = [];
  let n = 0;
  while (n < maks) {
    const { done, value } = await leser.read();
    if (done) break;
    const bit = value.subarray(0, maks - n);
    biter.push(bit);
    n += bit.length;
  }
  await leser.cancel().catch(() => {});
  const ut = new Uint8Array(n);
  let i = 0;
  for (const b of biter) { ut.set(b, i); i += b.length; }
  return ut;
}

/** Henter teksten på en side. Hver adresse sjekkes på nytt etter videresending, og alt deler én tidsgrense. */
export async function hentSide(lenke: string, nett: Nett = NETT): Promise<string> {
  const signal = AbortSignal.timeout(TID_MS);
  let u: URL;
  try { u = new URL(lenke.trim()); } catch { throw new Feil(400, "Lenken er ikke gyldig"); }
  try {
    for (let i = 0; i <= MAKS_HOPP; i++) {
      if (!tryggUrl(u) || !(await offentlig(u.hostname, nett))) throw new Feil(400, "Adressen er ikke tillatt");
      const r = await nett.hent(u, {
        redirect: "manual", signal,
        headers: { "user-agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", "accept-language": "nb-NO,nb;q=0.9,en;q=0.5" },
      });
      const til = r.headers.get("location");
      if (r.status >= 300 && r.status < 400 && til) { await r.body?.cancel(); u = new URL(til, u); continue; }
      if (!r.ok) { await r.body?.cancel(); throw new Feil(502, `Nettsiden svarte ${r.status}`); }
      const type = r.headers.get("content-type") ?? "";
      if (!/^(text\/(html|plain)|application\/xhtml)/i.test(type)) { await r.body?.cancel(); throw new Feil(415, "Lenken er ikke en nettside"); }
      const byte = await les(r, MAKS_BYTE);
      let dekoder: TextDecoder;
      try { dekoder = new TextDecoder(type.match(/charset=["']?([\w-]+)/i)?.[1] ?? "utf-8"); } catch { dekoder = new TextDecoder(); }
      const raa = dekoder.decode(byte);
      return /^text\/plain/i.test(type) ? raa.slice(0, MAKS_TEGN) : sideTekst(raa);
    }
    throw new Feil(502, "For mange videresendinger");
  } catch (e) {
    if (e instanceof Feil) throw e;
    throw new Feil(502, signal.aborted ? "Nettsiden brukte for lang tid" : "Fikk ikke hentet nettsiden");
  }
}

const TEGN: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " ", aelig: "æ", oslash: "ø", aring: "å", AElig: "Æ", Oslash: "Ø", Aring: "Å", frac12: "½", frac14: "¼", frac34: "¾" };
const tegn = (t: string) =>
  t.replace(/&(#x?[0-9a-f]+|\w+);/gi, (hel, k: string) => {
    if (k[0] !== "#") return TEGN[k] ?? hel;
    const n = /^#x/i.test(k) ? parseInt(k.slice(2), 16) : Number(k.slice(1));
    return n >= 0 && n <= 0x10ffff ? String.fromCodePoint(n) : hel;
  });

/** Ren tekst fra HTML. Oppskriftens ingredienser (JSON-LD) settes først, så de ikke kuttes bort på lange sider. */
export function sideTekst(html: string): string {
  const oppskrift: string[] = [];
  const finn = (v: unknown, dybde = 0) => {
    if (!v || typeof v !== "object" || dybde > 6) return;
    for (const [k, x] of Object.entries(v)) {
      if (k === "recipeIngredient" && Array.isArray(x)) oppskrift.push(...x.filter((s) => typeof s === "string"));
      else finn(x, dybde + 1);
    }
  };
  for (const m of html.matchAll(/<script[^>]*application\/ld\+json[^>]*>([\s\S]*?)<\/script>/gi)) {
    try { finn(JSON.parse(m[1])); } catch { /* ugyldig JSON */ }
  }
  const tekst = html
    .replace(/<!--[\s\S]*?-->/g, " ")
    .replace(/<(script|style|noscript|svg|template|nav|footer)\b[\s\S]*?<\/\1\s*>/gi, " ")
    .replace(/<\/?(p|div|li|ul|ol|br|tr|h[1-6]|section|article)\b[^>]*>/gi, "\n")
    .replace(/<[^>]*>/g, " ");
  const hele = (oppskrift.length ? `Ingredienser:\n${oppskrift.join("\n")}\n\n` : "") + tekst;
  return tegn(hele).replace(/[^\S\n]+/g, " ").replace(/ ?\n[ \n]*/g, "\n").trim().slice(0, MAKS_TEGN);
}

/** base64-JPEG, med eller uten «data:»-forstavelse */
export function jpeg(v: unknown): string {
  const s = String(v ?? "").replace(/^data:image\/jpe?g;base64,/i, "").replace(/\s/g, "");
  if (s.length > MAKS_BILDE) throw new Feil(413, "Bildet er for stort");
  if (!s.startsWith("/9j/") || !/^[A-Za-z0-9+/]+={0,2}$/.test(s)) throw new Feil(400, "Bildet må være JPEG");
  return s;
}

export type Vare = { tekst: string; trolig_hjemme: boolean };

/** Svaret fra Haiku ryddes: bare tekst, rimelig lengde, ingen dubletter. */
export function varer(inn: unknown): Vare[] {
  const sett = new Set<string>(), ut: Vare[] = [];
  for (const v of Array.isArray(inn) ? inn : []) {
    if (typeof v?.tekst !== "string") continue;
    const tekst = v.tekst.replace(/\s+/g, " ").trim().replace(/^./, (c: string) => c.toUpperCase());
    if (!tekst || tekst.length > 120 || sett.has(tekst.toLowerCase())) continue;
    sett.add(tekst.toLowerCase());
    ut.push({ tekst, trolig_hjemme: v.trolig_hjemme === true });
    if (ut.length === MAKS_VARER) break;
  }
  return ut;
}

/** Varene på lista som Haiku ser på bildet. Den svarer med nummer, så id og tekst alltid er fra lista. */
export function sett(liste: { id: string; tekst: string }[], inn: unknown) {
  const ut = new Map<string, { id: string; tekst: string; sikker: boolean }>();
  for (const v of Array.isArray(inn) ? inn : []) {
    const r = liste[Number(v?.nr) - 1];
    if (r && !ut.has(r.id)) ut.set(r.id, { id: r.id, tekst: r.tekst, sikker: v.sikker === true });
  }
  return [...ut.values()];
}
