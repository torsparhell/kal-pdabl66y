// Er regningen registrert i Fiken fra før? (feiljakt 2026-12-22-ko4-regnskap-7)
// Verken appen eller serveren så etter samme PDF eller samme leverandør og fakturanummer. Her er regelen, uten kall til Fiken eller databasen, så den kan prøves alene
// (tester/dublett_test.ts). index.ts henter kjøpene – både kopien i databasen og Fikens egen liste nå.

export type Kjop = {
  id: number;
  kontakt: number | null;
  leverandor: string | null;
  /** Fakturanummeret slik det står i Fiken */
  nr: string | null;
  /** I kroner */
  belop: number;
  dato: string;
  /** Filnavnene på vedleggene */
  filer: string[];
  /** Innholdet i vedleggene (sha256), når det er kjent */
  sha: string[];
  /** Det er registrert en betaling på kjøpet (også en som ligger til utbetaling) */
  betalt: boolean;
};
export type NyRegning = Pick<Kjop, "kontakt" | "leverandor" | "nr" | "belop" | "filer" | "sha">;

const rensNr = (s: string | null | undefined) => (s ?? "").toLowerCase().replace(/[^a-z0-9æøå]/g, "").replace(/^0+(?=.)/, "");
const rensNavn = (s: string | null | undefined) => (s ?? "").toLowerCase().replace(/[^a-z0-9æøå]+/g, " ").trim();

function sammeLeverandor(a: NyRegning, b: Kjop): boolean {
  if (a.kontakt && b.kontakt && a.kontakt === b.kontakt) return true;
  const n = rensNavn(a.leverandor);
  return n !== "" && n === rensNavn(b.leverandor);
}

/** Står fakturanummeret i filnavnet («Purring-100200.pdf», «900000001_30040_Faktura.pdf»)? Bare tydelige nummer:
 *  minst fire tegn med siffer i, og ikke et årstall – «2026» står i mange filnavn. */
export function navnHarNr(filnavn: string, nr: string | null): boolean {
  const deler = (nr ?? "").toLowerCase().split(/[^a-z0-9æøå]+/).filter(Boolean);
  const samlet = deler.join("");
  if (samlet.length < 4 || !/\d{3}/.test(samlet) || /^(19|20)\d\d$/.test(samlet)) return false;
  return new RegExp(`(?<![a-z0-9æøå])0*${deler.join("[^a-z0-9æøå]*")}(?![a-z0-9æøå])`).test(filnavn.toLowerCase());
}

const likeBelop = (a: number, b: number) => Math.abs(a - b) < 0.005;

/** Kjøpet som alt er registrert for samme regning, ellers null. Betalte kjøp går foran, så meldingen sier det viktigste. */
export function finnDublett(ny: NyRegning, kjop: Kjop[], unntatt: number | null = null): Kjop | null {
  const nr = rensNr(ny.nr);
  const treff = kjop.filter((k) => {
    if (k.id === unntatt) return false;
    const lev = sammeLeverandor(ny, k), belop = likeBelop(ny.belop, k.belop);
    const andre = rensNr(k.nr);
    if (nr && andre && nr !== andre) return false;    // to ulike fakturaer, også når samme vedtak ligger ved begge
    // Samme fil. Et honorarark eller vedtak ligger med vilje på kjøp til flere, så leverandøren må være den samme – eller ukjent på ett
    // av kjøpene, og da må beløpet være likt
    if (ny.sha.some((h) => h && k.sha.includes(h)) && (lev || (belop && !(ny.kontakt && k.kontakt)))) return true;
    if (nr && andre) {
      if (lev) return nr.length >= 4 || belop;      // korte nummer («12») kan gå igjen
      return nr.length >= 5 && belop;               // samme leverandør lagt inn to ganger i Fiken
    }
    // Bare den ene har nummeret i feltet: se etter det i filnavnet til den andre (en purring på samme faktura)
    if (!lev) return false;
    return (!!nr && k.filer.some((f) => navnHarNr(f, ny.nr))) || (!!andre && ny.filer.some((f) => navnHarNr(f, k.nr)));
  });
  return treff.sort((a, b) => Number(b.betalt) - Number(a.betalt) || a.id - b.id)[0] ?? null;
}

const kr = (x: number) => x.toFixed(2).replace(/\B(?=(\d{3})+(?!\d))/g, " ").replace(".", ",") + " kr";
export function dublettTekst(k: Kjop): string {
  const [aar, mnd, dag] = k.dato.split("-").map(Number);
  return `Regningen er allerede registrert i Fiken${k.betalt ? " og betalt eller lagt til utbetaling" : ""}: `
    + `${k.leverandor ?? "kjøp"}${k.nr ? " faktura " + k.nr : ""}, ${kr(k.belop)}, ${dag}.${mnd}.${aar} (kjøp ${k.id}).`;
}
