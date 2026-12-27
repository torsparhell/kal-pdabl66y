// Arkiv («foreningens minne», prøve 21.12.2026): leser dokumenter fra to delte disker i Google Drive og gjør dem søkbare.
//
// POENGET: teksten hentes og deles opp HER, på tjeneren. Den går aldri gjennom en språkmodell – null tokens per dokument.
// Søket er SQL-funksjonen arkiv.sok(spørsmål). Se supabase/migrasjoner/2026-12-21-arkiv_skjema.sql.
//
// TETTE SKOTT:
//  - Leser BARE de to diskene i arkiv.oppsett «disker» (sjekker driveId på hver eneste fil og nekter alt annet).
//  - Skriver BARE i skjemaet arkiv. Leser ingen andre tabeller, med ETT unntak: googleTilgang() henter innloggingen til
//    Google-kontoen som står i arkiv.oppsett («google_konto_id»). Ved flytting til et eget prosjekt byttes bare den funksjonen.
//  - Filer der tittel eller mappesti tyder på personopplysninger, leses som alt annet, men MERKES (dokument.mulig_personsak
//    med grunn), så en egen agent kan sortere dem ut før andre enn eieren får søke (eieren 21.12.2026).
//  - Bare lesing i Drive (drive.readonly). Ingenting endres eller slettes der.
//
// Kall (header x-arkiv = vault «arkiv_nokkel»; SQL: select arkiv.kjor(10)):
//   {handling:"indekser", antall:N}             les de neste N fra køen (én fil per kall, kjeder seg selv videre)
//   {handling:"indekser", ider:["…"], antall:N} legg disse i køen først
//   {handling:"finn"}                           finn filer på de to diskene som kan leses og ikke er kjent, og legg dem i køen (SQL: arkiv.kjor(1, 'finn'))
//   {handling:"embed", antall:N}                betydningsvektorer (gte-small, innebygd og gratis) for biter som mangler
//   {handling:"sporsmal", tekst:"…"}            vektoren til et spørsmål (brukes av arkiv.sok)
//   {handling:"sjekk"}                          hvilke Google-kontoer når diskene, og med hvilken tilgang (ingen innhold)
//   {handling:"sider", id:"…"}                 finn sidene uten tekst i en PDF som er lest før (SQL: arkiv.sidepumpe)
// Ingen betalte API-kall.
//
// DØRA TIL MACBOOKEN (23.12.2026, «Disk-arkivet … skal også lagre en OCR av bildene og pdfer»): workflowen arkiv-ocr.yml viser
// GitHubs OIDC-token (Authorization) i stedet for x-arkiv, og får BARE: neste fil fra køen, innholdet i den ene fila, og levere
// teksten. Den får en engangsbillett per fil – aldri navnet, Google-tokenet eller noe annet. Se arkiv-ocr/README.md.
//   {handling:"mac_neste", start:bool} · {handling:"mac_fil", billett, fra} · {handling:"mac_tekst", billett, sider} · {handling:"mac_feil", billett, kode}
// RETT FRA GOOGLE (27.12.2026, arkiv.oppsett «direkte» = paa): MacBooken henter fila selv med sin egen lesetilgang til de to diskene. Da
// (og bare da) får den fil-ID-en, og mac_fil er stengt, så filene aldri går gjennom Supabase i det stille.
//   {handling:"mac_del", billett, fra, sider}  sidene som er lest så langt i en stor fil · {handling:"mac_tilbake", billett}  legg fila tilbake
//   {handling:"mac_stopp", kode}  hvorfor den ga seg · {handling:"mac_tilgang"} og {handling:"mac_tilgang_svar", …}  kontroll av tilgangen

import postgres from "npm:postgres@3.4.5";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";

declare const EdgeRuntime: any;
declare const Supabase: any;

// Diskene (ID → navn) står i arkiv.oppsett («disker»), ikke i koden, siden repoet er offentlig (22.12.2026).
// Mangler raden, stopper alt: et tomt kart ville ellers sett ut som «ligger ikke på arkivdiskene» og slettet dokumentet.
type Disker = Record<string, string>;
export function lesDisker(verdi: unknown): Disker {
  let d: unknown = null;
  try { d = JSON.parse(String(verdi ?? "")); } catch { /* meldes under */ }
  const par = d && typeof d === "object" && !Array.isArray(d) ? Object.entries(d) : [];
  if (!par.length || par.some(([id, navn]) => !id.trim() || typeof navn !== "string" || !navn.trim())) throw new Error("arkiv.oppsett mangler «disker» (ID og navn)");
  return Object.fromEntries(par) as Disker;
}
async function hentDisker(): Promise<Disker> {
  const [o] = await sql`select verdi from arkiv.oppsett where nokkel = 'disker'`;
  return lesDisker(o?.verdi);
}

// Tittel eller mappe som tyder på personopplysninger → dokumentet merkes (mulig_personsak), men leses.
const PERSONVERN: [RegExp, string][] = [
  [/lønn/i, "lønn"],
  [/medlemsliste|medlemslister|medlemmer|medlemsregister/i, "medlemsliste"],
  [/jubilant/i, "jubilant"],
  [/(?<!lokomotiv)(?<!lok)personal/i, "personal"],
  [/syke?meld/i, "sykmelding"],
  [/f[øo]dselsn|personnummer|personnr/i, "fødselsnummer"],
  [/kontonummer|kontonr/i, "kontonummer"],
  [/oppsigelse/i, "oppsigelse"],
  [/advarsel/i, "advarsel"],
  [/varsling/i, "varsling"],
  [/deltaker ?list|deltager ?list|deltakeroversikt/i, "deltakerliste"],   // eieren 22.12.2026: lister over hvem som var med
  [/p[åa]meld/i, "påmelding"],
  [/\((svar|responses)\)/i, "skjemasvar"],                              // svararket til et Google-skjema
];
// NFC: filnavn lastet opp fra Mac har ofte æøå som bokstav + løst tegn, og da treffer ikke mønstrene.
export const personvern = (s: string) => { const n = s.normalize("NFC"); return PERSONVERN.filter(([r]) => r.test(n)).map(([, m]) => m).join(", ") || null; };

const MAKS_BYTES = 20 * 1024 * 1024;   // større filer leses ikke (status for_stor)
const MAKS_TEGN = 3_000_000;           // tak på tekst per dokument
const FIL_TID_MS = 90_000;             // tidsgrense per fil
const BIT_MAL = 1500;                  // ca. tegn per bit
const BIT_MAKS = 2000;
const OVERLAPP = 220;
const MAKS_LEDD = 400;

const URL_ = Deno.env.get("SUPABASE_URL")!;
const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2, idle_timeout: 20 });
const bakgrunn = (p: Promise<unknown>) => { try { EdgeRuntime.waitUntil(p); } catch { /* lokalt */ } };
const svar = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json" } });
const kort = (e: unknown) => String((e as Error)?.message ?? e).replace(/\s+/g, " ").slice(0, 300);

// ---------------- Google ----------------
// ENESTE sted som leser noe utenfor skjemaet arkiv: innloggingen (drive.readonly) til kontoen i arkiv.oppsett.
let husket = { token: "", til: 0 };   // samme token brukes om igjen så lenge arbeideren lever (Google gir en time)
async function googleTilgang(kontoId?: string): Promise<string> {
  if (!kontoId && husket.til > Date.now()) return husket.token;
  const o = await sql`select nokkel, verdi from arkiv.oppsett where nokkel in ('google_konto_id', 'google_klient_id')`;
  const verdi = (n: string) => o.find((r) => r.nokkel === n)?.verdi as string | undefined;
  const id = kontoId ?? verdi("google_konto_id");
  if (!id) throw new Error("arkiv.oppsett mangler google_konto_id");
  const [k] = await sql`select s.decrypted_secret as hemmelighet from public.brev_push_kontoer k
    join vault.decrypted_secrets s on s.id = k.hemmelighet_id where k.konto_id::text = ${id} and k.type = 'gmail'`;
  if (!k?.hemmelighet) throw new Error("Fant ikke Google-innloggingen til arkivkontoen");
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: verdi("google_klient_id") ?? "", refresh_token: k.hemmelighet, grant_type: "refresh_token" }),
    signal: AbortSignal.timeout(20000),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error("Google-innloggingen må fornyes (" + (j.error ?? r.status) + ")");
  if (!kontoId) husket = { token: j.access_token, til: Date.now() + 40 * 60_000 };
  return j.access_token;
}

