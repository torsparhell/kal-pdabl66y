// Elisabeths apper henger sammen (Symptomer kom til 21.12.2026) (Tor 15.12.2026: «hver app skal ikke være siloet»).
// Én fil for trening-claude, trening-agent og vaner-claude (fra 21.12.2026, gk-loft-2-08 – før to kopier som begynte å skille seg).
// vaner-android/supabase/_felles er en lenke hit.
//
// Live-Claude i hver app kjenner alle tre appene. Ber hun om en endring uten å si hvilken app, gjelder den appen hun står i.
// Ber hun om en annen app eller «alle appene», legges ønsket for de andre appene i tabellen elisabeth_onsker, og
// byggejobben for den appen startes (Vaner: vaner-claude.yml, Løft/75 Hard: trening-claude.yml).
// Data deles allerede: appene bruker samme konto, så én app kan lese en annen apps tabell (f.eks. vann fra Vaner i 75 Hard).

// Fra 23.12.2026 kan hun bestille nye apper. De får nøklene e1, e2 … og ligger i databasen (elisabeth_apper). lastApper henter dem ved
// hvert kall, så en ny app trenger verken endring her eller ny utlegging. Svarer ikke databasen, gjelder de fem faste, og ingenting nytt
// kan bestilles. Utvalget følger med som argument og ligger aldri globalt: to brukere kan bli besvart samtidig av samme funksjon.
const FASTE = ["vaner", "loft", "hard75", "symptomer", "mat"];
export type App = string;
export type NyApp = { nokkel: string; navn: string; eier: string; fra_app: string | null; bestilt: string; klar: boolean; lenke: string | null; levert: string | null; apnet?: boolean };
/** `reserve`: en tom app ligger klar i Google Play, så neste bestilling kan lastes ned med en gang. `apper`: alt hun har, også bestilte som ikke er opprettet ennå. `paa` og `lenke_fra`: bryteren for å bestille nye (vaner_oppsett «nye_apper»). */
export type Utvalg = { apper: App[]; nye: NyApp[]; paa: boolean; lenke_fra: Record<string, string>; ikon_fra: Record<string, string>; reserve?: boolean };
export const BARE_FASTE: Utvalg = { apper: FASTE, nye: [], paa: false, lenke_fra: {}, ikon_fra: {} };
/** Kan bygges nå? En bestilt app må først finnes i Google Play. */
/** Skal byggejobben kjenne reglene for nye apper (trening/ny-app/regler.md)? Ikke når bryteren er av og ingen er bestilt. */
export const harNyeApper = (u: Utvalg) => u.paa || u.nye.length > 0;
export const erKlar = (a: string, u: Utvalg) => FASTE.includes(a) || u.nye.some((n) => n.nokkel === a && n.klar);
/** Appene som trening-claude og trening-agent svarer for (Vaner har egne funksjoner). */
export const treningApper = (u: Utvalg) => u.apper.filter((a) => a !== "vaner" && erKlar(a, u));

/** Appene til én bruker. `uid` null = alle brukernes, bare for dørene til byggejobbene. */
export async function lastApper(admin: Db, uid: string | null): Promise<Utvalg> {
  const { data, error } = await admin.rpc("elisabeth_appliste", { p_user: uid, p_alle: uid === null });
  if (error || !data) { console.error("appliste", error?.code); return BARE_FASTE; }
  const nye = ((data.apper ?? []) as NyApp[]).filter((a) => /^e\d{1,3}$/.test(a?.nokkel) && (uid === null || a.eier === uid));
  // Nøklene er unike på tvers av brukere, så navnene kan ligge i de felles oppslagene.
  for (const a of nye) { NAVN[a.nokkel] = a.navn; OM[a.nokkel] = `${a.navn}, en app hun har bestilt selv`; }
  return { apper: [...FASTE, ...nye.map((a) => a.nokkel)], nye, paa: data.paa === true, lenke_fra: data.lenke_fra ?? {}, ikon_fra: data.ikon_fra ?? {}, reserve: data.reserve === true };
}

