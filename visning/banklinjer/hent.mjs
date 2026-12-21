// Døgnjobben for banklinjer på PC-en «visning» (vei B, Tor 19.12.2026 – prøves til 26.12.2026).
// Henter nye banklinjer fra Fiken én gang i døgnet og lagrer dem i Supabase (regnskap_banklinjer), som Regnskap-appen
// gjør når Tor åpner den. Fikens offisielle API har ikke banklinjene, så dette bruker Fikens egne nettside-kall
// (ctx dok-fiken-web) i en egen Edge-profil på PC-en, med en egen Fiken-innlogging («Husk meg»).
//
//   node hent.mjs            – døgnjobben (usynlig Edge). Skriver én rad i regnskap_hent_logg (kilde visning-pc).
//   node hent.mjs --logg-inn – åpner Edge synlig på Fikens innloggingsside. Logg inn med «Husk meg», så lukkes vinduet
//                              av seg selv når du er inne. Gjøres første gang, og når loggen sier innlogget = false.
//
// Miljø: REGNSKAP_HENTER_NOKKEL (fra Vault via installer.ps1). Ingen nøkler i repoet.
import { chromium } from "playwright-core";
import { homedir } from "node:os";
import { join } from "node:path";

const SUPABASE = "https://oqdjxiokzjepznvhbvkn.supabase.co";
const PUBLIC_KEY = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH";
const NØKKEL = (process.env.REGNSKAP_HENTER_NOKKEL ?? "").trim();
const FORETAK = "lokomotivpersonalets-forening-oslo";
const PROFIL = join(homedir(), "regnskap-banklinjer", "edge-profil");
const VERSJON = "1.0.0";

const logg = (...a) => console.log(new Date().toISOString().slice(0, 19).replace("T", " "), ...a);

