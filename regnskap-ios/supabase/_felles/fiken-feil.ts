// Fikens feilsvar som kort norsk tekst (gjennomgang 21.12.2026, gk-regnskap-3-21). Før gikk Fikens egne, ofte engelske
// meldinger ordrett til appen («Fiken svarte 400: Validation failed …»). Teksten begynner fortsatt med «Fiken svarte NNN»,
// fordi appen og mottak/faktura skiller avvist (4xx) fra uvisst (5xx) på det. Den rå meldingen logges i Edge-loggen.
// Samme funksjon står i ../index.ts (regnskap-funksjonen kan ikke importere herfra – den legges ut fra en annen mappe).

/** Kjente meldinger fra Fiken, oversatt. Mønsteret testes mot Fikens tekst. */
const KJENTE: [RegExp, string][] = [
  [/email-address for the recipient is required/i, "kunden har ingen e-postadresse i Fiken"],
  [/already (been )?(settled|paid)/i, "den er alt betalt"],
  [/\bnot found\b|\bdoes not exist\b/i, "fant den ikke i Fiken"],
  [/account.*(locked|closed)|period.*(locked|closed)|låst/i, "perioden eller kontoen er låst i Fiken"],
  [/duplicate|already exists/i, "den finnes alt i Fiken"],
  [/invalid.*date|date.*invalid/i, "datoen ble ikke godtatt"],
  [/invalid.*account|account.*invalid/i, "kontoen ble ikke godtatt"],
  // Hele ord: «vat» står også inne i «private» og «activate» (feiljakt 2026-12-22-fe-regnskap-09)
  [/\b(vat|mva)\b/i, "mva-koden ble ikke godtatt"],
  [/file.*(type|format)|unsupported media/i, "Fiken godtar ikke filtypen"],
  [/too large/i, "fila er for stor for Fiken"],
];

/** Hva statuskoden betyr, på norsk */
function statusTekst(status: number): string {
  if (status === 400 || status === 422) return "Fiken avviste forespørselen";
  if (status === 401 || status === 403) return "Fiken godtok ikke innloggingen";
  if (status === 404) return "fant ikke det i Fiken";
  if (status === 409) return "Fiken sier det alt er gjort";
  if (status === 429) return "Fiken ba oss vente litt";
  if (status >= 500) return "Fiken hadde en feil på sin side – sjekk i Fiken om det ble gjort";
  return "Fiken avviste forespørselen";
}

/** «Fiken svarte 400 – Fiken avviste forespørselen: kunden har ingen e-postadresse i Fiken» */
export function fikenFeiltekst(status: number, ra: string, sted = "regnskap"): string {
  let melding = ra;
  try {
    const j = JSON.parse(ra);
    melding = j.error_description ?? j.message ?? j.errors?.map?.((e: { message?: string }) => e.message ?? e).join("; ") ?? ra;
  } catch { /* ikke JSON */ }
  if (/^\s*</.test(String(melding))) melding = "";   // HTML-side
  console.error(`[${sted}] Fiken ${status}: ${String(melding).slice(0, 500)}`);
  const kjent = KJENTE.find(([m]) => m.test(String(melding)))?.[1];
  // Ingen kjent oversettelse: vis Fikens egen melding kort i parentes, så forklaringen ikke bare er en gjetning
  let egen = "";
  if (!kjent) {
    const m = String(melding ?? "").replace(/\s+/g, " ").trim();
    egen = m.length <= 120 ? m : m.slice(0, 120).replace(/\s+\S*$/, "");
  }
  return `Fiken svarte ${status} – ${statusTekst(status)}${kjent ? ": " + kjent : ""}${egen ? ` (Fiken: «${egen}»)` : ""}.`;
}