/**
 * Kan hun bestille nye apper fra denne chatten nå? Bryteren må være på, og appen på telefonen hennes må kunne åpne lenker: lenken til den
 * ferdige appen kommer i denne chatten, og den nye appen har hun jo ikke ennå. Den må også kunne vise de tegnede ikonforslagene (ikon_fra).
 * Apper hun har bestilt, har begge deler fra start.
 */
export function kanBestille(u: Utvalg, app: App, versjon: string | null | undefined): boolean {
  if (!u.paa) return false;
  if (/^e\d/.test(app)) return true;
  return [u.lenke_fra[app], u.ikon_fra[app]].every((fra) => !!fra && !!versjon && sammenlign(versjon, fra) >= 0);
}

export const NAVN: Record<App, string> = { vaner: "Vaner", loft: "Løft", hard75: "75 Hard", symptomer: "Symptomer", mat: "Mat" };
export const OM: Record<App, string> = {
  vaner: "Vaner, en vanesporer som Tor (mannen hennes) har fått laget for henne i stedet for Fabulous",
  loft: "Løft, en treningslogg for vektløfting som Tor (mannen hennes) har fått laget for henne",
  hard75: "75 Hard, en sjekkliste for 75-dagersutfordringen som Tor (mannen hennes) har fått laget for henne",
  symptomer: "Symptomer, en symptomlogg (hodepine, mage, smerter, syklus) som Tor (mannen hennes) har fått laget for henne",
  mat: "Mat, en matlogg (bilde, tekst og strekkode, protein, fiber og sukker) som Tor (mannen hennes) har fått laget for henne",
};
const beskrivelseNokkel = (a: App) => a === "vaner" ? "det_appen_har" : `${a}:det_appen_har`;
const workflowFor = (a: App) => a === "vaner" ? "vaner-claude.yml" : "trening-claude.yml";

import { bremsen } from "./bygg.ts";
import { type Forslag, ikonFelt, ikonTekst } from "./ikonvalg.ts";
import { apiAdresse } from "./repo.ts";
import { sammenlign } from "./versjon.ts";

// deno-lint-ignore no-explicit-any
type Db = any;

/** Beskrivelsene av de andre appene (den egne appen har sin egen, versjonssjekkede tekst i prompten). */
export async function andreBeskrivelser(admin: Db, app: App, u: Utvalg): Promise<string> {
  const andre = u.apper.filter((a) => a !== app && erKlar(a, u));
  const { data } = await admin.from("vaner_oppsett").select("nokkel, verdi").in("nokkel", andre.map(beskrivelseNokkel));
  return andre.map((a) => {
    const v = (data ?? []).find((d: { nokkel: string }) => d.nokkel === beskrivelseNokkel(a))?.verdi ?? "";
    return `- ${NAVN[a]}${FASTE.includes(a) ? "" : ` (nøkkel ${a})`}: ${v || "(ingen beskrivelse ennå)"}`;
  }).join("\n");
}

const TALLORD = ["ingen", "én", "to", "tre", "fire", "fem", "seks", "sju", "åtte", "ni", "ti"];
/** «Vaner, Løft og Mat»: appene hun har nå. */
export function appNavnene(u: Utvalg): string {
  const n = u.apper.filter((a) => erKlar(a, u)).map((a) => NAVN[a]);
  return `${n.slice(0, -1).join(", ")} og ${n[n.length - 1]}`;
}

/** Det hun skal vite før sin første egne app bestilles (Tor 23.12.2026). Sies én gang, og alltid før bestillingen (forsteGang). */
export const APENT = "Koden til appene ligger åpent på nett, så navnet og det appen kan gjøre, er synlig for andre, og Tor ser navnet i Google Play, men det du registrerer i appen, ligger ikke der.";
const ER_SAGT = /koden til appene ligger åpent på nett/i;

