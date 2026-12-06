// Analyse av en funnet e-post (Regnskap 0.11, Tor 5.12.2026):
// «Du påstår denne har samme sum, 580 kr, men det stemmer jo ikke. Finn en bedre, mer pålitelig måte å finne bilag på.
//  Og ha med kontekst, som at dette er en strømregning for et feriehjem som så er videresendt til kasserer i den komiteen.»
//
// Gmail-søket er bare en grovsortering (det treffer f.eks. «580,19 kWh» når vi leter etter 580,00).
// Her leser vi selv beløpene i emne, tekst og PDF-vedlegg og sjekker dem nøyaktig:
//  • Har dokumentet et hovedbeløp («Å betale», «Fakturabeløp», «Beløp kr.» …), må DET være likt banklinja.
//  • Ellers må beløpet stå som et helt beløp et sted (ikke som del av et annet tall eller en dato).
// I tillegg lages én linje kontekst: hva slags bilag, fra hvem, for hvilken periode, hvem det gjelder og hvem det er videresendt til.

/** Alle beløp i teksten, i øre. Tusenskille med mellomrom/punktum, desimal med komma/punktum, «580,-», «kr 580». */
export function belopIListe(tekst: string): number[] {
  const t = tekst.replace(/[\u00a0\u202f]/g, " ");
  const ut: number[] = [];
  const desimal = /(?<![\d.,])(\d{1,3}(?:[ .]\d{3})+|\d+)[,.](\d{2})(?![\d])(?![.,]\d)/g;
  for (const m of t.matchAll(desimal)) ut.push(Number(m[1].replace(/[ .]/g, "")) * 100 + Number(m[2]));
  for (const m of t.matchAll(/(?<![\d.,])(\d{1,3}(?:[ .]\d{3})+|\d+),-/g)) ut.push(Number(m[1].replace(/[ .]/g, "")) * 100);
  for (const m of t.matchAll(/\b(?:kr|nok)\.?\s*(\d{1,3}(?:[ .]\d{3})+|\d+)(?![\d,.])/gi)) ut.push(Number(m[1].replace(/[ .]/g, "")) * 100);
  return ut;
}

/** Hovedbeløpet i en faktura/kvittering (det som skal betales), i øre. Tom liste når vi ikke finner noe sikkert. */
export function hovedbelop(tekst: string): number[] {
  const t = tekst.replace(/[\u00a0\u202f]/g, " ");
  const ord = /(å\s*betale|beløp\s*å\s*betale|sum\s*å\s*betale|fakturabeløp|totalbeløp|totalt?\s*(?:inkl\.?\s*mva)?|sum\s*inkl\.?\s*mva|beløp|amount\s*due|total)\s*[:]?\s*(?:kr\.?|nok)?\s*[:]?\s*((?:\d{1,3}(?:[ .]\d{3})+|\d+)[,.]\d{2})(?![\d])/gi;
  const ut: number[] = [];
  for (const m of t.matchAll(ord)) ut.push(...belopIListe(m[2]));
  return [...new Set(ut)].filter((b) => b > 0);
}

export const kroner = (ore: number) => {
  const h = Math.trunc(ore / 100), o = String(ore % 100).padStart(2, "0");
  return `${String(h).replace(/\B(?=(\d{3})+(?!\d))/g, " ")},${o} kr`;
};

export type Kjent = { monster: string; hvem: string | null; gjelder: string | null };

export type Analyse = {
  treff: boolean;          // beløpet stemmer (sjekket av oss, ikke Gmail)
  sjekket: boolean;        // vi fant beløp å sjekke mot
  hoved: number | null;    // dokumentets hovedbeløp i kroner (når det er et annet enn banklinja)
  kontekst: string | null;
};

export function analyser(inn: {
  mal: number; emne: string; tekst: string; vedleggTekst: string[];
  fra: string; fraNavn: string; til: { navn: string; adresse: string }[]; kjente: Kjent[];
}): Analyse {
  const mal = Math.round(Math.abs(inn.mal) * 100);
  const alt = [inn.emne, inn.tekst, ...inn.vedleggTekst].join("\n");
  const hoved = hovedbelop(alt);
  const alle = belopIListe(alt);
  const treff = hoved.length ? hoved.includes(mal) : alle.includes(mal);
  const sjekket = hoved.length > 0 || alle.length > 0;
  // Hovedbeløpet vi viser når det ikke stemmer: det største «Å betale»-aktige beløpet (totalen)
  const annet = !treff && hoved.length ? Math.max(...hoved) / 100 : null;
  return { treff, sjekket, hoved: annet, kontekst: kontekst(inn, alt, treff ? mal : (hoved.length ? Math.max(...hoved) : null)) };
}

