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
// Ingen betalte API-kall.

import postgres from "npm:postgres@3.4.5";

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
async function googleTilgang(kontoId?: string): Promise<string> {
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
const DOCX = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
const XLSX = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
const PPTX = "application/vnd.openxmlformats-officedocument.presentationml.presentation";
const STOTTET = (mime: string) => !!G_EKSPORT[mime] || [DOCX, XLSX, PPTX, "application/pdf", "text/plain", "text/csv", "text/markdown"].includes(mime);

const xmlTekst = (x: string) => x.replace(/<\/a:p>|<a:br\s*\/?>/g, "\n").replace(/<[^>]+>/g, "")
  .replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)));

async function trekkUt(mime: string, bytes: Uint8Array): Promise<Uttrekk> {
  if (G_EKSPORT[mime] || mime.startsWith("text/")) return { sider: [new TextDecoder().decode(bytes)], medSidetall: false };
  if (mime === "application/pdf") {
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
  if (mime === DOCX) {
    const mammoth = (await import("npm:mammoth@1.12.3")).default;
    const { Buffer } = await import("node:buffer");
    const r = await mammoth.extractRawText({ buffer: Buffer.from(bytes) });
    return { sider: [r.value ?? ""], medSidetall: false };
  }
  if (mime === PPTX) {
    const { unzipSync, strFromU8 } = await import("npm:fflate@0.8.4");
    const filer = unzipSync(bytes, { filter: (f: { name: string }) => /^ppt\/slides\/slide\d+\.xml$/.test(f.name) });
    const navn = Object.keys(filer).sort((a, b) => Number(a.match(/\d+/)![0]) - Number(b.match(/\d+/)![0]));
    return { sider: navn.map((n) => xmlTekst(strFromU8(filer[n]))), medSidetall: true };
  }
  if (mime === XLSX && bytes.length > XLSX_LETT_BYTES) {
    const { unzipSync, strFromU8 } = await import("npm:fflate@0.8.4");
    const filer = unzipSync(bytes, { filter: (f: { name: string }) => f.name === "xl/sharedStrings.xml" });
    const x = filer["xl/sharedStrings.xml"];
    const tekst = x ? xmlTekst(strFromU8(x).slice(0, MAKS_TEGN).replace(/<\/si>/g, "\n")) : "";
    return { sider: [tekst], medSidetall: false, delvis: "bare tekstene, ikke tallene (stort regneark)" };
  }
  if (mime === XLSX) {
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
  const person = personvern(`${f.name} / ${sti}`);   // bare et merke – fila leses likevel
  const storrelse = f.size ? Number(f.size) : null;
  const meta = { disk, tittel: f.name as string, mime: f.mimeType as string, mappesti: sti, endret: f.modifiedTime as string, storrelse, lenke: (f.webViewLink ?? null) as string | null };

  const lagre = async (r: Resultat, biter: { tekst: string; side: number | null }[] | null, sider: number | null) => {
    await sql.begin(async (t: any) => {
      await t`delete from arkiv.bit where dokument = ${id}`;
      if (biter) {
        for (let i = 0; i < biter.length; i += 100) {
          const rader = biter.slice(i, i + 100).map((b, j) => ({ dokument: id, nr: i + j + 1, tekst: b.tekst, side: b.side }));
          await t`insert into arkiv.bit ${t(rader, "dokument", "nr", "tekst", "side")}`;
        }
        await t`update arkiv.bit set tsv = to_tsvector('norwegian', arkiv.norm(tekst)) where dokument = ${id}`;
      }
      await t`update arkiv.dokument set disk = ${meta.disk}, tittel = ${meta.tittel}, mime = ${meta.mime}, mappesti = ${meta.mappesti},
        endret = ${meta.endret}, storrelse = ${meta.storrelse}, lenke = ${meta.lenke}, status = ${r.status}, feil = ${r.feil ?? null},
        tekst_tegn = ${r.tegn ?? null}, biter = ${r.biter ?? null}, sider = ${sider}, indeksert = now(),
        mulig_personsak = ${person !== null}, personsak_grunn = ${person},
        tsv = setweight(to_tsvector('norwegian', arkiv.norm(${meta.tittel}::text)), 'A') || setweight(to_tsvector('norwegian', arkiv.norm(${meta.mappesti}::text)), 'C')
        where drive_id = ${id}`;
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
  };

  if (!STOTTET(meta.mime)) return await lagre({ status: "ikke_stottet", feil: meta.mime.split("/").pop()!.slice(0, 60) }, null, null);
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
  try { u = await trekkUt(meta.mime, bytes); }
  catch (e) { return await lagre({ status: "feil", feil: "uttrekk: " + ((e as Error)?.name ?? "") + " " + kort(e).slice(0, 120) }, null, null); }

  let tegn = 0;
  const sider: string[] = [];
  for (const s of u.sider) { if (tegn >= MAKS_TEGN) { sider.push(""); continue; } const t = s.slice(0, MAKS_TEGN - tegn); sider.push(t); tegn += t.length; }
  const biter = delIBiter(sider, u.medSidetall);
  const lest = biter.reduce((n, b) => n + b.tekst.replace(/\s/g, "").length, 0);
  const antSider = u.medSidetall ? u.sider.length : null;
  if (meta.mime === "application/pdf" && lest < Math.max(80, 40 * u.sider.length)) {
    return await lagre({ status: "trenger_ocr", tegn: lest, feil: `${u.sider.length} sider uten tekstlag` }, null, antSider);
  }
  if (lest < 20) return await lagre({ status: "tom", tegn: lest }, null, antSider);
  return await lagre({ status: "ok", biter: biter.length, tegn: biter.reduce((n, b) => n + b.tekst.length, 0),
    feil: u.delvis ? "delvis lest: " + u.delvis : undefined }, biter, antSider);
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

// ---------------- Finn det som mangler ----------------
// Går gjennom de to diskene (bare filliste: id og filtype) og legger filer som kan leses, og som ikke er kjent fra før, i køen.
// Leser ingen filer. Starter ikke indekseringen – kjør arkiv.kjor(n) etterpå. Svaret står i kjoringslogg (biter = nye i kø, tegn = filer sett, feil = opptelling per filtype).
async function finn(kjede: string) {
  const start = Date.now();
  let nye = 0, sett = 0, feil: string | null = null;
  const typer: Record<string, number> = {};
  try {
    const token = await googleTilgang();
    for (const disk of Object.keys(await hentDisker())) {
      let side: string | undefined;
      do {
        const q = new URLSearchParams({ corpora: "drive", driveId: disk, includeItemsFromAllDrives: "true", supportsAllDrives: "true",
          pageSize: "1000", fields: "nextPageToken,files(id,mimeType,driveId)", q: "trashed = false" });
        if (side) q.set("pageToken", side);
        const r = await drive(token, "files?" + q);
        if (!r.ok) throw new Error("liste: " + await driveFeil(r));
        const j = await r.json();
        const filer = (j.files ?? []) as { id: string; mimeType: string; driveId?: string }[];
        sett += filer.length;
        for (const f of filer) {   // bare en opptelling per filtype, så vi vet hva som gjenstår (ingen navn)
          const m = f.mimeType;
          const g = STOTTET(m) ? "lesbare" : m.endsWith(".folder") ? "mapper" : m.startsWith("image/") ? "bilder" : m.startsWith("video/") ? "video"
            : m.startsWith("audio/") ? "lyd" : /msword|ms-excel|ms-powerpoint|opendocument|macroEnabled/.test(m) ? "eldre kontorfiler" : m.startsWith("application/vnd.google-apps.") ? "andre Google-typer" : "annet";
          typer[g] = (typer[g] ?? 0) + 1;
        }
        const ider = filer.filter((f) => f.driveId === disk && STOTTET(f.mimeType)).map((f) => f.id);
        if (ider.length) {
          const [x] = await sql`with inn as (insert into arkiv.dokument (drive_id, status)
            select i, 'ko' from unnest(${ider}::text[]) i where not exists (select 1 from arkiv.hoppet_over h where h.drive_id = i)
            on conflict (drive_id) do nothing returning 1) select count(*)::int as n from inn`;
          nye += x.n;
        }
        side = j.nextPageToken;
      } while (side);
    }
  } catch (e) { feil = kort(e); }
  await sql`insert into arkiv.kjoringslogg (kjede, ledd, handling, status, ms, biter, tegn, feil)
    values (${kjede}, 0, 'finn', ${feil ? "feil" : "ok"}, ${Date.now() - start}, ${nye}, ${sett},
      ${feil ?? Object.entries(typer).map(([k, v]) => `${k} ${v}`).join(", ")})`.catch(() => {});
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
