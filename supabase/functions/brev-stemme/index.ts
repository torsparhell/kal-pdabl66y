// brev-stemme: stemmeknappen i Brev (Windows først, Tor 16.12.2026). Talen gjenkjennes på PC-en (NB-Whisper, gratis);
// hit kommer bare teksten Tor sa, sammen med e-posten han har åpen. Claude skriver svaret (modus «svar») eller
// endrer utkastet i skrivevinduet (modus «endre»). Svaret sendes ALDRI herfra – det lander i skrivevinduet, og Tor
// trykker Send selv. Nøkkelen ligger i hemmeligheten ANTHROPIC_API_KEY. Bare Tor (is_owner()).
// Inn: { modus: "svar"|"endre", tale, epost?: { fra, til, emne, dato, tekst }, utkast?, konto? }
// Inn (skrivevinduet, 16.12.2026): felter?: { til, kopi, emne } – da kan Tor også si mottakere og emne.
// Ut:  { tekst } – med felter også { til?: string[], kopi?: string[], emne? } når Tor ba om å endre dem.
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


const MODELL = "claude-haiku-5-5";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const SYSTEM = `Du skriver e-post for Tor på norsk bokmål, ut fra det han sa med stemmen.
- Tor sa en instruks («svar at jeg kommer, men blir litt sen») eller dikterte teksten selv. Lag den ferdige e-postteksten.
- Skriv kort, vennlig og saklig, slik Tor skriver: «Hei <fornavn>,» først, så det han vil si. Ingen fyllord, ingen
  «Håper alt står bra til», ingen «gjerne» når han krever noe han har rett på.
- Avslutt med «Hilsen Tor». Ikke legg til signatur, telefonnummer eller tittel – Brev setter inn signaturen selv.
- Finn ALDRI på fakta, tider, steder, beløp eller løfter Tor ikke sa. Mangler noe, skriv det enkelt uten.
- Talegjenkjenningen kan ha hørt feil på navn og ord: rett åpenbare feil ut fra e-posten (navn, steder, saker).
- Modus «endre»: du får utkastet slik det står nå og hva Tor vil endre. Gjør bare den endringen, behold resten.
- Svar bare med e-postteksten, uten forklaring, uten anførselstegn rundt.`;

