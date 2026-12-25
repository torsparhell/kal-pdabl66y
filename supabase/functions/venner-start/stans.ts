// Hvorfor et ønske eller en bestilling fra vennene står stille (Tor 23.12.2026): beskjed når det ikke har vært et eneste livstegn
// på én time, med årsaken, og bare én gang per stans. Livstegn: et steg som går, også et langt, og et steg som starter eller blir ferdig. Mange feilede
// runder på rad er derfor ikke stans.
// Rene regler uten nett, så de kan prøves lokalt: node --experimental-strip-types supabase/tester/venner_stans_test.ts
// Tiden telles i databasen (venner_stans_oppdater) fra siste livstegn, og bare når «teller» er sann. Tid da Tor er i møte teller ikke.
// Kodene pc, pc_liten, mac, kalender og kvote er noe Tor må gjøre noe med: de blir et gjøremål i Gjøreliste (se databasen). Resten er til Claude, i app_feil.
export type Ting = { app: string; plattform: "android" | "ios"; spor: string; i_gang: boolean; stopp: string | null; utfall: string | null; neste: string | null; bygg_tid: string | null; hos_apple: boolean; mac: boolean; kjoring: number | null };
// En kjøring hos GitHub. Flere går samtidig, hver med sin app (Ting.kjoring). «liv»: siste gang et steg i den startet eller ble ferdig
type Deler = { arbeid: { navn: string; vert: string }[]; smatt: { navn: string; vert: string }[]; ko: string[] };
export type Kjoring = Deler & { id: number; plattform: string; aktiv: boolean; feil?: number; liv: string | null };
export type Kalender = "ledig" | "mote" | "svarer_ikke";
export type Dom = { app: string; spor: string; arbeid: boolean; liv: string | null; teller: boolean; kode: string | null; tekst: string | null };
type Jobb = { name: string; status: string; conclusion: string | null; labels: string[]; created_at: string | null; started_at: string | null; completed_at: string | null };
export const vert = (merker: string[]) => merker.some((m) => m === "venner-mac" || m === "venner-signer-mac") ? "mac" : merker.includes("venner-liten") ? "liten" : "pc"; // liten: småjobbene på PC-en, når bryteren er på (README i venneapper)
// Små jobber som bare spør eller melder fra. De er ikke livstegn, ellers ville hvert nye spørsmål om Macen er ledig, nullstilt klokka
const LETT = /(^|\/ )(hent|svar|klar|klar_reserve|klar_arkiv|klar_signer)$|^spor\b/;
// Det samme gjelder en jobb som stopper nesten med en gang, som når kvoten er brukt opp og det bare spørres om den er tilbake
const KORT = 3 * 60_000, KO = 5 * 60_000;

export function lesJobber(jobber: Jobb[], naa = Date.now()): Deler {
  const gar = jobber.filter((j) => j.status === "in_progress"), ekte = (j: Jobb) => !LETT.test(j.name) && naa - Date.parse(j.started_at ?? "") >= KORT;
  const kort = (j: Jobb) => ({ navn: j.name, vert: vert(j.labels ?? []) });
  return { arbeid: gar.filter(ekte).map(kort), smatt: gar.filter((j) => !ekte(j)).map(kort),
    // en jobb som nettopp er lagt i kø, sier ingenting om maskinen er på
    ko: jobber.filter((j) => j.status === "queued" && (j.labels ?? []).includes("self-hosted") && !(naa - Date.parse(j.created_at ?? "") < KO)).map((j) => vert(j.labels)) };
}

export function sisteLiv(jobber: Jobb[]): string | null {
  const t = jobber.filter((j) => !LETT.test(j.name) && j.conclusion !== "skipped" && j.conclusion !== "cancelled" && !(j.conclusion === "failure" && Date.parse(j.completed_at ?? "") - Date.parse(j.started_at ?? "") < KORT))
    .flatMap((j) => [j.started_at, j.completed_at]).filter((x): x is string => !!x).map(Date.parse);
  return t.length ? new Date(Math.max(...t)).toISOString() : null;
}