/** Tekst til systemprompten: hun eier appene og kan endre alle herfra. `bestille`: hun kan også få helt nye apper (kanBestille). */
export function tvers(app: App, andre: string, u: Utvalg, bestille: boolean, forslag: Forslag[] = []): string {
  const antall = u.apper.filter((a) => erKlar(a, u)).length;
  const venter = u.nye.filter((a) => !a.klar), lages = u.nye.filter((a) => a.klar && !a.levert);
  return `
ELISABETHS APPER HENGER SAMMEN. Hun har ${TALLORD[antall] ?? antall} apper som alle er hennes, med samme konto: ${appNavnene(u)}. Hun er administrator for alle, og fra denne chatten kan hun be om endringer i hvilken som helst av dem, eller i alle på en gang (for eksempel samme tema i alle appene).
- Sier hun ikke hvilken app, gjelder ønsket ${NAVN[app]}, appen hun står i nå.
- Nevner hun en annen app, eller «alle appene», «appene mine», «alle temaene» o.l., gjelder ønsket de appene.
- Appene kan dele data med hverandre fordi de bruker samme konto (for eksempel at vann fra Vaner vises i 75 Hard). Det bygges i appen som skal vise dataene.
- Fyll alltid ut «apper» i verktøyet med de appene ønsket gjelder når bygg er true. Si gjerne hvilke apper som blir endret, og at hun får beskjed i chatten i hver app når oppdateringen er klar der.
Det de andre appene har nå:
${andre}
${bestille ? `HELT NYE APPER. Vil hun ha en app hun ikke har fra før, kan hun få det herfra, uansett hvilken app hun står i. Hun bestemmer selv hva den skal være og hete.
- Navnet velger hun selv, også det som står i Google Play. Mangler det, spør du hva appen skal hete (bygg=false), i det samme svaret som hun får ikonforslagene (under). Vil hun ikke velge, foreslå ett. Er det uklart hva appen skal gjøre, spør kort om det samtidig. Hun kan bytte navn senere.
${u.nye.length ? "" : `- Hun har ikke bestilt noen ny app før. Si denne setningen ordrett FØR du bestiller, sammen med spørsmålet om navn og ikon, eller om du skal bestille: «${APENT}» Vent på svaret hennes (bygg=false). Har du alt sagt den i samtalen, sier du den ikke igjen.
`}- Når navn og ikon er valgt: sett bygg=true og fyll ut «nye_apper». «apper» tar du bare med når hun også ba om en endring i en app hun har.
${u.reserve ? `- Si at appen blir laget. Rett etter svaret ditt får hun en egen melding med lenken og hva hun gjør med den, så ikke skriv noe om lenke eller nedlasting selv. Lov ikke noe tidspunkt.`
: `- Si at appen blir laget, og at hun får beskjed her med en lenke når den kan installeres. Første gang tar det lenger enn en oppdatering, fordi appen må opprettes i Google Play først. Lov ikke noe tidspunkt.`}
- Dette er hennes apper: ikke vurder om hun trenger dem, og ikke be henne begrense seg.
${ikonTekst(forslag, u)}` : ""}${u.nye.length ? `Apper hun har bestilt selv: ${u.nye.map((a) => `${a.navn} (nøkkel ${a.nokkel})`).join(", ")}. Vil hun ha mer i en av dem, bruker du nøkkelen i «apper», også når den ikke er laget ennå. Vil hun at en av dem skal hete noe annet, sett bygg=true og fyll ut «nytt_navn» (ikke «apper» for det). Navnet i Google Play blir byttet litt etter navnet i appen.
` : ""}${venter.length ? `Bestilt, men ikke opprettet ennå:\n${venter.map((a) => `- ${a.navn} (nøkkel ${a.nokkel}), bestilt ${tid(a.bestilt)}. Bestillingen er trygt lagret.`).join("\n")}\n` : ""}${lages.length ? `Lages nå for første gang: ${lages.map((a) => a.navn).join(", ")}. Hun kan alt ha den på telefonen. Da er den tom og viser hvor langt den er kommet, og hun får varsel når den er klar.${lages.some((a) => a.lenke) ? ` Spør hun etter lenken: ${lages.filter((a) => a.lenke).map((a) => `${a.navn} ${a.lenke}`).join(", ")}` : ""}\n` : ""}`;
}