function kontekst(inn: Parameters<typeof analyser>[0], alt: string, belop: number | null): string | null {
  const deler: string[] = [];
  const videresendt = /^(fwd?|vs|videresendt)\s*:/i.test(inn.emne) || /-{5,}\s*(forwarded message|videresendt melding)/i.test(inn.tekst);
  // Opprinnelig avsender i en videresendt e-post («From: Fiken <…>» / «Fra: …»)
  const opprinnelig = videresendt ? inn.tekst.match(/(?:^|\n|\s)(?:From|Fra):\s*\*?([^<\n*]+?)\s*</)?.[1]?.trim() : null;
  const emne = inn.emne.replace(/^((fwd?|vs|sv|re|videresendt)\s*:\s*)+/i, "").trim();

  // Utsteder: EHF-varsel fra Fiken («Mottatt EHF-faktura fra X»), ellers «Fra X» i teksten, ellers avsender
  const ehf = emne.match(/EHF-faktura fra (.+)$/i)?.[1]?.trim();
  const utsteder = ehf ?? inn.tekst.match(/\bFra\s*\n[>\s*]*([^\n>*]{2,60})/)?.[1]?.trim() ??
    (opprinnelig && !/fiken/i.test(opprinnelig) ? opprinnelig : null) ?? (videresendt ? null : inn.fraNavn || inn.fra);

  let type = "Bilag";
  if (/\bkWh\b|nettleie|energiledd|strømavtale|spotpris|kraftpris/i.test(alt)) type = "Strømregning";
  else if (/kommunale avgifter|eiendomsskatt|renovasjon|feiing|vann og avløp/i.test(alt)) type = "Kommunale avgifter";
  else if (/forsikring/i.test(emne)) type = "Forsikring";
  else if (/kvittering|receipt|ordrebekreftelse/i.test(alt)) type = "Kvittering";
  else if (/reiseregning/i.test(alt)) type = "Reiseregning";
  else if (/utlegg|refusjon/i.test(alt)) type = "Utlegg";
  else if (/faktura|invoice|EHF/i.test(alt)) type = ehf ? "EHF-faktura" : "Faktura";

  // Hvem det er sendt til / gjelder (kjente adresser i public.regnskap_kjente_adresser)
  const sok = (s: string) => inn.kjente.find((k) => s.toLowerCase().includes(k.monster.toLowerCase()));
  let gjelder: string | null = null, hvem: string | null = null;
  for (const t of inn.til) {
    const k = sok(t.adresse) ?? sok(t.navn);
    if (k) { gjelder ??= k.gjelder; hvem ??= k.hvem; }
  }
  if (!gjelder) for (const k of inn.kjente) if (k.gjelder && new RegExp(`\\b${k.monster.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}\\b`, "i").test(alt)) { gjelder = k.gjelder; break; }

  let forste = type + (utsteder ? ` fra ${utsteder}` : "");
  if (gjelder) forste += ` for ${gjelder}`;
  const periode = alt.match(/(\d{2}\.\d{2}\.\d{4})\s*(?:-|–|til)?\s*(\d{2}\.\d{2}\.\d{4})/);
  if (periode && type === "Strømregning") forste += `, ${periode[1]}–${periode[2]}`;
  if (belop) forste += `, ${kroner(belop)}`;
  deler.push(forste);

  const fraKasserer = /^kasserer@/i.test(inn.fra);
  if (videresendt && fraKasserer) {
    const mottaker = hvem ?? inn.til.map((t) => t.navn || t.adresse).filter(Boolean).join(", ");
    if (mottaker) deler.push(`videresendt av deg til ${mottaker}`);
  } else if (videresendt) {
    deler.push(`videresendt av ${inn.fraNavn || inn.fra}`);
  } else if (ehf) {
    deler.push("ligger i EHF-oversikten i Fiken");
  }
  return deler.join(" · ") || null;
}

