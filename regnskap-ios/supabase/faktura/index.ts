// regnskap-faktura – sende en faktura fra Regnskap med dokumentasjonen, slik Fiken gjør det (Tor 7.12.2026).
// I Fiken: «Send faktura» → «Vil du legge til dokumentasjon?» → «Legg til» på kvitteringene fra kjøpene som er
// viderefakturert → «Ja, legg til som dokumentasjon til bokføringen». Her gjør appen det samme med Fikens API:
//   dokumentasjon       – (faktura_id, eller kunde_id + kjop for et utkast) fakturaen, kunden, hvordan kunden fikk fakturaer sist (EHF/e-post) og kvitteringene fra
//                         kjøpene bak hver linje (funnet på beløp: viderefakturerte linjer har kjøpslinjas beløp)
//   opprett_fra_utkast  – fakturautkast (fra viderefaktureringen) → faktura. Ikke sendt.
//   legg_ved            – legger valgte kvitteringer ved fakturaen (hopper over filer den alt har)
//   send                – sender fakturaen (EHF eller e-post) med vedleggene
//                         uten_kvittering: [{kjop_id, kjop_dato, leverandor, tekst, belop}] → én sak per linje i
//                         regnskap_kvittering_sak («Kvittering ettersendes», Tor 15.12.2026), lages når sendingen gikk
//   kvittering_filer    – (kjop_id) vedleggene på kjøpet, til e-posten med kvitteringen til forbundet
//   usendte             – fakturaer fra de siste 120 dagene som er opprettet, men ikke sendt
//   utkast_liste / utkast_hent / utkast_lagre / utkast_slett – fakturautkastene i Fiken, endres fra Salg (Tor 10.12.2026)
// Ingenting skjer uten at Tor har trykket i appen og bekreftet. Nøkkelen ligger i Vault (fiken.token()).
import { tokenKrav } from "../_felles/tilgang.ts";
import postgres from "npm:postgres@3.4.5";
import { fikenFeiltekst } from "../_felles/fiken-feil.ts";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 4 });
/** Egen forbindelse for hver lås (feiljakt 2026-12-23-regnskap-laas-pool): låsen holdes mens Fiken svarer (opptil 60 s per kall). Tok den
 *  plass i `sql`, kunne fire låste kall samtidig bruke opp alle plassene og vente på hverandre. */
const laasForbindelse = () => postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 1 });
const SUPA = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const FIKEN = "https://api.fiken.no/api/v2/companies/lokomotivpersonalets-forening-oslo";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "content-type, authorization, apikey",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (d: unknown, status = 200) =>
  new Response(JSON.stringify(d), { status, headers: { ...cors, "content-type": "application/json; charset=utf-8" } });
class Feil extends Error { constructor(m: string, public status = 400) { super(m); } }

// Tilgangssjekken huskes i 5 minutter per innlogging, som i regnskap/index.ts (ytelse 2026-12-22-yt-regnskap-10): før gikk
// hvert kall – også hver autolagring av et fakturautkast og hver filnedlasting – først til auth-tjenesten og databasen.
// Bare et ja huskes; et nei sjekkes på nytt hver gang.
const godkjent = new Map<string, number>();
async function eier(req: Request) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) return false;
  if ((godkjent.get(jwt) ?? 0) > Date.now()) return true;
  const ok = await eierSjekk(req, jwt);
  if (ok) {
    if (godkjent.size > 50) godkjent.clear();
    godkjent.set(jwt, Date.now() + 5 * 60 * 1000);
  }
  return ok;
}
async function eierSjekk(req: Request, jwt: string) {
  const r = await fetch(`${SUPA}/auth/v1/user`, { signal: AbortSignal.timeout(10000), headers: { Authorization: `Bearer ${jwt}`, apikey: req.headers.get("apikey") ?? SERVICE } });
  if (!r.ok) return false;
  const u = await r.json();
  return await sql.begin(async (t) => {
    await t`select set_config('request.jwt.claims', ${JSON.stringify({ ...tokenKrav(jwt), sub: u.id, app_metadata: u.app_metadata ?? {} })}, true)`;
    const [x] = await t`select public.is_owner() as ok`;
    return x?.ok === true;
  });
}

