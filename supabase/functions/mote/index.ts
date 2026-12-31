// Edge-funksjonen «mote» i Supabase-prosjektet gjoreliste (verify_jwt = false – gjør egen innlogging).
// Kopi av det som er deployet. Endrer du den her, deploy på nytt med deploy_edge_function.
//
// Møte-appen (mote-ios) og Claude-kjøringene bruker den til:
//   POST /mote/last-opp  { filnavn, mime, base64, mote_id?, rolle?, kilde?, avsender?, mottatt?, tekst_md?, tolk? }
//        Lagrer originalen i bøtta «mote», henter ut teksten og legger dokumentet i kø (api: true = tolk med API-et).
//   POST /mote/tolk      { dokument_id, mote_id?, api? }  Uten api: legger dokumentet i kø (status «ny», tekst hentet ut) for
//        Claude-kjøringene på abonnementet. Med api: true leser Sonnet det med API-nøkkelen (koster credits).
//   POST /mote/forinn    { dokument_id, resultat, mote_id? }  Fører inn et ferdig tolket resultat (fra en Claude-kjøring).
//   POST /mote/spor      { sporsmal, mote_id?, sak_id?, tema? }  KI-svar med møtet, saken, historikken og Tors politikk som grunnlag.
//
// Innlogging: Tors Supabase-innlogging (is_owner()) eller x-mote-nokkel (vault «mote_nokkel», brukes av SQL-funksjonen
// public.mote_send). Claude-nøkkelen ligger i ANTHROPIC_API_KEY (betalt per bruk, små beløp).
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";
import { extractText, getDocumentProxy } from "npm:unpdf@0.12.1";
import mammoth from "npm:mammoth@1.12.3";
import { unzipSync, strFromU8 } from "npm:fflate@0.8.4";
import { Buffer } from "node:buffer";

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


const MODELL = "claude-sonnet-5-5";
const URL_ = Deno.env.get("SUPABASE_URL")!;
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-mote-nokkel",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

// deno-lint-ignore no-explicit-any
declare const EdgeRuntime: any;
const iBakgrunnen = (p: Promise<unknown>) => {
  try { EdgeRuntime.waitUntil(p); } catch { /* lokal kjøring */ }
};

// Kostnad per million tokens (USD), for å kunne vise hva «Claude følger med» koster
const PRIS: Record<string, [number, number]> = { "claude-haiku-5-5": [0.10, 0.50], "claude-sonnet-5-5": [2, 10] };
let forbruk = { usd: 0, inn: 0, ut: 0 };

// Klokkeslett i Europe/Oslo: +01:00 om vinteren, +02:00 om sommeren (feiljakt b37-01 – før sto det fast +01:00)
function osloForskyvning(s: string): string {
  const d = new Date(`${s.length <= 10 ? `${s.slice(0, 10)}T12:00:00` : s.slice(0, 19)}Z`);
  if (isNaN(d.getTime())) return "+01:00";
  try {
    const navn = new Intl.DateTimeFormat("en-US", { timeZone: "Europe/Oslo", timeZoneName: "longOffset" })
      .formatToParts(d).find((p) => p.type === "timeZoneName")?.value ?? "";
    const m = navn.match(/GMT([+-]\d{2}:\d{2})/);
    return m ? m[1] : "+01:00";
  } catch { return "+01:00"; }
}
// Dagens dato i Oslo (UTC-datoen er gårsdagens mellom 00 og 02 norsk tid)
/** Møtetida slik Tor ser den. Basen svarer i UTC, så Claude fikk «08:00» for et møte kl. 09, og heldagsmøter havnet på dagen før
 *  (sluttkontroll 22.12.2026). */
export function norskTid(s: unknown, heldag = false): string {
  const d = new Date(String(s ?? ""));
  if (!s || isNaN(d.getTime())) return "";
  const t = new Intl.DateTimeFormat("sv-SE", { timeZone: "Europe/Oslo", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" }).format(d);
  return heldag ? t.slice(0, 10) : t;
}
const osloIdag = () => new Intl.DateTimeFormat("sv-SE", { timeZone: "Europe/Oslo" }).format(new Date());

// Feiltekst til Tor etter feilregelen (13.12.2026): tjeneste, feilkode og om det hjelper å prøve igjen (gjennomgang 21.12.2026).
// Den tekniske teksten havner i loggen (feiljakt b37-05).
function norskFeil(e: unknown): string {
  const t = String((e as Error)?.message ?? e);
  console.error("mote-feil:", t);
  if ((e as Error)?.name === "TimeoutError" || (e as Error)?.name === "AbortError") return "Møter (mote): Claude svarte ikke i tide. Prøv igjen.";
  if (/ki_sperre/.test(t)) return "Møter (mote): KI-kvoten er brukt opp for nå (ki_sperre). Å prøve igjen hjelper ikke før om en time.";
  const k = t.match(/^Claude (\d{3})/);
  if (k) {
    const kode = Number(k[1]);
    if (kode === 429 || kode >= 500) return `Møter (mote): Claude svarte ${kode} (overbelastet). Prøv igjen om litt.`;
    return `Møter (mote): Claude svarte ${kode} og kunne ikke lese dette. Prøv igjen, eller legg inn dokumentet på nytt.`;
  }
  if (t.startsWith("Claude svarte uten verktøyet")) return "Møter (mote): Claude svarte ikke som ventet (uten verktøy). Prøv igjen.";
  if (/^(Fant ingen tekst|Fant ikke|Claude er ikke satt opp)/.test(t)) return t;
  return `Møter (mote): ${t.slice(0, 160)}`;
}

// `ms`: tidsgrense for kallet (feiljakt b37-03). Lang for tolking av store dokumenter, kortere for spørsmål.
async function claude(system: string, melding: string | unknown[], verktoy?: unknown, maks = 8000, modell = MODELL, ms = 240000): Promise<any> {
  const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
  if (!nokkel) throw new Error("Claude er ikke satt opp (ANTHROPIC_API_KEY mangler)");
  const body: Record<string, unknown> = {
    model: modell, max_tokens: maks, system,
    messages: [{ role: "user", content: melding }],
  };
  if (verktoy) {
    body.tools = [verktoy];
    // Sonnet 5.5 støtter ikke tvunget verktøyvalg; «auto» + systemprompten gir verktøykallet.
    body.tool_choice = { type: "auto" };
  }
  const r = await kiFetch("mote", "https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(ms),
  });
  const j = await r.json();
  if (!r.ok) throw new Error(`Claude ${r.status}: ${JSON.stringify(j).slice(0, 300)}`);
  const p = PRIS[modell] ?? [2, 10], u = j.usage ?? {};
  const inn = (u.input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0) * 1.25 + (u.cache_read_input_tokens ?? 0) * 0.1;
  forbruk = { usd: forbruk.usd + (inn * p[0] + (u.output_tokens ?? 0) * p[1]) / 1e6, inn: forbruk.inn + inn, ut: forbruk.ut + (u.output_tokens ?? 0) };
  if (verktoy) {
    const inn = j.content.find((c: { type: string }) => c.type === "tool_use")?.input;
    if (!inn) throw new Error("Claude svarte uten verktøyet");
    return inn;
  }
  return j.content.filter((c: { type: string }) => c.type === "text").map((c: { text: string }) => c.text).join("\n");
}

// ---------- Tekst fra filer ----------
async function tekstFraFil(bytes: Uint8Array, mime: string, filnavn: string): Promise<string> {
  const navn = filnavn.toLowerCase();
  if (mime.includes("pdf") || navn.endsWith(".pdf")) {
    const pdf = await getDocumentProxy(bytes);
    const { text } = await extractText(pdf, { mergePages: false });
    return (text as string[]).map((s, i) => `\n\n<!-- side ${i + 1} -->\n\n${s}`).join("").trim();
  }
  if (mime.includes("wordprocessingml") || navn.endsWith(".docx")) {
    const r = await mammoth.convertToHtml({ buffer: Buffer.from(bytes) });
    return htmlTilMarkdown(r.value);
  }
  if (mime.startsWith("text/") || navn.endsWith(".txt") || navn.endsWith(".md")) {
    return new TextDecoder().decode(bytes);
  }
  if (mime.includes("html") || navn.endsWith(".html") || navn.endsWith(".htm")) {
    return htmlTilMarkdown(new TextDecoder().decode(bytes));
  }
  // Excel og PowerPoint (de nye formatene er zip med XML inni) – feiljakt fg-mote-08
  if (mime.includes("spreadsheetml") || navn.endsWith(".xlsx")) return xlsxTekst(bytes);
  if (mime.includes("presentationml") || navn.endsWith(".pptx")) return pptxTekst(bytes);
  return "";
}

// ---------- Bilder: Claude skriver av teksten (bare ved tolking med API-et) ----------
async function tekstFraBilde(bytes: Uint8Array, mime: string, filnavn: string): Promise<string> {
  const navn = filnavn.toLowerCase();
  const type = mime.startsWith("image/") ? mime.split(";")[0]
    : navn.endsWith(".png") ? "image/png" : /\.jpe?g$/.test(navn) ? "image/jpeg" : navn.endsWith(".gif") ? "image/gif" : navn.endsWith(".webp") ? "image/webp" : "";
  if (!["image/png", "image/jpeg", "image/gif", "image/webp"].includes(type) || bytes.length > 5 * 1024 * 1024) return "";
  return await claude("Skriv av all teksten i bildet, ordrett, som markdown (overskrifter, lister og tabeller som i bildet). Svar bare med teksten. Er det ingen tekst i bildet, svar med et tomt svar.",
    [{ type: "image", source: { type: "base64", media_type: type, data: Buffer.from(bytes).toString("base64") } }, { type: "text", text: `Bildet heter ${filnavn}.` }],
    undefined, 8000, "claude-haiku-5-5", 120000);
}

// ---------- Excel (.xlsx) og PowerPoint (.pptx) ----------
const xmlTegn = (t: string) => t.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'")
  .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n))).replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
  .replace(/&amp;/g, "&");
