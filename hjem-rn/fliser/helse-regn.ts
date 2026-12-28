// Regnestykkene til helseflisene. Ren kode uten skjerm, så alt kan prøves for seg.
// Råtallene kommer fra Apple Helse på denne iPaden og blir der. Ingenting her lagres eller sendes.

export type Fase = 'dyp' | 'kjerne' | 'rem' | 'ukjent' | 'vaaken';
export type Sovnbit = { fra: number; til: number; fase: Fase; kilde?: string };
export type Ringdag = { energi?: number; energiMaal?: number; trening?: number; treningMaal?: number; staa?: number; staaMaal?: number };
export type DagNokkel = 'skritt' | 'hvilepuls' | 'hrv' | 'energi' | 'trening' | 'distanse' | 'kondisjon' | 'applePoeng';
/** Det broen leverer i kilden «helse». Dager er ÅÅÅÅ-MM-DD etter iPadens klokke. */
export type Helse = {
  tilstand: 'av' | 'paa' | 'finnesIkke';
  dag: Partial<Record<DagNokkel, Record<string, number>>>;
  /** [tid, kilo], eldste først */
  vekt?: [number, number][];
  sovn?: Sovnbit[];
  ringer?: Record<string, Ringdag>;
  /** Eget vektmål. Ligger bare på iPaden, ikke sammen med valgene til flisa. */
  vektMaal?: number;
};

/** Typene broen skal lese, med navn, så lista kan endres over nett. Finnes ikke navnet på iPaden, hopper broen over det. */
export type Helsetype = { nokkel: string; hk: string; slag: 'sum' | 'snitt' | 'siste' | 'prover' | 'sovn' | 'ringer'; enhet?: string; gang?: number; dager: number };
export const HELSETYPER: Helsetype[] = [
  { nokkel: 'skritt', hk: 'HKQuantityTypeIdentifierStepCount', slag: 'sum', enhet: 'count', dager: 120 },
  { nokkel: 'distanse', hk: 'HKQuantityTypeIdentifierDistanceWalkingRunning', slag: 'sum', enhet: 'km', dager: 120 },
  { nokkel: 'energi', hk: 'HKQuantityTypeIdentifierActiveEnergyBurned', slag: 'sum', enhet: 'kcal', dager: 120 },
  { nokkel: 'trening', hk: 'HKQuantityTypeIdentifierAppleExerciseTime', slag: 'sum', enhet: 'min', dager: 120 },
  { nokkel: 'hvilepuls', hk: 'HKQuantityTypeIdentifierRestingHeartRate', slag: 'snitt', enhet: 'count/min', dager: 120 },
  { nokkel: 'hrv', hk: 'HKQuantityTypeIdentifierHeartRateVariabilitySDNN', slag: 'snitt', enhet: 'ms', dager: 120 },
  { nokkel: 'kondisjon', hk: 'HKQuantityTypeIdentifierVO2Max', slag: 'siste', enhet: 'ml/kg*min', dager: 365 },
  { nokkel: 'vekt', hk: 'HKQuantityTypeIdentifierBodyMass', slag: 'prover', enhet: 'kg', dager: 3650 },
  { nokkel: 'sovn', hk: 'HKCategoryTypeIdentifierSleepAnalysis', slag: 'sovn', dager: 45 },
  { nokkel: 'ringer', hk: 'HKActivitySummaryTypeIdentifier', slag: 'ringer', dager: 45 },
];

// ---------- Tall og dager ----------
const MIN = 60000, TIME = 3600000, DAG = 86400000, NB = '\u00a0';
const to = (n: number) => String(n).padStart(2, '0');
export const dagAv = (ms: number) => { const d = new Date(ms); return `${d.getFullYear()}-${to(d.getMonth() + 1)}-${to(d.getDate())}`; };
export const dagMinus = (iso: string, n: number) => { const [a, m, d] = iso.split('-').map(Number); return dagAv(new Date(a, m - 1, d - n, 12).getTime()); };
export const sisteDager = (na: number, n: number) => Array.from({ length: n }, (_, i) => dagMinus(dagAv(na), n - 1 - i));
/** «8 412» og «82,4» */
export function nb(v: number, des = 0) {
  const [h, d] = Math.abs(v).toFixed(des).split('.'), t = h.replace(/\B(?=(\d{3})+$)/g, NB);
  return (v < 0 && Number(v.toFixed(des)) !== 0 ? '−' : '') + t + (d ? ',' + d : '');
}
/** «6 t 40 min» */
export function tt(min: number) { const m = Math.round(min), t = Math.floor(m / 60); return t ? (m % 60 ? `${t}${NB}t ${m % 60}${NB}min` : `${t}${NB}t`) : `${m}${NB}min`; }
export const median = (l: number[]) => { const s = [...l].sort((a, b) => a - b), n = s.length; return n ? (n % 2 ? s[(n - 1) / 2] : (s[n / 2 - 1] + s[n / 2]) / 2) : NaN; };
export const snitt = (l: number[]) => l.reduce((a, b) => a + b, 0) / l.length;