async function rpc(navn, body = {}) {
  const r = await fetch(`${SUPABASE}/rest/v1/rpc/${navn}`, {
    method: "POST", signal: AbortSignal.timeout(30_000),   // henger nettet, gir vi opp i stedet for å stå til Windows stopper jobben
    headers: { apikey: PUBLIC_KEY, authorization: `Bearer ${PUBLIC_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ p_nokkel: NØKKEL, ...body }),
  });
  const t = await r.text();
  if (!r.ok) throw new Error(`${navn}: ${r.status} ${t.slice(0, 200)}`);
  return t ? JSON.parse(t) : null;
}

const åpne = (synlig) => chromium.launchPersistentContext(PROFIL, {
  channel: "msedge", headless: !synlig, locale: "nb-NO", viewport: synlig ? null : { width: 1280, height: 900 },
});

const inne = (url) => /fiken\.no/.test(url) && !/logg-inn|login/.test(url);

// ---------- Første innlogging ----------
async function loggInn() {
  const ctx = await åpne(true);
  const side = ctx.pages()[0] ?? await ctx.newPage();
  await side.goto("https://fiken.no/logg-inn/");
  logg("Logg inn i Fiken i vinduet som åpnet seg. Husk å krysse av for «Husk meg».");
  const frist = Date.now() + 10 * 60_000;
  while (Date.now() < frist) {
    await side.waitForTimeout(2000);
    if (inne(side.url()) && await sjekkInnlogget(side)) {
      logg("Innlogget i Fiken. Døgnjobben bruker denne innloggingen. Vinduet lukkes.");
      await side.waitForTimeout(3000); // la Fiken skrive informasjonskapslene ferdig
      await ctx.close();
      return;
    }
  }
  logg("Ikke innlogget innen 10 minutter. Kjør «Logg inn i Fiken» på nytt.");
  await ctx.close();
  process.exitCode = 1;
}

// Kallet appen også bruker for å sjekke innloggingen (bankkontoene)
async function sjekkInnlogget(side) {
  const r = await kall(side, "GET", "bank/bkbf/kontoer").catch(() => null);
  return Array.isArray(r);
}

// Kallene gjøres inne i Fikens egen side, med nettleserens innlogging – akkurat som Fiken selv gjør dem
async function kall(side, metode, sti) {
  const svar = await side.evaluate(async ({ metode, url }) => {
    const r = await fetch(url, {
      method: metode, credentials: "include", signal: AbortSignal.timeout(60_000),
      headers: { accept: "application/json, text/plain, */*", "x-requested-with": "XMLHttpRequest",
                 ...(metode === "GET" ? {} : { "content-type": "application/json;charset=UTF-8" }) },
    });
    return { status: r.status, type: r.headers.get("content-type") ?? "", url: r.url, tekst: await r.text() };
  }, { metode, url: `/data/foretak/${FORETAK}/${sti}` });
  if (svar.status === 401 || svar.status === 403 || /logg-inn/.test(svar.url) || svar.type.includes("text/html")) {
    const e = new Error(`Fiken avviste kallet (${svar.status}) – ikke innlogget`);
    e.ikkeInnlogget = true;
    throw e;
  }
  if (svar.status < 200 || svar.status >= 300) throw new Error(`Fiken svarte ${svar.status}: ${svar.tekst.slice(0, 300)}`);
  return svar.tekst ? JSON.parse(svar.tekst) : null;
}

// ---------- Døgnjobben ----------
async function hent() {
  if (!NØKKEL) { logg("Mangler REGNSKAP_HENTER_NOKKEL – kjør installer.ps1 på nytt."); process.exit(1); }
  const detaljer = { versjon: VERSJON, maskin: process.env.COMPUTERNAME ?? "visning" };
  // Raden skrives FØR hentingen: blir jobben stoppet underveis, står forsøket igjen uten «ferdig» (= avbrutt)
  const id = await rpc("regnskap_hent_logg_start", { p_kilde: "visning-pc", p_detaljer: detaljer });
  logg(`Henter banklinjer (logg-rad ${id})`);
  let ctx;
  let innlogget = false;
  let nye = 0, totalt = 0;
  const feil = [];
  const kontoer = [];
  try {
    ctx = await åpne(false);
    const side = ctx.pages()[0] ?? await ctx.newPage();
    // Å åpne foretaket fornyer sesjonen med «Husk meg» hvis den er gått ut (som SkjultFornyelse i appen)
    await side.goto(`https://fiken.no/foretak/${FORETAK}/`, { waitUntil: "domcontentloaded", timeout: 60_000 });
    await side.waitForTimeout(3000);
    if (!inne(side.url()) || !(await sjekkInnlogget(side))) {
      feil.push(`Ikke innlogget i Fiken på PC-en (havnet på ${new URL(side.url()).pathname}). Kjør «Logg inn i Fiken».`);
    } else {
      innlogget = true;
      const liste = (await kall(side, "GET", "bank/bkbf/kontoer"))
        .filter((k) => k.bankkontoId && !k.bankkontoInfo?.inaktiv);
      for (const k of liste) {
        const kode = k.kontokode ?? k.bankkontoInfo?.kontokode ?? "";
        const info = { konto: kode };
        try { await kall(side, "POST", `bank/bkbf/samleNyeKontoutskriftlinjer?bankkonto=${k.bankkontoId}`); }
        catch (e) { info.samle_feil = e.message; feil.push(`samleNye ${kode}: ${e.message}`); }
        const linjer = [];
        let antall = 0;
        // Oppgir ikke Fiken antallet, er lista «ukjent», ikke komplett: da merker databasen ingen linjer som behandlet
        // (feiljakt 2026-12-22-fe-visning-1 – før ble en halv liste uten antall regnet som hele lista).
        let antallKjent = false;
        for (let s = 0; s < 20; s++) {
          const side_ = await kall(side, "GET",
            `bank/bkbf/linjer?bankkonto=${k.bankkontoId}&inkluderBehandlet=false&inkluderIgnorert=true&nyesteForst=false&pageNumber=${s}`);
          const data = side_?.data ?? [];
          antallKjent = typeof side_?.totalResults === "number";
          antall = antallKjent ? side_.totalResults : 0;
          for (const l of data) linjer.push(tilLagring(l));
          if (!data.length || (antallKjent && linjer.length >= antall)) break;
        }
        const komplett = antallKjent && linjer.length >= antall;
        if (!antallKjent) feil.push(`linjer ${kode}: Fiken oppga ikke antall – lista regnes ikke som komplett`);
        const n = await rpc("regnskap_banklinjer_lagre", { p_konto: kode, p_linjer: linjer, p_komplett: komplett });
        nye += n ?? 0; totalt += linjer.length;
        Object.assign(info, { linjer: linjer.length, nye: n ?? 0, komplett });
        kontoer.push(info);
        logg(`${kode}: ${linjer.length} ikke-førte linjer, ${n ?? 0} nye`);
      }
    }
  } catch (e) {
    if (e.ikkeInnlogget) innlogget = false;
    feil.push(e.message);
    logg("Feil:", e.message);
  } finally {
    await ctx?.close().catch(() => {});
  }
  await rpc("regnskap_hent_logg_ferdig", {
    p_id: id, p_innlogget: innlogget, p_nye_linjer: innlogget ? nye : null, p_totalt_linjer: innlogget ? totalt : null,
    p_feil: feil.length ? feil.join(" | ") : null, p_detaljer: { kontoer },
  });
  logg(`Ferdig: innlogget=${innlogget}, ${nye} nye av ${totalt}${feil.length ? `, feil: ${feil.join(" | ")}` : ""}`);
}

// Samme felt som appen lagrer (Banklinje.init i felles/Regnskap/RegnskapModeller.swift): kronebeløpet er Fikens linjeBelop
function tilLagring(l) {
  return {
    id: l.id, dato: l.besteDato ?? l.dato ?? "", belop: l.linjeBelop ?? l.besteBelop ?? 0,
    tittel: l.tittel ?? "", tekst: l.tekst ?? "", mottaker: l.motpartInfo?.tekst ?? "",
    ignorert: !!l.ignorert,
  };}

if (process.argv.includes("--logg-inn")) await loggInn();
else await hent().catch(async (e) => { logg("Stoppet:", e.message); process.exitCode = 1; });