const SYSTEM_FELTER = SYSTEM.replace("- Svar bare med e-postteksten, uten forklaring, uten anførselstegn rundt.", `- Du er i skrivevinduet og kan også fylle inn mottakere og emne når Tor sier det («send til Christian», «emne: frikjøp i mars»,
  «kopi til Oskar»). Du får Tors kontakter: velg mottakeren derfra og svar med e-postadressen. Talegjenkjenningen hører ofte navn
  og adresser feil («Torets sparehjemmel» = tor@sparhell.no) – finn den kontakten som ligner mest i lyd og mening.
  Finnes ingen som passer, skriv navnet slik Tor sa det. Gjett aldri en adresse som ikke står i lista.
- Emne: sier Tor et emne, bruk det. Er emnet tomt og Tor ikke sa noe, lag et kort, saklig emne ut fra teksten.
- Svar BARE med JSON, uten forklaring og uten kodeblokk: {"til": [...] eller null, "kopi": [...] eller null, "emne": "..." eller null, "tekst": "..." eller null}.
  null = ikke endre feltet. En liste er HELE det nye feltet (ta med dem som står der fra før og skal bli). "tekst" er bare e-postteksten (uten Til:, Emne: eller signatur).`);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
    });
    const { data: eier } = await bruker.rpc("is_owner");
    if (eier !== true) return svar(403, { feil: "Bare for Tor" });
    const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
    if (!nokkel) return svar(500, { feil: "ANTHROPIC_API_KEY mangler" });

    const inn = await req.json().catch(() => ({}));
    const tale = String(inn.tale ?? "").trim().slice(0, 4000);
    if (!tale) return svar(400, { feil: "Ingen tale" });
    const modus = inn.modus === "endre" ? "endre" : "svar";
    const e = inn.epost ?? {};
    const deler: string[] = [`Modus: ${modus}`];
    if (inn.konto) deler.push(`Tor skriver fra: ${String(inn.konto).slice(0, 200)}`);
    if (e.emne || e.tekst) {
      deler.push(`E-posten Tor har åpen:
Fra: ${String(e.fra ?? "").slice(0, 300)}
Til: ${String(e.til ?? "").slice(0, 600)}
Dato: ${String(e.dato ?? "").slice(0, 100)}
Emne: ${String(e.emne ?? "").slice(0, 300)}

${String(e.tekst ?? "").slice(0, 12000)}`);
    }
    const felter = inn.felter && typeof inn.felter === "object" ? inn.felter : null;
    if (felter) {
      deler.push(`Feltene i skrivevinduet nå:
Til: ${String(felter.til ?? "").slice(0, 600)}
Kopi: ${String(felter.kopi ?? "").slice(0, 600)}
Emne: ${String(felter.emne ?? "").slice(0, 300)}`);
    }
    if (felter && Array.isArray(inn.kontakter) && inn.kontakter.length) {
      deler.push(`Tors kontakter (mest brukt først):\n${inn.kontakter.slice(0, 320).map((k: unknown) => String(k).slice(0, 160)).join("\n")}`);
    }
    // Hele utkastet må med: før ble alt etter 8000 tegn kuttet uten beskjed, og svaret erstattet hele teksten (kontroll 22.12.2026)
    const utkast = String(inn.utkast ?? "");
    if (modus === "endre" && utkast.length > 20000) return svar(400, { feil: "Utkastet er for langt til å endres med stemmen. Teksten står som før." });
    if (modus === "endre") deler.push(`Utkastet slik det står nå:\n${utkast}`);
    deler.push(`Det Tor sa: «${tale}»`);

    const r = await kiFetch("brev-stemme", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      signal: AbortSignal.timeout(90000),
      headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({
        model: MODELL,
        max_tokens: 8000,   // 1200 kuttet lange utkast midt i (kontroll 22.12.2026)
        system: felter ? SYSTEM_FELTER : SYSTEM,
        messages: [{ role: "user", content: deler.join("\n\n") }],
      }),
    });
    if (!r.ok) return svar(502, { feil: `Claude svarte ${r.status}`, detalj: (await r.text()).slice(0, 300) });
    const j = await r.json();
    const tekst = (j.content ?? []).filter((c: { type: string }) => c.type === "text").map((c: { text: string }) => c.text).join("").trim();
    if (!tekst) return svar(502, { feil: "Claude skrev ikke noe" });
    // Kuttet midt i: et halvt utkast skal aldri erstatte det Tor har skrevet
    if (j.stop_reason === "max_tokens") return svar(502, { feil: "Svaret ble for langt og ble kuttet. Teksten står som før. Prøv igjen." });
    if (felter) {
      const rå = tekst.replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "");
      try {
        const o = JSON.parse(rå.slice(rå.indexOf("{"), rå.lastIndexOf("}") + 1));
        const liste = (v: unknown) => Array.isArray(v) ? v.map((x) => String(x).trim()).filter(Boolean).slice(0, 20) : undefined;
        return svar(200, {
          tekst: typeof o.tekst === "string" && o.tekst.trim() ? o.tekst.trim() : null,
          til: liste(o.til), kopi: liste(o.kopi),
          emne: typeof o.emne === "string" && o.emne.trim() ? o.emne.trim() : undefined,
        });
      } catch {
        // Ødelagt JSON skal ikke havne som e-posttekst
        if (rå.startsWith("{") || rå.endsWith("}")) return svar(502, { feil: "Claude svarte med noe som ikke kunne leses. Prøv igjen." });
        // Ikke JSON: alt er e-postteksten
        return svar(200, { tekst });
      }
    }
    return svar(200, { tekst });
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