let token: string | null = null;
function erFikenAdresse(url: string): boolean {
  try {
    const u = new URL(url);
    return u.protocol === "https:" && (u.hostname === "api.fiken.no" || u.hostname === "fiken.no")
      && !u.username && !u.password && (u.port === "" || u.port === "443");
  } catch { return false; }
}
async function fiken(sti: string, init: RequestInit = {}) {
  if (!token) {
    const [r] = await sql`select fiken.token() as t`;
    token = r?.t ?? null;
    if (!token) throw new Feil("Fiken-nøkkelen mangler i Vault", 500);
  }
  const url = sti.startsWith("http") ? sti : `${FIKEN}/${sti}`;
  // Nøkkelen sendes bare til Fikens egne https-adresser (som erFikenAdresse i index.ts). Før var sikkerheten bare
  // regex-ene i fil() og leggVed() (gjennomgang 21.12.2026, gk-regnskap-3-14). Vedlegg kan ligge på fiken.no.
  if (!erFikenAdresse(url)) throw new Feil("Adressen er ikke Fikens", 400);
  const hent = () => fetch(url, { ...init, signal: AbortSignal.timeout(30000), headers: { ...(init.headers ?? {}), Authorization: `Bearer ${token}` } });
  let r = await hent();
  // «Vent litt» på en ren henting: ett forsøk til. Aldri på noe som sender, fører eller endrer.
  if (r.status === 429 && (init.method ?? "GET") === "GET") {
    await r.body?.cancel();
    await new Promise((ok) => setTimeout(ok, Math.min(5, Math.max(1, Number(r.headers.get("retry-after")) || 1)) * 1000));
    r = await hent();
  }
  if (!r.ok) {
    const tekst = await r.text();
    let melding = tekst.slice(0, 400);
    try {
      const j = JSON.parse(tekst);
      melding = j.error_description ?? j.message ?? j.errors?.map?.((e: any) => e.message ?? e).join("; ") ?? melding;
    } catch { /* ikke JSON */ }
    // Kjente avvisninger på norsk (app_feil 16.12.2026: utkast fra Fiken satt til e-post, kunden uten e-postadresse)
    if (/email-address for the recipient is required/i.test(String(melding))) {
      throw new Feil("Fiken lager ikke fakturaen: utkastet er satt til å sendes på e-post, men kunden har ingen e-postadresse i Fiken. Legg inn e-post på kunden i Fiken (Kontakter), eller velg en annen sendemåte på utkastet i Fiken, og prøv igjen.", 502);
    }
    throw new Feil(fikenFeiltekst(r.status, tekst, "regnskap-faktura"), 502);
  }
  return r;
}
const idFraLocation = (r: Response) => (r.headers.get("location") ?? "").split("/").pop() ?? null;
const osloDato = (d = new Date()) => d.toLocaleDateString("sv-SE", { timeZone: "Europe/Oslo" });
const filnavnFra = (url: string) => { try { return decodeURIComponent((url.split("?")[0].split("/").pop() ?? "").trim()); } catch { return ""; } };

/** Fiken leser filnavn i opplastingen som Latin-1, så vi sender vanlige tegn (samme regel som i regnskap/index.ts) */
function fikenTrygg(t: string): string {
  const bytt: Record<string, string> = { "æ": "ae", "Æ": "Ae", "ø": "o", "Ø": "O", "å": "a", "Å": "A",
    "·": "-", "–": "-", "—": "-", "/": "-", "«": '"', "»": '"' };
  return [...t].map((c) => bytt[c] ?? c).join("").normalize("NFD").replace(/[̀-ͯ]/g, "")
    .replace(/[^\x20-\x7e]/g, "").replace(/  +/g, " ").trim();
}

async function faktura(id: number) { return await (await fiken(`invoices/${id}`)).json(); }

async function vedleggForKjop(kjopId: number, harFra: Set<string>) {
  const v = (await (await fiken(`purchases/${kjopId}/attachments`)).json()) as any[];
  const liste = v.filter((a) => a.downloadUrl).map((a) => {
    const navn = filnavnFra(String(a.downloadUrl)) || String(a.identifier ?? "vedlegg");
    return { url: a.downloadUrl, navn, lagt_ved: harFra.has(fikenTrygg(navn)), nokkel: `fiken-kjop:${kjopId}:${navn}`, pent_navn: null as string | null };
  });
  // Lesbare navn fra KI-sjekken (Tor 11.12.2026: «Hadde vært fint å kunne se når tittelen er shit»)
  if (liste.length) {
    const rader = await sql`select nokkel, navn from public.regnskap_vedlegg_navn where nokkel = any(${liste.map((l) => l.nokkel)})`;
    const navn = new Map(rader.map((r: any) => [r.nokkel, r.navn]));
    for (const l of liste) l.pent_navn = navn.get(l.nokkel) ?? null;
  }
  return liste;
}

