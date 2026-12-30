import type { Gjoremal, Vaersted } from './data';

// Regnestykkene bak Neste tog, Strømpris, Bursdager, Billetter, Maskinene, Uka som gikk og Sesongen (Tor 29.12.2026). Uten React, så de kan prøves.
const T = 3600000, D = 24 * T;
const midt = (t: number) => new Date(t).setHours(12, 0, 0, 0);
export const dagerTil = (t: number, naa: number) => Math.round((midt(t) - midt(naa)) / D);

// ---------- Tog ----------
export type Avgang = { avgang: number; planlagt: number; framme: number; linje?: string; innstilt?: boolean };
export type Reisen = { dag?: { dato: string; hvem: string; hva: string; start?: number } | null; gaa: number; fra: string; til: string; avganger: Avgang[]; anbefalt?: Avgang; mangler?: boolean };
/** Toget å vise stort: det som er framme i tide, ellers det første han rekker å gå til */
export function toget(r: Reisen | undefined, naa: number): { tog: Avgang; gaa: number; /** Må gå om så mange minutter */ om: number; plan: boolean } | null {
  if (!r) return null;
  const rekker = (r.avganger ?? []).filter((a) => !a.innstilt && a.avgang - r.gaa * 60000 >= naa - 60000), plan = !!r.anbefalt && r.anbefalt.avgang - r.gaa * 60000 >= naa - 60000, tog = plan ? r.anbefalt! : rekker[0];
  return tog ? { tog, gaa: tog.avgang - r.gaa * 60000, om: Math.max(0, Math.round((tog.avgang - r.gaa * 60000 - naa) / 60000)), plan } : null;
}

// ---------- Strømpris ----------
export type Pris = { tid: number; ore: number };
/** De tre timene på rad som er billigst framover */
export function billigst(l: Pris[], naa: number, timer = 3): { fra: number; til: number; ore: number } | null {
  const f = l.filter((x) => x.tid + T > naa); let best: { fra: number; til: number; ore: number } | null = null;
  for (let i = 0; i + timer <= f.length; i++) {
    if (f[i + timer - 1].tid - f[i].tid !== (timer - 1) * T) continue;
    const ore = f.slice(i, i + timer).reduce((a, x) => a + x.ore, 0) / timer;
    if (!best || ore < best.ore - 0.05) best = { fra: f[i].tid, til: f[i + timer - 1].tid + T, ore };
  }
  return best;
}

// ---------- Bursdager og billetter ----------
export type Rad = { tittel?: string | null; start_tekst?: string | null; kalender_navn?: string | null };
/** Navnet slik det står i kalenderen. Festen for noen er ikke selve dagen. */
export function bursdager(l: Rad[], naa: number): { navn: string; tid: number; om: number }[] {
  const ut = new Map<string, { navn: string; tid: number; om: number }>(), aar = new Date(naa).getFullYear();
  for (const r of l) {
    const t = String(r.tittel ?? '').trim(), d = /^\d{4}-(\d\d)-(\d\d)/.exec(r.start_tekst ?? '');
    if (!d || !/\bbursdag$/i.test(t)) continue;
    const navn = t.replace(/\s*(sin\s+)?bursdag$/i, '').trim();
    if (!navn) continue;
    let tid = new Date(aar, Number(d[1]) - 1, Number(d[2]), 12).getTime();
    if (dagerTil(tid, naa) < 0) tid = new Date(aar + 1, Number(d[1]) - 1, Number(d[2]), 12).getTime();
    const f = ut.get(navn.toLowerCase());
    if (!f || tid < f.tid) ut.set(navn.toLowerCase(), { navn: t.replace(/\s+sin\s+bursdag$/i, ' bursdag'), tid, om: dagerTil(tid, naa) });
  }
  return [...ut.values()].sort((a, b) => a.tid - b.tid);
}
export function billetter(l: Rad[], naa: number): { navn: string; tid: number; heldag: boolean; om: number }[] {
  const ut = l.flatMap((r) => {
    const heldag = (r.start_tekst ?? '').length <= 10, tid = Date.parse(heldag ? `${r.start_tekst}T12:00` : r.start_tekst ?? '');
    const navn = String(r.tittel ?? '').replace(/^(ordrebekreftelse|billetter?|bestilling|ticket)\s*[-–:]*\s*(til\s+)?/i, '').trim();
    return navn && Number.isFinite(tid) && tid > naa - 3 * T ? [{ navn: navn.charAt(0).toUpperCase() + navn.slice(1), tid, heldag, om: dagerTil(tid, naa) }] : [];
  }).sort((a, b) => a.tid - b.tid);
  return ut.filter((x, i) => ut.findIndex((y) => y.navn === x.navn && dagerTil(y.tid, x.tid) === 0) === i);
}

