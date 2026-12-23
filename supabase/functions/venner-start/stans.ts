// Hvorfor et ønske eller en bestilling fra vennene står stille (Tor 23.12.2026): beskjed når det ikke har vært et eneste livstegn
// på én time, med årsaken, og bare én gang per stans. Livstegn: et steg som går, også et langt, og et steg som starter eller blir ferdig. Mange feilede
// runder på rad er derfor ikke stans.
// Rene regler uten nett, så de kan prøves lokalt: node --experimental-strip-types supabase/tester/venner_stans_test.ts
// Tiden telles i databasen (venner_stans_oppdater) fra siste livstegn, og bare når «teller» er sann. Tid da Tor er i møte teller ikke.
export type Ting = { app: string; plattform: "android" | "ios"; spor: string; i_gang: boolean; stopp: string | null; utfall: string | null; neste: string | null; bygg_tid: string | null; hos_apple: boolean; mac: boolean };
export type Kjoring = { feil?: number; finnes: boolean; arbeid: { navn: string; vert: string }[]; ko: string[]; liv?: Liv[] };
export type Liv = { fra: string; til: string; liv: string | null }; // en kjøring, og siste gang et steg i den startet eller ble ferdig
export type Kalender = "ledig" | "mote" | "svarer_ikke";
export type Dom = { app: string; spor: string; arbeid: boolean; liv: string | null; teller: boolean; kode: string | null; tekst: string | null };
export const vert = (merker: string[]) => merker.some((m) => m === "venner-mac" || m === "venner-signer-mac") ? "mac" : "pc";
// Små jobber som bare spør eller melder fra. De er ikke livstegn, ellers ville hvert nye spørsmål om Macen er ledig, nullstilt klokka
const LETT = /(^|\/ )(hent|svar|klar|klar_reserve|klar_arkiv|klar_signer)$|^spor\b/;

export function lesJobber(jobber: { name: string; status: string; labels: string[] }[]): Kjoring {
  return { finnes: true, arbeid: jobber.filter((j) => j.status === "in_progress").map((j) => ({ navn: j.name, vert: vert(j.labels ?? []) })),
    ko: jobber.filter((j) => j.status === "queued" && (j.labels ?? []).includes("self-hosted")).map((j) => vert(j.labels)) };
}

export function sisteLiv(jobber: { name: string; conclusion: string | null; started_at: string | null; completed_at: string | null }[]): string | null {
  const t = jobber.filter((j) => !LETT.test(j.name) && j.conclusion !== "skipped" && j.conclusion !== "cancelled").flatMap((j) => [j.started_at, j.completed_at]).filter((x): x is string => !!x).map(Date.parse);
  return t.length ? new Date(Math.max(...t)).toISOString() : null;
}

export function vurder(t: Ting, alle: Record<string, Kjoring>, kal: Kalender, startet: string, naa = Date.now()): Dom {
  const min = alle[t.plattform], b = t.bygg_tid ? Date.parse(t.bygg_tid) : NaN;
  const liv = (min.liv ?? []).find((k) => Date.parse(k.fra) <= b && b <= Date.parse(k.til))?.liv ?? null; // kjøringen som laget akkurat denne
  const ut = (kode: string | null, tekst: string | null = null, teller = kode !== null, arbeid = false): Dom => ({ app: t.app, spor: t.spor, arbeid, liv, teller, kode, tekst });
  const kl = t.neste && Date.parse(t.neste) > naa ? ` Prøves igjen av seg selv kl. ${new Date(t.neste).toLocaleTimeString("nb-NO", { timeZone: "Europe/Oslo", hour: "2-digit", minute: "2-digit" })}.` : " Prøves igjen av seg selv.";
  if (min.arbeid.length) return ut(null, null, false, t.i_gang && min.arbeid.some((a) => !LETT.test(a.navn))); // det jobbes, med denne eller en annen app
  if (kal === "mote") return ut(null);
  if (t.stopp === "av") return ut("av", "Byggingen er skrudd av (oppsett «bygging»).");
  if (t.stopp === "dogn" || t.stopp === "dogn_alle" || t.stopp === "forbruk") return ut("dagen", "Kvoten for i dag er brukt opp. Den lages i morgen av seg selv.");
  if (min.feil) return ut("github", `GitHub svarer ikke (feil ${min.feil}).`);
  if (min.ko.length) {
    const v = min.ko[0];
    if (Object.values(alle).some((k) => k.arbeid.some((a) => a.vert === v))) return ut(null); // maskinen bygger noe annet, og denne står for tur
    return v === "mac" ? ut("mac", "MacBooken svarer ikke. Den er av, sover, eller har for lite strøm, minne eller plass.") : ut("pc", "PC-en svarer ikke. Den er av eller sover, eller byggetjenesten er stoppet.");
  }
  if (t.i_gang) return ut("borte", "Kjøringen ble borte før den var ferdig. Den prøves på nytt av seg selv innen et døgn.");
  if (t.utfall === "kvote") return ut("kvote", "Claude-kvoten er brukt opp, eller Claude er nede." + kl);
  if (t.plattform === "ios" && t.hos_apple) return ut("apple", "Utgaven er sendt, men Apple er ikke ferdig med å godkjenne den. Kjeden spør igjen av seg selv.");
  if (t.plattform === "ios" && t.mac && kal === "svarer_ikke") return ut("kalender", "Kalenderen svarer ikke, så MacBooken bygger ikke.");
  if (/^(GitHub|feil)/.test(startet)) return ut("github", `GitHub starter ikke kjeden (${startet}). Er den slått av der?`);
  if (t.utfall === "butikk") return ut("butikk", `Ferdig laget, men ${t.plattform === "ios" ? "App Store Connect" : "Google Play"} tok ikke imot den. Finnes appen der?` + kl);
  if (t.utfall === "sagt_fra") return ut(null); // brukte opp forsøkene, og Tor fikk vite det med en gang
  if (t.utfall === "feil") return ut("feil", "Siste forsøk ble ikke godkjent av testene eller kontrollen." + kl);
  if (t.utfall === "utsatt") return ut("mac", "MacBooken ble ikke ledig." + kl);
  return ut("ukjent", "Den er ikke kommet i gang, og årsaken er ukjent.");
}