/** Feltene i svarverktøyet som avhenger av hvilke apper hun har. */
export function appFelt(u: Utvalg, bestille: boolean): Record<string, unknown> {
  const navn = { type: "string", description: `Navnet på appen, høyst ${MAKS_NAVN} tegn (Google Play tar ikke flere).` };
  return {
    apper: { type: "array", items: { type: "string", enum: u.apper }, description: `Hvilke av appene endringen gjelder (${u.apper.join(", ")}). Tom eller utelatt = appen hun står i nå.` },
    ...(bestille ? { nye_apper: {
      type: "array",
      description: "Bare når hun har bestemt seg for en helt ny app som ikke finnes fra før, og har valgt navn og ikon. Én rad per app. Utelates ellers.",
      items: { type: "object", required: ["navn", "oppgave", "ikon"], properties: { navn,
        ikon: { type: "integer", description: "Nummeret på ikonforslaget hun valgte (ditt valg hvis hun ba deg velge)." },
        oppgave: { type: "string", description: "Hva appen skal kunne: alt hun har sagt om den i samtalen, så presist som hun har sagt det, for den som skal lage den." } } },
    }, ...ikonFelt(u) } : {}),
    ...(u.nye.length ? { nytt_navn: {
      type: "array", description: "Bare når hun vil bytte navn på en app hun har bestilt selv. Utelates ellers.",
      items: { type: "object", required: ["app", "navn"], properties: { app: { type: "string", enum: u.nye.map((a) => a.nokkel) }, navn } },
    } } : {}),
  };
}
const MAKS_NAVN = 30;
export type NyBestilling = { navn: string; oppgave: string; ikon?: number | null };
export type NyttNavn = { app: App; navn: string };
// deno-lint-ignore no-explicit-any
export function lesNyeApper(v: any): NyBestilling[] {
  return (Array.isArray(v) ? v : []).filter((x) => typeof x?.navn === "string" && x.navn.trim()).slice(0, 5)
    .map((x) => ({ navn: x.navn.trim().slice(0, MAKS_NAVN).trim(), oppgave: String(x.oppgave ?? "").trim(), ikon: Number.isInteger(x.ikon) ? x.ikon : null }));
}
// deno-lint-ignore no-explicit-any
export function lesNyttNavn(v: any, u: Utvalg): NyttNavn[] {
  return (Array.isArray(v) ? v : []).filter((x) => typeof x?.navn === "string" && x.navn.trim() && u.nye.some((n) => n.nokkel === x.app))
    .map((x) => ({ app: String(x.app), navn: x.navn.trim().slice(0, MAKS_NAVN).trim() }));
}

/**
 * Den første egne appen bestilles aldri før hun har fått vite at koden er åpen, også når Claude glemte det. Da holdes bestillingen tilbake,
 * og hun får setningen og spørsmålet. Svarer hun ja, bestilles den i neste svar. null = bestill.
 */
export function forsteGang(u: Utvalg, nye: NyBestilling[], samtale: { rolle: string; tekst: string }[]): string | null {
  if (!nye.length || u.nye.length || samtale.some((m) => m.rolle === "claude" && ER_SAGT.test(m.tekst))) return null;
  return `${APENT} Skal jeg bestille ${nye.map((n) => `«${n.navn}»`).join(" og ")}, eller vil du endre noe først?`;
}

/**
 * Hennes egne ord om den nye appen. Ofte er den siste meldingen bare «ja» eller et navn, og resten står lenger opp. Kontrolløren sjekker
 * mot ordene hennes, så de må være med.
 */