export function vurder(t: Ting, alle: Kjoring[], ghFeil: number | undefined, kal: Kalender, startet: string): Dom {
  const egen = alle.find((k) => k.id === t.kjoring), aktive = alle.filter((k) => k.aktiv && k.plattform === t.plattform), liv = egen?.liv ?? null;
  // Er appen i gang, gjelder bare dens egen kjøring. Venter den, gjelder alle: da står den for tur
  const mine = t.i_gang && t.kjoring !== null ? (egen?.aktiv ? [egen] : []) : aktive;
  const min = { arbeid: mine.flatMap((k) => k.arbeid), smatt: mine.flatMap((k) => k.smatt), ko: mine.flatMap((k) => k.ko), feil: ghFeil ?? mine.find((k) => k.feil)?.feil };
  const ut = (kode: string | null, tekst: string | null = null, teller = kode !== null, arbeid = false): Dom => ({ app: t.app, spor: t.spor, arbeid, liv, teller, kode, tekst });
  // PC-en jobber, men småjobb-tjenestene tar ikke det som ligger i kø til dem. Uten dette så det ut som om den bare sto for tur
  const paa = alle.some((k) => k.arbeid.some((a) => a.vert === "pc") || k.smatt.some((a) => a.vert === "pc")), svarer = alle.some((k) => [...k.arbeid, ...k.smatt].some((a) => a.vert === "liten"));
  if (min.ko.includes("liten") && paa && !svarer) return ut("liten", "Småjobb-tjenestene på PC-en svarer ikke. Sett bryteren «liten» til av, og be Tor starte PC-en på nytt, så fortsetter jobben i køen. Ikke avbryt den (README i venneapper).");
  if (min.arbeid.length) return ut(null, null, false, t.i_gang); // det jobbes, med denne eller en annen app
  if (kal === "mote") return ut(null);
  if (t.utfall === "sagt_fra") return ut(null); // tre like feil på rad: stoppet, og det er sagt fra
  if (t.stopp === "av") return ut("av", "Byggingen er skrudd av (oppsett «bygging»).");
  if (t.stopp === "dogn" || t.stopp === "dogn_alle" || t.stopp === "forbruk") return ut(null); // grensen Tor har satt. Lages i morgen av seg selv
  if (min.feil) return ut("github", `GitHub svarer ikke (feil ${min.feil}).`);
  if (min.ko.length) {
    const v = min.ko[0] === "liten" ? "pc" : min.ko[0];
    if (alle.some((k) => k.arbeid.some((a) => a.vert === v))) return ut(null); // maskinen bygger noe annet, og denne står for tur
    // Er det småjobbene som venter, kan PC-en være på selv om de står. Da er «slå på» feil råd
    if (v === "pc" && min.ko.includes("liten")) return ut("pc_liten", "PC-en eller hurtigkassene på den svarer ikke. PC-en må startes på nytt.");
    return v === "mac" ? ut("mac", "MacBooken svarer ikke.") : ut("pc", "PC-en svarer ikke.");
  }
  if (t.utfall === "kvote") return ut("kvote", "Claude-kvoten er brukt opp, eller Claude er nede.");
  if (min.smatt.length || t.i_gang && mine.length) return ut(null); // mellom to steg
  if (t.i_gang) return ut("borte", "Kjøringen ble borte før den var ferdig. Den prøves på nytt av seg selv innen et døgn.");
  if (t.plattform === "ios" && t.hos_apple) return ut("apple", "Utgaven er sendt, men Apple er ikke ferdig med å godkjenne den. Kjeden spør igjen av seg selv.");
  if (t.plattform === "ios" && t.mac && kal === "svarer_ikke") return ut("kalender", "Kalenderen svarer ikke, så MacBooken bygger ikke.");
  if (/^(GitHub|feil)/.test(startet)) return ut("github", `GitHub starter ikke kjeden (${startet}). Er den slått av der?`);
  if (t.utfall === "utenfra") return ut(null); // butikken, GitHub eller nettet er nede. Databasen til vennene sier selv fra når det har vart i en time
  if (t.utfall === "butikk") return ut("butikk", `Ferdig laget, men ${t.plattform === "ios" ? "App Store Connect" : "Google Play"} tok ikke imot den.`);
  if (t.utfall === "feil") return ut("feil", "Siste forsøk ble ikke godkjent av testene eller kontrollen, og det neste kom ikke i gang.");
  if (t.utfall === "utsatt") return ut("mac_opptatt", "MacBooken er på, men tok ikke jobben i tide.");
  return ut("ukjent", "Den er ikke kommet i gang, og årsaken er ukjent.");
}