// ---------- Hva som er vanlig for deg ----------
export type Vanlig = { midt: number; fra: number; til: number; dager: number };
/** Midten av de siste fire ukene før dagen, og hvor mye den pleier å variere. Trenger minst sju målte dager. */
export function vanlig(verdier: number[], minst: number): Vanlig | undefined {
  if (verdier.length < 7) return undefined;
  const m = median(verdier), v = Math.max(minst, median(verdier.map((x) => Math.abs(x - m))) * 1.5);
  return { midt: m, fra: m - v, til: m + v, dager: verdier.length };
}
export const foer = (rad: Record<string, number> | undefined, iso: string, dager = 28) => { const fra = dagMinus(iso, dager); return Object.entries(rad ?? {}).filter(([d, v]) => d >= fra && d < iso && Number.isFinite(v)).map(([, v]) => v); };
export const mot = (v: number, u?: Vanlig): -1 | 0 | 1 | undefined => (u ? (v < u.fra ? -1 : v > u.til ? 1 : 0) : undefined);
export const MOT = { [-1]: 'Lavere enn du pleier', 0: 'Som vanlig for deg', 1: 'Høyere enn du pleier' };
/** Siste målte dag, høyst `dager` gammel */
export function siste(rad: Record<string, number> | undefined, na: number, dager = 3) {
  const fra = dagMinus(dagAv(na), dager), d = Object.keys(rad ?? {}).filter((x) => x >= fra && x <= dagAv(na)).sort().pop();
  return d ? { dato: d, v: rad![d] } : undefined;
}

// ---------- Søvn ----------
export type Natt = { dato: string; fra: number; til: number; sover: number; dyp: number; kjerne: number; rem: number; faser: boolean; vaaken: number; oppvaak: number; biter: Sovnbit[]; lurer: { fra: number; til: number; min: number }[] };
type Tid = { fra: number; til: number };
const slaaSammen = (l: Tid[], luft = 0) => { const ut: Tid[] = []; for (const x of [...l].sort((a, b) => a.fra - b.fra)) { const s = ut[ut.length - 1]; if (s && x.fra <= s.til + luft) s.til = Math.max(s.til, x.til); else ut.push({ fra: x.fra, til: x.til }); } return ut; };
const sum = (l: Tid[]) => l.reduce((a, x) => a + x.til - x.fra, 0) / MIN;

/** Prøvene fra klokka satt sammen til netter. Søvn hører til dagen du våknet, også når det er etter en nattevakt.
 *  Over halvannen time våken gir ny søvn. Den lengste hver dag er natta, resten er lurer. Flere kilder telles aldri dobbelt. */
export function netter(biter: Sovnbit[] | undefined): Natt[] {
  const gyldig = (biter ?? []).filter((b) => b.til > b.fra && b.til - b.fra < DAG), perDag = new Map<string, Natt[]>();
  for (const okt of slaaSammen(gyldig.filter((b) => b.fase !== 'vaaken'), 90 * MIN)) {
    const inni = gyldig.filter((b) => b.fra < okt.til && b.til > okt.fra), kilder = new Map<string, number>();
    for (const b of inni) if (b.fase === 'dyp' || b.fase === 'kjerne' || b.fase === 'rem') kilder.set(b.kilde ?? '', (kilder.get(b.kilde ?? '') ?? 0) + b.til - b.fra);
    // Kilden med flest søvnfaser gjelder. Uten faser brukes alt samlet.
    const best = [...kilder].sort((a, b) => b[1] - a[1])[0]?.[0], bruk = best === undefined ? inni : inni.filter((b) => (b.kilde ?? '') === best);
    const sovn = slaaSammen(bruk.filter((b) => b.fase !== 'vaaken')), fase = (f: Fase) => sum(slaaSammen(bruk.filter((b) => b.fase === f)));
    if (!sovn.length) continue;
    const start = sovn[0].fra, slutt = sovn[sovn.length - 1].til;
    const hull: Tid[] = []; for (let i = 1; i < sovn.length; i++) if (sovn[i].fra - sovn[i - 1].til >= MIN) hull.push({ fra: sovn[i - 1].til, til: sovn[i].fra });
    const n: Natt = { dato: dagAv(slutt), fra: start, til: slutt, sover: sum(sovn), dyp: fase('dyp'), kjerne: fase('kjerne'), rem: fase('rem'), faser: best !== undefined, vaaken: sum(hull), oppvaak: hull.length, biter: bruk.filter((b) => b.fra < slutt && b.til > start).sort((a, b) => a.fra - b.fra), lurer: [] };
    perDag.set(n.dato, [...(perDag.get(n.dato) ?? []), n]);
  }
  return [...perDag.values()].map((l) => { const [natt, ...lurer] = l.sort((a, b) => b.sover - a.sover); return { ...natt, lurer: lurer.filter((x) => x.sover >= 10).map((x) => ({ fra: x.fra, til: x.til, min: x.sover })) }; }).filter((n) => n.sover >= 60).sort((a, b) => a.til - b.til);
}
export const iAlt = (n: Natt) => n.sover + n.lurer.reduce((a, x) => a + x.min, 0);