// ── 0.19 (Tor 6.12.2026): utlegg betalt i utenlandsk valuta, og flere vedlegg som til sammen er banklinja ──
// «Er det ingen av mailene fra han eller chat hvor vedleggene til sammen blir denne summen?» – Henning Heranger −2 053,37
// (10.9) var fem Brevo-fakturaer i euro i én e-post (182,01 €). Hver for seg ligner ingen på banklinja.
// Her leser vi totalen i HVERT vedlegg (med valuta), legger dem sammen og sjekker summen:
//  • i kroner: summen må være lik banklinja
//  • i annen valuta: summen × Norges Banks kurs på betalingsdagen må ligge innen 4 % av banklinja
//    (kortselskap og banker legger på et påslag på 1–3 %, så kursen blir aldri helt lik).

export type Valuta = "NOK" | "EUR" | "USD" | "SEK" | "DKK" | "GBP";
export type DokTotal = { ore: number; valuta: Valuta };

const VALUTATEGN: [RegExp, Valuta][] = [
  [/€|\bEUR\b|\beuro?\b/i, "EUR"], [/US\$|\bUSD\b|\$/, "USD"], [/£|\bGBP\b/, "GBP"],
  [/\bSEK\b/, "SEK"], [/\bDKK\b/, "DKK"],
];

/** Valuta som står rett ved et beløp (ca. 12 tegn før eller etter), ellers dokumentets valuta. */
function valutaVed(t: string, start: number, slutt: number, dokument: Valuta): Valuta {
  const rundt = t.slice(Math.max(0, start - 12), Math.min(t.length, slutt + 12));
  if (/\b(kr|nok)\b|,-/i.test(rundt)) return "NOK";
  for (const [re, v] of VALUTATEGN) if (re.test(rundt)) return v;
  return dokument;
}

/** Valutaen et dokument mest sannsynlig er i (flest valutatreff vinner, kroner når ingenting annet står). */
export function dokumentValuta(tekst: string): Valuta {
  const tell = new Map<Valuta, number>();
  tell.set("NOK", (tekst.match(/\b(kr|nok)\b/gi) ?? []).length);
  for (const [re, v] of VALUTATEGN) tell.set(v, (tekst.match(new RegExp(re.source, "gi")) ?? []).length);
  let best: Valuta = "NOK", n = 0;
  for (const [v, k] of tell) if (k > n) { best = v; n = k; }
  return best;
}

/** Totalen i ett dokument (det som er betalt/skal betales), med valuta. null når vi ikke finner en sikker total. */
export function dokumentTotal(tekst: string): DokTotal | null {
  const t = tekst.replace(/[\u00a0\u202f]/g, " ");
  const dok = dokumentValuta(t);
  const ord = /(å\s*betale|beløp\s*å\s*betale|sum\s*å\s*betale|fakturabeløp|totalbeløp|totalt?|sum\s*inkl\.?\s*mva|invoice\s*amount|amount\s*paid|grand\s*total|beløp)\s*:?\s*(?:\((?:eur|usd|nok|sek|dkk|gbp)\))?\s*(?:kr\.?|nok|eur|usd|sek|dkk|gbp|€|\$|£)?\s*((?:\d{1,3}(?:[ .,]\d{3})+|\d+)[,.]\d{2})(?!\d)\s*(?:kr|nok|eur|usd|sek|dkk|gbp|€|\$|£)?/gi;
  const funn: DokTotal[] = [];
  for (const m of t.matchAll(ord)) {
    const ore = belopTilOre(m[2]);
    if (ore > 0) funn.push({ ore, valuta: valutaVed(t, m.index!, m.index! + m[0].length, dok) });
  }
  if (!funn.length) return null;
  // Største totalen (forbi «Sub Total» og mva) i den valutaen som er mest brukt i dokumentet
  const iDok = funn.filter((f) => f.valuta === dok);
  const kandidater = iDok.length ? iDok : funn;
  return kandidater.reduce((a, b) => (b.ore > a.ore ? b : a));
}

/** «1 234,56», «1,234.56», «47.50» → øre */
function belopTilOre(s: string): number {
  const m = s.match(/^(.*)[,.](\d{2})$/);
  if (!m) return 0;
  return Number(m[1].replace(/[ .,]/g, "")) * 100 + Number(m[2]);
}

export type Samlet = { treff: boolean; forklaring: string; antall: number } | null;

/**
 * Flere vedlegg i samme e-post som til sammen er banklinja (i kroner eller omregnet fra annen valuta).
 * kurs(valuta) gir Norges Banks kurs (kroner per enhet) på betalingsdagen, eller null.
 */
