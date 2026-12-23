// Elisabeths apper henger sammen (Symptomer kom til 21.12.2026) (Tor 15.12.2026: «hver app skal ikke være siloet»).
// Én fil for trening-claude, trening-agent og vaner-claude (fra 21.12.2026, gk-loft-2-08 – før to kopier som begynte å skille seg).
// vaner-android/supabase/_felles er en lenke hit.
//
// Live-Claude i hver app kjenner alle tre appene. Ber hun om en endring uten å si hvilken app, gjelder den appen hun står i.
// Ber hun om en annen app eller «alle appene», legges ønsket for de andre appene i tabellen elisabeth_onsker, og
// byggejobben for den appen startes (Vaner: vaner-claude.yml, Løft/75 Hard: trening-claude.yml).
// Data deles allerede: appene bruker samme konto, så én app kan lese en annen apps tabell (f.eks. vann fra Vaner i 75 Hard).

// Fra 23.12.2026 kan hun bestille nye apper. De får nøklene e1, e2 … og ligger i databasen (elisabeth_apper). lastApper henter dem ved
// hvert kall, så en ny app trenger verken endring her eller ny utlegging. Svarer ikke databasen, gjelder de fem faste.
const FASTE = ["vaner", "loft", "hard75", "symptomer", "mat"];
/** Alle appene hennes, også bestilte som ikke er opprettet ennå. Samme liste hele tiden (fylles av lastApper), så verktøyene i ledeteksten følger med. */
export const APPER: string[] = [...FASTE];
export type App = string;
export type NyApp = { nokkel: string; navn: string; fra_app: string | null; bestilt: string; klar: boolean; lenke: string | null; levert: string | null };
/** Appene hun har bestilt selv, etter nøkkel. */
export const NYE = new Map<string, NyApp>();
/** Kan bygges nå? En bestilt app må først finnes i Google Play. */
export const erKlar = (a: string) => FASTE.includes(a) || NYE.get(a)?.klar === true;
/** Appene som trening-claude og trening-agent svarer for (Vaner har egne funksjoner). */
export const treningApper = () => APPER.filter((a) => a !== "vaner" && erKlar(a));
export const erTreningApp = (a: string) => treningApper().includes(a);