/** Leggetid i minutter fra klokka 12, så 23.30 og 00.30 ligger ved siden av hverandre */
export const leggetid = (ms: number) => { const d = new Date(ms); return (d.getHours() * 60 + d.getMinutes() + 720) % 1440; };
export const somKlokke = (m: number) => { const x = ((Math.round(m) - 720) % 1440 + 1440) % 1440; return `${to(Math.floor(x / 60))}.${to(x % 60)}`; };
/** Avstand på klokka, −720 til 720. Mer enn null: senere. */
const avstand = (a: number, b: number) => ((a - b + 2160) % 1440) - 720;
const midtTid = (l: number[]) => l.reduce((best, x) => { const s = (y: number) => l.reduce((a, z) => a + Math.abs(avstand(z, y)), 0); return s(x) < s(best) ? x : best; }, l[0]);
/** Hvor samlet leggetidene er: halvparten av nettene ligger innenfor så mange minutter fra midten */
export function jevnhet(l: Natt[]) {
  if (l.length < 5) return undefined;
  const t = l.map((n) => leggetid(n.fra)), m = midtTid(t);
  return { midt: m, spredning: median(t.map((x) => Math.abs(avstand(x, m)))) };
}

const mellom = (x: number, p: [number, number][]) => { if (x <= p[0][0]) return p[0][1]; for (let i = 1; i < p.length; i++) if (x <= p[i][0]) return p[i - 1][1] + ((x - p[i - 1][0]) / (p[i][0] - p[i - 1][0])) * (p[i][1] - p[i - 1][1]); return p[p.length - 1][1]; };
export type Poeng = { sum: number; fraApple: boolean; varighet?: number; leggetid?: number; avbrudd?: number };
/** Søvnpoeng, 0–100. Delene og vektene (50, 30 og 20, og de 13 siste nettene) er Apples egne. Kurvene inni delene er ikke offentlige;
 *  de følger målinger andre har gjort, se KILDER-helse.md. `vakter`: leggetiden måles bare mot netter med omtrent samme leggetid. */
export function sovnpoeng(alle: Natt[], n: Natt, vakter: boolean, apple?: Record<string, number>): Poeng | undefined {
  const a = apple?.[n.dato];
  if (a !== undefined && a >= 0 && a <= 100) return { sum: Math.round(a), fraApple: true };
  const naa = leggetid(n.fra);
  let for_ = alle.filter((x) => x.til < n.til && x.til > n.til - 21 * DAG).slice(-13).map((x) => leggetid(x.fra));
  if (for_.length < 5) return undefined;
  if (vakter) for_ = for_.filter((x) => Math.abs(avstand(x, naa)) <= 180);
  const varighet = Math.round(mellom(n.sover, [[210, 0], [290, 17], [350, 37], [410, 45], [470, 50]]));
  let legg = 30;
  if (for_.length >= (vakter ? 3 : 1)) { const d = avstand(naa, midtTid(for_)); legg = Math.round(d >= 0 ? 30 - mellom(d, [[15, 0], [60, 10], [150, 30]]) : 30 - Math.min(6, Math.max(0, (-d - 60) / 30))); }
  const avbrudd = Math.max(0, Math.round(20 - Math.max(0, n.vaaken - 11) / 4 - Math.max(0, Math.floor((n.oppvaak - 2) / 2))));
  return { sum: varighet + legg + avbrudd, fraApple: false, varighet, leggetid: legg, avbrudd };
}

// ---------- Vekt ----------
export type Vektpunkt = { t: number; ekte: number; trend: number };
const TREG = 21;
/** Utjevnet vekt. Eksponentiell utjevning som veier etter hvor lang tid som er gått, så dager uten måling ikke gir hopp.
 *  To runder: den andre retter opp at en enkel utjevning ellers henger etter når vekta endrer seg jevnt. */