export async function samletSum(malKr: number, vedleggTekst: string[], kurs: (v: Valuta) => Promise<number | null>): Promise<Samlet> {
  const mal = Math.round(Math.abs(malKr) * 100);
  const totaler = vedleggTekst.map(dokumentTotal).filter((d): d is DokTotal => !!d);
  if (!totaler.length) return null;
  const valutaer = new Set(totaler.map((d) => d.valuta));
  if (valutaer.size !== 1) return null;
  const valuta = totaler[0].valuta;
  const sum = totaler.reduce((s, d) => s + d.ore, 0);
  const n = totaler.length;
  const flere = n > 1 ? `Summen av ${n} vedlegg` : "Vedlegget";
  if (valuta === "NOK") {
    if (n < 2 || sum !== mal) return null;   // ett vedlegg i kroner sjekkes allerede av analyser()
    return { treff: true, antall: n, forklaring: `${flere} er ${kroner(sum)} – samme som banklinja` };
  }
  const nb = await kurs(valuta);
  const brukt = mal / sum;                    // kursen banken faktisk brukte
  const iValuta = valutaTekst(sum, valuta);
  if (nb) {
    const avvik = brukt / nb - 1;
    const treff = Math.abs(avvik) <= 0.04;
    const pst = `${avvik >= 0 ? "+" : "−"}${Math.abs(avvik * 100).toFixed(1).replace(".", ",")} %`;
    return {
      treff, antall: n,
      forklaring: treff
        ? `${flere} er ${iValuta} ≈ ${kroner(mal)} (kurs ${desimal(brukt, 4)}; Norges Bank ${desimal(nb, 4)}, ${pst})`
        : `${flere} er ${iValuta} – med Norges Banks kurs ${desimal(nb, 4)} blir det ${kroner(Math.round(sum * nb))}, ikke ${kroner(mal)}`,
    };
  }
  // Uten Norges Bank: godta bare når kursen er innenfor et rimelig spenn for valutaen
  const spenn: Record<Exclude<Valuta, "NOK">, [number, number]> = { EUR: [10, 13.5], USD: [8.5, 12.5], GBP: [11.5, 15.5], SEK: [0.85, 1.15], DKK: [1.35, 1.8] };
  const [lav, hoy] = spenn[valuta];
  const treff = brukt >= lav && brukt <= hoy;
  return { treff, antall: n, forklaring: `${flere} er ${iValuta} – banklinja gir kurs ${desimal(brukt, 4)} (fikk ikke hentet Norges Banks kurs)` };
}

const desimal = (x: number, d: number) => x.toFixed(d).replace(".", ",");
export function valutaTekst(ore: number, v: Valuta): string {
  const tall = kroner(ore).replace(/ kr$/, "");
  return v === "EUR" ? `${tall} €` : v === "USD" ? `${tall} $` : v === "GBP" ? `${tall} £` : `${tall} ${v}`;
}

/** Norges Banks midtkurs (kroner per enhet) siste bankdag til og med dato. */
export async function norgesBankKurs(valuta: Valuta, dato: string): Promise<number | null> {
  if (valuta === "NOK") return 1;
  try {
    const slutt = new Date(dato + "T12:00:00Z"), start = new Date(slutt.getTime() - 10 * 864e5);
    const d = (x: Date) => x.toISOString().slice(0, 10);
    const r = await fetch(`https://data.norges-bank.no/api/data/EXR/B.${valuta}.NOK.SP?format=sdmx-json&startPeriod=${d(start)}&endPeriod=${d(slutt)}&locale=no`);
    if (!r.ok) return null;
    const j = await r.json();
    const serie = Object.values(j?.data?.dataSets?.[0]?.series ?? {})[0] as { observations?: Record<string, string[]> } | undefined;
    const obs = Object.entries(serie?.observations ?? {}).sort((a, b) => Number(a[0]) - Number(b[0]));
    const siste = obs.at(-1)?.[1]?.[0];
    const mult = Number(j?.data?.structure?.attributes?.series?.find((a: { id: string }) => a.id === "UNIT_MULT")?.values?.[0]?.id ?? 0);
    const k = siste ? Number(siste) / 10 ** mult : NaN;   // SEK/DKK oppgis per 100
    return isFinite(k) && k > 0 ? k : null;
  } catch { return null; }
}