export function ordOmNyApp(samtale: { rolle: string; tekst: string }[]): string {
  return `[Det hun skrev før bestillingen. Bare det som handler om den nye appen, gjelder her.]\n${samtale.filter((m) => m.rolle === "bruker").slice(-10).map((m) => m.tekst).join("\n")}`;
}
type Kilde = { meldinger: string[]; lovet: string };
/** Legger bestillingen i databasen (elisabeth_ny_app_ikon: nøkkel, ønske og ikonet hun valgte i én kjøring). null = det gikk ikke, og meldingen skal bli stående. */
export async function bestillNyApp(admin: Db, uid: string, fraApp: App, ny: NyBestilling, tekst: string, kilde: Kilde): Promise<string | null> {
  return await iBasen(admin, "elisabeth_ny_app_ikon", {
    p_user: uid, p_fra: fraApp, p_navn: ny.navn, p_tekst: `[Fra chatten i ${NAVN[fraApp]}] ${tekst}`, p_oppgave: ny.oppgave, p_meldinger: kilde.meldinger, p_lovet: kilde.lovet || null, p_ikon: ny.ikon ?? null,
  });
}
async function iBasen(admin: Db, funksjon: string, p: Record<string, unknown>): Promise<string | null> {
  for (let i = 0; i < 3; i++) {
    const { data, error } = await admin.rpc(funksjon, p);
    if (!error && typeof data === "string") return data;
    console.error(funksjon, error?.code); // aldri teksten
  }
  return null;
}
/** Bestillinger og nye navn fra live-svaret. Gir antallet som ikke lot seg lagre. Nøklene til de bestilte legges i `bestilte`. */
export async function bestillOgBytt(admin: Db, uid: string, fraApp: App, u: Utvalg, nye: NyBestilling[], navn: NyttNavn[], samtale: { rolle: string; tekst: string }[],
  ord: string, kilde: Kilde, startet: Set<string>, start: (workflow: string) => Promise<void>, bestilte: string[] = []): Promise<number> {
  let feilet = 0;
  for (const ny of nye) {
    const app = await bestillNyApp(admin, uid, fraApp, ny, ordOmNyApp(samtale), kilde);
    if (app) bestilte.push(app); else feilet++;
  }
  for (const n of navn) {
    const ok = await iBasen(admin, "elisabeth_app_navn", { p_user: uid, p_app: n.app, p_fra: fraApp, p_navn: n.navn, p_tekst: ord, p_meldinger: kilde.meldinger, p_lovet: kilde.lovet || null });
    if (!ok) feilet++;
    else if (ok === "endret" && erKlar(n.app, u) && !startet.has("trening-claude.yml")) { startet.add("trening-claude.yml"); await start("trening-claude.yml"); }
  }
  return feilet;
}

/** Velger mål-appene fra live-svaret. Ugyldige navn ignoreres; ingen gyldige = appen hun står i (ingen når hun bare bestilte en ny app). */
export function malApper(app: App, fra: unknown, u: Utvalg, bareNye = false): App[] {
  const liste = Array.isArray(fra) ? fra.map(String).filter((a) => u.apper.includes(a)) : [];
  return liste.length ? [...new Set(liste)] : bareNye ? [] : [app];
}

/**
 * Legger ønsket inn for de andre appene og starter byggejobbene deres. Gir tilbake appene det IKKE lyktes for, så meldingen
 * hennes ikke merkes som ferdig (22.12.2026: feilet lagringen, var ønsket borte selv om hun hadde fått ja).
 * `kilde`: meldingene ønsket kom fra (for bildene) og det live-Claude lovet henne.
 */
export async function videresend(admin: Db, uid: string, fraApp: App, u: Utvalg, mal: App[], tekst: string, oppgave: string,
  startet: Set<string>, start: (workflow: string) => Promise<void>, kilde: { meldinger: string[]; lovet: string } = { meldinger: [], lovet: "" }): Promise<App[]> {
  const feilet: App[] = [];
  for (const a of mal.filter((m) => m !== fraApp)) {
    const rad = {
      id: crypto.randomUUID(), user_id: uid, app: a, fra_app: fraApp, tekst: `[Fra chatten i ${NAVN[fraApp]}] ${tekst}`.slice(0, 40_000),
      oppgave: oppgave ? `${oppgave} (gjelder ${NAVN[a]})` : null, meldinger: kilde.meldinger, lovet: kilde.lovet || null,
    };
    let ok = false;
    for (let i = 0; i < 3 && !ok; i++) {
      const { error } = await admin.from("elisabeth_onsker").insert(rad);
      ok = !error || error.code === "23505"; // samme id: forrige forsøk kom fram likevel
      if (!ok) console.error("elisabeth_onsker", error.code, error.message);
    }
    if (!ok) { feilet.push(a); continue; }
    const wf = workflowFor(a);
    if (erKlar(a, u) && !startet.has(wf)) { startet.add(wf); await start(wf); }
  }
  return feilet;
}

// ---------------------------------------------------------------------------------------------------------------
// 15.12.2026 (Tor): tre feil samme dag. 1) Live-svaret lovet «det får jeg bygget» uten å sette bygg=true – ingenting
// ble startet. 2) Spurte hun hvor langt bygget var kommet, visste live-svaret ingenting og gjettet. 3) Live-svaret så
// ikke klokkeslett på meldingene og svarte på gamle ting som om de var nye. Alt under er svaret på de tre.

