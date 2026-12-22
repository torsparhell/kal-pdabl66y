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
export type NyRegning = Pick<Kjop, "kontakt" | "leverandor" | "nr" | "belop" | "filer" | "sha"> & { dato?: string };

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
const sifre = (s: string) => s.replace(/\D/g, "");
/** Samme fakturanummer, også når det er skrevet med ord eller bokstaver foran i den ene kilden («Faktura 600755», «F-600755» og
 *  «600755»): da er sifrene de samme, og minst fem (sluttkontroll 22.12.2026) */
const sammeNr = (a: string, b: string) => a === b || (sifre(a).length >= 5 && sifre(a).replace(/^0+/, "") === sifre(b).replace(/^0+/, ""));
/** Dager mellom to datoer (ÅÅÅÅ-MM-DD), eller null når en av dem mangler */
function dagerMellom(a: string | undefined, b: string | undefined): number | null {
  const x = Date.parse((a ?? "").slice(0, 10) + "T12:00:00Z"), y = Date.parse((b ?? "").slice(0, 10) + "T12:00:00Z");
  return isFinite(x) && isFinite(y) ? Math.abs(x - y) / 86400000 : null;
}

/** Kjøpet som alt er registrert for samme regning, ellers null. Betalte kjøp går foran, så meldingen sier det viktigste. */
export function finnDublett(ny: NyRegning, kjop: Kjop[], unntatt: number | null = null): Kjop | null {
  const nr = rensNr(ny.nr);
  const treff = kjop.filter((k) => {
    if (k.id === unntatt) return false;
    const lev = sammeLeverandor(ny, k), belop = likeBelop(ny.belop, k.belop);
    const andre = rensNr(k.nr);
    // En kreditnota er ikke regningen den krediterer, selv om nummeret eller filnavnet viser til den (sluttkontroll 22.12.2026)
    if (ny.belop * k.belop < 0) return false;
    const likeNr = !!nr && !!andre && sammeNr(nr, andre);
    if (nr && andre && !likeNr) return false;    // to ulike fakturaer, også når samme vedtak ligger ved begge
    const dager = dagerMellom(ny.dato, k.dato);
    // Samme bilag hver måned til samme mottaker (fast godtgjørelse etter ett vedtak, samme avtale-PDF): filen alene er ikke samme
    // regning når det er minst 25 dager mellom datoene og ingen av dem har samme fakturanummer (sluttkontroll 22.12.2026)
    const fastBilag = !likeNr && dager !== null && dager >= 25;
    // Samme fil. Et honorarark eller vedtak ligger med vilje på kjøp til flere, så leverandøren må være den samme – eller ukjent på ett
    // av kjøpene, og da må beløpet være likt
    if (!fastBilag && ny.sha.some((h) => h && k.sha.includes(h)) && (lev || (belop && !(ny.kontakt && k.kontakt)))) return true;
    if (likeNr) {
      if (lev) return nr.length >= 4 || belop;      // korte nummer («12») kan gå igjen
      return nr.length >= 5 && belop;               // samme leverandør lagt inn to ganger i Fiken
    }
    // Forsøket som ikke svarte: kjøpet ble laget i Fiken, men bilaget kom aldri med. Samme leverandør, beløp og dato, ingen av dem med
    // fakturanummer, og kjøpet i Fiken står uten bilag – da er det samme regning, ikke en ny (sluttkontroll 22.12.2026)
    if (!nr && !andre && belop && dager === 0 && !!ny.kontakt && ny.kontakt === k.kontakt && k.filer.length === 0 && k.sha.length === 0) return true;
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