async function drive(token: string, sti: string, sig?: AbortSignal): Promise<Response> {
  return await fetch("https://www.googleapis.com/drive/v3/" + sti, { headers: { authorization: `Bearer ${token}` }, signal: sig ?? AbortSignal.timeout(30000) });
}

async function driveFeil(r: Response): Promise<string> {
  let grunn = "";
  try { const j = await r.json(); grunn = j?.error?.errors?.[0]?.reason ?? j?.error?.status ?? ""; } catch { /* ikke JSON */ }
  return `Drive ${r.status}${grunn ? " " + grunn : ""}`;
}

// Mappestien, fra disken og ned. Hver mappe slås opp én gang og huskes i arkiv.mappe.
async function mappesti(token: string, forelder: string | undefined, disk: string): Promise<string> {
  const deler: string[] = [];
  let id = forelder;
  for (let i = 0; id && id !== disk && i < 25; i++) {
    let [m] = await sql`select navn, forelder from arkiv.mappe where id = ${id}`;
    if (!m) {
      const r = await drive(token, `files/${id}?supportsAllDrives=true&fields=id,name,parents,driveId`);
      if (!r.ok) throw new Error("mappe: " + await driveFeil(r));
      const f = await r.json();
      if (f.driveId !== disk) throw new Error("mappe utenfor disken");
      m = { navn: f.name as string, forelder: (f.parents?.[0] ?? null) as string | null } as any;
      await sql`insert into arkiv.mappe (id, navn, forelder, disk) values (${id}, ${m.navn}, ${m.forelder}, ${disk}) on conflict (id) do nothing`;
    }
    deler.unshift(m.navn);
    id = m.forelder ?? undefined;
  }
  return deler.join(" / ");
}

// ---------------- Tekst ut av filene ----------------
type Uttrekk = { sider: string[]; medSidetall: boolean; delvis?: string };
// Edge dreper arbeideren etter ca. 2 s regnetid. Tunge filer leses derfor så langt budsjettet rekker (og merkes «delvis lest»)
// i stedet for å bli drept gang på gang (22.12.2026).
const REGNETID_MS = 1000;
const XLSX_LETT_BYTES = 300 * 1024;   // større regneark: bare tekstene (sharedStrings), ikke hele arket

const G_EKSPORT: Record<string, string> = {
  "application/vnd.google-apps.document": "text/plain",
  "application/vnd.google-apps.spreadsheet": "text/csv",   // bare første ark
  "application/vnd.google-apps.presentation": "text/plain",
};
const OX = "application/vnd.openxmlformats-officedocument.", OD = "application/vnd.oasis.opendocument.";
const TYPE_AV_MIME: Record<string, string> = {
  "application/pdf": "pdf", "text/plain": "tekst", "text/csv": "tekst", "text/markdown": "tekst", "text/html": "html",
  [OX + "wordprocessingml.document"]: "docx", [OX + "wordprocessingml.template"]: "docx", "application/vnd.ms-word.document.macroenabled.12": "docx",
  [OX + "spreadsheetml.sheet"]: "xlsx", [OX + "spreadsheetml.template"]: "xlsx", "application/vnd.ms-excel.sheet.macroenabled.12": "xlsx", "application/vnd.ms-excel.sheet.binary.macroenabled.12": "xls",
  [OX + "presentationml.presentation"]: "pptx", [OX + "presentationml.slideshow"]: "pptx", [OX + "presentationml.template"]: "pptx", "application/vnd.ms-powerpoint.presentation.macroenabled.12": "pptx",
  "application/msword": "doc", "application/vnd.ms-excel": "xls", "application/vnd.ms-powerpoint": "ppt",
  "application/rtf": "rtf", "text/rtf": "rtf", [OD + "text"]: "odf", [OD + "spreadsheet"]: "odf", [OD + "presentation"]: "odf", [OD + "text-template"]: "odf",
  "message/rfc822": "epost",
};
const TYPE_AV_ENDELSE: Record<string, string> = {
  pdf: "pdf", txt: "tekst", csv: "tekst", md: "tekst", htm: "html", html: "html", docx: "docx", dotx: "docx", docm: "docx",
  xlsx: "xlsx", xlsm: "xlsx", xltx: "xlsx", xlsb: "xls", pptx: "pptx", ppsx: "pptx", potx: "pptx", pptm: "pptx", doc: "doc", dot: "doc", xls: "xls", xlt: "xls",
  ppt: "ppt", pps: "ppt", pot: "ppt", rtf: "rtf", odt: "odf", ods: "odf", odp: "odf", ott: "odf", eml: "epost",
  jpg: "bilde", jpeg: "bilde", png: "bilde", heic: "bilde", tif: "bilde", tiff: "bilde", gif: "bilde", bmp: "bilde", webp: "bilde",
};
/** Hva slags fil dette er. Filendelsen brukes bare når Drive ikke kjenner filtypen (gamle filer ligger ofte som «octet-stream»). */
export function filtype(mime: string, navn = ""): string {
  const m = mime.toLowerCase();
  if (G_EKSPORT[m]) return "google";
  if (TYPE_AV_MIME[m]) return TYPE_AV_MIME[m];
  if (m.startsWith("image/")) return /svg|dwg|dxf/.test(m) ? "annet" : "bilde";
  if (/^(video|audio)\/|^application\/vnd\.google-apps\./.test(m)) return "annet";
  return TYPE_AV_ENDELSE[navn.toLowerCase().match(/\.([a-z0-9]{2,5})$/)?.[1] ?? ""] ?? "annet";
}
const EDGE_TYPER = ["google", "pdf", "tekst", "html", "docx", "xlsx", "pptx", "doc", "xls", "ppt", "rtf", "odf", "epost"];   // leses her
const MAC_TYPER = ["pdf", "bilde", "docx", "xlsx", "pptx", "doc", "rtf"];   // MacBooken kan lese (bilder alltid, resten når det stopper her)

const xmlTekst = (x: string) => x.replace(/<\/a:p>|<a:br\s*\/?>/g, "\n").replace(/<[^>]+>/g, "")
  .replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)));

/** Gamle tekstfiler er ofte Windows-1252: da blir æøå til «�» når de leses som UTF-8. */
export const dekod = (b: Uint8Array) => { const t = new TextDecoder().decode(b); return t.includes("\ufffd") ? new TextDecoder("windows-1252").decode(b) : t; };
const utenTagger = (x: string) => xmlTekst(x.replace(/<(script|style)[\s\S]*?<\/\1>/gi, " ").replace(/<\/(p|div|tr|li|h\d|table)>|<br\s*\/?>/gi, "\n").replace(/<\/t[dh]>/gi, "\t")).replace(/&nbsp;/g, " ");