// ---------- Maskinene ----------
type Enhet = { id: string; navn: string; tilstand: string; attr: Record<string, unknown> };
const MASKIN: [RegExp, string, string][] = [[/dishwasher|oppvask/, 'Oppvask', 'dishwasher.fill'], [/dryer|torketrommel|trommel/, 'Tørketrommel', 'dryer.fill'], [/wash|vaskemaskin|klesvask/, 'Klesvask', 'washer.fill'], [/oven|stekeovn/, 'Ovnen', 'oven.fill']];
export type Maskin = { id: string; navn: string; ikon: string; tilstand: 'gaar' | 'ferdig' | 'venter' | 'av'; /** Minutter */ igjen?: number };
/** Miele i Home Assistant: én måler for tilstanden og én for tida som er igjen */
export function maskiner(l: Enhet[]): Maskin[] {
  return l.filter((e) => /_status$/.test(e.id) && MASKIN.some(([r]) => r.test(e.id))).map((e) => {
    const [, navn, ikon] = MASKIN.find(([r]) => r.test(e.id))!, foran = e.id.replace(/_status$/, ''), t = l.find((x) => x.id === `${foran}_remaining_time`), n = Number(t?.tilstand), time = /^h/.test(String(t?.attr?.unit_of_measurement ?? ''));
    const s = e.tilstand, tilstand = /in_use|running|rinse|spin/.test(s) ? 'gaar' as const : /ended|finish|program_ended/.test(s) ? 'ferdig' as const : /wait|program/.test(s) ? 'venter' as const : 'av' as const;
    return { id: e.id, navn, ikon, tilstand, ...(tilstand === 'gaar' && t && Number.isFinite(n) && n > 0 ? { igjen: Math.round(time ? n * 60 : n) } : {}) };
  }).sort((a, b) => ['ferdig', 'gaar', 'venter', 'av'].indexOf(a.tilstand) - ['ferdig', 'gaar', 'venter', 'av'].indexOf(b.tilstand));
}

// ---------- Uka som gikk ----------
export type Uka = { dager: { tid: number; antall: number }[]; sum: number; best?: number; okter: number };
export function uka(gjort: { done_at?: string | null; gjort_av?: string | null }[], okter: { start: number }[], naa: number): Uka {
  const dager = Array.from({ length: 7 }, (_, i) => ({ tid: midt(naa) - (6 - i) * D, antall: 0 }));
  for (const g of gjort) {
    // Det Claude, regnskapet og Elisabeth har krysset av, er ikke hans
    if (g.gjort_av && !/^tor\b/i.test(g.gjort_av)) continue;
    const t = Date.parse(g.done_at ?? ''), i = Number.isFinite(t) ? 6 + dagerTil(t, naa) : -1;
    if (i >= 0 && i < 7) dager[i].antall++;
  }
  const sum = dager.reduce((a, x) => a + x.antall, 0), flest = Math.max(...dager.map((x) => x.antall));
  return { dager, sum, ...(flest ? { best: dager.find((x) => x.antall === flest)!.tid } : {}), okter: okter.filter((o) => { const d = dagerTil(o.start, naa); return d <= 0 && d > -7; }).length };
}

// ---------- Sesongen ----------
export type Sesong = { id: string; navn: string; ikon: string; hvorfor: string; naa: boolean; /** Gjøremålet hans om det samme */ gm?: string };
/** Det årstida og varselet sier er på tide. Bare det som er sesong for nå eller snart, aldri noe som er forsinket. */
export function sesongen(v: Vaersted | undefined, gjoremal: Gjoremal[], naa: number): Sesong[] {
  const d = new Date(naa), mnd = d.getMonth() + 1, dag = d.getDate(), md = mnd * 100 + dag, fram = (v?.dager ?? []).slice(0, 7), min = fram.length ? Math.min(...fram.map((x) => x.min)) : undefined, torre = fram.filter((x) => x.nedbor < 0.5).length;
  const gm = (r: RegExp) => gjoremal.find((g) => !g.gjort && r.test(g.tekst))?.id, ut: Sesong[] = [], ta = (id: string, navn: string, ikon: string, naar: [number, number], paa: boolean, hvorfor: string, vent: string, r: RegExp) => { if (md >= naar[0] && md <= naar[1]) ut.push({ id, navn, ikon, naa: paa, hvorfor: paa ? hvorfor : vent, gm: gm(r) }); };
  const mildt = min !== undefined && min >= 2, frost = min !== undefined && min <= 1;
  ta('sommerdekk', 'Sommerdekk', 'car.fill', [401, 520], mildt, 'Ingen frost de neste dagene', 'Vent til nettene er milde', /dekk/i);
  ta('vinterdekk', 'Vinterdekk', 'snowflake', [1001, 1130], frost || md >= 1101, frost ? 'Det blir frost de neste dagene' : 'Greit å ha på før frosten', 'Ingen frost i sikte ennå', /dekk/i);
  ta('plante', 'Plante ute', 'leaf.fill', [425, 630], min !== undefined && min >= 6, 'Milde netter hele uka', 'Det er for kalde netter ennå', /plant|blomst/i);
  ta('platting', 'Jobbe på plattingen', 'hammer.fill', [415, 1015], torre >= 3, `${torre} tørre dager framover`, 'Det blir vått de neste dagene', /platting|terrasse/i);
  ta('grill', 'Grillvær', 'flame.fill', [501, 915], fram.some((x) => x.maks >= 17 && x.nedbor < 0.5), 'Varmt og tørt i sikte', 'Snart', /grill/i);
  ta('utekran', 'Stenge utekrana', 'drop.fill', [1001, 1115], frost, 'Det blir frost', 'Gjøres før frosten kommer', /utekran|hageslange/i);
  if ((md >= 1201 || md <= 331) && fram.some((x) => x.maks <= 0 && x.nedbor < 1)) ut.push({ id: 'skitur', navn: 'Skiføre', ikon: 'figure.skiing.crosscountry', naa: true, hvorfor: 'Kaldt og tørt de neste dagene', gm: gm(/ski/i) });
  if (md >= 1227 || md <= 113) ut.push({ id: 'juletre', navn: 'Rydde ut jula', ikon: 'tree.fill', naa: md >= 102 && md <= 113, hvorfor: md >= 102 && md <= 113 ? 'Jula varer til 13. januar' : 'Etter nyttår', gm: gm(/juletre|julepynt/i) });
  if (mnd <= 2) ut.push({ id: 'lys', navn: 'Lysere dager', ikon: 'sun.max.fill', naa: false, hvorfor: 'Dagene blir lengre for hver uke' });
  return ut.sort((a, b) => Number(b.naa) - Number(a.naa));
}
