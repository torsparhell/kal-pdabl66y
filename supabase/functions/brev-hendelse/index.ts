// Brev: finner møtet/hendelsen i en e-post (Tor 3.12.2026 for e-post med vedlegg; fra 21.12.2026 all e-post
// der telefonen/Macen finner en dato eller en ukedag – Apples språkmodell foreslo møter som ikke fantes).
// Med PDF-er (innkallinger, sakslister) står tid og sted ofte bare i vedlegget, og da leser Claude både e-posten
// og vedlegget, og sjekker mot Tors kalender om møtet alt står der (også når navnet er forkortet, f.eks. «FSmøte»).
// Nøkkelen ligger i hemmeligheten ANTHROPIC_API_KEY. Bare Tor (is_owner()) kan bruke den.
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

const SYSTEM = `Du leser en e-post til Tor, med vedleggene, og finner ut om den innkaller til, inviterer til eller
avtaler et konkret møte, en avtale eller et arrangement på en bestemt dag (også styremøter, fylkesstyremøter,
konferanser, kurs og samlinger).
- Les vedleggene nøye: innkallinger og sakslister har ofte dato, klokkeslett og sted bare i vedlegget.
  Klokkeslettet i vedlegget går foran et gjetning. Står det ikke noe klokkeslett noe sted, la time stå tom.
  Gjett ALDRI et klokkeslett.
- found = false for reklame, kvitteringer, fakturaer, forfallsdatoer, frister alene og ting som allerede har vært.
- En dato er ikke et møte bare fordi den står der. found = false når datoen bare sier når noen er borte, reiser,
  er på ferie, kommer tilbake eller kan svare igjen («jeg reiser bort og kommer ikke tilbake før 5. januar»),
  eller når et svar bare sier at noe ser greit ut. Det må være et konkret møte, en avtale eller et arrangement
  som Tor er invitert til, skal være med på eller avtaler.
- Sted: bruk bare et sted som står i e-posten eller vedlegget som møtested. Står det ikke, la location stå tom.
- Regn ut datoen ut fra når e-posten ble sendt. Sendetidspunktet er aldri møtetiden. Tidspunkter i videresendte
  e-poster og svarlinjer («Fra: …», «Sendt: …», «Kari · 8. des. 13:34», «Skanningsdato: …») er når noe ble sendt
  eller skannet, aldri et møte. Adresser i signaturer er aldri et møtested.
- Er vedlegget en skannet PDF uten tekst, eller videresendes bare et dokument («denne skulle til dere»), er
  found = false med mindre selve e-postteksten nevner et møte med dato. Finn aldri på et møte ut fra hvem som sendte.
- Tors kalender for de neste månedene står nederst. Sjekk om møtet alt står der: samme dag og samme
  møte, også når navnet er kortet ned eller skrevet annerledes ${P("hendelse_eksempel", "(for eksempel «AU» = arbeidsutvalg)")}, eller samme dag og omtrent samme tid. Sett da finnes_i_kalender = true
  og kalender_tittel til tittelen slik den står i kalenderen.
Svar alltid med verktøyet «hendelse».`;

const VERKTOY = {
  name: "hendelse",
  description: "Møtet/hendelsen i e-posten",
  input_schema: {
    type: "object",
    properties: {
      found: { type: "boolean" },
      title: { type: "string", description: "Kort tittel til kalenderen på norsk" },
      date: { type: "string", description: "yyyy-MM-dd" },
      time: { type: "string", description: "HH:mm, eller tom hvis hele dagen / ikke nevnt" },
      duration_minutes: { type: "integer", description: "Varighet i minutter, 60 hvis ukjent" },
      location: { type: "string" },
      finnes_i_kalender: { type: "boolean" },
      kalender_tittel: { type: "string", description: "Tittelen i kalenderen hvis den finnes, ellers tom" },
    },
    required: ["found", "title", "date", "time", "duration_minutes", "location", "finnes_i_kalender", "kalender_tittel"],
  },
};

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
    const kalender: string[] = (inn.kalender ?? []).slice(0, 400);
    const melding = `Sendt: ${inn.sendt ?? ""}
Fra: ${inn.fra ?? ""}
Emne: ${inn.emne ?? ""}

E-posten:
${String(inn.tekst ?? "").slice(0, 4000)}

Vedleggene (tekst):
${String(inn.vedlegg ?? "").slice(0, 12000)}

Tors kalender (dato tid tittel):
${kalender.join("\n") || "(tom)"}`;

    const r = await kiFetch("brev-hendelse", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({
        model: MODELL,
        max_tokens: 400,
        system: SYSTEM,
        tools: [VERKTOY],
        tool_choice: { type: "tool", name: "hendelse" },
        messages: [{ role: "user", content: melding }],
      }),
    });
    if (!r.ok) {
      const t = await r.text();
      const sperre = /ki_sperre/.test(t);
      return svar(sperre ? 429 : 502, { feil: sperre ? "Claude (brev-hendelse): KI-kvoten er brukt opp for nå – å prøve igjen hjelper ikke før om en time"
        : `Claude (brev-hendelse) svarte ${r.status}`, kode: sperre ? "ki_sperre" : `claude_${r.status}`, detalj: t.slice(0, 300) });
    }
    const j = await r.json();
    const bruk = (j.content ?? []).find((c: { type: string }) => c.type === "tool_use");
    if (!bruk) return svar(502, { feil: "Claude fant ikke noe svar" });
    return svar(200, bruk.input);
  } catch (e) {
    return svar(500, { feil: String((e as Error)?.message ?? e).slice(0, 300) });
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