/** RTF: bare teksten. Grupper som ikke er tekst (skrifttabell, farger, bilder, feltkoder) hoppes over. */
export function rtfTekst(x: string): string {
  const ut: string[] = [], stabel: boolean[] = [];
  let hopp = false, uc = 1, spis = 0;
  const legg = (t: string) => { if (spis > 0) { spis--; return; } if (!hopp) ut.push(t); };
  for (const m of x.matchAll(/\\([a-z]{1,32})(-?\d+)? ?|\\'([0-9a-f]{2})|\\([^a-z])|([{}])|\r?\n|([^\\{}\r\n]+)/gi)) {
    if (m[5] === "{") stabel.push(hopp);
    else if (m[5] === "}") { hopp = stabel.pop() ?? false; spis = 0; }
    else if (m[1]) {
      const o = m[1];
      if (/^(fonttbl|colortbl|stylesheet|info|pict|object|themedata|listtable|listoverridetable|rsidtbl|generator|datastore|latentstyles|xmlnstbl|fldinst)$/.test(o)) hopp = true;
      else if (o === "uc") uc = Number(m[2] ?? 1);
      else if (o === "u") { if (!hopp) ut.push(String.fromCharCode((Number(m[2]) + 65536) % 65536)); spis = uc; }
      else if (/^(par|line|row|sect|page)$/.test(o)) { if (!hopp) ut.push("\n"); }
      else if (o === "tab" || o === "cell") { if (!hopp) ut.push("\t"); }
    } else if (m[3]) legg(new TextDecoder("windows-1252").decode(new Uint8Array([parseInt(m[3], 16)])));
    else if (m[4] === "*") hopp = true;
    else if (m[4] === "~") legg(" ");
    else if (m[4] && "\\{}".includes(m[4])) legg(m[4]);
    else if (m[6]) { let t = m[6]; if (spis > 0) { const n = Math.min(spis, t.length); t = t.slice(n); spis -= n; } if (t && !hopp) ut.push(t); }
  }
  return ut.join("");
}

/** Tekst fra gamle .ppt: tekstatomene i strømmen «PowerPoint Document», i rekkefølge (0x0FA0 = UTF-16, 0x0FA8 = én byte per tegn). */
export function pptTekst(d: Uint8Array): string {
  const v = new DataView(d.buffer, d.byteOffset, d.byteLength), ut: string[] = [];
  const gaa = (fra: number, til: number) => {
    for (let p = fra; p + 8 <= til;) {
      const ver = v.getUint16(p, true) & 0xf, type = v.getUint16(p + 2, true), n = v.getUint32(p + 4, true), slutt = Math.min(p + 8 + n, til);
      if (type === 0x03f8) { p = slutt; continue; }   // malen («Klikk for å redigere …»)
      if (ver === 0xf) gaa(p + 8, slutt);
      else if (type === 0x0fa0) ut.push(new TextDecoder("utf-16le").decode(d.subarray(p + 8, slutt)));
      else if (type === 0x0fa8) ut.push(new TextDecoder("windows-1252").decode(d.subarray(p + 8, slutt)));
      p = slutt;
    }
  };
  gaa(0, d.length);
  return [...new Set(ut.map((t) => t.replace(/[\r\u000b]/g, "\n").trim()))].filter((t) => t && t !== "*").join("\n\n");   // samme tekst ligger ofte to ganger
}

const TEGN_PER_SIDE = 25;   // færre tegn enn dette på en PDF-side = siden har ikke tekstlag (trolig skannet)
export const tommeSider = (sider: string[]) => sider.flatMap((s, i) => s.replace(/\s/g, "").length < TEGN_PER_SIDE ? [i + 1] : []);

/** Mange gamle «.doc» og «.xls» er egentlig noe annet: innholdet avgjør, ikke navnet. */
export function ekteType(type: string, bytes: Uint8Array): string {
  if (!["doc", "xls", "ppt"].includes(type)) return type;
  const hode = dekod(bytes.subarray(0, 200)).trimStart();
  if (hode.startsWith("{\\rtf")) return "rtf";
  if (/^(<!doctype|<html|<table)/i.test(hode)) return "html";
  if (hode.startsWith("%PDF")) return "pdf";
  if (hode.startsWith("PK")) return type === "doc" ? "docx" : type === "ppt" ? "pptx" : type;
  return type;
}

async function trekkUt(type: string, bytes: Uint8Array): Promise<Uttrekk> {
  if (type === "google" || type === "tekst") return { sider: [dekod(bytes)], medSidetall: false };
  if (type === "html") return { sider: [utenTagger(dekod(bytes))], medSidetall: false };
  if (type === "rtf") return { sider: [rtfTekst(new TextDecoder("windows-1252").decode(bytes))], medSidetall: false };
  if (type === "epost") {   // .eml-filer noen har lagret på disken
    const Leser = (await import("npm:postal-mime@2.4.4")).default;
    const e = await new Leser().parse(bytes);
    const navn = (a: any) => a ? [a].flat().map((x: any) => x.name || x.address || "").filter(Boolean).join(", ") : "";
    const topp = [["Emne", e.subject], ["Fra", navn(e.from)], ["Til", navn(e.to)], ["Dato", e.date], ["Vedlegg", (e.attachments ?? []).map((a: any) => a.filename).filter(Boolean).join(", ")]];
    return { sider: [topp.filter(([, v]) => v).map(([k, v]) => `${k}: ${v}`).join("\n") + "\n\n" + (e.text || utenTagger(e.html ?? ""))], medSidetall: false };
  }
  if (type === "odf") {
    const { unzipSync, strFromU8 } = await import("npm:fflate@0.8.4");
    const x = unzipSync(bytes, { filter: (f: { name: string }) => f.name === "content.xml" })["content.xml"];
    return { sider: [x ? xmlTekst(strFromU8(x).replace(/<\/text:(p|h)>|<text:line-break\/>/g, "\n").replace(/<text:(s|tab)\b[^>]*>/g, " ")) : ""], medSidetall: false };
  }
  if (type === "doc") {
    const Uttrekker = (await import("npm:word-extractor@1.0.4")).default;
    const { Buffer } = await import("node:buffer");
    const d = await new Uttrekker().extract(Buffer.from(bytes));
    const deler = [d.getHeaders({ includeFooters: false }), d.getBody(), d.getTextboxes({ includeHeadersAndFooters: false }), d.getFootnotes(), d.getEndnotes()];
    return { sider: [deler.map((t: string) => (t ?? "").trim()).filter(Boolean).join("\n\n")], medSidetall: false };
  }
  if (type === "ppt") {
    const X = await import("npm:@e965/xlsx@0.20.3");
    const strom = X.CFB.find(X.CFB.read(bytes, { type: "array" }), "PowerPoint Document");
    if (!strom?.content) throw new Error("ikke en PowerPoint-fil");
    return { sider: [pptTekst(new Uint8Array(strom.content as any))], medSidetall: false };
  }
  if (type === "pdf") {
    const { getDocumentProxy, extractText } = await import("npm:unpdf@0.12.1");
    const pdf = await getDocumentProxy(bytes);
    if (bytes.length < 1024 * 1024) {
      const { text } = await extractText(pdf, { mergePages: false });
      return { sider: (Array.isArray(text) ? text : [text]).map((s: unknown) => String(s ?? "")), medSidetall: true };
    }
    // Stor PDF: side for side, og stopp når regnetiden er brukt opp.
    const sider: string[] = [];
    let brukt = 0, delvis: string | undefined;
    for (let i = 1; i <= pdf.numPages; i++) {
      const t0 = performance.now();
      const side = await pdf.getPage(i);
      const innhold = await side.getTextContent();
      sider.push(innhold.items.map((x: any) => (x.str ?? "") + (x.hasEOL ? "\n" : "")).join(""));
      try { side.cleanup(); } catch { /* ikke viktig */ }
      brukt += performance.now() - t0;
      if (brukt > REGNETID_MS && i < pdf.numPages) { delvis = `${i} av ${pdf.numPages} sider`; break; }
    }
    return { sider, medSidetall: true, delvis };
  }
  if (type === "docx") {
    const mammoth = (await import("npm:mammoth@1.12.3")).default;
    const { Buffer } = await import("node:buffer");
    const r = await mammoth.extractRawText({ buffer: Buffer.from(bytes) });
    return { sider: [r.value ?? ""], medSidetall: false };
  }
  if (type === "pptx") {
    const { unzipSync, strFromU8 } = await import("npm:fflate@0.8.4");
    const filer = unzipSync(bytes, { filter: (f: { name: string }) => /^ppt\/slides\/slide\d+\.xml$/.test(f.name) });
    const navn = Object.keys(filer).sort((a, b) => Number(a.match(/\d+/)![0]) - Number(b.match(/\d+/)![0]));
    return { sider: navn.map((n) => xmlTekst(strFromU8(filer[n]))), medSidetall: true };
  }
  if (type === "xlsx" && bytes.length > XLSX_LETT_BYTES) {
    const { unzipSync, strFromU8 } = await import("npm:fflate@0.8.4");
    const filer = unzipSync(bytes, { filter: (f: { name: string }) => f.name === "xl/sharedStrings.xml" });
    const x = filer["xl/sharedStrings.xml"];
    const tekst = x ? xmlTekst(strFromU8(x).slice(0, MAKS_TEGN).replace(/<\/si>/g, "\n")) : "";
    return { sider: [tekst], medSidetall: false, delvis: "bare tekstene, ikke tallene (stort regneark)" };
  }
  if (type === "xlsx" || type === "xls") {
    const XLSXlib = await import("npm:@e965/xlsx@0.20.3");
    const bok = XLSXlib.read(bytes, { type: "array" });
    return { sider: bok.SheetNames.map((n: string) => `Ark: ${n}\n` + XLSXlib.utils.sheet_to_csv(bok.Sheets[n], { blankrows: false })), medSidetall: false };
  }
  throw new Error("ikke_stottet");
}

const rens = (s: string) => s.replace(/\u0000/g, "").replace(/\r\n?/g, "\n").replace(/[ \t\u00a0]+/g, " ").replace(/ ?\n ?/g, "\n").replace(/\n{3,}/g, "\n\n").replace(/,{4,}/g, ",,,").trim();

// Deler i biter på ca. BIT_MAL tegn, helst på avsnittsgrenser, med litt overlapp så et treff ikke deles i to.
export function delIBiter(sider: string[], medSidetall: boolean): { tekst: string; side: number | null }[] {
  const avsnitt: { t: string; side: number }[] = [];
  sider.forEach((s, i) => {
    for (const a of rens(s).split(/\n\s*\n/)) {
      let t = a.trim();
      if (!t) continue;
      while (t.length > BIT_MAKS) {   // kjempeavsnitt (tabeller, PDF uten avsnitt): del på setning, linje eller mellomrom
        const bit = t.slice(0, BIT_MAL);
        let kutt = Math.max(bit.lastIndexOf(". "), bit.lastIndexOf("\n"));
        if (kutt < BIT_MAL * 0.5) kutt = bit.lastIndexOf(" ");
        if (kutt < BIT_MAL * 0.5) kutt = BIT_MAL - 1;
        avsnitt.push({ t: t.slice(0, kutt + 1).trim(), side: i + 1 });
        t = t.slice(kutt + 1).trim();
      }
      if (t) avsnitt.push({ t, side: i + 1 });
    }
  });
  const ut: { tekst: string; side: number | null }[] = [];
  let naa = "", side = 0, nytt = false;
  const ferdig = () => { if (nytt && naa.trim()) ut.push({ tekst: naa.trim(), side: medSidetall ? side : null }); };
  for (const a of avsnitt) {
    if (naa && naa.length + a.t.length + 2 > BIT_MAL) {
      ferdig();
      let hale = naa.slice(-OVERLAPP);
      const start = hale.search(/(?<=[.!?\n] ?)\S/);
      hale = start > 0 ? hale.slice(start) : hale.slice(hale.indexOf(" ") + 1);
      naa = hale.trim(); side = a.side; nytt = false;
    }
    if (!naa) side = a.side;
    naa += (naa ? "\n\n" : "") + a.t; nytt = true;
  }
  ferdig();
  return ut;
}

// ---------------- Én fil ----------------
type Resultat = { status: string; biter?: number; tegn?: number; feil?: string };

type Meta = { disk: string; tittel: string; mime: string; mappesti: string; endret: string; storrelse: number | null; lenke: string | null };
type Bit = { tekst: string; side: number | null; ocr?: boolean; nr?: number };
type Side = { side: number; metode: string; tegn: number; maal: Record<string, number> | null };   // én side lest på MacBooken (arkiv.side)

/** ENESTE sted som lagrer teksten til et dokument. `mac`: teksten kom fra MacBooken (da er dokumentet ferdig der også). */
async function lagreDokument(id: string, meta: Meta, r: Resultat, biter: Bit[] | null, sider: number | null, v: { tomme?: number[] | null; mac?: Side[] } = {}): Promise<Resultat> {
  const person = personvern(`${meta.tittel} / ${meta.mappesti}`);   // bare et merke – fila leses likevel
  const kilde = !biter ? null : biter.every((b) => b.ocr) ? "ocr" : biter.some((b) => b.ocr) ? "blandet" : "tekstlag";
  await sql.begin(async (t: any) => {
    await t`delete from arkiv.bit where dokument = ${id}`;
    await t`delete from arkiv.side where dokument = ${id}`;
    await t`delete from arkiv.mac_del where dokument = ${id}`;
    for (let i = 0; i < (biter?.length ?? 0); i += 100) {
      const rader = biter!.slice(i, i + 100).map((b, j) => ({ dokument: id, nr: b.nr ?? i + j + 1, tekst: b.tekst, side: b.side, ocr: b.ocr === true }));
      await t`insert into arkiv.bit (dokument, nr, tekst, side, ocr, tsv)
        select x.dokument, x.nr, x.tekst, x.side, x.ocr, to_tsvector('norwegian', arkiv.norm(x.tekst))
        from jsonb_to_recordset(${t.json(rader)}::jsonb) x(dokument text, nr int, tekst text, side int, ocr boolean)`;
    }
    await t`update arkiv.dokument set disk = ${meta.disk}, tittel = ${meta.tittel}, mime = ${meta.mime}, mappesti = ${meta.mappesti},
      endret = ${meta.endret}, storrelse = ${meta.storrelse}, lenke = ${meta.lenke}, status = ${r.status}, feil = ${r.feil ?? null},
      tekst_tegn = ${r.tegn ?? null}, biter = ${r.biter ?? null}, sider = ${sider}, indeksert = now(), kilde = ${kilde}, tomme_sider = ${v.tomme ?? null}::int[],
      mac = ${v.mac ? "ferdig" : null}, mac_forsok = 0, mac_billett = null, tsv = arkiv.navn_tsv(${meta.tittel}, ${meta.mappesti}),
      fnr_i_tekst = exists (select 1 from arkiv.bit b where b.dokument = ${id} and arkiv.har_fnr(b.tekst))
      where drive_id = ${id}`;
    await t`update arkiv.dokument set mulig_personsak = ${person !== null}::boolean or fnr_i_tekst,
      personsak_grunn = nullif(concat_ws(', ', ${person}::text, case when fnr_i_tekst then 'fødselsnummer i teksten' end), '') where drive_id = ${id}`;
    if (v.mac?.length) {
      await t`insert into arkiv.side (dokument, side, metode, tegn, maal)
        select ${id}, x.side, x.metode, x.tegn, x.maal from jsonb_to_recordset(${t.json(v.mac)}::jsonb) x(side int, metode text, tegn int, maal jsonb)`;
      await t`select arkiv.kvalitet_beregn(${id})`;
    }
    // Tekniske grunner til at innholdet ikke er lest, samles også i hoppet_over.
    if (r.status === "for_stor" || r.status === "ikke_stottet") {
      await t`insert into arkiv.hoppet_over (drive_id, disk, tittel, mappesti, mime, endret, grunn)
        values (${id}, ${meta.disk}, ${meta.tittel}, ${meta.mappesti}, ${meta.mime}, ${meta.endret}, ${r.status + (r.feil ? ": " + r.feil : "")})
        on conflict (drive_id) do update set tittel = excluded.tittel, mappesti = excluded.mappesti, mime = excluded.mime, endret = excluded.endret, grunn = excluded.grunn, tid = now()`;
    } else {
      await t`delete from arkiv.hoppet_over where drive_id = ${id}`;
    }
  });
  return r;
}

async function lesFil(token: string, id: string, sig: AbortSignal): Promise<Resultat> {
  const disker = await hentDisker();   // først: uten kartet leses og slettes ingenting
  const mr = await drive(token, `files/${id}?supportsAllDrives=true&fields=id,name,mimeType,size,modifiedTime,driveId,parents,webViewLink,trashed`);
  if (!mr.ok) {
    const feil = "metadata: " + await driveFeil(mr);
    await sql`update arkiv.dokument set status = 'feil', feil = ${feil}, indeksert = now() where drive_id = ${id}`;
    return { status: "feil", feil };
  }
  const f = await mr.json();

  // SKOTTET: bare de to diskene. Alt annet nektes, og ingenting om fila lagres.
  const disk = disker[f.driveId ?? ""];
  if (!disk) {
    await sql`insert into arkiv.hoppet_over (drive_id, grunn) values (${id}, 'nektet: ligger ikke på arkivdiskene') on conflict (drive_id) do update set grunn = excluded.grunn, tid = now()`;
    await sql`delete from arkiv.dokument where drive_id = ${id}`;
    return { status: "nektet" };
  }
  if (f.trashed) { await sql`delete from arkiv.dokument where drive_id = ${id}`; return { status: "i_papirkurven" }; }

  const sti = await mappesti(token, f.parents?.[0], f.driveId);
  const storrelse = f.size ? Number(f.size) : null;
  const meta = { disk, tittel: f.name as string, mime: f.mimeType as string, mappesti: sti, endret: f.modifiedTime as string, storrelse, lenke: (f.webViewLink ?? null) as string | null };

  const lagre = (r: Resultat, biter: Bit[] | null, sider: number | null, tomme: number[] | null = null) => lagreDokument(id, meta, r, biter, sider, { tomme });

  let type = filtype(meta.mime, meta.tittel);
  if (!EDGE_TYPER.includes(type)) return await lagre({ status: "ikke_stottet", feil: meta.mime.split("/").pop()!.slice(0, 60) }, null, null);
  if (storrelse !== null && storrelse > MAKS_BYTES && !G_EKSPORT[meta.mime]) return await lagre({ status: "for_stor", feil: `${Math.round(storrelse / 1048576)} MB` }, null, null);

  const eksport = G_EKSPORT[meta.mime];
  const r = await drive(token, eksport ? `files/${id}/export?mimeType=${encodeURIComponent(eksport)}` : `files/${id}?alt=media&supportsAllDrives=true`, sig);
  if (!r.ok) {
    const fe = await driveFeil(r);
    return await lagre(/exportSizeLimitExceeded/.test(fe) ? { status: "for_stor", feil: "for stor for eksport fra Google" } : { status: "feil", feil: "henting: " + fe }, null, null);
  }
  const bytes = new Uint8Array(await r.arrayBuffer());
  if (bytes.length > MAKS_BYTES) return await lagre({ status: "for_stor", feil: `${Math.round(bytes.length / 1048576)} MB` }, null, null);

  let u: Uttrekk;
  try { type = ekteType(type, bytes); u = await trekkUt(type, bytes); }
  catch (e) { return await lagre({ status: "feil", feil: "uttrekk: " + ((e as Error)?.name ?? "") + " " + kort(e).slice(0, 120) }, null, null); }

  let tegn = 0;
  const sider: string[] = [];
  for (const s of u.sider) { if (tegn >= MAKS_TEGN) { sider.push(""); continue; } const t = s.slice(0, MAKS_TEGN - tegn); sider.push(t); tegn += t.length; }
  const biter = delIBiter(sider, u.medSidetall);
  const lest = biter.reduce((n, b) => n + b.tekst.replace(/\s/g, "").length, 0);
  const antSider = u.medSidetall ? u.sider.length : null;
  if (type === "pdf" && lest < Math.max(80, 40 * u.sider.length)) {
    return await lagre({ status: "trenger_ocr", tegn: lest, feil: `${u.sider.length} sider uten tekstlag` }, null, antSider);
  }
  if (lest < 20) return await lagre({ status: "tom", tegn: lest }, null, antSider);
  return await lagre({ status: "ok", biter: biter.length, tegn: biter.reduce((n, b) => n + b.tekst.length, 0),
    feil: u.delvis ? "delvis lest: " + u.delvis : undefined }, biter, antSider, type === "pdf" ? tommeSider(u.sider) : null);
}

// ---------------- Køen ----------------
async function nesteLedd(nokkel: string, inn: Record<string, unknown>) {
  await fetch(`${URL_}/functions/v1/arkiv-indekser`, {
    method: "POST", headers: { "content-type": "application/json", "x-arkiv": nokkel }, body: JSON.stringify(inn), signal: AbortSignal.timeout(20000),
  }).then((r) => r.body?.cancel()).catch(() => {});
}

async function indekser(nokkel: string, igjen: number, kjede: string, ledd: number) {
  // Filer som ble stående i «henter» (kjøringen ble drept av tid, minne eller CPU): merk dem, så de ikke blokkerer.
  await sql`update arkiv.dokument set status = 'feil', feil = 'avbrutt (tid, minne eller CPU-grense i Edge)'
    where status = 'henter' and indeksert < now() - interval '4 minutes'`;
  const [d] = await sql`update arkiv.dokument set status = 'henter', forsok = forsok + 1, indeksert = now()
    where drive_id = (select drive_id from arkiv.dokument where status = 'ko' order by rekkefolge nulls last, lagt_i_ko, drive_id limit 1 for update skip locked)
    returning drive_id`;
  if (!d) return;
  const start = Date.now();
  let res: Resultat;
  const avbryt = new AbortController();
  const klokke = setTimeout(() => avbryt.abort(), FIL_TID_MS);
  try {
    const token = await googleTilgang();
    res = await Promise.race([
      lesFil(token, d.drive_id, avbryt.signal),
      new Promise<Resultat>((_, nei) => setTimeout(() => nei(new Error(`tidsgrense ${FIL_TID_MS / 1000} s`)), FIL_TID_MS + 2000)),
    ]);
  } catch (e) {
    res = { status: "feil", feil: kort(e) };
    await sql`update arkiv.dokument set status = 'feil', feil = ${res.feil!}, indeksert = now() where drive_id = ${d.drive_id}`.catch(() => {});
  } finally { clearTimeout(klokke); }
  const ms = Date.now() - start;
  await sql`update arkiv.dokument set ms = ${ms} where drive_id = ${d.drive_id}`.catch(() => {});
  await sql`insert into arkiv.kjoringslogg (kjede, ledd, handling, drive_id, status, ms, biter, tegn, feil)
    values (${kjede}, ${ledd}, 'indekser', ${d.drive_id}, ${res.status}, ${ms}, ${res.biter ?? null}, ${res.tegn ?? null}, ${res.feil ?? null})`.catch(() => {});
  if (igjen > 1 && ledd < MAKS_LEDD) await nesteLedd(nokkel, { handling: "indekser", antall: igjen - 1, kjede, ledd: ledd + 1 });
}

// ---------------- Finn nye, endrede og slettede filer ----------------
// Går gjennom fillista på de to diskene (leser ingen filer) og legger den i arkiv.funnet. SQL-funksjonen arkiv.finn_avslutt() sammenligner
// med det som er kjent: nye og endrede filer legges i køen, flyttede og omdøpte får ny sti, og slettede fjernes fra søket.
// Kjøres hver natt (cron «arkiv-finn»). Svaret står i kjoringslogg (biter = nye og endrede, tegn = filer sett, feil = opptelling).
type DriveFil = { id: string; name: string; mimeType: string; driveId?: string; parents?: string[]; modifiedTime: string; size?: string; webViewLink?: string };
export function stiAv(mapper: Map<string, { navn: string; forelder: string | null }>, forelder: string | undefined, disk: string): string {
  const deler: string[] = [];
  for (let id = forelder ?? null, i = 0; id && id !== disk && i < 25; i++) { const m = mapper.get(id); if (!m) break; deler.unshift(m.navn); id = m.forelder; }
  return deler.join(" / ");
}
async function finn(kjede: string) {
  const start = Date.now();
  let nye = 0, sett = 0, melding = "", status = "ok";
  try {
    const token = await googleTilgang();
    await sql`truncate arkiv.funnet`;
    for (const [disk, disknavn] of Object.entries(await hentDisker())) {
      const mapper = new Map<string, { navn: string; forelder: string | null }>(), filer: DriveFil[] = [];
      let side: string | undefined;
      do {
        const q = new URLSearchParams({ corpora: "drive", driveId: disk, includeItemsFromAllDrives: "true", supportsAllDrives: "true", pageSize: "1000",
          fields: "nextPageToken,incompleteSearch,files(id,name,mimeType,driveId,parents,modifiedTime,size,webViewLink)", q: "trashed = false" });
        if (side) q.set("pageToken", side);
        const r = await drive(token, "files?" + q);
        if (!r.ok) throw new Error("liste: " + await driveFeil(r));
        const j = await r.json();
        if (j.incompleteSearch) throw new Error("liste: Drive ga en ufullstendig liste");
        for (const f of (j.files ?? []) as DriveFil[]) {
          if (f.driveId !== disk) continue;   // SKOTTET
          if (f.mimeType === "application/vnd.google-apps.folder") mapper.set(f.id, { navn: f.name, forelder: f.parents?.[0] ?? null });
          else filer.push(f);
        }
        side = j.nextPageToken;
      } while (side);
      sett += filer.length;
      const mrader = [...mapper].map(([id, m]) => ({ id, navn: m.navn, forelder: m.forelder, disk }));
      if (mrader.length) await sql`insert into arkiv.mappe (id, navn, forelder, disk) select x.id, x.navn, x.forelder, x.disk
        from jsonb_to_recordset(${sql.json(mrader)}::jsonb) x(id text, navn text, forelder text, disk text)
        where not exists (select 1 from arkiv.mappe m where m.id = x.id and m.navn is not distinct from x.navn and m.forelder is not distinct from x.forelder)
        on conflict (id) do update set navn = excluded.navn, forelder = excluded.forelder, hentet = now()`;
      for (let i = 0; i < filer.length; i += 1000) {
        const rader = filer.slice(i, i + 1000).map((f) => {
          const sti = stiAv(mapper, f.parents?.[0], disk), storrelse = f.size ? Number(f.size) : null, type = filtype(f.mimeType, f.name);
          return { drive_id: f.id, disk: disknavn, tittel: f.name, mime: f.mimeType, mappesti: sti, endret: f.modifiedTime, storrelse,
            lenke: f.webViewLink ?? null, type, hvem: hvemLeser(type, storrelse), person: personvern(`${f.name} / ${sti}`) };
        });
        await sql`insert into arkiv.funnet select * from jsonb_populate_recordset(null::arkiv.funnet, ${sql.json(rader)}::jsonb) on conflict do nothing`;
      }
    }
    const [x] = await sql`select nye, melding from arkiv.finn_avslutt(${sett}::int)`;
    nye = x.nye; melding = x.melding;
  } catch (e) { status = "feil"; melding = kort(e); }
  await sql`insert into arkiv.kjoringslogg (kjede, ledd, handling, status, ms, biter, tegn, feil)
    values (${kjede}, 0, 'finn', ${status}, ${Date.now() - start}, ${nye}, ${sett}, ${melding})`.catch(() => {});
}
/** edge = leses her, mac = MacBooken (bilder og det som er for stort her), navn = kan bare finnes på navn og mappe. */
export function hvemLeser(type: string, storrelse: number | null): string {
  if (type === "google") return "edge";
  if (EDGE_TYPER.includes(type)) return (storrelse ?? 0) <= MAKS_BYTES ? "edge" : MAC_TYPER.includes(type) ? "mac" : "navn";
  return MAC_TYPER.includes(type) ? "mac" : "navn";
}

// Sidene uten tekst i en PDF som ble lest før 23.12.2026. Endrer ingenting annet enn dokument.tomme_sider.
async function finnTommeSider(id: string) {
  const token = await googleTilgang(), disker = await hentDisker();
  const m = await (await drive(token, `files/${id}?supportsAllDrives=true&fields=driveId,trashed,size`)).json();
  if (!disker[m.driveId ?? ""] || m.trashed || Number(m.size ?? 0) > MAKS_BYTES) return;
  const r = await drive(token, `files/${id}?alt=media&supportsAllDrives=true`, AbortSignal.timeout(60000));
  if (!r.ok) throw new Error("henting: " + await driveFeil(r));
  const u = await trekkUt("pdf", new Uint8Array(await r.arrayBuffer()));
  await sql`update arkiv.dokument set tomme_sider = ${tommeSider(u.sider)}::int[] where drive_id = ${id} and status = 'ok'`;
}

// ---------------- Døra til MacBooken ----------------
const UTSTEDER = "https://token.actions.githubusercontent.com";
const JWKS = createRemoteJWKSet(new URL(`${UTSTEDER}/.well-known/jwks`));
const REPO = "torsparhell/kal-pdabl66y";
/** Bare arkiv-ocr.yml på main i vårt eget repo, startet av planen eller for hånd, på en selvdrevet maskin. */
export function slipperInn(k: Record<string, unknown>): boolean {
  return k.repository === REPO && k.ref === "refs/heads/main" && k.workflow_ref === `${REPO}/.github/workflows/arkiv-ocr.yml@refs/heads/main`
    && (k.event_name === "schedule" || k.event_name === "workflow_dispatch") && k.runner_environment === "self-hosted";
}
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const DEL_BYTES = 24 * 1024 * 1024;       // store filer hentes i deler, så ikke én overføring kan ryke på tidsgrensen
const BILDE_PIKSLER = 2400;               // bilder hentes nedskalert fra Google: nok til OCR, og en brøkdel av trafikken (Supabase: 5 GB ut i måneden). -rw = WebP, omtrent halv størrelse
const nedskaleres = (type: string, mime: string) => type === "bilde" && !/tiff?$/i.test(mime);   // TIFF kan ha flere sider: hentes hel
const MAC_FEIL: Record<string, string> = { last: "låst med passord", ugyldig: "fila kan ikke åpnes", tid: "tok for lang tid", henting: "fikk ikke hentet fila", stoppet: "leseren stoppet" };

/** Det MacBooken leverer: {sider:[{t, ocr, maal}], medSidetall}. Null når det ikke ser riktig ut. Hver side får egne biter, så én side kan leses på nytt alene. */
export function macSider(inn: any): { biter: Bit[]; sider: Side[]; delvis?: string } | null {
  if (!Array.isArray(inn?.sider) || !inn.sider.length || inn.sider.length > 5000 || inn.sider.some((s: any) => typeof s?.t !== "string")) return null;
  const biter: Bit[] = [], sider: Side[] = [];
  let tegn = 0, delvis: string | undefined;
  inn.sider.forEach((s: any, i: number) => {
    const t = s.t.slice(0, Math.max(0, MAKS_TEGN - tegn)); tegn += t.length;
    if (t.length < s.t.length) delvis = "teksten er kuttet";
    const maal = s.maal && typeof s.maal === "object" ? Object.fromEntries(Object.entries(s.maal).filter(([k, v]) => /^[a-z]{1,12}$/.test(k) && Number.isFinite(v))) as Record<string, number> : null;
    if (maal && t.trim()) maal.aeoe = Math.round((t.match(/[æøå]/gi)?.length ?? 0) / t.replace(/\s/g, "").length * 10000) / 10000;   // norsk tekst uten æøå er feil lest
    sider.push({ side: i + 1, metode: s.ocr === true ? "vision" : "tekstlag", tegn: t.replace(/\s/g, "").length, maal });
    delIBiter([t], true).forEach((b, j) => biter.push({ tekst: b.tekst, side: inn.medSidetall === true || s.ocr === true ? i + 1 : null, ocr: s.ocr === true, nr: (i + 1) * 10000 + j }));
  });
  return { biter, sider, delvis };
}

/** Hvordan MacBooken får sin egen lesetilgang hos Google (ingen hemmeligheter). null = ikke satt opp. */
type Direkte = { tilbyder: string; konto: string; paa: boolean };
export function lesDirekte(o: Record<string, string | undefined>): Direkte | null {
  const tilbyder = o.direkte_tilbyder ?? "", konto = o.direkte_konto ?? "";
  if (!/^projects\/\d+\/locations\/global\/workloadIdentityPools\/[a-z0-9-]+\/providers\/[a-z0-9-]+$/.test(tilbyder) || !/^[a-z0-9-]+@[a-z0-9-]+\.iam\.gserviceaccount\.com$/.test(konto)) return null;
  return { tilbyder, konto, paa: o.direkte === "paa" };
}
async function hentDirekte(): Promise<Direkte | null> {
  const r = await sql`select nokkel, verdi from arkiv.oppsett where nokkel in ('direkte', 'direkte_tilbyder', 'direkte_konto')`;
  const o = Object.fromEntries([...r].map((x: any) => [x.nokkel, x.verdi])), d = lesDirekte(o);
  if (o.direkte === "paa" && !d) throw new Error("direkte er på, men oppsettet mangler");   // aldri tilbake til den gamle veien i det stille
  return d;
}
/** Kontrollen er bestått når MacBooken ser og kan lese nøyaktig diskene våre, ingen andre filer, og ikke kan skrive. */
export function tilgangOk(s: any, antall: number): boolean {
  return antall > 0 && s?.vare === antall && s?.lesbare === antall && s?.andre === 0 && s?.losefiler === 0 && s?.skrive === 0;
}
const STOPP: Record<string, string> = { tilgang: "Google ga ikke lesetilgang", disk: "en fil lå utenfor de to diskene", plass_mac: "for lite ledig plass på MacBooken" };

async function macDor(inn: any): Promise<Response> {
  if (inn.handling === "mac_neste") {
    if (inn.start === true) await sql`insert into arkiv.kjoringslogg (handling, status) values ('mac_start', 'ok')`;
    const token = await googleTilgang(), disker = await hentDisker(), direkte = await hentDirekte();
    for (let i = 0; i < 20; i++) {   // hopper over filer som er slettet siden fillista ble laget
      const [d] = await sql`select * from arkiv.mac_neste()`;
      if (!d?.drive_id) return svar({ stopp: d?.stopp ?? "tom", igjen: d?.igjen ?? 0 });
      const mr = await drive(token, `files/${d.drive_id}?supportsAllDrives=true&fields=driveId,trashed,size,md5Checksum`);
      const f = mr.ok ? await mr.json() : null;
      if (f && (!disker[f.driveId ?? ""] || f.trashed)) { await sql`delete from arkiv.dokument where drive_id = ${d.drive_id}`; continue; }   // SKOTTET
      if (!f) { await sql`select arkiv.mac_feil(${d.billett}::uuid, 'metadata')`; continue; }
      const type = filtype(d.mime, d.tittel);
      if (direkte?.paa) {
        // Sider fra en eldre utgave av fila kan ikke brukes
        await sql`delete from arkiv.mac_del where dokument = ${d.drive_id} and md5 is distinct from ${f.md5Checksum ?? null}::text`;
        const [l] = await sql`select coalesce(sum(antall), 0)::int as n from arkiv.mac_del where dokument = ${d.drive_id}`;
        return svar({ billett: d.billett, type, bytes: Number(f.size ?? 0), igjen: d.igjen, fra_side: l.n + 1,
          direkte: { tilbyder: direkte.tilbyder, konto: direkte.konto, fil: d.drive_id, disk: f.driveId, disker: Object.keys(disker), md5: f.md5Checksum ?? null } });
      }
      return svar({ billett: d.billett, type, bytes: Number(f.size ?? 0), nedskalert: nedskaleres(type, d.mime), igjen: d.igjen });
    }
    return svar({ stopp: "tom", igjen: 0 });
  }
  if (inn.handling === "mac_stopp") {
    await sql`insert into arkiv.kjoringslogg (handling, status, feil) values ('mac_stopp', 'feil', ${STOPP[String(inn.kode ?? "")] ?? "ukjent grunn"})`;
    return svar({ ok: true });
  }
  if (inn.handling === "mac_tilgang") {
    const direkte = await hentDirekte();
    return direkte ? svar({ tilbyder: direkte.tilbyder, konto: direkte.konto, disker: Object.keys(await hentDisker()) }) : svar({ feil: "ikke satt opp" }, 409);
  }
  if (inn.handling === "mac_tilgang_svar") {
    const ok = tilgangOk(inn, Object.keys(await hentDisker()).length);
    if (ok) await sql`select arkiv.oppsett_sett('direkte_provd', now()::text)`;
    else await sql`delete from arkiv.oppsett where nokkel = 'direkte_provd'`;
    return svar({ ok });
  }
  if (!UUID.test(String(inn.billett))) return svar({ feil: "nei" }, 400);
  const [d] = await sql`select drive_id, disk, tittel, mime, mappesti, endret, storrelse, lenke, status from arkiv.dokument
    where mac_billett = ${inn.billett}::uuid and mac = 'henter' and mac_tid > now() - interval '90 minutes'`;
  if (!d) return svar({ feil: "billetten gjelder ikke" }, 410);
  const type = filtype(d.mime, d.tittel);

  if (inn.handling === "mac_fil") {
    if ((await hentDirekte())?.paa) return svar({ feil: "stengt: filene hentes rett fra Google" }, 409);
    const token = await googleTilgang();
    if (nedskaleres(type, d.mime)) {
      const m = await (await drive(token, `files/${d.drive_id}?supportsAllDrives=true&fields=thumbnailLink,size`)).json();
      if (m.thumbnailLink && Number(m.size ?? 0) > 400_000) {
        const adr = new URL(String(m.thumbnailLink).replace(/=s\d+(-[a-z]+)?$/, `=s${BILDE_PIKSLER}-rw`));
        // Tokenet sendes bare til Googles egne bildetjenere
        const egen = /(^|\.)(googleusercontent|google)\.com$/.test(adr.hostname) && adr.protocol === "https:";
        const b = egen ? await fetch(adr, { headers: { authorization: `Bearer ${token}` }, signal: AbortSignal.timeout(60000) }).catch(() => null) : null;
        if (b?.ok && (b.headers.get("content-type") ?? "").startsWith("image/")) {
          const bytes = new Uint8Array(await b.arrayBuffer());
          await sql`insert into arkiv.trafikk (bytes) values (${bytes.length})`;
          return new Response(bytes, { headers: { "content-type": "application/octet-stream", "x-hel": "ja" } });
        }
        await b?.body?.cancel();
      }
    }
    const fra = Math.max(0, Math.floor(Number(inn.fra ?? 0)) || 0);
    const r = await fetch(`https://www.googleapis.com/drive/v3/files/${d.drive_id}?alt=media&supportsAllDrives=true`,
      { headers: { authorization: `Bearer ${token}`, range: `bytes=${fra}-${fra + DEL_BYTES - 1}` }, signal: AbortSignal.timeout(140000) });
    if (!r.ok) return svar({ feil: await driveFeil(r) }, 502);
    await sql`insert into arkiv.trafikk (bytes) values (${Number(r.headers.get("content-length") ?? DEL_BYTES)})`;
    return new Response(r.body, { headers: { "content-type": "application/octet-stream" } });
  }
  if (inn.handling === "mac_feil") {
    await sql`select arkiv.mac_feil(${inn.billett}::uuid, ${MAC_FEIL[String(inn.kode ?? "")] ?? "ukjent feil"})`;
    return svar({ ok: true });
  }
  if (inn.handling === "mac_tilbake") {
    await sql`select arkiv.mac_tilbake(${inn.billett}::uuid)`;
    return svar({ ok: true });
  }
  if (inn.handling === "mac_del") {   // en stor fil: ta vare på det som er lest, og forny billetten
    const fra = Number(inn.fra), md5 = String(inn.md5 ?? "");
    if (!macSider(inn) || !/^[0-9a-f]{32}$/.test(md5)) return svar({ feil: "ugyldig" }, 400);
    const sider = inn.sider.map((s: any) => ({ t: s.t.replaceAll("\u0000", ""), ocr: s.ocr === true, maal: s.maal ?? null }));   // Postgres tar ikke tegnet 0
    const ok = await sql.begin(async (t: any) => {
      const [l] = await t`select coalesce(sum(antall), 0)::int as n from arkiv.mac_del where dokument = ${d.drive_id}`;
      if (fra <= l.n) return true;     // kom fram sist, men svaret ble borte
      if (fra !== l.n + 1) return false;
      await t`insert into arkiv.mac_del (dokument, fra_side, antall, md5, sider) values (${d.drive_id}, ${fra}, ${inn.sider.length}, ${md5}, ${t.json(sider)}::jsonb)`;
      await t`update arkiv.dokument set mac_tid = now() where drive_id = ${d.drive_id}`;
      return true;
    });
    return ok ? svar({ ok: true }) : svar({ feil: "hull i sidene" }, 409);
  }
  if (inn.handling === "mac_tekst") {
    if (Number(inn.fra ?? 1) > 1) {   // slutten på en stor fil: sett sammen med det som er levert før
      const deler = await sql`select sider from arkiv.mac_del where dokument = ${d.drive_id} order by fra_side`;
      const for_ = [...deler].flatMap((x: any) => x.sider);
      if (for_.length !== Number(inn.fra) - 1) { await sql`delete from arkiv.mac_del where dokument = ${d.drive_id}`; return svar({ feil: "hull i sidene" }, 409); }
      inn = { ...inn, sider: [...for_, ...(Array.isArray(inn.sider) ? inn.sider : [])] };
    }
    const u = macSider(inn);
    if (!u) return svar({ feil: "ugyldig" }, 400);
    const lest = u.biter.reduce((n, b) => n + b.tekst.replace(/\s/g, "").length, 0);
    // Fikk ikke Macen ut noe av et dokument som alt er lest, beholdes det som finnes
    if (lest < 20 && d.status === "ok") {
      await sql`update arkiv.dokument set mac = 'ferdig', mac_billett = null, tomme_sider = '{}' where drive_id = ${d.drive_id}`;
      await sql`delete from arkiv.mac_del where dokument = ${d.drive_id}`;
      return svar({ status: "uendret" });
    }
    const meta = { ...d, storrelse: d.storrelse === null ? null : Number(d.storrelse) } as unknown as Meta;
    const antSider = type === "pdf" || u.sider.length > 1 ? u.sider.length : null;
    const r: Resultat = lest < 20 ? { status: "tom", tegn: lest }
      : { status: "ok", biter: u.biter.length, tegn: u.biter.reduce((n, b) => n + b.tekst.length, 0), feil: u.delvis ? "delvis lest: " + u.delvis : undefined };
    await lagreDokument(d.drive_id as string, meta, r, lest < 20 ? null : u.biter, antSider, { mac: u.sider, tomme: [] });
    await sql`insert into arkiv.kjoringslogg (ledd, handling, drive_id, status, ms, biter, tegn)
      values (${u.sider.length}, 'mac', ${d.drive_id}, ${r.status}, ${Math.round(Number(inn.ms) || 0)}, ${r.biter ?? null}, ${r.tegn ?? null})`;
    return svar({ status: r.status });
  }
  return svar({ feil: "ukjent handling" }, 400);
}

// ---------------- Betydningssøk (gte-small, innebygd i Edge – gratis) ----------------
let modell: any = null;
async function vektor(tekst: string): Promise<number[]> {
  modell ??= new Supabase.ai.Session("gte-small");
  return await modell.run(tekst.slice(0, 2000), { mean_pool: true, normalize: true });
}

// Én bit per kall: Edge dreper kjøringen etter omtrent to vektorer (CPU-grensen, målt 21.12.2026), så kjeden tar én om gangen.
// Tilfeldig bit blant dem som mangler, så flere kjeder kan gå samtidig. Stopper kjeden: kjør arkiv.kjor(n, 'embed') igjen.
async function embed(nokkel: string, igjen: number, kjede: string, ledd: number) {
  const start = Date.now();
  let n = 0, feil: string | null = null;
  try {
    const [r] = await sql`select b.dokument, b.nr, d.tittel, b.tekst from arkiv.bit b join arkiv.dokument d on d.drive_id = b.dokument
      where b.embedding is null order by random() limit 1`;
    if (!r) return;
    const v = await vektor(`${r.tittel}\n${r.tekst}`.slice(0, 1200));
    await sql`update arkiv.bit set embedding = ${JSON.stringify(v)}::extensions.vector where dokument = ${r.dokument} and nr = ${r.nr}`;
    n = 1;
  } catch (e) { feil = kort(e); }
  if (feil || ledd % 50 === 0) await sql`insert into arkiv.kjoringslogg (kjede, ledd, handling, status, ms, biter, feil)
    values (${kjede}, ${ledd}, 'embed', ${feil ? "feil" : "ok"}, ${Date.now() - start}, ${n}, ${feil})`.catch(() => {});
  if (!feil && igjen > 1 && ledd < 20000) await nesteLedd(nokkel, { handling: "embed", antall: igjen - 1, kjede, ledd: ledd + 1 });
}

// Hvilke Google-kontoer når diskene? Bare ja/nei og tilgangsnivå – ingen filer, ingen innhold.
async function sjekk() {
  const disker = await hentDisker();
  const kontoer = await sql`select konto_id::text as id, epost from public.brev_push_kontoer where type = 'gmail' and hemmelighet_id is not null order by epost`;
  const ut = [];
  for (const k of kontoer) {
    const rad: Record<string, unknown> = { konto_id: k.id, epost: k.epost };
    try {
      const token = await googleTilgang(k.id);
      const ti = await (await fetch("https://oauth2.googleapis.com/tokeninfo?access_token=" + token, { signal: AbortSignal.timeout(15000) })).json();
      rad.drive_lesing = /auth\/drive(\.readonly)?(\s|$)/.test(ti.scope ?? "");
      for (const [id, navn] of Object.entries(disker)) {
        const r = await drive(token, `drives/${id}?fields=id`);
        rad[navn] = r.ok ? "ja" : await driveFeil(r);
      }
    } catch (e) { rad.feil = kort(e); }
    ut.push(rad);
  }
  return ut;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("nei", { status: 405 });
  if (!req.headers.has("x-arkiv")) {   // MacBooken: OIDC-token fra GitHub, og bare dens egen dør
    try {
      const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
      const { payload } = await jwtVerify(token, JWKS, { issuer: UTSTEDER, audience: "arkiv-ocr" });
      if (!slipperInn(payload)) return new Response("nei", { status: 403 });
    } catch { return new Response("nei", { status: 401 }); }
    try { return await macDor(await req.json().catch(() => ({}))); }
    catch (e) { console.error("mac:", kort(e)); return svar({ feil: "feil i arkivet" }, 500); }
  }
  const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'arkiv_nokkel'`;
  const nokkel = req.headers.get("x-arkiv") ?? "";
  if (!n?.decrypted_secret || nokkel !== n.decrypted_secret) return new Response("nei", { status: 401 });
  let inn: any = {};
  try { inn = await req.json(); } catch { /* tom */ }
  const kjede = typeof inn.kjede === "string" ? inn.kjede : crypto.randomUUID();
  const ledd = Number(inn.ledd ?? 0);
  const antall = Math.min(Math.max(Number(inn.antall ?? 1) || 1, 1), 5000);
  try {
    switch (inn.handling ?? "indekser") {
      case "sjekk": return svar({ kontoer: await sjekk() });
      case "sporsmal": return svar({ embedding: await vektor(String(inn.tekst ?? "")) });
      case "embed": bakgrunn(embed(nokkel, antall, kjede, ledd)); return svar({ startet: "embed", kjede }, 202);
      case "sider": bakgrunn(finnTommeSider(String(inn.id)).catch(() => {})); return svar({ startet: "sider" }, 202);
      case "finn": bakgrunn(finn(kjede)); return svar({ startet: "finn", kjede }, 202);
      case "indekser": {
        if (Array.isArray(inn.ider) && inn.ider.length) await sql`select arkiv.legg_i_ko(${inn.ider.map(String).slice(0, 2000)}::text[])`;
        bakgrunn(indekser(nokkel, antall, kjede, ledd));
        return svar({ startet: "indekser", kjede }, 202);
      }
      default: return svar({ feil: "ukjent handling" }, 400);
    }
  } catch (e) { return svar({ feil: kort(e) }, 500); }
});
// balanse-ok: «{\rtf» i tekststrenger er åpnet uten makker med vilje (23.12.2026)