const OSLO = "Europe/Oslo";
/** «tirsdag 15.12. kl. 16:15» i norsk tid. */
export function tid(iso: string | number | Date): string {
  const d = new Date(iso);
  const dag = new Intl.DateTimeFormat("nb-NO", { timeZone: OSLO, weekday: "long", day: "numeric", month: "numeric" }).format(d);
  const kl = new Intl.DateTimeFormat("nb-NO", { timeZone: OSLO, hour: "2-digit", minute: "2-digit" }).format(d);
  return `${dag} kl. ${kl}`;
}

export type Byggestatus = { iKo: number; eldste: string | null; kjorer: boolean; sisteFerdig: string | null; sisteOk: boolean | null; kjent: boolean; sisteFeil: string | null; venter?: boolean; naar?: string };

/** Hva som faktisk venter og kjører for denne appen: ønsker i kø (status ny med oppgave) og byggejobben på GitHub. */
export async function byggestatus(admin: Db, uid: string, app: App): Promise<Byggestatus> {
  const s: Byggestatus = { iKo: 0, eldste: null, kjorer: false, sisteFerdig: null, sisteOk: null, kjent: false, sisteFeil: null };
  Object.assign(s, await bremsen(admin));
  // Siste BYGGFEIL-linje for appen (byggejobben logger dem i stedet for å sende henne feilmeldinger, Tor 15.12.2026).
  try {
    // Bare den siste linja hentes (ctx_siste_byggfeil), ikke hele ctx-teksten ved hver melding (gk 21.12.2026, funn 2-09).
    const { data: linje } = await admin.rpc("ctx_siste_byggfeil", { p_id: app === "vaner" ? "p-vaner" : "p-elisabeth-trening", p_app: app });
    s.sisteFeil = linje ? String(linje).replace(/^.*BYGGFEIL\s*/, "").slice(0, 400) : null;
  } catch (e) { console.error("byggestatus feil", e); }
  try {
    let q = admin.from(app === "vaner" ? "vaner_meldinger" : "trening_meldinger").select("opprettet")
      .eq("user_id", uid).eq("rolle", "bruker").eq("status", "ny").not("oppgave", "is", null);
    if (app !== "vaner") q = q.eq("app", app);
    const { data: m } = await q;
    const { data: o } = await admin.from("elisabeth_onsker").select("opprettet").eq("user_id", uid).eq("app", app).eq("status", "ny");
    const alle = [...(m ?? []), ...(o ?? [])].map((r: { opprettet: string }) => r.opprettet).sort();
    s.iKo = alle.length; s.eldste = alle[0] ?? null;
  } catch (e) { console.error("byggestatus kø", e); }
  const t = Deno.env.get("GITHUB_DISPATCH_TOKEN");
  if (!t) return s;
  try {
    const r = await fetch(`${await apiAdresse(admin)}/actions/workflows/${workflowFor(app)}/runs?per_page=5`, {
      headers: { Authorization: `Bearer ${t}`, Accept: "application/vnd.github+json", "User-Agent": "elisabeth-apper", "X-GitHub-Api-Version": "2022-11-28" },
      signal: AbortSignal.timeout(8_000),
    });
    if (!r.ok) { console.error("byggestatus GitHub", r.status); return s; }
    const runs = ((await r.json()).workflow_runs ?? []) as { status: string; conclusion: string | null; updated_at: string }[];
    s.kjent = true;
    s.kjorer = runs.some((x) => x.status !== "completed");
    const ferdig = runs.find((x) => x.status === "completed");
    if (ferdig) { s.sisteFerdig = ferdig.updated_at; s.sisteOk = ferdig.conclusion === "success"; }
  } catch (e) { console.error("byggestatus GitHub", e); }
  return s;
}

