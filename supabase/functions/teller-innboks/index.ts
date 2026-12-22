// teller-innboks: teller innboksene som har en teller i Gjøreliste (tabellen tellere, Tor 7.12.2026).
// Kjøres hvert andre minutt av pg_cron (jobben teller-innboks, med headeren x-brev-push fra Vault). Teller uten konto = alle innboksene i Brev, lagt sammen.
// Gmail: antall samtaler i innboksen (som i Gmail og Brev), via IMAP med samme innlogging som brev-push. Andre: e-poster.
// Ingen hemmeligheter i koden: innloggingen hentes fra Vault med teller_kontoer().
import { createClient } from "npm:@supabase/supabase-js@2";

// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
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

const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

type Konto = { teller: string; type: string; imap_host: string; imap_port: number; brukernavn: string; hemmelighet: string | null };

async function googleTilgang(refresh: string): Promise<string> {
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: refresh, grant_type: "refresh_token" }),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error("Google: " + (j.error ?? r.status));
  return j.access_token;
}

/** Antall i innboksen med IMAP: samtaler for Gmail (X-GM-THRID, som i Gmail og Brev), e-poster ellers */
async function imapAntall(k: Konto): Promise<number> {
  const conn = await medFrist(Deno.connectTls({ hostname: k.imap_host, port: k.imap_port }), 20000, `IMAP ${k.imap_host}`);
  const enc = new TextEncoder(), dec = new TextDecoder();
  let buf = "";
  const les = async (tag: string) => {
    while (!new RegExp(`^${tag} [^\\n]*\\n`, "m").test(buf)) {
      const c = new Uint8Array(16384);
      const n = await medFrist(conn.read(c), 30000, "IMAP", () => conn.close());
      if (n === null) throw new Error("IMAP brutt");
      buf += dec.decode(c.subarray(0, n));
    }
    const svar = buf; buf = "";
    if (!new RegExp(`^${tag} OK`, "m").test(svar)) throw new Error("IMAP avviste: " + svar.slice(-120));
    return svar;
  };
  const q = (s: string) => '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
  try {
    while (!buf.includes("\n")) { const c = new Uint8Array(4096); const n = await medFrist(conn.read(c), 30000, "IMAP", () => conn.close()); if (n === null) break; buf += dec.decode(c.subarray(0, n)); }
    buf = "";
    if (k.type === "gmail") {
      const tilgang = await googleTilgang(k.hemmelighet ?? "");
      await conn.write(enc.encode(`a1 AUTHENTICATE XOAUTH2 ${btoa(`user=${k.brukernavn}\x01auth=Bearer ${tilgang}\x01\x01`)}\r\n`));
    } else {
      await conn.write(enc.encode(`a1 LOGIN ${q(k.brukernavn)} ${q(k.hemmelighet ?? "")}\r\n`));
    }
    await les("a1");
    await conn.write(enc.encode(`a2 EXAMINE INBOX\r\n`));
    const valg = await les("a2");
    const m = valg.match(/^\* (\d+) EXISTS/im);
    if (!m) throw new Error("Fant ikke antallet");
    let antall = Number(m[1]);
    if (k.type === "gmail" && antall > 0) {
      await conn.write(enc.encode(`a3 FETCH 1:* (X-GM-THRID)\r\n`));
      const f = await les("a3");
      antall = new Set([...f.matchAll(/X-GM-THRID (\d+)/gi)].map((x) => x[1])).size;
    }
    await conn.write(enc.encode(`a4 LOGOUT\r\n`));
    return antall;
  } finally { try { conn.close(); } catch { /* */ } }
}

Deno.serve(async (req) => {
  // Bare pg_cron (samme nøkkel som brev-spam) – ellers kunne hvem som helst utløse IMAP-innlogginger (feiljakt 9.12.2026)
  let nøkkel = (req.headers.get("x-brev-push") ?? "").trim();
  // Databasen sender en engangsbillett i stedet for nøkkelen, som ellers lå lesbar i pg_net-køen (fe-supabase-01, 22.12.2026)
  if (nøkkel.startsWith("engang:")) nøkkel = (await db.rpc("nettkall_billett_bruk", { p_billett: nøkkel })).data ?? "";
  const { error: nei } = await db.rpc("brev_push_hent", { p_nokkel: nøkkel });
  if (!nøkkel || nei) return new Response("nei", { status: 401 });
  const logg: string[] = [];
  const { data, error } = await db.rpc("teller_kontoer");
  if (error) return new Response(JSON.stringify({ feil: error.message }), { status: 500 });
  // En teller kan gjelde flere kontoer (alle innboksene i Brev): tallene legges sammen
  const sum = new Map<string, number | null>();
  await Promise.all(((data ?? []) as Konto[]).map(async (k) => {
    try {
      if (!k.hemmelighet) throw new Error("mangler innlogging");
      const n = await imapAntall(k);
      if (sum.get(k.teller) !== null) sum.set(k.teller, (sum.get(k.teller) ?? 0) + n);
    } catch (err) {
      // Feiler én konto, står forrige tall for hele telleren – aldri en falsk nedtelling eller «tom innboks»
      sum.set(k.teller, null);
      logg.push(`${k.teller} ${k.brukernavn.split("@")[1] ?? ""}: ${String((err as Error)?.message ?? err).slice(0, 160)}`);
    }
  }));
  for (const [teller, antall] of sum) {
    if (antall === null) continue;
    const { error: e } = await db.rpc("teller_oppdater", { p_id: teller, p_antall: antall });
    logg.push(e ? `${teller}: ${e.message}` : `${teller}: ${antall}`);
  }
  return new Response(JSON.stringify({ logg }), { headers: { "content-type": "application/json" } });
});
