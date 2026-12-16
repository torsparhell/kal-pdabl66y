// brev-stemme: stemmeknappen i Brev (Windows først, Tor 16.12.2026). Talen gjenkjennes på PC-en (NB-Whisper, gratis);
// hit kommer bare teksten Tor sa, sammen med e-posten han har åpen. Claude skriver svaret (modus «svar») eller
// endrer utkastet i skrivevinduet (modus «endre»). Svaret sendes ALDRI herfra – det lander i skrivevinduet, og Tor
// trykker Send selv. Nøkkelen ligger i hemmeligheten ANTHROPIC_API_KEY. Bare Tor (is_owner()).
// Inn: { modus: "svar"|"endre", tale, epost?: { fra, til, emne, dato, tekst }, utkast?, konto? }
// Ut:  { tekst }
import { createClient } from "npm:@supabase/supabase-js@2";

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
    if (modus === "endre") deler.push(`Utkastet slik det står nå:\n${String(inn.utkast ?? "").slice(0, 8000)}`);
    deler.push(`Det Tor sa: «${tale}»`);

    const r = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      signal: AbortSignal.timeout(45000),
      headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({
        model: MODELL,
        max_tokens: 1200,
        system: SYSTEM,
        messages: [{ role: "user", content: deler.join("\n\n") }],
      }),
    });
    if (!r.ok) return svar(502, { feil: `Claude svarte ${r.status}`, detalj: (await r.text()).slice(0, 300) });
    const j = await r.json();
    const tekst = (j.content ?? []).filter((c: { type: string }) => c.type === "text").map((c: { text: string }) => c.text).join("").trim();
    if (!tekst) return svar(502, { feil: "Claude skrev ikke noe" });
    return svar(200, { tekst });
  } catch (e) {
    return svar(500, { feil: String((e as Error)?.message ?? e).slice(0, 300) });
  }
});