/** Selve fila bak et vedlegg i Fiken (downloadUrl fra API-et), så appen kan vise den (Tor 11.12.2026) */
async function fil(b: any): Promise<Response> {
  const url = String(b.url ?? "");
  if (!/^https:\/\/api\.fiken\.no\//.test(url)) throw new Feil("Bare filer fra Fiken kan hentes", 400);
  const r = await fiken(url);
  return new Response(await r.arrayBuffer(), {
    headers: { ...cors, "content-type": r.headers.get("content-type") ?? "application/octet-stream" },
  });
}

/** Kontaktpersonene på kunden i Fiken (navn og e-post), så Tor kan sende til en av dem (Tor 16.12.2026:
 *  «her vil jeg velge annen kontaktperson eller adresse»). Feil her skal aldri stoppe sendesiden. */
async function kontaktpersoner(kundeId: number, kjent?: any) {
  if (!kundeId) return [];
  try {
    const k = kjent ?? await (await fiken(`contacts/${kundeId}`)).json();
    return ((k.contactPerson ?? []) as any[])
      .filter((p) => String(p.email ?? "").includes("@"))
      .map((p) => ({ navn: String(p.name ?? ""), epost: String(p.email) }));
  } catch { return []; }
}

async function tidligereTil(kundeId: number) {
  return await sql`
    select s.data->>'invoiceNumber' as nr, s.utstedt::text as dato,
           s.data->'dispatches'->-1->>'dispatchType' as metode, s.data->'dispatches'->-1->>'status' as status,
           coalesce((s.data->'sale'->>'settled')::boolean, false) as betalt
      from fiken.salg s
     where (s.data->'customer'->>'contactId')::bigint = ${kundeId}
       and jsonb_array_length(coalesce(s.data->'dispatches','[]')) > 0
     order by s.utstedt desc limit 4`;
}

/** Kjører jobbene høyst to om gangen og gir svarene i samme rekkefølge (ytelse 2026-12-22-yt-regnskap-10). To, ikke alle:
 *  Fiken svarer «vent litt» (429) når det kommer mange kall samtidig. */
async function toOmGangen<T, U>(liste: T[], jobb: (x: T) => Promise<U>): Promise<U[]> {
  const ut = new Array<U>(liste.length);
  let neste = 0;
  await Promise.all([0, 1].map(async () => {
    while (neste < liste.length) { const i = neste++; ut[i] = await jobb(liste[i]); }
  }));
  return ut;
}

/** Utkast (ikke faktura ennå): kjøpene er kjent fra viderefaktureringen (kjop: [{id, tekst, belop}]) */
async function dokumentasjonUtkast(b: any) {
  const kundeId = Number(b.kunde_id);
  if (!kundeId || !Array.isArray(b.kjop)) throw new Feil("Mangler kunde eller kjøp");
  const k = await (await fiken(`contacts/${kundeId}`)).json();
  const linjer = await toOmGangen(b.kjop as any[], async (x) => {
    const id = Number(x.id);
    const [r] = await sql`select dato::text as dato, leverandor, beskrivelse from fiken.kjop where purchase_id = ${id}`;
    return {
      tekst: String(x.tekst ?? ""), belop: Number(x.belop ?? 0), flere_mulige: false,
      kjop: { id, dato: r?.dato ?? null, leverandor: r?.leverandor === "cash_purchase" ? "Kontantkjøp" : (r?.leverandor ?? null), tekst: r?.beskrivelse ?? null },
      vedlegg: await vedleggForKjop(id, new Set()),
    };
  });
  return {
    ok: true, faktura: null,
    kunde: { id: kundeId, navn: k.name ?? "", orgnr: k.organizationNumber ?? null, epost: k.email ?? null,
             kontakter: await kontaktpersoner(kundeId, k) },
    tidligere: await tidligereTil(kundeId),
    linjer,
  };
}

/** Alt appen trenger for å sende fakturaen */
async function dokumentasjon(b: any) {
  if (!b.faktura_id && b.kjop) return await dokumentasjonUtkast(b);
  const id = Number(b.faktura_id);
  if (!id) throw new Feil("Mangler faktura");
  const f = await faktura(id);
  const kunde = f.customer ?? {};
  // Slik fikk kunden de siste fakturaene (EHF eller e-post), og om det kom fram
  const tidligere = await tidligereTil(Number(kunde.contactId ?? 0));
  const harFra = new Set(((f.attachments ?? []) as any[]).map((a) => fikenTrygg(filnavnFra(String(a.downloadUrl ?? "")))));
  const til = String(f.issueDate ?? osloDato());
  const fra = osloDato(new Date(new Date(til).getTime() - 420 * 86400000));
  const brukt = new Set<number>();
  const linjer: any[] = [];
  const fakturalinjer = ((f.lines ?? []) as any[]).map((l) => ({
    belop: Number(l.net ?? Math.round(Number(l.unitPrice ?? 0) * Number(l.quantity ?? 1))), tekst: String(l.description ?? "") }));
  // Kandidatene for alle linjene i ÉN spørring (yt-regnskap-10: før pakket hver fakturalinje ut linjene i alle kjøp på nytt).
  // Samme regel og rekkefølge per linje: samme beløp, lik tekst først, så nyeste, høyst fire.
  const alleKandidater = fakturalinjer.length ? await sql`
    with kl as materialized (
      select k.purchase_id, k.dato, k.leverandor, x->>'description' as tekst,
             coalesce((x->>'netPrice')::numeric, (x->>'net')::numeric) as belop
        from fiken.kjop k, jsonb_array_elements(k.data->'lines') x
       where k.dato between ${fra}::date and ${til}::date)
    select i.nr::int as nr, t.rang::int as rang, t.purchase_id, t.dato::text as dato, t.leverandor, t.tekst
      from unnest(${fakturalinjer.map((l) => String(l.belop))}::text[], ${fakturalinjer.map((l) => l.tekst)}::text[])
           with ordinality as i(belop, tekst, nr)
      cross join lateral (
        select kl.*, row_number() over (order by (lower(coalesce(kl.tekst,'')) = lower(i.tekst)) desc, kl.dato desc) as rang
          from kl where kl.belop = i.belop::numeric
         order by rang limit 4) t
     order by i.nr, t.rang` : [];
  for (const [nr, { belop, tekst }] of fakturalinjer.entries()) {
    const kandidater = alleKandidater.filter((x: any) => Number(x.nr) === nr + 1);
    const valgt = kandidater.filter((x: any) => !brukt.has(Number(x.purchase_id)));
    const k = valgt[0];
    const rad: any = { tekst, belop: belop / 100, kjop: null, vedlegg: [], flere_mulige: valgt.length > 1 };
    if (k) {
      brukt.add(Number(k.purchase_id));
      rad.kjop = { id: Number(k.purchase_id), dato: k.dato, leverandor: k.leverandor === "cash_purchase" ? "Kontantkjøp" : k.leverandor, tekst: k.tekst };
    }
    linjer.push(rad);
  }
  await toOmGangen(linjer.filter((l) => l.kjop), async (l) => { l.vedlegg = await vedleggForKjop(l.kjop.id, harFra); });
  return {
    ok: true,
    faktura: {
      id, nr: f.invoiceNumber, dato: f.issueDate, forfall: f.dueDate, brutto: Number(f.gross ?? 0) / 100,
      tekst: f.invoiceText ?? "", sendt: ((f.dispatches ?? []) as any[]).length > 0 || !!f.sentManually,
      vedlegg: ((f.attachments ?? []) as any[]).map((a) => filnavnFra(String(a.downloadUrl ?? ""))).filter(Boolean),
    },
    kunde: { id: kunde.contactId ?? null, navn: kunde.name ?? "", orgnr: kunde.organizationNumber ?? null, epost: kunde.email ?? null,
             kontakter: await kontaktpersoner(Number(kunde.contactId ?? 0)) },
    tidligere,
    linjer,
  };
}

/** Fakturautkast → faktura. Fiken-nettsidens utkast-id er API-ets draftId; uuid-en sjekkes, så vi aldri tar feil utkast. */
async function opprettFraUtkast(b: any) {
  const id = Number(b.utkast_id);
  if (!id || !b.uuid) throw new Feil("Mangler utkast");
  const u = await (await fiken(`invoices/drafts/${id}`)).json();
  if (String(u.uuid ?? "") !== String(b.uuid)) throw new Feil("Fant ikke akkurat dette utkastet i Fikens API – opprett fakturaen i Fiken i stedet", 409);
  const r = await fiken(`invoices/drafts/${id}/createInvoice`, { method: "POST" });
  const fakturaId = Number(idFraLocation(r));
  if (!fakturaId) throw new Feil("Fiken opprettet trolig fakturaen, men sa ikke hvilken – sjekk i Fiken før du prøver igjen", 502);
  // Fakturaen er laget: feiler bare oppslaget av nummeret, skal det ikke se ut som om opprettingen feilet (feiljakt 2026-12-22-ko-regnskap-15)
  let nr: unknown = null;
  try { nr = (await faktura(fakturaId)).invoiceNumber ?? null; } catch (e) { console.error("fakturanummer", (e as Error).message); }
  try { await sql`select fiken.kjor()`; } catch { /* synken tar den neste gang */ }
  return { ok: true, faktura_id: fakturaId, fakturanr: nr };
}

/** Legger kvitteringene ved fakturaen. Bare filer fra Fiken, og bare de fakturaen ikke har fra før. */
async function leggVed(b: any) {
  const id = Number(b.faktura_id);
  const liste = Array.isArray(b.vedlegg) ? b.vedlegg : [];
  if (!id || liste.length === 0) throw new Feil("Mangler vedlegg");
  const f = await faktura(id);
  const har = new Set(((f.attachments ?? []) as any[]).map((a) => fikenTrygg(filnavnFra(String(a.downloadUrl ?? "")))));
  let lagtVed = 0;
  // To kvitteringer med samme filnavn i samme bestilling er to filer: den andre får «-2» (fast, så et nytt forsøk
  // ikke legger den ved en gang til). Før ble den andre hoppet over som «finnes fra før» (feiljakt 13.12.2026).
  const sett = new Map<string, number>();
  for (const v of liste) {
    const url = String(v.url ?? "");
    if (!/^https:\/\/(api\.)?fiken\.no\//.test(url)) throw new Feil("Ukjent filadresse");
    let navn = fikenTrygg(String(v.navn ?? "") || filnavnFra(url)) || "vedlegg";
    const nr = (sett.get(navn) ?? 0) + 1;
    sett.set(navn, nr);
    if (nr > 1) navn = navn.replace(/(\.[A-Za-z0-9]+)?$/, `-${nr}$1`);
    if (har.has(navn)) continue;
    const r = await fiken(url);
    const bytes = new Uint8Array(await r.arrayBuffer());
    const type = r.headers.get("content-type") ?? "application/pdf";
    // Fiken godtar bare .pdf, .png, .jpg, .jpeg og .gif
    if (!/\.(pdf|png|jpe?g|gif)$/i.test(navn)) {
      navn += type.includes("png") ? ".png" : type.includes("jpeg") ? ".jpg" : type.includes("gif") ? ".gif" : ".pdf";
      // Fila ligger i Fiken med endelsen: sjekk på nytt, ellers la «Prøv igjen» den ved en gang til (feiljakt 2026-12-22-ko-regnskap-14)
      if (har.has(navn)) continue;
    }
    const fd = new FormData();
    fd.append("filename", navn);
    fd.append("file", new Blob([bytes], { type }), navn);
    await fiken(`invoices/${id}/attachments`, { method: "POST", body: fd });
    har.add(navn);
    lagtVed++;
  }
  return { ok: true, lagt_ved: lagtVed };
}

/** «Kvittering ettersendes» (Tor 15.12.2026): linjer sendt uten kvittering blir hver sin sak i Regnskap. Feiler stille –
 *  saken skal aldri stoppe sendingen. Samme linje på samme faktura gir aldri to saker (unique faktura_id + nokkel). */
async function lagKvitteringSaker(f: any, id: number, metode: string, liste: unknown) {
  const linjer = Array.isArray(liste) ? liste : [];
  if (linjer.length === 0) return 0;
  let epost: string | null = null;
  const kontakt = Number(f.customer?.contactId ?? 0);
  if (kontakt) {
    try { const k = await (await fiken(`contacts/${kontakt}`)).json(); epost = k.email ?? null; } catch { /* rettes i utkastet */ }
  }
  let n = 0;
  for (const l of linjer as any[]) {
    const kjop = Number(l.kjop_id) || null;
    const tekst = String(l.tekst ?? "");
    const belop = Number(l.belop ?? 0);
    const nokkel = kjop ? `kjop:${kjop}` : `linje:${tekst}|${belop}`;
    try {
      await sql`insert into public.regnskap_kvittering_sak (faktura_id, fakturanr, kunde, kunde_id, kunde_epost, metode,
          fakturert_dato, kjop_id, kjop_dato, leverandor, linjetekst, belop, nokkel)
        values (${id}, ${String(f.invoiceNumber ?? "")}, ${f.customer?.name ?? ""}, ${kontakt || null}, ${epost}, ${metode},
          ${osloDato()}::date, ${kjop}, ${l.kjop_dato ? String(l.kjop_dato) : null}::date, ${l.leverandor ? String(l.leverandor) : null},
          ${tekst}, ${belop}, ${nokkel})
        on conflict (faktura_id, nokkel) do nothing`;
      n++;
    } catch (e) { console.error("regnskap_kvittering_sak", (e as Error).message); }
  }
  return n;
}

/** Vedleggene på et kjøp, til e-posten med kvitteringen (Kvittering ettersendes) */
async function kvitteringFiler(b: any) {
  const kjop = Number(b.kjop_id);
  if (!kjop) throw new Feil("Mangler kjøp");
  return { ok: true, vedlegg: await vedleggForKjop(kjop, new Set()) };
}

/** Kort norsk tekst om hvorfor sendingen feilet, til regnskap_fakturasending (vises ordrett i Sendingsvakt) */
function sendefeilNorsk(e: unknown): string {
  const m = (e as Error)?.message ?? "";
  const navn = (e as Error)?.name ?? "";
  if (navn === "TimeoutError" || navn === "AbortError") return "Fiken svarte ikke i tide – sjekk i Fiken om den ble sendt";
  const k = /^Fiken svarte (\d{3})/.exec(m);
  if (k) {
    const kode = Number(k[1]);
    if (kode === 401 || kode === 403) return `Fiken godtok ikke innloggingen (feil ${kode})`;
    if (kode === 429) return "Fiken ba oss vente litt (feil 429)";
    if (kode >= 500) return `Fiken hadde en feil på sin side (feil ${kode}) – sjekk i Fiken om den ble sendt`;
    return `Fiken avviste sendingen (feil ${kode})`;
  }
  return "ukjent feil ved sendingen";
}

/** Bare én sending om gangen per faktura (feiljakt 2026-12-22-ko-regnskap-16): iPhone og Mac samtidig passerte før begge sjekken
 *  «alt sendt», og kunden kunne få fakturaen to ganger. Låsen ligger i databasen og slippes når forbindelsen lukkes. */
async function sendLast(b: any) {
  const nokkel = "regnskap-faktura-send:" + Number(b.faktura_id);
  const f = laasForbindelse();
  try {
    const [l] = await f`select pg_try_advisory_lock(hashtext(${nokkel})) as ok`;
    if (!l?.ok) throw new Feil("Fakturaen sendes alt fra en annen enhet. Vent litt og åpne den på nytt.", 409);
    try { return await send(b); }
    finally { try { await f`select pg_advisory_unlock(hashtext(${nokkel}))`; } catch { /* slippes når forbindelsen lukkes */ } }
  } finally { await f.end({ timeout: 5 }).catch(() => {}); }
}

/** Sender fakturaen med vedleggene. EHF går til kundens organisasjonsnummer (EHF har ingen melding). */
async function send(b: any) {
  const id = Number(b.faktura_id);
  if (!id) throw new Feil("Mangler faktura");
  const metode = b.metode === "email" ? "email" : b.metode === "ehf" ? "ehf" : null;
  if (!metode) throw new Feil("Velg EHF eller e-post");
  const f = await faktura(id);
  // Tor 15.12.2026: hver sending logges i regnskap_fakturasending, så appen kan si fra og la ham prøve igjen –
  // også om appen lukkes eller krasjer midt i (serveren fullfører og skriver resultatet uansett).
  const vf = Array.isArray(b.vf_ider) ? (b.vf_ider as unknown[]).map(Number).filter((x) => x > 0) : [];
  const logg = async (status: string, melding: string | null) => {
    try {
      await sql`insert into public.regnskap_fakturasending (faktura_id, fakturanr, kunde, metode, status, melding, vf_ider)
        values (${id}, ${String(f.invoiceNumber ?? "")}, ${f.customer?.name ?? ""}, ${metode}, ${status}, ${melding}, ${vf})
        on conflict (faktura_id) do update set status = excluded.status, melding = excluded.melding, metode = excluded.metode,
          fakturanr = excluded.fakturanr, kunde = excluded.kunde, kontrollert = false, oppdatert = now(),
          vf_ider = case when cardinality(excluded.vf_ider) > 0 then excluded.vf_ider else public.regnskap_fakturasending.vf_ider end`;
    } catch { /* loggen skal aldri stoppe sendingen */ }
  };
  // Alt sendt (f.eks. andre trykk etter et uvisst svar): ingen ny sending, men det regnes som sendt
  if (((f.dispatches ?? []) as any[]).length > 0 || f.sentManually) {
    await logg("sendt", null);
    await lagKvitteringSaker(f, id, metode, b.uten_kvittering);
    return { ok: true, altSendt: true };
  }
  const body: Record<string, unknown> = { invoiceId: id, method: [metode], includeDocumentAttachments: true };
  if (metode === "email") {
    if (!b.epost) throw new Feil("Mangler e-postadresse");
    body.recipientEmail = String(b.epost);
    if (b.navn) body.recipientName = String(b.navn);
    if (b.melding) body.message = String(b.melding);
    // Som når Tor sender fra Fiken: Fikens egen innstilling (én e-post med lenker nederst). «attachment» ga
    // en egen e-post per vedlegg hos mottakeren (Tor 16.12.2026: «hvorfor kom alle vedleggene som egne eposter?»)
    body.emailSendOption = "auto";
  }
  // Feiljakt 16.12.2026: «sender» logges først når de tidlige sjekkene har gått – før ble en sending som stoppet på
  // «Mangler e-postadresse» stående som «sender», og Sendingsvakt sa «appen ble lukket under sendingen»
  await logg("sender", null);
  try {
    await fiken("invoices/send", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  } catch (e) {
    // Rå tekst fra Fiken (ofte engelsk) bare i loggen; Sendingsvakt viser meldingen til Tor ordrett
    console.error("invoices/send", (e as Error).message);
    await logg("feil", sendefeilNorsk(e));
    throw e;
  }
  await logg("sendt", null);
  const saker = await lagKvitteringSaker(f, id, metode, b.uten_kvittering);
  try { await sql`select fiken.kjor()`; } catch { /* synken tar den neste gang */ }
  return { ok: true, kvittering_saker: saker };
}

async function usendte() {
  // Alle sidene (feiljakt 2026-12-09-regnskap-faktura-side: før bare de 100 første). Fiken oppgir antall sider i en header.
  const fra = osloDato(new Date(Date.now() - 120 * 86400000));
  const liste: any[] = [];
  for (let side = 0; side < 20; side++) {
    const r = await fiken(`invoices?issueDateGe=${fra}&pageSize=100&page=${side}`);
    const del = (await r.json()) as any[];
    liste.push(...del);
    const sider = Number(r.headers.get("fiken-api-page-count") ?? "");
    if (del.length < 100 || (sider > 0 && side + 1 >= sider)) break;
  }
  return {
    ok: true,
    fakturaer: liste
      .filter((f) => ((f.dispatches ?? []) as any[]).length === 0 && !f.sentManually && !f.cash && !f.sale?.settled)
      .map((f) => ({ id: f.invoiceId, nr: f.invoiceNumber, dato: f.issueDate, kunde: f.customer?.name ?? "",
                     brutto: Number(f.gross ?? 0) / 100, tekst: f.invoiceText ?? "",
                     // Det som faktureres, som brikker på raden – som utkastene (Tor 16.12.2026, skisse A)
                     innhold: ((f.lines ?? []) as any[]).map((l) => ({ tekst: String(l.description ?? l.productName ?? ""), antall: Number(l.quantity ?? 1) }))
                       .filter((l) => l.tekst) })),
  };
}

// MARK: Fakturautkast (Tor 10.12.2026: «jeg ønsker å endre antall i Regnskap også»)
const ore = (kr: number) => Math.round(kr * 100);
const sumAv = (d: any) => ((d.lines ?? []) as any[]).reduce((s, l) => s + Number(l.quantity ?? 1) * Number(l.unitPrice ?? 0), 0) / 100;

async function utkastMedSjekk(b: any) {
  const id = Number(b.utkast_id);
  if (!id || !b.uuid) throw new Feil("Mangler utkast");
  const u = await (await fiken(`invoices/drafts/${id}`)).json();
  if (String(u.uuid ?? "") !== String(b.uuid)) throw new Feil("Utkastet er endret eller borte i Fiken – oppdater lista", 409);
  return { id, u };
}

/** Avtrykk av det appen kan endre i utkastet. Appen får det med utkastet og sender det tilbake ved lagring, så vi ser om
 *  utkastet er endret på en annen enhet eller i Fiken imens (feiljakt 2026-12-22-ko-regnskap-13). */
async function avtrykkAv(u: any): Promise<string> {
  const felt = [
    u.issueDate ?? "", Number(u.daysUntilDueDate ?? 14), Number(u.customerId ?? u.customers?.[0]?.contactId ?? 0),
    u.invoiceText ?? "", u.yourReference ?? "", u.ourReference ?? "",
    ((u.lines ?? []) as any[]).map((l) => [l.description ?? "", Number(l.quantity ?? 1), Number(l.unitPrice ?? 0), l.vatType ?? "",
                                          String(l.incomeAccount ?? ""), Number(l.productId ?? 0)]),
  ];
  const h = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(JSON.stringify(felt)));
  return [...new Uint8Array(h)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

async function utkastListe() {
  const liste = (await (await fiken("invoices/drafts?pageSize=100")).json()) as any[];
  return {
    ok: true,
    utkast: liste.filter((d) => !d.type || d.type === "invoice").map((d) => ({
      id: d.draftId, uuid: d.uuid, kunde: d.customers?.[0]?.name ?? "", kunde_id: d.customers?.[0]?.contactId ?? null,
      dato: d.issueDate ?? null, tekst: d.invoiceText ?? "", linjer: ((d.lines ?? []) as any[]).length, sum: sumAv(d),
      // Hva som faktureres, til brikkene på raden i Salg (Tor 14.12.2026: «oppsummert hva de skal faktureres for»)
      innhold: ((d.lines ?? []) as any[]).map((l) => ({ tekst: l.description ?? "", antall: Number(l.quantity ?? 1) })),
    })),
  };
}

async function utkastHent(b: any) {
  const { id, u } = await utkastMedSjekk(b);
  // Vedleggene på utkastet (navnelister, kvitteringer) – Tor 15.12.2026: «Hvor er bilaget du laget?». Fikens GET på
  // utkastet tar dem ikke med, så de hentes for seg. Feiler stille: utkastet skal åpnes selv om lista ikke kom.
  let vedlegg: { navn: string; url: string }[] = [];
  try {
    const v = (await (await fiken(`invoices/drafts/${id}/attachments`)).json()) as any[];
    vedlegg = v.filter((a) => a.downloadUrl).map((a) => ({ navn: String(a.filename ?? "Vedlegg"), url: String(a.downloadUrl) }));
  } catch { /* lista mangler, utkastet åpnes likevel */ }
  return {
    vedlegg, avtrykk: await avtrykkAv(u),
    ok: true, id, uuid: u.uuid, kunde_id: u.customers?.[0]?.contactId ?? null, dato: u.issueDate ?? null,
    dager_forfall: u.daysUntilDueDate ?? 14, tekst: u.invoiceText ?? "", deres_ref: u.yourReference ?? "", var_ref: u.ourReference ?? "",
    linjer: ((u.lines ?? []) as any[]).map((l, nr) => ({
      nr, // plassen i Fiken-utkastet, så autolagringen beholder rabatt og kommentar på linja (feiljakt 2026-12-13-gk-regnserver-04)
      tekst: l.description ?? "", antall: Number(l.quantity ?? 1), enhetspris: Number(l.unitPrice ?? 0) / 100,
      mva: l.vatType ?? "OUTSIDE", konto: l.incomeAccount ?? null, produkt_id: l.productId ?? null,
    })),
  };
}

/** Kontokoden (f.eks. 1920:10001) til bankkontoen utkastet allerede har. Utkastet har kontonummeret, PUT trenger koden. */
async function bankkodeFor(u: any): Promise<string | null> {
  if (u.paymentAccount) return String(u.paymentAccount);
  if (u.bankAccountCode) return String(u.bankAccountCode);
  const nr = String(u.bankAccountNumber ?? "").replace(/[^0-9]/g, "");
  if (nr) {
    const [k] = await sql`select kontokode from fiken.bankkontoer where regexp_replace(kontonr, '[^0-9]', '', 'g') = ${nr} limit 1`;
    if (k?.kontokode) return String(k.kontokode);
    try {
      const kontoer = (await (await fiken("bankAccounts?pageSize=100")).json()) as any[];
      const t = kontoer.find((a) => String(a.bankAccountNumber ?? "").replace(/[^0-9]/g, "") === nr);
      if (t?.accountCode) return String(t.accountCode);
    } catch { /* faller tilbake under */ }
  }
  // Ukjent på utkastet: samme valg som når appen lager en ny faktura (kontoen på siste faktura)
  const [s] = await sql`select b.kontokode as k from fiken.salg s join fiken.bankkontoer b
                          on regexp_replace(b.kontonr, '[^0-9]', '', 'g') = regexp_replace(s.data->>'bankAccountNumber', '[^0-9]', '', 'g')
                        where s.data ? 'bankAccountNumber' order by s.utstedt desc limit 1`;
  return s?.k ?? null;
}

/** Autolagring fra appen: skriver hele utkastet på nytt (Fikens PUT). Det appen ikke viser (rabatt og kommentar på linjene,
 *  ordrereferanse, prosjekt, kontaktperson og bankkonto) hentes fra utkastet i Fiken, så det blir stående (feiljakt 2026-12-13-gk-regnserver-04). */
async function utkastLagre(b: any) {
  const { id, u } = await utkastMedSjekk(b);
  if (!Array.isArray(b.linjer) || b.linjer.length === 0) throw new Feil("Utkastet må ha minst én linje");
  const gamle = (u.lines ?? []) as any[];
  const brukt = new Set<number>();
  /** Linja i Fiken som appens linje kom fra: plassen fra utkast_hent, ellers (eldre app) samme tekst */
  const gammelFor = (l: any) => {
    const nr = typeof l.nr === "number" ? l.nr : NaN;
    // Forrige lagring kan ha kommet fram uten at appen fikk svaret, og da er plassene kanskje flyttet (en linje slettet):
    // teksten først, og plassen bare når antallet linjer er det samme (feiljakt 2026-12-22-ko-regnskap-28)
    if (b.nr_usikker === true) {
      const i = gamle.findIndex((g, j) => !brukt.has(j) && String(g.description ?? "") === String(l.tekst ?? ""));
      if (i >= 0) { brukt.add(i); return gamle[i]; }
      if (gamle.length !== b.linjer.length) return null;
    }
    if (Number.isInteger(nr) && nr >= 0 && nr < gamle.length && !brukt.has(nr)) { brukt.add(nr); return gamle[nr]; }
    if (l.nr === undefined || l.nr === null) {
      const i = gamle.findIndex((g, j) => !brukt.has(j) && String(g.description ?? "") === String(l.tekst ?? ""));
      if (i >= 0) { brukt.add(i); return gamle[i]; }
    }
    return null;
  };
  const bankkode = await bankkodeFor(u);
  const body: Record<string, unknown> = {
    type: "invoice",
    issueDate: b.dato ?? u.issueDate,
    daysUntilDueDate: Number(b.dager_forfall ?? u.daysUntilDueDate ?? 14),
    customerId: Number(b.kunde_id ?? u.customers?.[0]?.contactId),
    cash: false,
    currency: u.currency ?? "NOK",
    lines: b.linjer.map((l: any) => {
      const x: Record<string, unknown> = {
        description: l.tekst ?? "", quantity: Number(l.antall ?? 1), unitPrice: ore(Number(l.enhetspris ?? 0)), vatType: l.mva || "OUTSIDE",
      };
      if (l.konto) x.incomeAccount = String(l.konto);
      if (l.produkt_id) x.productId = Number(l.produkt_id);
      const g = gammelFor(l);
      if (g?.discount != null) x.discount = g.discount;
      if (g?.comment) x.comment = g.comment;
      return x;
    }),
  };
  if (bankkode) body.bankAccountCode = bankkode;
  // Utkast trenger kontonummeret (bankAccountNumber) – uten det sletter PUT kontoen fra utkastet, og «Lag faktura» avvises
  // med «The invoice has no bank account number» (Tor 15.12.2026). Behold utkastets, ellers kontonummeret til kontokoden.
  let kontonr = String(u.bankAccountNumber ?? "").replace(/[^0-9]/g, "");
  if (!kontonr && bankkode) {
    const [k] = await sql`select kontonr from fiken.bankkontoer where kontokode = ${bankkode} limit 1`;
    kontonr = String(k?.kontonr ?? "").replace(/[^0-9]/g, "");
  }
  if (kontonr) body.bankAccountNumber = kontonr;
  if (u.orderReference) body.orderReference = u.orderReference;
  const prosjekt = u.projectId ?? u.project?.projectId;
  if (prosjekt) body.projectId = Number(prosjekt);
  if (u.contactPersonId && Number(b.kunde_id ?? 0) === Number(u.customers?.[0]?.contactId)) body.contactPersonId = u.contactPersonId;
  if (b.tekst) body.invoiceText = String(b.tekst);
  if (b.deres_ref) body.yourReference = String(b.deres_ref);
  if (b.var_ref) body.ourReference = String(b.var_ref);
  // Endret et annet sted siden appen hentet det: ikke skriv over. Er innholdet alt likt det appen vil lagre (forrige forsøk kom
  // fram uten at appen fikk svaret), er det ingen konflikt. Eldre apper sender ikke avtrykk og lagrer som før.
  if (b.avtrykk) {
    const naa = await avtrykkAv(u);
    if (naa !== String(b.avtrykk)) {
      // Alt lagret slik (kallet ble sendt på nytt av appen): ikke skriv igjen – linjenes plasser gjelder utkastet slik det var før
      if (naa === await avtrykkAv(body)) return { ok: true, uuid: u.uuid, sum: sumAv(u), avtrykk: naa };
      throw new Feil("Utkastet er endret på en annen enhet eller i Fiken etter at du åpnet det her. Lukk det og åpne det på nytt.", 409);
    }
  }
  await fiken(`invoices/drafts/${id}`, { method: "PUT", headers: { "content-type": "application/json" }, body: JSON.stringify(body) });
  const ny = await (await fiken(`invoices/drafts/${id}`)).json();
  return { ok: true, uuid: ny.uuid ?? u.uuid, sum: sumAv(ny), avtrykk: await avtrykkAv(ny) };
}

async function utkastSlett(b: any) {
  const { id } = await utkastMedSjekk(b);
  await fiken(`invoices/drafts/${id}`, { method: "DELETE" });
  return { ok: true };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  try {
    if (!(await eier(req))) return json({ feil: "Ikke tilgang" }, 403);
    const handling = new URL(req.url).pathname.split("/").filter(Boolean).pop();
    const b = await req.json().catch(() => ({}));
    switch (handling) {
      case "dokumentasjon": return json(await dokumentasjon(b));
      case "opprett_fra_utkast": return json(await opprettFraUtkast(b));
      case "legg_ved": return json(await leggVed(b));
      case "send": return json(await sendLast(b));
      case "usendte": return json(await usendte());
      case "kvittering_filer": return json(await kvitteringFiler(b));
      case "utkast_liste": return json(await utkastListe());
      case "utkast_hent": return json(await utkastHent(b));
      case "utkast_lagre": return json(await utkastLagre(b));
      case "utkast_slett": return json(await utkastSlett(b));
      case "fil": return await fil(b);
      default: throw new Feil("Ukjent handling", 404);
    }
  } catch (e) {
    const f = e instanceof Feil ? e : new Feil((e as Error).message ?? "Ukjent feil", 500);
    return json({ feil: f.message }, f.status);
  }
});
