// Elisabeths apper henger sammen (Symptomer kom til 21.12.2026) (Tor 15.12.2026: «hver app skal ikke være siloet»).
// Én fil for trening-claude, trening-agent og vaner-claude (fra 21.12.2026, gk-loft-2-08 – før to kopier som begynte å skille seg).
// vaner-android/supabase/_felles er en lenke hit.
//
// Live-Claude i hver app kjenner alle tre appene. Ber hun om en endring uten å si hvilken app, gjelder den appen hun står i.
// Ber hun om en annen app eller «alle appene», legges ønsket for de andre appene i tabellen elisabeth_onsker, og
// byggejobben for den appen startes (Vaner: vaner-claude.yml, Løft/75 Hard: trening-claude.yml).
// Data deles allerede: appene bruker samme konto, så én app kan lese en annen apps tabell (f.eks. vann fra Vaner i 75 Hard).

export const APPER = ["vaner", "loft", "hard75", "symptomer", "mat"] as const;
export type App = typeof APPER[number];
/** Appene som trening-claude og trening-agent svarer for (Vaner har egne funksjoner). */
export const TRENING_APPER = ["loft", "hard75", "symptomer", "mat"] as const;
export const erTreningApp = (a: string): a is typeof TRENING_APPER[number] => (TRENING_APPER as readonly string[]).includes(a);

export const NAVN: Record<App, string> = { vaner: "Vaner", loft: "Løft", hard75: "75 Hard", symptomer: "Symptomer", mat: "Mat" };
export const OM: Record<App, string> = {
  vaner: "Vaner, en vanesporer som Tor (mannen hennes) har fått laget for henne i stedet for Fabulous",
  loft: "Løft, en treningslogg for vektløfting som Tor (mannen hennes) har fått laget for henne",
  hard75: "75 Hard, en sjekkliste for 75-dagersutfordringen som Tor (mannen hennes) har fått laget for henne",
  symptomer: "Symptomer, en symptomlogg (hodepine, mage, smerter, syklus) som Tor (mannen hennes) har fått laget for henne",
  mat: "Mat, en matlogg (bilde, tekst og strekkode, protein, fiber og sukker) som Tor (mannen hennes) har fått laget for henne",
};
const BESKRIVELSE_NOKKEL: Record<App, string> = { vaner: "det_appen_har", loft: "loft:det_appen_har", hard75: "hard75:det_appen_har", symptomer: "symptomer:det_appen_har", mat: "mat:det_appen_har" };
const WORKFLOW: Record<App, string> = { vaner: "vaner-claude.yml", loft: "trening-claude.yml", hard75: "trening-claude.yml", symptomer: "trening-claude.yml", mat: "trening-claude.yml" };

import { bremsen } from "./bygg.ts";
import { apiAdresse } from "./repo.ts";

// deno-lint-ignore no-explicit-any
type Db = any;

/** Beskrivelsene av de andre appene (den egne appen har sin egen, versjonssjekkede tekst i prompten). */
export async function andreBeskrivelser(admin: Db, app: App): Promise<string> {
  const andre = APPER.filter((a) => a !== app);
  const { data } = await admin.from("vaner_oppsett").select("nokkel, verdi").in("nokkel", andre.map((a) => BESKRIVELSE_NOKKEL[a]));
  return andre.map((a) => {
    const v = (data ?? []).find((d: { nokkel: string }) => d.nokkel === BESKRIVELSE_NOKKEL[a])?.verdi ?? "";
    return `- ${NAVN[a]}: ${v || "(ingen beskrivelse ennå)"}`;
  }).join("\n");
}

/** Tekst til systemprompten: hun eier tre apper og kan endre alle herfra. */
export function tvers(app: App, andre: string): string {
  return `
ELISABETHS APPER HENGER SAMMEN. Hun har fem apper som alle er hennes, med samme konto: Vaner, Løft, 75 Hard, Symptomer og Mat. Hun er administrator for alle, og fra denne chatten kan hun be om endringer i hvilken som helst av dem, eller i alle på en gang (for eksempel samme tema i alle appene).
- Sier hun ikke hvilken app, gjelder ønsket ${NAVN[app]}, appen hun står i nå.
- Nevner hun en annen app, eller «alle appene», «appene mine», «alle temaene» o.l., gjelder ønsket de appene.
- Appene kan dele data med hverandre fordi de bruker samme konto (for eksempel at vann fra Vaner vises i 75 Hard). Det bygges i appen som skal vise dataene.
- Fyll alltid ut «apper» i verktøyet med de appene ønsket gjelder når bygg er true. Si gjerne hvilke apper som blir endret, og at hun får beskjed i chatten i hver app når oppdateringen er klar der.
Det de andre appene har nå:
${andre}
`;
}

export const APPER_FELT = {
  type: "array",
  items: { type: "string", enum: [...APPER] },
  description: "Hvilke av appene endringen gjelder (vaner, loft, hard75, symptomer, mat). Tom eller utelatt = appen hun står i nå.",
};

/** Velger mål-appene fra live-svaret. Ugyldige navn ignoreres; ingen gyldige = appen hun står i. */
export function malApper(app: App, fra: unknown): App[] {
  const liste = Array.isArray(fra) ? fra.map(String).filter((a): a is App => (APPER as readonly string[]).includes(a)) : [];
  return liste.length ? [...new Set(liste)] : [app];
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
    if (!startet.has(WORKFLOW[a])) { startet.add(WORKFLOW[a]); await start(WORKFLOW[a]); }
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
    const r = await fetch(`${await apiAdresse(admin)}/actions/workflows/${WORKFLOW[app]}/runs?per_page=5`, {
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
  // Nødbremsen (bygg.ts). Kjører jobben, bygges det som sto først, selv om det er dagens siste.
  const naar = s.naar ?? "i morgen tidlig";
  const koRegel = !s.venter ? "Står ønsker i kø mens byggejobben IKKE kjører, har forsøket stoppet: si kort at det stoppet, grunnen fra «Siste stopp» i enkle ord hvis den finnes, og at du starter det på nytt. Sett bygg=true."
    : `${s.kjorer ? `Det som bygges nå, blir ferdig som vanlig, men det nyeste hun ber om, kan måtte vente til ${naar}.` : `Byggingen har pause, og det som står i kø, begynner av seg selv ${naar}. Ingenting har stoppet, og ingenting er borte. Si aldri at noe bygges nå eller i dag.`} Ber hun om noe nytt, tar du imot som vanlig (bygg=true) og sier det i én rolig setning i det samme svaret, med ordene «${naar}». Det er det eneste tidspunktet du kan nevne. Ikke nevn grenser eller tall, og ikke be henne vente med å ønske seg mer. Spør hun bare om status, er bygg=false.`;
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
