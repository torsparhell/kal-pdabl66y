// Edge-funksjonen «brev-faktura» i Supabase-prosjektet gjoreliste (verify_jwt = true).
// Kopi av det som er deployet. Endrer du den her, deploy på nytt med deploy_edge_function.
//
// Brev sender teksten fra en faktura (PDF-en leses på telefonen) når Tor trykker «Betal via Fiken».
// Claude henter ut leverandør, beløp, forfall, KID og kontonummer, så Fiken-skallet kan fylle ut
// skjemaene og Tor kan se over før noe sendes. Nøkkelen ligger i ANTHROPIC_API_KEY. Bare Tor (is_owner()).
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


// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
const _fetch = globalThis.fetch;
// deno-lint-ignore no-explicit-any
const fetch = (inn: any, init: RequestInit = {}) => _fetch(inn, { signal: AbortSignal.timeout(60000), ...init });

// Det som sier hvem Tor er (verv og organisasjoner), ligger i databasen (config «ledetekst-privat»), ikke i denne
// offentlige koden (Tor 13.12.2026). Leses én gang når funksjonen starter. Mangler raden, brukes nøytral tekst.
const PRIVAT: Record<string, string> = await (async () => {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const r = await globalThis.fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/config?id=eq.ledetekst-privat&select=tekst`,
      { headers: { apikey: n, authorization: `Bearer ${n}` }, signal: AbortSignal.timeout(5000) });
    return JSON.parse((await r.json())?.[0]?.tekst ?? "{}");
  } catch { return {}; }
})();
const P = (k: string, ellers = "") => PRIVAT[k] ?? ellers;

const MODELL = "claude-haiku-5-5";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const SYSTEM = `Du leser en faktura som Tor${P("faktura_rolle")} har fått på e-post, og henter ut feltene
han trenger for å føre og betale den i Fiken. Svar bare med verktøyet «faktura».
- belop: beløpet som skal betales, i kroner som tall (1 249,50 → 1249.5). Ved kreditnota: negativt.
- forfall: forfallsdato som ÅÅÅÅ-MM-DD.
- kid: KID-nummeret nøyaktig som det står, bare sifre. Tomt hvis det ikke finnes.
- kontonummer: mottakers kontonummer, bare sifre (11 sifre for norske kontoer).
- melding: tekst til mottaker hvis det ikke er KID (for eksempel «Faktura 20417»).
- Finner du ikke et felt, la det stå tomt. Ikke gjett tall.
- er_faktura: false hvis dette ikke er en faktura eller regning som skal betales.
- sikkerhet: «høy» bare når beløp, forfall og KID/kontonummer står tydelig.`;

const VERKTOY = {
  name: "faktura",
  description: "Feltene fra fakturaen.",
  input_schema: {
    type: "object",
    properties: {
      er_faktura: { type: "boolean" },
      leverandor: { type: "string" },
      fakturanummer: { type: "string" },
      belop: { type: "number" },
      valuta: { type: "string" },
      fakturadato: { type: "string" },
      forfall: { type: "string" },
      kid: { type: "string" },
      kontonummer: { type: "string" },
      melding: { type: "string" },
      beskrivelse: { type: "string", description: "Kort: hva fakturaen gjelder (maks 8 ord)" },
      sikkerhet: { type: "string", enum: ["høy", "middels", "lav"] },
    },
    required: ["er_faktura", "leverandor", "belop", "forfall", "sikkerhet"],
  },
};

// Norsk kontonummer: 11 sifre, vekter 5,4,3,2,7,6,5,4,3,2 og kontrollsiffer mod 11. Kalles bare med 11 sifre (se under).
function mod11(k: string): boolean {
  if (k.length !== 11) return true;
  const v = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2];
  const sum = v.reduce((a, w, i) => a + w * Number(k[i]), 0);
  const rest = 11 - (sum % 11);
  const kontroll = rest === 11 ? 0 : rest;
  return kontroll !== 10 && kontroll === Number(k[10]);
}

/** Navnet uten selskapsform, tegn og store bokstaver: «EKSEMPEL A/S» og «Eksempel AS avd. Oslo» er samme leverandør */
function navneord(n: unknown): string[] {
  return String(n ?? "").toLowerCase().replace(/\ba\/s\b/g, "as").split(/[^\p{L}\p{N}]+/u)
    .filter((o) => o.length > 1 && !/^(as|asa|ans|da|sa|enk|nuf|ab|aps|ltd|gmbh|inc|avd|avdeling|norge|norway)$/.test(o));
}
/** Alle ordene i det korteste navnet står i det lengste */
function sammeLeverandor(a: unknown, b: unknown): boolean {
  const [kort, lang] = [navneord(a), navneord(b)].sort((x, y) => x.length - y.length);
  return kort.length > 0 && kort.every((o) => lang.includes(o));
}

type Tidligere = { faktura: Record<string, unknown>; laget: string };
/** Kontonummeret på fakturaen kontrolleres: 11 sifre, mod 11, og mot det samme leverandør hadde på tidligere fakturaer. Avvik gir
 *  advarsel og sikkerhet «lav». Et norsk IBAN (NO + 2 + 11 sifre) er det samme kontonummeret og kontrolleres likt; et utenlandsk
 *  kontonummer fra en leverandør som før brukte norsk konto, gir også advarsel – før slapp alt med bokstaver i forbi kontrollen
 *  (sluttkontroll 22.12.2026). */
async function kontoKontroll(f: Record<string, unknown>, hentTidligere: (leverandor: string) => Promise<Tidligere[]>) {
  const raa = String(f.kontonummer ?? "").trim();
  if (!raa) return;
  const norskIban = /^NO\d{13}$/i.exec(raa.replace(/[\s.]/g, ""));
  // Bokstaver = utenlandsk (IBAN): nummeret beholdes som det står
  const utenlandsk = /[A-Za-z]/.test(raa) && !norskIban;
  const konto = utenlandsk ? "" : norskIban ? norskIban[0].slice(4) : raa.replace(/\D/g, "");
  const kjenteFor = async () => {
    if (!f.leverandor) return new Set<string>();
    const tidligere = await hentTidligere(String(f.leverandor));
    // Et kontonummer det er advart mot, blir aldri «kjent» av seg selv: en falsk faktura som lå i 60 dager, godkjente ellers
    // sitt eget nummer (2026-12-22-slutt-fiken-10). Er det riktig, viser «Betal i Fiken» det mot leverandøren i Fiken.
    return new Set(tidligere.filter((x) => !x.faktura?.kontonummer_advarsel && sammeLeverandor(x.faktura?.leverandor, f.leverandor))
      .map((x) => String(x.faktura?.kontonummer ?? "")).filter((k) => !/[A-Za-z]/.test(k) || /^\s*NO/i.test(k))
      .map((k) => k.replace(/\D/g, "").slice(-11)).filter((k) => k.length === 11));
  };
  if (utenlandsk) {
    const kjente = await kjenteFor();
    if (kjente.size) {
      f.kontonummer_advarsel = `Utenlandsk kontonummer for ${f.leverandor} – tidligere fakturaer brukte ${[...kjente].join(", ")}. Sjekk med leverandøren før du betaler.`;
      f.sikkerhet = "lav";
    }
    return;
  }
  if (!konto) return;
  if (!norskIban) f.kontonummer = konto;
  // Bare sifre, men ikke 11 av dem: trolig feillest – før slapp det rett gjennom (fe-regnskap-12, 22.12.2026)
  if (konto.length !== 11) {
    f.kontonummer_advarsel = `Kontonummeret har ${konto.length} sifre, ikke 11. Det kan være lest feil – sjekk mot fakturaen.`;
    f.sikkerhet = "lav";
  } else if (!mod11(konto)) { f.kontonummer_advarsel = "Kontonummeret er ikke gyldig (kontrollsifferet stemmer ikke)"; f.sikkerhet = "lav"; }
  else {
    const kjente = await kjenteFor();
    if (kjente.size && !kjente.has(konto)) {
      f.kontonummer_advarsel = `Nytt kontonummer for ${f.leverandor} – tidligere fakturaer brukte ${[...kjente].join(", ")}. Sjekk med leverandøren før du betaler.`;
      f.sikkerhet = "lav";
    }
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const auth = req.headers.get("Authorization") ?? "";
    const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: auth } }, auth: { persistSession: false },
    });
    const { data: eier } = await bruker.rpc("is_owner");
    if (eier !== true) return svar(403, { feil: "Bare for Tor" });
    const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
    if (!nokkel) return svar(503, { feil: "Claude er ikke satt opp" });

    const inn = await req.json();
    // Dokumentfakta (Tor 18.12.2026): Brev sender sha256 av PDF-en. Er fakturaen alt lest (av Brev før, eller av
    // epost-live/innboks-skann med fakturafelt), brukes den lesingen – intet nytt KI-kall.
    const hash = typeof inn.sha256 === "string" && /^[0-9a-f]{64}$/.test(inn.sha256) ? inn.sha256 : null;
    if (hash) {
      const { data: kjent } = await bruker.from("dokument_fakta").select("faktura").eq("sha256", hash).not("faktura", "is", null).maybeSingle();
      if (kjent?.faktura) { await bruker.rpc("dokument_fakta_brukt", { p_sha256: hash }); return svar(200, { ...kjent.faktura, fra_lager: true }); }
    }
    const melding = `Fra: ${inn.fra ?? ""}
Emne: ${inn.emne ?? ""}
Filnavn: ${inn.filnavn ?? ""}

Teksten i fakturaen:
${String(inn.tekst ?? "").slice(0, 12000)}`;

    const r = await kiFetch("brev-faktura", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({
        model: MODELL,
        max_tokens: 600,
        system: SYSTEM,
        tools: [VERKTOY],
        tool_choice: { type: "tool", name: "faktura" },
        messages: [{ role: "user", content: melding }],
      }),
    });
    if (!r.ok) {
      const t = await r.text();
      const sperre = /ki_sperre/.test(t);
      return svar(sperre ? 429 : 502, { feil: sperre ? "Claude (brev-faktura): KI-kvoten er brukt opp for nå – å prøve igjen hjelper ikke før om en time"
        : `Claude (brev-faktura) svarte ${r.status}`, kode: sperre ? "ki_sperre" : `claude_${r.status}`, detalj: t.slice(0, 300) });
    }
    const j = await r.json();
    const bruk = (j.content ?? []).find((c: { type: string }) => c.type === "tool_use");
    if (!bruk) return svar(502, { feil: "Claude (brev-faktura) fant ikke feltene", kode: "ingen_felt" });
    // Gjennomgang 21.12.2026: fakturaen er data fra utenforstående. Kontonummeret kontrolleres med mod 11 og mot det
    // samme leverandør hadde på tidligere fakturaer; avvik gir advarsel og sikkerhet «lav», aldri stille betalingsforslag.
    const f = bruk.input as Record<string, unknown>;
    await kontoKontroll(f, async (leverandor) => {
      const { data } = await bruker.from("dokument_fakta").select("faktura, laget")
        .ilike("faktura->>leverandor", `%${(navneord(leverandor)[0] ?? leverandor).replace(/[\\%_]/g, "\\$&")}%`)
        .not("faktura->>kontonummer", "is", null).order("laget", { ascending: false }).limit(200);
      return (data ?? []) as Tidligere[];
    });
    if (hash) await bruker.rpc("dokument_fakta_faktura", { p_sha256: hash, p_faktura: bruk.input });
    return svar(200, bruk.input);
  } catch (e) {
    return svar(500, { feil: `brev-faktura: ${String((e as Error)?.message ?? e).slice(0, 300)}`, kode: "intern" });
  }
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