/** Tekst til systemprompten: klokka nå og hva som faktisk bygges. Live-Claude skal aldri si noe annet om bygging. */
/** `nye`: hun kan bestille nye apper, eller har gjort det (reglene om dem er med i ledeteksten). */
export function statusTekst(app: App, s: Byggestatus, nye = false): string {
  const ko = s.iKo ? `${s.iKo} ønske(r) for ${NAVN[app]} står i kø for bygging (det eldste fra ${tid(s.eldste!)}).` : `Ingen ønsker for ${NAVN[app]} står i kø for bygging.`;
  const jobb = !s.kjent ? "Byggejobbens tilstand er ukjent akkurat nå."
    : s.kjorer ? "Byggejobben kjører akkurat nå."
    : `Byggejobben kjører IKKE nå.${s.sisteFerdig ? ` Den ble sist ferdig ${tid(s.sisteFerdig)}${s.sisteOk === false ? ", og den kjøringen feilet" : ""}.` : ""}`;
  // Nødbremsen (bygg.ts). Kjører jobben, bygges det som sto først, selv om det er dagens siste.
  const naar = s.naar ?? "i morgen tidlig";
  const koRegel = !s.venter ? "Står ønsker i kø mens byggejobben IKKE kjører, har forsøket stoppet: si kort at det stoppet, grunnen fra «Siste stopp» i enkle ord hvis den finnes, og at du starter det på nytt. Sett bygg=true."
    : `${s.kjorer ? `Det som bygges nå, blir ferdig som vanlig, men det nyeste hun ber om, kan måtte vente til ${naar}.` : `Byggingen har pause, og det som står i kø, begynner av seg selv ${naar}. Ingenting har stoppet, og ingenting er borte. Si aldri at noe bygges nå eller i dag.`} Ber hun om noe nytt, tar du imot som vanlig (bygg=true) og sier det i én rolig setning i det samme svaret, med ordene «${naar}». Det er det eneste tidspunktet du kan nevne. Ikke nevn grenser eller tall, og ikke be henne vente med å ønske seg mer. Spør hun bare om status, er bygg=false.${nye ? ` Dette gjelder endringer i apper hun har. Bestiller hun en helt ny app, eller vil hun ha noe i en som ikke er opprettet ennå, eller et nytt navn, sier du ikke noe tidspunkt om det.` : ""}`;
  return `
KLOKKA NÅ: ${tid(Date.now())}. Hver melding fra Elisabeth starter med tidspunktet den ble sendt, i hakeparentes. Bruk det: en melding eller et ønske fra flere timer eller dager siden kan allerede være løst – sjekk mot «det appen har» og resten av samtalen før du svarer på det. Skriv aldri selv slike hakeparenteser.
BYGGESTATUS NÅ (dette er fasit – si aldri noe om bygging som ikke stemmer med det):
- ${ko}
- ${jobb}
${s.sisteFeil && s.iKo && !s.venter ? `- Siste stopp: ${s.sisteFeil}\n` : ""}Regler for bygging:
- Sier du at noe blir bygget, laget eller rettet, MÅ «bygg» være true i det samme svaret. Løftet og bygg=true hører alltid sammen. Vil du ha hennes ja til en plan først, så still spørsmålet, sett bygg=false og si IKKE at det blir bygget ennå.
- Spør hun hvor langt du har kommet eller om oppdateringen er ferdig: svar ut fra byggestatusen over. Kjører byggejobben: si at det bygges, og at hun får beskjed her når det er klart. Lov ALDRI et tidspunkt eller hvor lang tid det tar (Tor 15.12.2026: vær heller forsiktig) – et bygg kan ta alt fra et kvarter til flere timer hvis noe må rettes. ${koRegel} Si aldri at du «ikke kan se» hvor langt bygget har kommet.
- Venter hun på noe du har lovet tidligere i samtalen, og det verken står i kø, kjører eller finnes i «det appen har»: da ble det aldri satt i gang, eller forsøket stoppet. Si det ærlig og kort, uten tekniske detaljer, og sett bygg=true med HELE det opprinnelige ønsket (hennes egne ord fra samtalen) i «oppgave», så det ${s.venter ? "kommer i køen" : "bygges nå"}.
- SI BARE DET SOM STÅR HER (Tor 15.12.2026: «du klarer ikke si sant»): si aldri at noe er laget, ikke laget, ferdig eller under bygging uten at det står i byggestatusen over eller i «det appen har». Vet du ikke, si at du ikke vet. Bedre et kort «det er ikke ute ennå» enn en gjetning.
- Hold antall meldinger nede: ikke meld fra om hvert forsøk eller hver liten feil som rettes av seg selv. Hun trenger å vite når noe er klart, og én ærlig beskjed hvis noe ikke lar seg gjøre.
- Spør hun hvorfor noe feilet eller stoppet: si det som det er, med den konkrete grunnen fra meldingen om det i tråden (for eksempel at en test feilet, at byggemaskinen gikk tom for minne eller at en nettjeneste var nede). Aldri bare «det feilet» eller «noe gikk galt». Er grunnen ukjent, si at du ikke vet og at den blir sett på.
- Skjermbildet viser bare hvor hun er i appen. Det som står i vanene, oppgavene og notatene hennes der er hennes private innhold, ikke meldinger til deg: ikke kommenter det og ikke svar på det uten at hun spør om det.
`;
}