// All tekst i <t>-elementene (også <a:t> i PowerPoint) innenfor en bit XML
const tTekst = (xml: string) => [...xml.matchAll(/<(?:a:)?t(?:\s[^>]*)?>([\s\S]*?)<\/(?:a:)?t>/g)].map((m) => xmlTegn(m[1])).join("");
const filNr = (f: string) => Number(f.match(/(\d+)\.xml$/)?.[1] ?? 0);

function xlsxTekst(bytes: Uint8Array): string {
  const z = unzipSync(bytes);
  const les = (f: string) => (z[f] ? strFromU8(z[f]) : "");
  const delte = [...les("xl/sharedStrings.xml").matchAll(/<si>([\s\S]*?)<\/si>/g)].map((m) => tTekst(m[1]));
  // Arknavn i riktig rekkefølge, koblet til filene via workbook.xml.rels
  const rels = new Map([...les("xl/_rels/workbook.xml.rels").matchAll(/<Relationship\b[^>]*>/g)].map((m) => [
    m[0].match(/\bId="([^"]+)"/)?.[1] ?? "", (m[0].match(/\bTarget="([^"]+)"/)?.[1] ?? "").replace(/^\/?(xl\/)?/, "xl/"),
  ]));
  let ark = [...les("xl/workbook.xml").matchAll(/<sheet\b[^>]*>/g)].map((m) => ({
    navn: xmlTegn(m[0].match(/\bname="([^"]*)"/)?.[1] ?? "Ark"), fil: rels.get(m[0].match(/\br:id="([^"]+)"/)?.[1] ?? "") ?? "",
  })).filter((a) => z[a.fil]);
  if (!ark.length) {
    ark = Object.keys(z).filter((f) => /^xl\/worksheets\/sheet\d+\.xml$/.test(f)).sort((a, b) => filNr(a) - filNr(b))
      .map((f, i) => ({ navn: `Ark ${i + 1}`, fil: f }));
  }
  const ut: string[] = [];
  for (const a of ark) {
    const rader: string[] = [];
    for (const r of les(a.fil).matchAll(/<row\b[^>]*>([\s\S]*?)<\/row>/g)) {
      const celler: string[] = [];
      for (const c of r[1].matchAll(/<c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
        const type = c[1].match(/\bt="([^"]+)"/)?.[1], inni = c[2] ?? "";
        const v = inni.match(/<v>([\s\S]*?)<\/v>/)?.[1];
        const verdi = type === "s" ? (delte[Number(v)] ?? "") : type === "inlineStr" ? tTekst(inni) : xmlTegn(v ?? "");
        celler.push(verdi.replace(/\s+/g, " ").trim());
      }
      while (celler.length && !celler[celler.length - 1]) celler.pop();
      if (celler.some(Boolean)) rader.push(celler.join(" | "));
    }
    if (rader.length) ut.push(`## ${a.navn}\n\n${rader.join("\n")}`);
  }
  return ut.join("\n\n").trim();
}

function pptxTekst(bytes: Uint8Array): string {
  const z = unzipSync(bytes);
  const avsnitt = (xml: string) => [...xml.matchAll(/<a:p\b[^>]*>([\s\S]*?)<\/a:p>/g)].map((m) => tTekst(m[1]).trim()).filter(Boolean);
  const lysbilder = Object.keys(z).filter((f) => /^ppt\/slides\/slide\d+\.xml$/.test(f)).sort((a, b) => filNr(a) - filNr(b));
  return lysbilder.map((f, i) => {
    const tekst = avsnitt(strFromU8(z[f]));
    const notat = z[`ppt/notesSlides/notesSlide${filNr(f)}.xml`];
    // Notatsidene har lysbildenummeret som eget felt – ta bare med linjer som ikke bare er et tall
    const notater = notat ? avsnitt(strFromU8(notat)).filter((l) => !/^\d+$/.test(l)) : [];
    return `## Lysbilde ${i + 1}\n\n${tekst.join("\n")}` + (notater.length ? `\n\nNotater: ${notater.join("\n")}` : "");
  }).join("\n\n").trim();
}

function htmlTilMarkdown(h: string): string {
  return h
    .replace(/<h1[^>]*>/g, "\n\n# ").replace(/<h2[^>]*>/g, "\n\n## ").replace(/<h3[^>]*>/g, "\n\n### ")
    .replace(/<\/h[1-6]>/g, "\n\n")
    .replace(/<(strong|b)>/g, "**").replace(/<\/(strong|b)>/g, "**")
    .replace(/<(em|i)>/g, "*").replace(/<\/(em|i)>/g, "*")
    .replace(/<li[^>]*>/g, "\n- ").replace(/<\/li>/g, "")
    .replace(/<\/(ul|ol|table)>/g, "\n\n").replace(/<(p|div|tr|ul|ol|table)[\s>]/g, "\n\n$&")
    .replace(/<\/(p|div|tr)>/g, "\n\n").replace(/<br\s*\/?>/g, "\n")
    .replace(/<\/t[dh]>/g, "  ").replace(/<[^>]+>/g, "")
    .replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, " ")
    .replace(/\*\*\s*\*\*/g, "").replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
}