export function vekttrend(prover: [number, number][] | undefined): Vektpunkt[] {
  const dager = new Map<string, { t: number; v: number[] }>();
  for (const [t, v] of [...(prover ?? [])].sort((a, b) => a[0] - b[0])) if (Number.isFinite(v) && v > 20 && v < 400) { const d = dagAv(t), x = dager.get(d); if (x) { x.v.push(v); x.t = t; } else dager.set(d, { t, v: [v] }); }
  const l = [...dager.values()].map((x) => ({ t: x.t, v: snitt(x.v) }));
  if (!l.length) return [];
  // Starter i midten av den første uka, så en skjev første måling ikke preger ukene etter
  const start = median(l.filter((x) => x.t < l[0].t + 7 * DAG).map((x) => x.v));
  let a = start, b = start, for_ = l[0].t - DAG;
  return l.map((x, i) => {
    // Etter et langt opphold skal ikke én måling alene bestemme: da brukes midten av de første målingene etterpå
    const v = x.t - for_ > 14 * DAG ? median(l.slice(i, i + 5).filter((y) => y.t < x.t + 10 * DAG).map((y) => y.v)) : x.v;
    const k = 1 - Math.exp(-Math.max(0.2, (x.t - for_) / DAG) / TREG);
    a += k * (v - a); b += k * (a - b); for_ = x.t;
    return { t: x.t, ekte: x.v, trend: 2 * a - b };
  });
}
export function trendVed(l: Vektpunkt[], t: number) {
  const i = l.findIndex((x) => x.t >= t);
  if (i < 0) return l[l.length - 1]?.trend;
  if (!i) return l[0].trend;
  return l[i - 1].trend + ((t - l[i - 1].t) / (l[i].t - l[i - 1].t)) * (l[i].trend - l[i - 1].trend);
}
/** Kilo per uke, regnet av trenden over de siste fire ukene. Trenger to uker med målinger. */
export function perUke(l: Vektpunkt[]) {
  const s = l[l.length - 1]; if (!s) return undefined;
  const fra = Math.max(l[0].t, s.t - 28 * DAG), uker = (s.t - fra) / (7 * DAG);
  return uker < 2 || l.filter((x) => x.t >= fra).length < 4 ? undefined : (s.trend - trendVed(l, fra)) / uker;
}
export const perUkeTekst = (v?: number) => (v === undefined ? '' : Math.abs(v) < 0.05 ? 'Holder seg jevn' : `${nb(Math.abs(v), 1)}${NB}kg ${v < 0 ? 'ned' : 'opp'} i uka`);

// ---------- Formen i dag ----------
export type Form = { kort: string; setning: string; sovn?: { v: number; u?: Vanlig; m?: -1 | 0 | 1 }; puls?: { v: number; u?: Vanlig; m?: -1 | 0 | 1 } };
export function form(h: Helse, l: Natt[], na: number): Form | undefined {
  const n = l[l.length - 1], natt = n && na - n.til < 20 * TIME ? n : undefined, p = siste(h.dag.hvilepuls, na, 1);
  const su = natt ? vanlig(l.filter((x) => x.til < natt.til && x.til > natt.til - 29 * DAG).map(iAlt), 30) : undefined, pu = p ? vanlig(foer(h.dag.hvilepuls, p.dato), 2) : undefined;
  const sovn = natt ? { v: iAlt(natt), u: su, m: mot(iAlt(natt), su) } : undefined, puls = p ? { v: p.v, u: pu, m: mot(p.v, pu) } : undefined, a = sovn?.m, b = puls?.m;
  if (a === undefined && b === undefined) return undefined;
  const S = a === undefined ? '' : a < 0 ? 'mindre søvn enn du pleier' : a > 0 ? 'mer søvn enn du pleier' : 'søvn som vanlig', P = b === undefined ? '' : b > 0 ? 'litt høyere hvilepuls' : b < 0 ? 'litt lavere hvilepuls' : 'hvilepuls som vanlig';
  const setning = a === 0 && b === 0 ? 'både søvn og hvilepuls er som vanlig for deg.' : (S && P ? `${S}, og ${P}` : S || P) + '.';
  const kort = a === undefined || b === undefined ? (a ?? b) === 0 ? 'Som vanlig' : 'Litt annerledes' : a < 0 && b > 0 ? 'Rolig start' : a < 0 ? 'Litt kort natt' : b > 0 ? 'Litt høyere puls' : a > 0 ? 'Godt med søvn' : 'Som vanlig';
  return { kort, setning: setning.charAt(0).toUpperCase() + setning.slice(1), sovn, puls };
}