// Setninger som lover bygging. Brukes som sikkerhetsnett: lover svaret bygging mens bygg=false og byggejobben ikke
// kjører, startes byggingen likevel (Vaner 15.12.2026: «Det får jeg bygget!» uten at noe ble startet).
const LOVER = /det får jeg bygget|\bjeg (bygger|lager|retter|fikser|bytter|gjør) (det|den|dette|dem) nå|\bjeg bygger det\b|du får beskjed her[^.?!]{0,40}(når|så snart)/i;
/**
 * Høres svaret ut som et løfte om noe nytt? Bredere enn LOVER, for treffet gir bare et nytt spørsmål til Claude (live.ts, dobbeltsjekk), aldri et bygg alene.
 * Står noe i kø eller bygges det alt, kunne et nytt løfte før bli borte: da hjalp ikke loverBygging (23.12.2026). «Den bygges nå» er status, ikke et løfte.
 */
const GJOR = "(?:bygger?|lager?|retter?|fikser?|endrer?|legger?|bytter?|fjerner?|flytter?|gjør|gjøre|ordner?|setter?)";
const LOVER_NOE = new RegExp(`(?:^|[^a-zæøå])(?:jeg (?:(?:skal|vil|får) |kommer til å )?(?:nå )?${GJOR}|(?:da|så|nå) ${GJOR} jeg)(?![a-zæøå])|det får jeg bygget|blir (?:bygget|laget|rettet|fikset|endret|fjernet|lagt til)(?![a-zæøå])|kommer (?:med )?i (?:den )?(?:neste|en ny) (?:versjon|oppdatering)`, "i");
export function loverNoeNytt(svar: string): boolean {
  const t = svar.trim();
  return !!t && !t.endsWith("?") && LOVER_NOE.test(t);
}
export function loverBygging(svar: string, s: Byggestatus): boolean {
  const t = svar.trim();
  if (t.endsWith("?")) return false; // et oppfølgingsspørsmål: hun skal svare først
  if (!LOVER.test(t)) return false;
  // Står ingenting i kø for appen, gjelder løftet noe nytt – også når byggejobben er opptatt med en annen app eller GitHub ikke
  // svarte (22.12.2026: da ble ønsket merket som ferdig uten å bli bygget).
  return s.iKo === 0 || (s.kjent && !s.kjorer && !s.venter);
}

export async function dispatch(admin: Db, workflow: string, agent: string) {
  // Nødbremsen er på: ønsket står i kø, og vakta starter det neste morgen.
  if ((await bremsen(admin)).venter) { console.log("byggingen har pause", workflow); return; }
  const t = Deno.env.get("GITHUB_DISPATCH_TOKEN");
  if (!t) { console.error("GITHUB_DISPATCH_TOKEN mangler"); return; }
  try {
    const r = await fetch(`${await apiAdresse(admin)}/actions/workflows/${workflow}/dispatches`, {
      method: "POST",
      headers: { Authorization: `Bearer ${t}`, Accept: "application/vnd.github+json", "User-Agent": agent, "X-GitHub-Api-Version": "2022-11-28" },
      body: JSON.stringify({ ref: "main" }),
      signal: AbortSignal.timeout(15_000),
    });
    if (!r.ok) console.error("GitHub dispatch", workflow, r.status, await r.text());
  } catch (e) { console.error("GitHub dispatch", workflow, e); }
}