const norm = (s: string) => s.toLowerCase().replace(/[*#_>\-–—:.,()«»"]/g, " ").replace(/\s+/g, " ").trim();

/** Finner der en sak starter i teksten ut fra de første ordene Claude oppga. */
function finnStart(tekst: string, start: string, fra: number): number {
  if (!start) return -1;
  const ord = norm(start).split(" ").filter(Boolean).slice(0, 8);
  // bygg et regex som tåler formatering mellom ordene
  for (let n = ord.length; n >= Math.min(3, ord.length); n--) {
    const re = new RegExp(ord.slice(0, n).map((o) => o.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("[^\\p{L}\\p{N}]+"), "iu");
    const del = tekst.slice(fra);
    const m = del.match(re);
    if (m && m.index !== undefined) {
      // gå tilbake til starten av linja
      const abs = fra + m.index;
      const linje = tekst.lastIndexOf("\n", abs);
      return linje < fra ? abs : linje + 1;
    }
  }
  return -1;
}

// ---------- Tolking av sakspapirer ----------
const TOLK_SYSTEM = `Du er sekretæren til Tor Sparhell. ${P("mote_rolle")}Han får sakspapirer til møter og vil ha dem lettleste på mobilen.
Du får teksten i et dokument som er sendt i forbindelse med et møte (innkalling, saksliste, sakspapirer, tilleggspapirer, endringer eller protokoll),
og lista over møtene og sakene som allerede finnes. Svar bare med verktøyet «dokument».
Regler:
- Finn hvilket møte dokumentet hører til. Bruk et eksisterende møte når organ og dato passer (også når dokumentet er ettersendt eller er protokollen).
  Ellers: lag nytt møte med tittel (kort, f.eks. «Styremøte 9-2026» eller «Regionråd Oslo»), organ${P("mote_organer")}, nummer, start (ÅÅÅÅ-MM-DDTHH:MM, norsk tid) og sted.
- rolle: innkalling | saksliste | sakspapir | vedlegg | tillegg | endring | protokoll | annet.
- saker: én per sak i dokumentet, i rekkefølge. nr nøyaktig som det står (f.eks. «84/26» eller «26/03»). tittel uten nummer.
  start_tekst: de første 6–10 ordene der saken begynner i selve saksframstillingen (ikke i innholdsfortegnelsen/sakslista øverst), ordrett.
  type: vedtak (skal fattes vedtak), orientering, diskusjon, valg, eventuelt eller annet.
  forslag: forslag til vedtak/innstilling ordrett hvis det står. vedtak: bare hvis dokumentet er en protokoll og vedtaket står der, ordrett.
  utfall: bare for protokoll/referat: 1–2 korte setninger om hva som skjedde med saken i møtet (hva som ble bestemt, hvem som fikk ansvar, eller «Orientering tatt til etterretning»).
  sammendrag: 1–3 korte setninger på norsk om hva saken gjelder og hva Tor må ta stilling til. Ikke gjenta tittelen.
  endring: «ny» hvis saken ikke finnes i møtet fra før, «uendret» hvis den finnes og dokumentet ikke tilfører noe, «tillegg» hvis dokumentet gir mer
  informasjon om en eksisterende sak, «endret» hvis saksliste/forslag er endret, «trukket» hvis saken er trukket/utsatt. endring_tekst: hva som er nytt, kort.
  eksisterende_sak_id: id-en hvis saken finnes fra før.
- videre: når dokumentet sier at saken er utsatt, ikke ferdigbehandlet eller skal behandles (på nytt) i et senere møte, oppgi det møtet:
  dato (ÅÅÅÅ-MM-DD, første dag), organ (samme form som over; utelat hvis det er samme organ) og tittel. Saken blir da også lagt inn i det møtet,
  koblet til saken her, så dokumentene og historikken vises begge steder. Ikke bruk vedtak for slike saker; skriv det i utfall.
  Kommer et dokument etter møtet om en sak som er utsatt til et senere møte, hører det til det senere møtet (saken finnes der).
- Er dokumentet bare et vedlegg til én sak, legg det som én sak med samme nr/tittel og endring «tillegg».
- mote.tidsplan: hvis dokumentet har et program eller en dagsorden med klokkeslett: ett punkt per klokkeslett, i rekkefølge, med tid (ÅÅÅÅ-MM-DDTHH:MM, norsk tid,
  riktig dag for flerdagersmøter), tekst (kort), type (sak, pause, maltid for lunsj/middag/frokost, slutt for «slutt dag 1» o.l.) og saker (nr på sakene i sakslista punktet gjelder).
  Ingen klokkeslett i dokumentet: la tidsplan være tom.
- dokument_sammendrag: 1–2 setninger om hva dokumentet er.
- Ikke finn på noe. Står det ikke, la feltet være tomt.`;

const TOLK_VERKTOY = {
  name: "dokument",
  description: "Strukturen i dokumentet.",
  input_schema: {
    type: "object",
    properties: {
      mote: {
        type: "object",
        properties: {
          eksisterende_id: { type: "string" },
          tittel: { type: "string" }, organ: { type: "string" }, nummer: { type: "string" },
          start: { type: "string", description: "ÅÅÅÅ-MM-DDTHH:MM (norsk tid) når dokumentet har klokkeslett for møtet, ellers bare ÅÅÅÅ-MM-DD" },
          slutt: { type: "string" }, sted: { type: "string" },
          avholdt: { type: "boolean", description: "true når dokumentet viser at møtet er holdt (protokoll)" },
          tidsplan: { type: "array", description: "Programmet med klokkeslett, hvis dokumentet har det", items: { type: "object", properties: {
            tid: { type: "string" }, tekst: { type: "string" }, type: { type: "string", enum: ["sak", "pause", "maltid", "slutt"] },
            saker: { type: "array", items: { type: "string" } } }, required: ["tid", "tekst"] } },
        },
      },
      rolle: { type: "string", enum: ["innkalling", "saksliste", "sakspapir", "vedlegg", "tillegg", "endring", "protokoll", "annet"] },
      dokument_sammendrag: { type: "string" },
      saker: {
        type: "array",
        items: {
          type: "object",
          properties: {
            nr: { type: "string" }, tittel: { type: "string" }, start_tekst: { type: "string" },
            type: { type: "string", enum: ["vedtak", "orientering", "diskusjon", "valg", "eventuelt", "annet"] },
            forslag: { type: "string" }, vedtak: { type: "string" }, utfall: { type: "string" }, sammendrag: { type: "string" },
            endring: { type: "string", enum: ["ny", "uendret", "tillegg", "endret", "trukket"] },
            endring_tekst: { type: "string" }, eksisterende_sak_id: { type: "string" },
            videre: { type: "object", description: "Møtet saken er utsatt/sendt videre til", properties: {
              dato: { type: "string" }, organ: { type: "string" }, tittel: { type: "string" } } },
          },
          required: ["tittel", "endring"],
        },
      },
    },
    required: ["mote", "rolle", "saker"],
  },
};

async function tolk(db: SupabaseClient, dokumentId: string, moteId?: string) {
  const { data: dok } = await db.from("mote_dokumenter").select("*").eq("id", dokumentId).single();
  if (!dok) throw new Error("Fant ikke dokumentet");
  await db.from("mote_dokumenter").update({ status: "behandles", feil: null }).eq("id", dokumentId);
  try {
    let tekst: string = dok.tekst_md ?? "";
    if (!tekst && dok.sti) {
      const { data: fil, error } = await db.storage.from("mote").download(dok.sti);
      if (error) throw error;
      const bytes = new Uint8Array(await fil.arrayBuffer());
      tekst = await tekstFraFil(bytes, dok.mime ?? "", dok.filnavn);
      // Bilde (skannet ark, foto av papir): Claude skriver av teksten. Bare her, der Tor allerede har bedt om tolking med API-et
      // (koster litt), og bare for formatene og størrelsen API-et tar imot (feiljakt fg-mote-08).
      if (!tekst) tekst = await tekstFraBilde(bytes, dok.mime ?? "", dok.filnavn);
      await db.from("mote_dokumenter").update({ tekst_md: tekst }).eq("id", dokumentId);
    }
    if (tekst.replace(/\s/g, "").length < 40) throw new Error("Fant ingen tekst i dokumentet (skannet PDF eller bilde?)");

    // Kandidatmøter: fra 45 dager før dokumentet kom til 180 dager etter
    const mott = new Date(dok.mottatt ?? Date.now()).getTime();
    const fra = new Date(mott - 45 * 864e5).toISOString();
    const til = new Date(mott + 180 * 864e5).toISOString();
    let q = db.from("mote_moter").select("id,tittel,organ,nummer,start,heldag,sted,status").order("start", { ascending: true });
    q = moteId ? q.eq("id", moteId) : q.or(`and(start.gte.${fra},start.lte.${til}),start.is.null`);
    const { data: moter } = await q.limit(60);
    const ids = (moter ?? []).map((m) => m.id);
    const { data: saker } = ids.length
      ? await db.from("mote_saker").select("id,mote_id,nr,tittel,forslag").in("mote_id", ids).order("rekkefolge")
      : { data: [] };
    const oversikt = (moter ?? []).map((m) =>
      `- møte ${m.id}: ${m.tittel} | ${m.organ} | ${norskTid(m.start, m.heldag) || "ukjent dato"} | ${m.sted ?? ""}\n` +
      (saker ?? []).filter((s) => s.mote_id === m.id).map((s) => `    · sak ${s.id}: ${s.nr ?? ""} ${s.tittel}`).join("\n")
    ).join("\n");

    const melding = `${moteId ? "Dokumentet hører til møtet under (bruk det).\n" : ""}Møter som finnes:\n${oversikt || "(ingen)"}

Dokument: ${dok.filnavn}
Fra: ${dok.avsender ?? ""}  Mottatt: ${dok.mottatt}
${dok.kontekst ? `E-posten dokumentet kom med:\n${String(dok.kontekst).slice(0, 4000)}\n` : ""}Tekst:
${tekst.slice(0, 120000)}`;
    const r = await claude(TOLK_SYSTEM, melding, TOLK_VERKTOY, 12000);
    await forInn(db, dok, tekst, r, moteId);
  } catch (e) {
    await db.from("mote_dokumenter").update({ status: "feilet", feil: norskFeil(e) }).eq("id", dokumentId);
    throw e;
  }
}

// Saken i møtet som en sak i dokumentet gjelder. Id-en fra Claude går foran alt: før vant den første i lista som passet på nummer
// ELLER tittel, så vedtaket kunne havne på feil sak når sakslista var skrevet med egne numre (ko-mote-17).
// deno-lint-ignore no-explicit-any
function finnEksisterende(finnes: any[], s: any): any {
  const medId = s.eksisterende_sak_id && finnes.find((f) => f.id === s.eksisterende_sak_id);
  if (medId) return medId;
  const t = norm(s.tittel ?? "");
  const sammeNr = s.nr ? finnes.filter((f) => f.nr && norm(f.nr) === norm(s.nr)) : [];
  const sammeTittel = t ? finnes.filter((f) => norm(f.tittel) === t) : [];
  const begge = sammeNr.find((f) => sammeTittel.includes(f));
  if (begge) return begge;
  if (sammeTittel.length === 1) return sammeTittel[0];
  // «84/26» er organets eget nummer og entydig. «3» er bare plassen i lista: da må titlene ha et ord felles.
  const ord = new Set(t.split(" ").filter((o) => o.length >= 4));
  return sammeNr.find((f) => String(s.nr).includes("/") || norm(f.tittel).split(" ").some((o: string) => ord.has(o)));
}

// deno-lint-ignore no-explicit-any
async function forInn(db: SupabaseClient, dok: any, tekst: string, r: any, moteId?: string) {
  // 1. Møtet
  let mid = moteId || r.mote?.eksisterende_id || "", ikkeHoldt = false;
  // deno-lint-ignore no-explicit-any
  let fantes: any = null;
  const styrer = ["innkalling", "saksliste", "endring"].includes(r.rolle);
  if (mid) {
    const { data } = await db.from("mote_moter").select("id,start,sted,tidsplan").eq("id", mid).maybeSingle();
    if (!data) mid = "";
    fantes = data;
    // Protokollen fra forrige møte ligger ofte ved som sakspapir til det neste (den skal godkjennes der). Da skal ikke et
    // møte som ikke har vært ennå, bli stående som avholdt og forsvinne fra de kommende (kontroll 2026-12-22-ko-mote-9).
    ikkeHoldt = !!data?.start && new Date(data.start).getTime() > Date.now();
  }
  const m = r.mote ?? {};
  // Protokoll på et møte som ikke har vært: det er protokollen fra forrige møte. Sakene, vedtakene og programmet i den gjelder
  // ikke dette møtet – før kunne vedtaket i «Økonomi» sist bli stående på «Økonomi» neste gang (ko-mote-17). Dokumentet beholdes.
  const gammelProtokoll = ikkeHoldt && (r.rolle === "protokoll" || dok.rolle === "protokoll");
  const tid = (s?: string) => (s && /^\d{4}-\d{2}-\d{2}/.test(s) ? new Date(s.length <= 10 ? `${s}T12:00:00${osloForskyvning(s)}` : (/[zZ]|[+-]\d\d:?\d\d$/.test(s) ? s : `${s}${osloForskyvning(s)}`)).toISOString() : null);
  if (!mid) {
    const { data, error } = await db.from("mote_moter").insert({
      tittel: m.tittel || dok.filnavn, organ: m.organ ?? "", nummer: m.nummer || null,
      start: tid(m.start), slutt: tid(m.slutt), sted: m.sted || null, kilde: dok.kilde,
      status: m.avholdt ? "avholdt" : "kommende",
      // Bare dato i dokumentet = heldagsmøte (lagres kl. 12:00, vises uten klokkeslett). Feiljakt b29-10.
      heldag: typeof m.start === "string" && /^\d{4}-\d{2}-\d{2}$/.test(m.start.trim()),
    }).select("id").single();
    if (error) throw error;
    mid = data.id;
  } else {
    const opp: Record<string, unknown> = {};
    if ((m.avholdt || r.rolle === "protokoll") && !ikkeHoldt) opp.status = "avholdt";
    // Sted og program kan Tor ha rettet selv: de skrives bare over av innkalling, saksliste eller endring (ko-mote-18)
    if (m.sted && !gammelProtokoll && (styrer || !fantes?.sted)) opp.sted = m.sted;
    if (Object.keys(opp).length) await db.from("mote_moter").update(opp).eq("id", mid);
  }
  // Programmet med klokkeslett (tidsplan)
  const harPlan = Array.isArray(fantes?.tidsplan) && fantes.tidsplan.length > 0;
  if (Array.isArray(m.tidsplan) && m.tidsplan.length && !gammelProtokoll && (styrer || !harPlan)) {
    // deno-lint-ignore no-explicit-any
    const plan = m.tidsplan.map((p: any) => ({ tid: tid(p.tid), tekst: p.tekst, type: p.type ?? "sak", saker: p.saker ?? [] })).filter((p: any) => p.tid);
    if (plan.length) await db.from("mote_moter").update({ tidsplan: plan }).eq("id", mid);
  }

  // 2. Sakene – skjær ut teksten for hver sak
  const saker = (gammelProtokoll ? [] : r.saker ?? []) as any[];
  const starter: number[] = [];
  let pos = 0;
  for (const s of saker) {
    const i = finnStart(tekst, s.start_tekst ?? `${s.nr ?? ""} ${s.tittel ?? ""}`, pos);
    starter.push(i);
    if (i >= 0) pos = i + 10;
  }
  const { data: finnes } = await db.from("mote_saker").select("*").eq("mote_id", mid).order("rekkefolge");
  let maksRekke = Math.max(0, ...(finnes ?? []).map((s) => s.rekkefolge));
  const idag = osloIdag();

  for (let k = 0; k < saker.length; k++) {
    const s = saker[k];
    let neste = -1;
    for (let j = k + 1; j < saker.length; j++) if (starter[j] > starter[k]) { neste = starter[j]; break; }
    let slutt = neste > 0 ? neste : tekst.length;
    if (starter[k] >= 0) {
      // Vern mot at en sak tar med seg neste sak når den ikke ble funnet: stopp ved neste linje som starter med «Sak NN/NN».
      const m = tekst.slice(starter[k] + 12, slutt).match(/(^|\n)[ \t>*#-]*Sak\s+\d{1,3}\s*\/\s*\d{2}\b/i);
      if (m && m.index !== undefined) slutt = starter[k] + 12 + m.index;
    }
    const utdrag = starter[k] >= 0 ? tekst.slice(starter[k], slutt).trim() : "";
    const eks = finnEksisterende(finnes ?? [], s);
    if (!eks) {
      maksRekke += 1;
      const { data: ny } = await db.from("mote_saker").insert({
        mote_id: mid, nr: s.nr || null, tittel: s.tittel, type: s.type ?? "annet", rekkefolge: maksRekke,
        tekst_md: utdrag, forslag: s.forslag || null, vedtak: ikkeHoldt ? null : s.vedtak || null, utfall: ikkeHoldt ? null : s.utfall || null, sammendrag: s.sammendrag || null,
        status: (finnes ?? []).length && r.rolle !== "protokoll" ? "ny" : "aktiv",
        endringer: (finnes ?? []).length ? [{ dato: idag, hva: `Ny sak i «${dok.filnavn}»`, dokument_id: dok.id }] : [],
      }).select("id").single();
      if (ny && s.videre?.dato) await sendVidere(db, mid, ny.id, s, idag);
      continue;
    }
    const opp: Record<string, unknown> = {};
    const endr = [...(eks.endringer ?? [])];
    if (s.vedtak && !ikkeHoldt) opp.vedtak = s.vedtak;   // et møte som ikke har vært, har ingen vedtak
    if (s.utfall && !ikkeHoldt) opp.utfall = s.utfall;
    if (s.forslag && !eks.forslag) opp.forslag = s.forslag;
    if (s.sammendrag && !eks.sammendrag) opp.sammendrag = s.sammendrag;
    if (!eks.tekst_md && utdrag) opp.tekst_md = utdrag;
    if (["tillegg", "endret", "trukket"].includes(s.endring) && r.rolle !== "protokoll") {
      if (utdrag && eks.tekst_md && !eks.tekst_md.includes(utdrag.slice(0, 200))) {
        opp.tekst_md = `${eks.tekst_md}\n\n---\n\n### ${s.endring === "endret" ? "Endret" : "Tillegg"} ${idag} – ${dok.filnavn}\n\n${utdrag}`;
      }
      if (s.endring === "endret" && s.forslag && s.forslag !== eks.forslag) opp.forslag = s.forslag;
      // En sak som er strøket, kommer ikke tilbake bare fordi det kommer et tillegg til den
      opp.status = s.endring === "trukket" || (s.endring === "tillegg" && eks.status === "trukket") ? "trukket" : "endret";
      opp.lest = false;
      endr.push({ dato: idag, hva: s.endring_tekst || `${s.endring} i «${dok.filnavn}»`, dokument_id: dok.id });
      opp.endringer = endr;
    }
    if (Object.keys(opp).length) await db.from("mote_saker").update(opp).eq("id", eks.id);
    if (s.videre?.dato) await sendVidere(db, mid, eks.id, s, idag);
  }

  // 3. Dokumentet
  const sakId = saker.length === 1 && r.rolle !== "protokoll"
    ? (await db.from("mote_saker").select("id").eq("mote_id", mid).eq("tittel", saker[0].tittel).maybeSingle()).data?.id ?? null
    : null;
  await db.from("mote_dokumenter").update({
    mote_id: mid, sak_id: sakId, rolle: dok.rolle !== "sakspapir" && dok.rolle !== "annet" ? dok.rolle : r.rolle,
    sammendrag: r.dokument_sammendrag || null, status: "ferdig", feil: null,
  }).eq("id", dok.id);
}

// ---------- Utsatte saker: legg saken inn i møtet den er sendt videre til (Tor 3.12.2026) ----------
// deno-lint-ignore no-explicit-any
async function sendVidere(db: SupabaseClient, fraMote: string, fraSak: string, s: any, idag: string) {
  if (!/^\d{4}-\d{2}-\d{2}/.test(s.videre.dato)) return;
  const { data: kilde } = await db.from("mote_moter").select("organ,tittel").eq("id", fraMote).single();
  const organ = s.videre.organ || kilde?.organ || "";
  const dato = s.videre.dato.slice(0, 10);
  const dag = new Date(`${dato}T12:00:00${osloForskyvning(dato)}`);
  const fra = new Date(dag.getTime() - 3 * 864e5).toISOString(), til = new Date(dag.getTime() + 3 * 864e5).toISOString();
  let { data: m } = await db.from("mote_moter").select("id").eq("organ", organ).neq("id", fraMote).gte("start", fra).lte("start", til).limit(1).maybeSingle();
  if (!m) {
    const tittel = s.videre.tittel || `${organ.split(",")[0]} ${dag.toLocaleDateString("nb-NO", { day: "numeric", month: "long", year: "numeric", timeZone: "Europe/Oslo" })}`;
    m = (await db.from("mote_moter").insert({ tittel, organ, start: `${dato}T12:00:00${osloForskyvning(dato)}`, heldag: true, status: "kommende" }).select("id").single()).data;
  }
  if (!m) return;
  const { data: har } = await db.from("mote_saker").select("id,fra_sak").eq("mote_id", m.id);
  const lik = (har ?? []).find((x) => x.fra_sak === fraSak);
  if (lik) return;
  const { data: alle } = await db.from("mote_saker").select("id,nr,tittel,fra_sak,rekkefolge,mitt_standpunkt,mine_notater").eq("mote_id", m.id);
  const samme = (alle ?? []).find((x) => !x.fra_sak && ((s.nr && x.nr && norm(x.nr) === norm(s.nr)) || norm(x.tittel) === norm(s.tittel ?? "")));
  // Standpunktet og notatene følger saken til det nye møtet (feiljakt fl-mote-01, 22.12.2026).
  // Bare tomme felt fylles – det Tor alt har skrevet på den nye saken, røres aldri.
  const { data: gammel } = await db.from("mote_saker").select("mitt_standpunkt,mine_notater").eq("id", fraSak).maybeSingle();
  const medStandpunkt = (gammel?.mitt_standpunkt ?? "").trim() ? gammel!.mitt_standpunkt : null;
  const medNotater = (gammel?.mine_notater ?? "").trim() ? `Fra ${kilde?.tittel ?? "forrige møte"}:\n\n${gammel!.mine_notater}` : null;
  if (samme) {
    const opp: Record<string, unknown> = { fra_sak: fraSak };
    if (medStandpunkt && !(samme.mitt_standpunkt ?? "").trim()) opp.mitt_standpunkt = medStandpunkt;
    if (medNotater && !(samme.mine_notater ?? "").trim()) opp.mine_notater = medNotater;
    await db.from("mote_saker").update(opp).eq("id", samme.id);
    return;
  }
  await db.from("mote_saker").insert({
    ...(medStandpunkt ? { mitt_standpunkt: medStandpunkt } : {}), ...(medNotater ? { mine_notater: medNotater } : {}),
    mote_id: m.id, nr: s.nr || null, tittel: s.tittel, type: s.type ?? "vedtak",
    rekkefolge: Math.max(0, ...(alle ?? []).map((x) => x.rekkefolge ?? 0)) + 1, tekst_md: "",
    sammendrag: `Utsatt fra ${kilde?.tittel ?? "et tidligere møte"}.${s.utfall ? " " + s.utfall : ""}`,
    status: "ny", fra_sak: fraSak, endringer: [{ dato: idag, hva: `Utsatt fra ${kilde?.tittel ?? "et tidligere møte"}` }],
  });
}

// ---------- Oppsummering av et møte ----------
const OPPSUM_VERKTOY = {
  name: "oppsummering",
  description: "Sammendrag av møtet og hver sak.",
  input_schema: {
    type: "object",
    properties: {
      mote_sammendrag: { type: "string", description: "2–4 setninger: hva møtet handlet om og de viktigste vedtakene/sakene å ta stilling til" },
      saker: {
        type: "array",
        items: {
          type: "object",
          properties: {
            id: { type: "string" },
            sammendrag: { type: "string", description: "1–3 korte setninger: hva saken gjelder og hva som ble/skal vedtas" },
            type: { type: "string", enum: ["vedtak", "orientering", "diskusjon", "valg", "eventuelt", "annet"] },
          },
          required: ["id", "sammendrag"],
        },
      },
    },
    required: ["mote_sammendrag", "saker"],
  },
};

async function oppsummer(db: SupabaseClient, moteId: string) {
  const { data: m } = await db.from("mote_moter").select("*").eq("id", moteId).single();
  const { data: ss } = await db.from("mote_saker").select("id,nr,tittel,type,forslag,vedtak,tekst_md,sammendrag").eq("mote_id", moteId).order("rekkefolge");
  if (!m || !ss?.length) return;
  const melding = `Møte: ${m.tittel} (${m.organ}) ${norskTid(m.start, m.heldag)} – status ${m.status}\n\n` + ss.map((s) =>
    `SAK id=${s.id}: ${s.nr ?? ""} ${s.tittel}\nForslag: ${s.forslag ?? "–"}\nVedtak: ${s.vedtak ?? "–"}\nFra før: ${s.sammendrag ?? "–"}\n${(s.tekst_md ?? "").slice(0, 4000)}`).join("\n\n---\n\n");
  const r = await claude(`Du er sekretæren til Tor Sparhell. Lag korte, presise sammendrag på norsk av møtet og hver sak, for mobilskjerm. Svar bare med verktøyet «oppsummering».
Skriv i fortid når møtet er avholdt (hva ble vedtatt), ellers hva Tor skal ta stilling til. Ikke gjenta tittelen. Ikke finn på noe.
Sett type: vedtak (det fattes/ble fattet et realt vedtak), orientering, diskusjon, valg, eventuelt eller annet.`, melding, OPPSUM_VERKTOY, 8000);
  await db.from("mote_moter").update({ sammendrag: r.mote_sammendrag }).eq("id", moteId);
  // Har saken verken papirer, forslag eller vedtak (sakslista Tor skrev selv), er sammendraget det han skrev. Det og typen
  // beholdes – Claude hadde bare tittelen å gå etter og diktet et nytt (ko-mote-19).
  const utenGrunnlag = new Set(ss.filter((s) => !(s.tekst_md ?? "").trim() && !(s.forslag ?? "").trim() && !(s.vedtak ?? "").trim()).map((s) => s.id));
  for (const s of r.saker ?? []) {
    if (utenGrunnlag.has(s.id) || !String(s.sammendrag ?? "").trim()) continue;
    const opp: Record<string, unknown> = { sammendrag: s.sammendrag };
    if (s.type) opp.type = s.type;
    await db.from("mote_saker").update(opp).eq("id", s.id).eq("mote_id", moteId);
  }
}

// ---------- Spørsmål til KI ----------
const SPOR_SYSTEM = `Du er sekretæren og rådgiveren til Tor Sparhell${P("mote_rolle_kort")}.
Du hjelper ham å forberede seg til møter: lese lange sakspapirer, se hva som er nytt, finne ut hva som er vedtatt før, og komme fram til et standpunkt.
Svar på norsk, kort og konkret, tilpasset mobilskjerm (korte avsnitt, punktlister ved behov). Bygg på grunnlaget under.
Vis til organisasjon, møte, dato og saksnummer når du bruker historikken (f.eks. «FU i foreningen 12.11.2026, sak 89/26»). Står det ikke i grunnlaget, si det – ikke gjett.
${P("vakt_organisasjoner", "Tor er med i flere organisasjoner. ")}Møtet og saken han ser på hører til én organisasjon, og hver tidligere sak i grunnlaget er merket med organisasjonen den kommer fra.
- «Vi», «organisasjonen» og «vedtatt før» betyr organisasjonen møtet hører til. Bare sakene under «SAMME ORGANISASJON» er denne organisasjonens egne vedtak.
- Det en annen organisasjon har sagt eller vedtatt («ANDRE ORGANISASJONER»), er ikke denne organisasjonens vedtak og binder den ikke. Bruk det bare som bakgrunn eller innspill, og si alltid hvilken organisasjon det kommer fra (f.eks. «fra SV», «fra foreningen»).
- Fakta (tall, datoer, hendelser) gjelder uansett hvor de står, og kan brukes på tvers – si likevel hvor de kommer fra.
Når Tor ber om hjelp til å ta stilling: gi de viktigste argumentene for og mot, hva det koster, om det henger sammen med tidligere vedtak,
hva han bør spørre om i møtet, og et forslag til standpunkt han kan være uenig i. Beslutningen er hans.
Står «TORS POLITIKK» i grunnlaget, er det hans egen linje og de artiklene han har lest (Politikk i Møter-appen). Bruk den: si hvordan saken
passer eller skurrer med linja hans, og skill strengt mellom det Tor mener og det forfatterne mener. Nevn egeninteresser som er notert.`;

// Samme inndeling som Organkategori i appene (mote-ios/Mote/Models.swift). «Annet» sammenlignes på selve organnavnet.
function organKat(organ?: string | null): string {
  const o = String(organ ?? "").toLowerCase();
  const ord = new Set(o.split(/[^\p{L}\p{N}]+/u));
  if (ord.has("sv")) return "SV";
  if (ord.has("lo")) return "LO";
  if (o.includes("nlf") || o.includes("osloforeningen") || o.includes("forbundet")) return "NLF og Osloforeningen";
  return "Annet";
}
function sammeOrganisasjon(a?: string | null, b?: string | null): boolean {
  const ka = organKat(a), kb = organKat(b);
  if (ka !== kb) return false;
  return ka !== "Annet" || String(a ?? "").split(",")[0].trim().toLowerCase() === String(b ?? "").split(",")[0].trim().toLowerCase();
}

const STOPP = new Set("og i på av for til med som det den de er var har en et om at ikke kan skal vi hva hvordan hvem når hvor sist vedtok vedtak sak saker møte møtet møter oss jeg du han hun dette disse fra eller men så også vil".split(" "));

async function spor(db: SupabaseClient, sporsmal: string, moteId?: string, sakId?: string, tema?: string) {
  const deler: string[] = [];
  // Tors politikk (Politikk-fanen, 14.12.2026): linja og kildene for temaene spørsmålet eller saken handler om
  const { data: politikk } = await db.rpc("politikk_kontekst", { p_tekst: sporsmal, p_tema: tema ?? null, p_sak: sakId ?? null });
  if (typeof politikk === "string" && politikk) deler.push(politikk);
  let mid = moteId;
  let moteOrgan: string | null = null;
  if (sakId) {
    const { data: s } = await db.from("mote_saker").select("*").eq("id", sakId).single();
    if (s) {
      mid = s.mote_id;
      deler.push(`SAKEN TOR SER PÅ: ${s.nr ?? ""} ${s.tittel}\nType: ${s.type}\nForslag til vedtak: ${s.forslag ?? "–"}\nVedtak: ${s.vedtak ?? "–"}\n` +
        `Tors standpunkt: ${s.mitt_standpunkt ?? "ikke valgt"}\nTors notater: ${s.mine_notater || "–"}\nEndringer: ${JSON.stringify(s.endringer)}\n\nSaksframstilling:\n${(s.tekst_md ?? "").slice(0, 40000)}`);
      const { data: dk } = await db.from("mote_dokumenter").select("filnavn,tekst_md").eq("sak_id", sakId).limit(5);
      for (const d of dk ?? []) deler.push(`VEDLEGG «${d.filnavn}»:\n${(d.tekst_md ?? "").slice(0, 15000)}`);
    }
  }
  if (mid) {
    const { data: m } = await db.from("mote_moter").select("*").eq("id", mid).single();
    const { data: ss } = await db.from("mote_saker").select("nr,tittel,type,forslag,vedtak,sammendrag,tekst_md,mitt_standpunkt,mine_notater,status").eq("mote_id", mid).order("rekkefolge");
    if (m) {
      moteOrgan = m.organ ?? null;
      deler.push(`MØTET: ${m.tittel} (${m.organ}) – organisasjon: ${organKat(m.organ)} – ${norskTid(m.start, m.heldag)} ${m.sted ?? ""}\nTors notater til møtet: ${m.mine_notater || "–"}\n` +
        (ss ?? []).map((s) => `- ${s.nr ?? ""} ${s.tittel} [${s.type}${s.status !== "aktiv" ? ", " + s.status : ""}] ` +
          `Forslag: ${s.forslag ?? "–"} | Vedtak: ${s.vedtak ?? "–"} | Tors standpunkt: ${s.mitt_standpunkt ?? "–"} | Notat: ${s.mine_notater || "–"}\n  ` +
          (sakId ? (s.sammendrag ?? "") : (s.tekst_md ?? "").slice(0, 3000))).join("\n"));
    }
  }
  // Historikk: fulltekstsøk på ordene i spørsmålet (+ sakstittelen)
  const sakLinje = deler.find((d) => d.startsWith("SAKEN TOR SER PÅ"))?.split("\n")[0] ?? "";
  const ord = (sporsmal + " " + sakLinje).toLowerCase().match(/[\p{L}\p{N}]{4,}/gu) ?? [];
  const sok = [...new Set(ord.filter((o) => !STOPP.has(o)))].slice(0, 12);
  if (sok.length) {
    const { data: treff } = await db.from("mote_saker")
      .select("nr,tittel,vedtak,forslag,sammendrag,tekst_md,mote_id,mote_moter(tittel,organ,start)")
      .textSearch("sok", sok.map((o) => `${o}:*`).join(" | "), { config: "norwegian" })
      .neq("mote_id", mid ?? "00000000-0000-0000-0000-000000000000")
      .limit(60);
    // deno-lint-ignore no-explicit-any
    const t = (treff ?? []) as any[];
    t.sort((a, b) => String(b.mote_moter?.start ?? "").localeCompare(String(a.mote_moter?.start ?? "")));
    // deno-lint-ignore no-explicit-any
    const linje = (s: any) =>
      `- [${organKat(s.mote_moter?.organ) === "Annet" ? (s.mote_moter?.organ ?? "ukjent organisasjon") : organKat(s.mote_moter?.organ)}] ${s.mote_moter?.tittel} (${s.mote_moter?.organ}) ${norskTid(s.mote_moter?.start, true)}, sak ${s.nr ?? ""} ${s.tittel}\n  ` +
      `Forslag: ${s.forslag ?? "–"}\n  Vedtak: ${s.vedtak ?? "–"}\n  ${(s.sammendrag || (s.tekst_md ?? "").slice(0, 600)).replace(/\n+/g, " ")}`;
    // Vervene holdes fra hverandre (feiljakt 2026-12-22-fe-mote-2): samme organisasjon som møtet først, andre bare som merket bakgrunn
    if (moteOrgan) {
      const samme = t.filter((s) => sammeOrganisasjon(s.mote_moter?.organ, moteOrgan)).slice(0, 20);
      const andre = t.filter((s) => !sammeOrganisasjon(s.mote_moter?.organ, moteOrgan)).slice(0, 8);
      if (samme.length) deler.push(`TIDLIGERE SAKER I SAMME ORGANISASJON (${organKat(moteOrgan) === "Annet" ? moteOrgan : organKat(moteOrgan)}) – denne organisasjonens egne saker og vedtak, nyeste først:\n` + samme.map(linje).join("\n"));
      else deler.push("TIDLIGERE SAKER I SAMME ORGANISASJON: ingen treff i arkivet.");
      if (andre.length) deler.push("TIDLIGERE SAKER I ANDRE ORGANISASJONER – bare bakgrunn og innspill, IKKE denne organisasjonens vedtak. Si alltid hvilken organisasjon det kommer fra:\n" + andre.map(linje).join("\n"));
    } else if (t.length) {
      deler.push("TIDLIGERE SAKER SOM KAN VÆRE RELEVANTE (nyeste først; hver sak er merket med organisasjonen i hakeparentes – si alltid hvilken organisasjon et vedtak kommer fra):\n" + t.slice(0, 25).map(linje).join("\n"));
    }
  }
  // Møteoversikt siste år
  const { data: alle } = await db.from("mote_moter").select("tittel,organ,start,status").gte("start", new Date(Date.now() - 400 * 864e5).toISOString()).order("start");
  deler.push("ALLE MØTER SISTE ÅR OG FRAMOVER:\n" + (alle ?? []).map((m) => `- ${norskTid(m.start, true)} ${m.tittel} (${m.organ}) ${m.status}`).join("\n"));
  deler.push(`I dag er ${osloIdag()}.`);

  const tekst = await claude(SPOR_SYSTEM, `${deler.join("\n\n=====\n\n")}\n\n=====\n\nTORS SPØRSMÅL: ${sporsmal}`, undefined, 3000, MODELL, 120000);
  const { data: lagret } = await db.from("mote_samtaler").insert({ mote_id: mid ?? null, sak_id: sakId ?? null, tema: tema ?? null, sporsmal, svar: tekst }).select("*").single();
  return lagret ?? { sporsmal, svar: tekst };
}


// «Claude følger med» ligger i Edge-funksjonen mote-vakt. Den gamle /mote/vakt er fjernet (feiljakt b37-07).

// ---------- Inngang ----------
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const db = createClient(URL_, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  try {
    const nokkel = req.headers.get("x-mote-nokkel");
    let ok = false;
    if (nokkel) {
      const { data } = await db.rpc("mote_nokkel_ok", { t: nokkel });
      ok = data === true;
    } else {
      const bruker = createClient(URL_, Deno.env.get("SUPABASE_ANON_KEY")!, {
        global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
      });
      const { data } = await bruker.rpc("is_owner");
      ok = data === true;
    }
    if (!ok) return svar(403, { feil: "Bare for Tor" });

    const handling = new URL(req.url).pathname.split("/").filter(Boolean).pop();
    const inn = await req.json().catch(() => ({}));

    if (handling === "last-opp") {
      const bytes = inn.base64 ? Uint8Array.from(atob(inn.base64), (c) => c.charCodeAt(0)) : null;
      // Dobbelttrykk eller nytt forsøk etter tidsavbrudd (gjennomgang 21.12.2026): samme fil til samme møte de siste
      // 10 minuttene gir det samme dokumentet tilbake – ingen ny rad og intet nytt betalt Sonnet-kall.
      if (bytes) {
        let q = db.from("mote_dokumenter").select("id,sti").eq("filnavn", inn.filnavn ?? "dokument").eq("storrelse", bytes.length)
          .gte("opprettet", new Date(Date.now() - 10 * 60_000).toISOString());
        q = inn.mote_id ? q.eq("mote_id", inn.mote_id) : q.is("mote_id", null);
        const { data: fins } = await q.limit(1);
        if (fins?.length) return svar(200, { dokument_id: fins[0].id, sti: fins[0].sti, fantes: true });
      }
      let sti: string | null = null;
      if (bytes) {
        // Storage tåler bare ASCII i nøkkelen
        const trygt = String(inn.filnavn ?? "dokument").replace(/[æÆ]/g, "ae").replace(/[øØ]/g, "o").replace(/[åÅ]/g, "a")
          .normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^A-Za-z0-9._ -]/g, "_").slice(-120);
        sti = `${new Date().getFullYear()}/${crypto.randomUUID()}/${trygt}`;
        const { error } = await db.storage.from("mote").upload(sti, bytes, { contentType: inn.mime ?? "application/octet-stream" });
        if (error) throw error;
      }
      const { data: dok, error } = await db.from("mote_dokumenter").insert({
        mote_id: inn.mote_id ?? null, sak_id: inn.sak_id ?? null, filnavn: inn.filnavn ?? "dokument", mime: inn.mime ?? null,
        sti, storrelse: bytes?.length ?? null, rolle: inn.rolle ?? "sakspapir", kilde: inn.kilde ?? null,
        avsender: inn.avsender ?? null, kontekst: inn.kontekst ?? null, mottatt: inn.mottatt ?? new Date().toISOString(), tekst_md: inn.tekst_md ?? null,
        status: inn.tolk === false ? "ferdig" : "ny",
      }).select("*").single();
      if (error) throw error;
      if (inn.tolk !== false && inn.api) {
        // Bare når noen ber om det: tolk med API-nøkkelen (koster credits)
        if (inn.vent) await tolk(db, dok.id, inn.mote_id);
        else iBakgrunnen(tolk(db, dok.id, inn.mote_id).catch((e) => console.error("tolk", e)));
      } else if (bytes && !inn.tekst_md) {
        const t = await tekstFraFil(bytes, inn.mime ?? "", inn.filnavn ?? "");
        await db.from("mote_dokumenter").update({ tekst_md: t }).eq("id", dok.id);
      }
      return svar(200, { dokument_id: dok.id, sti });
    }
    if (handling === "tolk" && !inn.api) {
      // Standard: legg i kø. Claude-kjøringene (abonnementet) leser køen og kaller /forinn.
      const { data: d } = await db.from("mote_dokumenter").select("id,tekst_md,sti,mime,filnavn").eq("id", inn.dokument_id).single();
      if (d && !d.tekst_md && d.sti) {
        const { data: fil } = await db.storage.from("mote").download(d.sti);
        if (fil) await db.from("mote_dokumenter").update({ tekst_md: await tekstFraFil(new Uint8Array(await fil.arrayBuffer()), d.mime ?? "", d.filnavn) }).eq("id", d.id);
      }
      await db.from("mote_dokumenter").update({ status: "ny", feil: null, mote_id: inn.mote_id ?? undefined }).eq("id", inn.dokument_id);
      return svar(202, { ok: true, ko: true });
    }
    if (handling === "forinn") {
      // { dokument_id, resultat } – resultatet fra en Claude-kjøring (samme form som verktøyet «dokument»)
      const { data: dok } = await db.from("mote_dokumenter").select("*").eq("id", inn.dokument_id).single();
      if (!dok) return svar(404, { feil: "Fant ikke dokumentet" });
      try {
        await forInn(db, dok, dok.tekst_md ?? "", inn.resultat, inn.mote_id);
      } catch (e) {
        await db.from("mote_dokumenter").update({ status: "feilet", feil: "Kunne ikke føre inn dokumentet: " + norskFeil(e) }).eq("id", dok.id);
        throw e;
      }
      return svar(200, { ok: true });
    }
    if (handling === "tolk") {
      if (inn.vent) { await tolk(db, inn.dokument_id, inn.mote_id); return svar(200, { ok: true }); }
      iBakgrunnen(tolk(db, inn.dokument_id, inn.mote_id).catch((e) => console.error("tolk", e)));
      return svar(202, { ok: true });
    }
    if (handling === "oppsummer") {
      // { mote_id } eller { alle: true } (alle møter uten sammendrag, ett om gangen i bakgrunnen)
      const jobb = async () => {
        let ids: string[] = inn.mote_id ? [inn.mote_id] : [];
        if (inn.alle) {
          // Bare møter med minst én sak – ellers ble de samme tomme møtene valgt hver gang (feiljakt b37-06)
          const { data } = await db.from("mote_moter").select("id,mote_saker!inner(id)").is("sammendrag", null)
            .order("start", { ascending: false }).limit(60);
          ids = (data ?? []).map((d) => d.id);
        }
        const feil: string[] = [];
        for (const id of ids) {
          try { await oppsummer(db, id); } catch (e) { console.error("oppsummer", id, e); feil.push(norskFeil(e)); }
        }
        return feil;
      };
      if (inn.vent) { const feil = await jobb(); return svar(feil.length ? 500 : 200, { ok: !feil.length, feil }); }
      iBakgrunnen(jobb());
      return svar(202, { ok: true });
    }
    if (handling === "spor") {
      if (!inn.sporsmal) return svar(400, { feil: "Mangler spørsmål" });
      return svar(200, await spor(db, inn.sporsmal, inn.mote_id, inn.sak_id, inn.tema));
    }
    return svar(404, { feil: "Ukjent handling" });
  } catch (e) {
    return svar(500, { feil: norskFeil(e) });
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
