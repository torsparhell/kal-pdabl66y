// Regnestykkene til hjem-ute, uten nett: hvilken dag de tar toget, avgangene og strømprisen time for time.
export type Reise = {
  fra: string; til: string;
  /** Minutter hjemmefra til stasjonen, og fra stasjonen til møtet */
  gaa: number; fram: number;
  /** Hvilke avtaler som betyr tog. Ligger i hjem_server (id «reise»), aldri i koden. */
  regler: { hvem: string; kalender: string; ord?: string; ikke?: string }[];
};
export type Avtale = { tittel: string | null; kalender_navn: string | null; start_tekst: string | null; slettet?: string | null };
export type Togdag = { dato: string; hvem: string; hva: string; /** Når avtalen starter. Mangler for heldagsavtaler. */ start?: number };
export type Avgang = { avgang: number; planlagt: number; framme: number; linje?: string; innstilt?: boolean };

const T = 3600000;
export const osloDato = (ms: number) => new Date(ms).toLocaleDateString("sv-SE", { timeZone: "Europe/Oslo" });
const osloTime = (ms: number) => Number(new Date(ms).toLocaleString("en-GB", { timeZone: "Europe/Oslo", hour: "2-digit", hour12: false }));

/** Den første togdagen i dag eller i morgen. I dag teller til avtalen har startet, eller til kl. 10 når den varer hele dagen. */
export function togdag(l: Avtale[], r: Reise, naa: number): Togdag | null {
  const dager = [osloDato(naa), osloDato(naa + 24 * T)];
  const ut = l.flatMap((a): Togdag[] => {
    if (a.slettet || !a.start_tekst || !a.tittel) return [];
    const regel = r.regler.find((x) => x.kalender === a.kalender_navn && (!x.ord || new RegExp(x.ord, "i").test(a.tittel!)) && !(x.ikke && new RegExp(x.ikke, "i").test(a.tittel!)));
    if (!regel) return [];
    const helDag = a.start_tekst.length <= 10, start = helDag ? undefined : Date.parse(a.start_tekst), dato = helDag ? a.start_tekst : osloDato(start!);
    if (!dager.includes(dato)) return [];
    if (dato === dager[0] && (start === undefined ? osloTime(naa) >= 10 : start <= naa)) return [];
    // En avtale om kvelden er ikke en dag på kontoret
    if (start !== undefined && (osloTime(start) < 6 || osloTime(start) >= 17)) return [];
    return [{ dato, hvem: regel.hvem, hva: a.tittel, ...(start === undefined ? {} : { start }) }];
  });
  return ut.sort((a, b) => a.dato.localeCompare(b.dato) || (a.start ?? Infinity) - (b.start ?? Infinity))[0] ?? null;
}

// deno-lint-ignore no-explicit-any
export function avganger(d: any): Avgang[] {
  // deno-lint-ignore no-explicit-any
  return (Array.isArray(d?.data?.trip?.tripPatterns) ? d.data.trip.tripPatterns : []).flatMap((p: any): Avgang[] => {
    const tog = (p.legs ?? []).find((x: { mode?: string }) => x.mode === "rail");
    if (!tog) return [];
    const avgang = Date.parse(tog.expectedStartTime), planlagt = Date.parse(tog.aimedStartTime), framme = Date.parse(p.expectedEndTime);
    if (!Number.isFinite(avgang) || !Number.isFinite(planlagt) || !Number.isFinite(framme)) return [];
    return [{ avgang, planlagt, framme, ...(tog.line?.publicCode ? { linje: String(tog.line.publicCode) } : {}), ...(tog.fromEstimatedCall?.cancellation ? { innstilt: true } : {}) }];
  }).sort((a: Avgang, b: Avgang) => a.avgang - b.avgang);
}

/** Øre per kWh med moms, snitt per time. Kilden kan ha kvarter. */
export function priser(l: { NOK_per_kWh: number; time_start: string }[]): { tid: number; ore: number }[] {
  const timer = new Map<number, number[]>();
  for (const x of l) {
    const t = Math.floor(Date.parse(x.time_start) / T) * T;
    if (Number.isFinite(t) && Number.isFinite(x.NOK_per_kWh)) timer.set(t, [...(timer.get(t) ?? []), x.NOK_per_kWh]);
  }
  return [...timer].sort((a, b) => a[0] - b[0]).map(([tid, v]) => ({ tid, ore: Math.round((v.reduce((a, b) => a + b, 0) / v.length) * 125 * 10) / 10 }));
}