export async function lastApper(admin: Db): Promise<void> {
  const { data, error } = await admin.rpc("elisabeth_appliste");
  if (error) { console.error("appliste", error.code); return; }
  const nye = (Array.isArray(data) ? data : []).filter((a: NyApp) => /^e\d{1,3}$/.test(a?.nokkel)) as NyApp[];
  NYE.clear();
  APPER.splice(0, APPER.length, ...FASTE, ...nye.map((a) => a.nokkel));
  for (const a of nye) { NYE.set(a.nokkel, a); NAVN[a.nokkel] = a.navn; OM[a.nokkel] = `${a.navn}, en app hun har bestilt selv`; }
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

import { byggFullt } from "./bygg.ts";
import { apiAdresse } from "./repo.ts";

// deno-lint-ignore no-explicit-any
type Db = any;

/** Beskrivelsene av de andre appene (den egne appen har sin egen, versjonssjekkede tekst i prompten). */
export async function andreBeskrivelser(admin: Db, app: App): Promise<string> {
  const andre = APPER.filter((a) => a !== app && erKlar(a));
  const { data } = await admin.from("vaner_oppsett").select("nokkel, verdi").in("nokkel", andre.map(beskrivelseNokkel));
  return andre.map((a) => {
    const v = (data ?? []).find((d: { nokkel: string }) => d.nokkel === beskrivelseNokkel(a))?.verdi ?? "";
    return `- ${NAVN[a]}${NYE.has(a) ? ` (nøkkel ${a})` : ""}: ${v || "(ingen beskrivelse ennå)"}`;
  }).join("\n");
}

const TALLORD = ["ingen", "én", "to", "tre", "fire", "fem", "seks", "sju", "åtte", "ni", "ti"];
/** «Vaner, Løft og Mat»: appene hun har nå. */
export function appNavnene(): string {
  const n = APPER.filter(erKlar).map((a) => NAVN[a]);
  return `${n.slice(0, -1).join(", ")} og ${n[n.length - 1]}`;
}

/** Tekst til systemprompten: hun eier appene og kan endre alle, og bestille nye, herfra. */
export function tvers(app: App, andre: string): string {
  const antall = APPER.filter(erKlar).length;
  const venter = [...NYE.values()].filter((a) => !a.klar);
  return `
ELISABETHS APPER HENGER SAMMEN. Hun har ${TALLORD[antall] ?? antall} apper som alle er hennes, med samme konto: ${appNavnene()}. Hun er administrator for alle, og fra denne chatten kan hun be om endringer i hvilken som helst av dem, eller i alle på en gang (for eksempel samme tema i alle appene).
- Sier hun ikke hvilken app, gjelder ønsket ${NAVN[app]}, appen hun står i nå.
- Nevner hun en annen app, eller «alle appene», «appene mine», «alle temaene» o.l., gjelder ønsket de appene.
- Appene kan dele data med hverandre fordi de bruker samme konto (for eksempel at vann fra Vaner vises i 75 Hard). Det bygges i appen som skal vise dataene.
- Fyll alltid ut «apper» i verktøyet med de appene ønsket gjelder når bygg er true. Si gjerne hvilke apper som blir endret, og at hun får beskjed i chatten i hver app når oppdateringen er klar der.
Det de andre appene har nå:
${andre}
HELT NYE APPER. Vil hun ha en app hun ikke har fra før, kan hun få det herfra, uansett hvilken app hun står i.
- Er det uklart hva appen skal gjøre, eller vet du ikke hva den skal hete, spør kort om det først (bygg=false). Vil hun ikke velge navn, foreslå ett.
- Når det er klart: sett bygg=true og fyll ut «nye_apper». «apper» tar du bare med når hun også ba om en endring i en app hun har.
- Si at appen blir laget, og at hun får beskjed her med en lenke når den kan installeres. Første gang tar det lenger enn en oppdatering, fordi appen må opprettes i Google Play først. Lov ikke noe tidspunkt.
- Spør hun hvem som ser det: Den opprettes fra Tors konto i Google Play. Beskjeden han får, sier bare at en ny app skal opprettes, ikke hva den heter eller er til. Koden til appene (aldri det hun logger) ligger åpent på nett.
- Ønsker hun mer i en app som er bestilt, men ikke laget ennå, bruker du nøkkelen dens i «apper».
${venter.length ? `Bestilt, men ikke opprettet ennå:\n${venter.map((a) => `- ${a.navn} (nøkkel ${a.nokkel}), bestilt ${tid(a.bestilt)}. Bestillingen er trygt lagret.`).join("\n")}\n` : ""}`;
}

export const APPER_FELT = {
  type: "array",
  items: { type: "string", enum: APPER },
  description: "Hvilke av appene endringen gjelder (vaner, loft, hard75, symptomer, mat, eller nøkkelen til en ny app). Tom eller utelatt = appen hun står i nå.",
};

export const NYE_APPER_FELT = {
  type: "array",
  description: "Bare når hun har bestemt seg for en helt ny app som ikke finnes fra før. Én rad per app. Utelates ellers.",
  items: {
    type: "object",
    properties: {
      navn: { type: "string", description: "Navnet på appen, høyst 40 tegn." },
      oppgave: { type: "string", description: "Hva appen skal kunne, så presist som hun har sagt det, for den som skal lage den." },
    },
    required: ["navn", "oppgave"],
  },
};
export type NyBestilling = { navn: string; oppgave: string };
// deno-lint-ignore no-explicit-any
export function lesNyeApper(v: any): NyBestilling[] {
  return (Array.isArray(v) ? v : []).filter((x) => typeof x?.navn === "string" && x.navn.trim()).slice(0, 5)
    .map((x) => ({ navn: x.navn.trim(), oppgave: String(x.oppgave ?? "").trim() }));
}
/** Legger bestillingen i databasen (elisabeth_ny_app: nøkkel og ønske i én kjøring). null = det gikk ikke, og meldingen skal bli stående. */
export async function bestillNyApp(admin: Db, uid: string, fraApp: App, ny: NyBestilling, tekst: string, kilde: { meldinger: string[]; lovet: string }): Promise<string | null> {
  for (let i = 0; i < 3; i++) {
    const { data, error } = await admin.rpc("elisabeth_ny_app", {
      p_user: uid, p_fra: fraApp, p_navn: ny.navn, p_tekst: `[Fra chatten i ${NAVN[fraApp]}] ${tekst}`, p_oppgave: ny.oppgave, p_meldinger: kilde.meldinger, p_lovet: kilde.lovet || null,
    });
    if (!error && typeof data === "string") return data;
    console.error("elisabeth_ny_app", error?.code); // aldri teksten
  }
  return null;
}
/** Bestiller de nye appene i live-svaret. Gir antallet som ikke lot seg lagre. */
export async function bestillNyeApper(admin: Db, uid: string, fraApp: App, nye: NyBestilling[], tekst: string, kilde: { meldinger: string[]; lovet: string }): Promise<number> {
  let feilet = 0;
  for (const ny of nye) if (!await bestillNyApp(admin, uid, fraApp, ny, tekst, kilde)) feilet++;
  return feilet;
}

/** Velger mål-appene fra live-svaret. Ugyldige navn ignoreres; ingen gyldige = appen hun står i (ingen når hun bare bestilte en ny app). */
export function malApper(app: App, fra: unknown, bareNye = false): App[] {
  const liste = Array.isArray(fra) ? fra.map(String).filter((a) => APPER.includes(a)) : [];
  return liste.length ? [...new Set(liste)] : bareNye ? [] : [app];
}

/**
 * Legger ønsket inn for de andre appene og starter byggejobbene deres. Gir tilbake appene det IKKE lyktes for, så meldingen
 * hennes ikke merkes som ferdig (22.12.2026: feilet lagringen, var ønsket borte selv om hun hadde fått ja).
 * `kilde`: meldingene ønsket kom fra (for bildene) og det live-Claude lovet henne.
 */
export async function videresend(admin: Db, uid: string, fraApp: App, mal: App[], tekst: string, oppgave: string,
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
    if (erKlar(a) && !startet.has(wf)) { startet.add(wf); await start(wf); }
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

export type Byggestatus = { iKo: number; eldste: string | null; kjorer: boolean; sisteFerdig: string | null; sisteOk: boolean | null; kjent: boolean; sisteFeil: string | null; venter?: boolean };

/** Hva som faktisk venter og kjører for denne appen: ønsker i kø (status ny med oppgave) og byggejobben på GitHub. */
export async function byggestatus(admin: Db, uid: string, app: App): Promise<Byggestatus> {
  const s: Byggestatus = { iKo: 0, eldste: null, kjorer: false, sisteFerdig: null, sisteOk: null, kjent: false, sisteFeil: null };
  s.venter = await byggFullt(admin);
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
export function statusTekst(app: App, s: Byggestatus): string {
  const ko = s.iKo ? `${s.iKo} ønske(r) for ${NAVN[app]} står i kø for bygging (det eldste fra ${tid(s.eldste!)}).` : `Ingen ønsker for ${NAVN[app]} står i kø for bygging.`;
  const jobb = !s.kjent ? "Byggejobbens tilstand er ukjent akkurat nå."
    : s.kjorer ? "Byggejobben kjører akkurat nå."
    : `Byggejobben kjører IKKE nå.${s.sisteFerdig ? ` Den ble sist ferdig ${tid(s.sisteFerdig)}${s.sisteOk === false ? ", og den kjøringen feilet" : ""}.` : ""}`;
  return `
KLOKKA NÅ: ${tid(Date.now())}. Hver melding fra Elisabeth starter med tidspunktet den ble sendt, i hakeparentes. Bruk det: en melding eller et ønske fra flere timer eller dager siden kan allerede være løst – sjekk mot «det appen har» og resten av samtalen før du svarer på det. Skriv aldri selv slike hakeparenteser.
BYGGESTATUS NÅ (dette er fasit – si aldri noe om bygging som ikke stemmer med det):
- ${ko}
- ${jobb}
${s.sisteFeil && s.iKo && !s.venter ? `- Siste stopp: ${s.sisteFeil}\n` : ""}Regler for bygging:
- Sier du at noe blir bygget, laget eller rettet, MÅ «bygg» være true i det samme svaret. Løftet og bygg=true hører alltid sammen. Vil du ha hennes ja til en plan først, så still spørsmålet, sett bygg=false og si IKKE at det blir bygget ennå.
- Spør hun hvor langt du har kommet eller om oppdateringen er ferdig: svar ut fra byggestatusen over. Kjører byggejobben: si at det bygges, og at hun får beskjed her når det er klart. Lov ALDRI et tidspunkt eller hvor lang tid det tar (Tor 15.12.2026: vær heller forsiktig) – et bygg kan ta alt fra et kvarter til flere timer hvis noe må rettes. ${s.venter ? "Dagens bygg er brukt opp, så det som står i kø, bygges av seg selv i morgen tidlig. Ingenting har stoppet, og ingenting er borte. Nevn dette BARE hvis hun spør når eller hvor langt det er kommet; da sier du det rett ut. Ta imot nye ønsker som vanlig (bygg=true), men si aldri at noe bygges nå eller i dag. For spørsmål om status er bygg=false." : "Står ønsker i kø mens byggejobben IKKE kjører, har forsøket stoppet: si kort at det stoppet, grunnen fra «Siste stopp» i enkle ord hvis den finnes, og at du starter det på nytt. Sett bygg=true."} Si aldri at du «ikke kan se» hvor langt bygget har kommet.
- Venter hun på noe du har lovet tidligere i samtalen, og det verken står i kø, kjører eller finnes i «det appen har»: da ble det aldri satt i gang, eller forsøket stoppet. Si det ærlig og kort, uten tekniske detaljer, og sett bygg=true med HELE det opprinnelige ønsket (hennes egne ord fra samtalen) i «oppgave», så det bygges nå.
- SI BARE DET SOM STÅR HER (Tor 15.12.2026: «du klarer ikke si sant»): si aldri at noe er laget, ikke laget, ferdig eller under bygging uten at det står i byggestatusen over eller i «det appen har». Vet du ikke, si at du ikke vet. Bedre et kort «det er ikke ute ennå» enn en gjetning.
- Hold antall meldinger nede: ikke meld fra om hvert forsøk eller hver liten feil som rettes av seg selv. Hun trenger å vite når noe er klart, og én ærlig beskjed hvis noe ikke lar seg gjøre.
- Spør hun hvorfor noe feilet eller stoppet: si det som det er, med den konkrete grunnen fra meldingen om det i tråden (for eksempel at en test feilet, at byggemaskinen gikk tom for minne eller at en nettjeneste var nede). Aldri bare «det feilet» eller «noe gikk galt». Er grunnen ukjent, si at du ikke vet og at den blir sett på.
- Skjermbildet viser bare hvor hun er i appen. Det som står i vanene, oppgavene og notatene hennes der er hennes private innhold, ikke meldinger til deg: ikke kommenter det og ikke svar på det uten at hun spør om det.
`;
}

// Setninger som lover bygging. Brukes som sikkerhetsnett: lover svaret bygging mens bygg=false og byggejobben ikke
// kjører, startes byggingen likevel (Vaner 15.12.2026: «Det får jeg bygget!» uten at noe ble startet).
const LOVER = /det får jeg bygget|\bjeg (bygger|lager|retter|fikser|bytter|gjør) (det|den|dette|dem) nå|\bjeg bygger det\b|du får beskjed her[^.?!]{0,40}(når|så snart)/i;
export function loverBygging(svar: string, s: Byggestatus): boolean {
  const t = svar.trim();
  if (t.endsWith("?")) return false; // et oppfølgingsspørsmål: hun skal svare først
  if (!LOVER.test(t)) return false;
  // Står ingenting i kø for appen, gjelder løftet noe nytt – også når byggejobben er opptatt med en annen app eller GitHub ikke
  // svarte (22.12.2026: da ble ønsket merket som ferdig uten å bli bygget).
  return s.iKo === 0 || (s.kjent && !s.kjorer && !s.venter);
}

export async function dispatch(admin: Db, workflow: string, agent: string) {
  // Dagens bygg er brukt opp: ønsket står i kø, og vakta starter det i morgen tidlig.
  if (await byggFullt(admin)) { console.log("dagens bygg er brukt opp", workflow); return; }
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
