// Regnestykkene fra Tors app Løft (loft-ios/Loft/Regler.swift og Lager.swift), gjort om til TypeScript så veggen viser de samme tallene.
// Endres reglene der, må de endres her. Bare Tors egne økter (loft_tor_okter), aldri Elisabeths. Ingen React: kan kjøres i broen eller på serveren.
//   e1rm, rekordReps, styrkescore, restitusjon og forslag er appens egne regler, ordrett.
//   nestVekt følger regelen i Edge «loft-coach»: flere reps til toppen, så 2,5 kg mer.
export type Raasett = { kg: number; reps: number; ferdig?: boolean; tid?: string | null; rekord?: boolean; type?: string | null };
export type Raaokt = { id: string; start: string; slutt?: string | null; navn?: string; data: { navn?: string; neste?: string | null; ovelser?: { navn: string; muskler?: string[]; mal?: { reps?: number; kg?: number }; sett?: Raasett[] }[] } };
export type Raaprofil = { rutiner?: { navn: string; ovelser: { navn: string; muskler?: string[]; mal?: { sett?: number; reps?: number; kg?: number } }[] }[] | null } | null;

export type LoftSett = { kg: number; reps: number };
export type LoftGang = { dato: number; e1rm: number; tyngst: number; volum: number; kg: number; reps: number; rekord: boolean };
export type LoftOvelse = {
  navn: string; muskler: string[]; ganger: LoftGang[]; beste: LoftGang; sist: { dato: number; sett: LoftSett[] };
  /** Beste siste 30 dager mot beste i de 30 dagene før. null når det ikke finnes noe å måle mot. */
  endring: number | null;
  /** Så mange reps på vekta fra sist gir ny rekord */
  rekord: LoftSett | null;
  neste: { kg: number; reps: number; hvorfor: string };
  /** Antall ganger siden forrige rekord, når det er fire eller flere */
  stille: { ganger: number; siden: number } | null;
};
export type Loft = {
  ovelser: LoftOvelse[]; okter: number; styrkescore: number; scoreUker: number[]; klarhet: Record<string, number>; forslag: { navn: string; muskler: string[]; hvorfor: string };
  muskelsett: Record<string, number>; sistTrent: Record<string, number>; neste: { navn: string; sist: number | null; grunn: string; ovelser: { navn: string; sett: number; kg: number; reps: number }[] } | null;
  ukerPaaRad: number; totaltKg: number; sisteRekord: { navn: string; kg: number; reps: number; dato: number } | null;
};

const DAG = 86400000;
export const MUSKLER = ['bryst', 'rygg', 'skuldre', 'biceps', 'triceps', 'mage', 'lår', 'hamstrings', 'sete', 'legger'];
export const e1rm = (s: LoftSett) => (s.reps <= 1 ? s.kg : s.kg * (1 + s.reps / 30));
/** Færrest reps på denne vekta som slår den beste */
export function rekordReps(kg: number, beste: number): number | null {
  if (!(kg > 0 && beste > 0)) return null;
  if (kg > beste) return 1;
  let n = Math.max(2, Math.floor((beste / kg - 1) * 30));
  while (e1rm({ kg, reps: n }) <= beste) n++;
  return n;
}
type Okt = { id: string; start: number; navn: string; ovelser: { navn: string; muskler: string[]; malReps: number; malKg: number; sett: (LoftSett & { tid: number; rekord: boolean })[] }[] };

export function styrkescore(okter: Okt[], per: number): number {
  const ofte: Record<string, number> = {}, beste: Record<string, number> = {};
  for (const o of okter) if (o.start <= per && o.start >= per - 30 * DAG) for (const v of o.ovelser) if (v.malKg > 0) {
    const n = v.navn.toLowerCase();
    ofte[n] = (ofte[n] ?? 0) + 1;
    for (const s of v.sett) beste[n] = Math.max(beste[n] ?? 0, e1rm(s));
  }
  return Math.round(Object.keys(ofte).sort((a, b) => ofte[b] - ofte[a] || (beste[b] ?? 0) - (beste[a] ?? 0) || (a < b ? -1 : 1)).slice(0, 5).reduce((x, n) => x + (beste[n] ?? 0), 0));
}
const mandagen = (ms: number) => { const d = new Date(ms); d.setHours(12, 0, 0, 0); d.setDate(d.getDate() - ((d.getDay() + 6) % 7)); return d; };
const dagnr = (d: Date) => Math.round(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / DAG);

export function regnLoft(rader: Raaokt[], profil: Raaprofil, na: number): Loft {
  const okter: Okt[] = rader.filter((r) => r.slutt).map((r) => {
    const start = Date.parse(r.start);
    return { id: r.id, start, navn: r.data.navn ?? r.navn ?? 'Økt', ovelser: (r.data.ovelser ?? []).map((v) => ({ navn: v.navn, muskler: v.muskler ?? [], malReps: v.mal?.reps ?? 0, malKg: v.mal?.kg ?? 0, sett: (v.sett ?? []).filter((s) => s.ferdig).map((s) => ({ kg: s.kg, reps: s.reps, rekord: !!s.rekord, tid: s.tid ? Date.parse(s.tid) : start })) })) };
  }).sort((a, b) => b.start - a.start);

  // Per øvelse, eldste først
  const per = new Map<string, { navn: string; muskler: string[]; ganger: LoftGang[]; sett: LoftSett[]; dato: number; malReps: number }>();
  for (const o of [...okter].reverse()) {
    const idag = new Map<string, Okt['ovelser']>();
    for (const v of o.ovelser) if (v.sett.length) idag.set(v.navn.toLowerCase(), [...(idag.get(v.navn.toLowerCase()) ?? []), v]);
    for (const [n, vs] of idag) {
      const sett = vs.flatMap((v) => v.sett), topp = sett.reduce((a, b) => (e1rm(b) > e1rm(a) ? b : a)), x = per.get(n);
      const gang: LoftGang = { dato: o.start, e1rm: e1rm(topp), tyngst: Math.max(...sett.map((s) => s.kg)), volum: sett.reduce((a, s) => a + s.kg * s.reps, 0), kg: topp.kg, reps: topp.reps, rekord: sett.some((s) => s.rekord) };
      per.set(n, { navn: vs[0].navn, muskler: vs[0].muskler, ganger: [...(x?.ganger ?? []), gang], sett: vs[0].sett.map(({ kg, reps }) => ({ kg, reps })), dato: o.start, malReps: vs[0].malReps });
    }
  }
  const nestVekt = (sett: LoftSett[], mal: number) => {
    const kg = Math.max(...sett.map((s) => s.kg)), tunge = sett.filter((s) => s.kg === kg), faerrest = Math.min(...tunge.map((s) => s.reps)), topp = mal || faerrest;
    return kg > 0 && mal > 0 && faerrest >= mal ? { kg: kg + 2.5, reps: mal, hvorfor: `Du klarte ${mal} reps i alle settene sist` } : { kg, reps: Math.min(faerrest + 1, Math.max(topp, faerrest + 1)), hvorfor: 'Én rep til før vekta øker' };
  };
  const ovelser = [...per.values()].map((x): LoftOvelse => {
    const med = x.ganger.filter((g) => g.kg > 0), beste = (med.length ? med : x.ganger).reduce((a, b) => (b.e1rm > a.e1rm ? b : a)), siste = x.ganger.filter((g) => g.dato > na - 30 * DAG), foer = x.ganger.filter((g) => g.dato <= na - 30 * DAG && g.dato > na - 60 * DAG);
    const maks = (l: LoftGang[]) => Math.max(...l.map((g) => g.e1rm)), neste = nestVekt(x.sett, x.malReps), kg = Math.max(...x.sett.map((s) => s.kg)), rr = rekordReps(kg, beste.e1rm), etter = x.ganger.length - 1 - x.ganger.indexOf(beste);
    return { navn: x.navn, muskler: x.muskler, ganger: x.ganger, beste, sist: { dato: x.dato, sett: x.sett }, endring: siste.length && foer.length ? Math.round(maks(siste)) - Math.round(maks(foer)) : null, rekord: rr ? { kg, reps: rr } : null, neste, stille: beste.e1rm > 0 && etter >= 4 ? { ganger: etter, siden: beste.dato } : null };
  }).sort((a, b) => b.ganger.length - a.ganger.length || b.beste.e1rm - a.beste.e1rm || (a.navn < b.navn ? -1 : 1));

  // Hvor uthvilt hver muskel er: halvert etter ca. 21 timer
  const trett: Record<string, number> = {}, muskelsett: Record<string, number> = {}, sistTrent: Record<string, number> = {};
  okter.forEach((o, i) => o.ovelser.forEach((v) => v.sett.forEach((s) => v.muskler.forEach((m, n) => {
    const timer = (na - s.tid) / 3600000, del = n ? 0.5 : 1;
    if (i < 20 && timer < 168) trett[m] = (trett[m] ?? 0) + Math.exp(-timer / 30) * del;
    if (timer < 168) muskelsett[m] = (muskelsett[m] ?? 0) + del;
    if (!n) sistTrent[m] = Math.max(sistTrent[m] ?? 0, s.tid);
  }))));
  const klarhet = Object.fromEntries(MUSKLER.map((m) => [m, Math.max(0, Math.min(100, Math.trunc(100 - (trett[m] ?? 0) * 9)))]));
  const snitt = (m: string[]) => Math.trunc(m.reduce((x, y) => x + klarhet[y], 0) / m.length);
  const valg: [string, string[]][] = [['Push', ['bryst', 'skuldre', 'triceps']], ['Pull', ['rygg', 'biceps']], ['Bein', ['lår', 'hamstrings', 'sete']]];
  const best = valg.reduce((a, b) => (snitt(b[1]) > snitt(a[1]) ? b : a)), svak = valg.reduce((a, b) => (snitt(b[1]) < snitt(a[1]) ? b : a)), uthvilt = best[1].join(', ');
  const forslag = valg.every((v) => snitt(v[1]) > 85) ? { navn: 'Hele kroppen', muskler: MUSKLER, hvorfor: 'Alt er uthvilt' } : { navn: best[0], muskler: best[1], hvorfor: `${uthvilt.charAt(0).toUpperCase()}${uthvilt.slice(1)} er uthvilt. ${svak[0]} trenger litt mer hvile` };

  // Neste økt: rutinen det er lengst siden, ellers økta (etter navn) det er lengst siden blant de tre siste ulike
  const sistMed = (navn: string) => okter.find((o) => o.navn.toLowerCase() === navn.toLowerCase())?.start ?? null;
  const plan = (navn: string, sett: number, reps: number, kg: number) => { const x = ovelser.find((o) => o.navn.toLowerCase() === navn.toLowerCase()); return x ? { navn, sett: x.sist.sett.length, kg: x.neste.kg, reps: x.neste.reps } : { navn, sett, kg, reps }; };
  let neste: Loft['neste'] = null;
  const rutine = [...(profil?.rutiner ?? [])].sort((a, b) => (sistMed(a.navn) ?? 0) - (sistMed(b.navn) ?? 0))[0];
  if (rutine) neste = { navn: rutine.navn, sist: sistMed(rutine.navn), grunn: sistMed(rutine.navn) ? 'Rutinen det er lengst siden' : 'Rutinen du ikke har prøvd ennå', ovelser: rutine.ovelser.map((v) => plan(v.navn, v.mal?.sett ?? 3, v.mal?.reps ?? 8, v.mal?.kg ?? 0)) };
  else if (okter.length) {
    const ulike = okter.filter((o, i) => okter.findIndex((x) => x.navn.toLowerCase() === o.navn.toLowerCase()) === i).slice(0, 3), o = ulike[ulike.length - 1];
    neste = { navn: o.navn, sist: o.start, grunn: ulike.length > 1 ? 'Den det er lengst siden' : 'Samme som sist', ovelser: o.ovelser.filter((v) => v.sett.length).map((v) => plan(v.navn, v.sett.length, v.malReps, v.malKg)) };
  }

  // Uker på rad. Denne uka teller først når den har en økt, men bryter ikke rekka.
  const uker = new Set(okter.map((o) => dagnr(mandagen(o.start)))), denne = dagnr(mandagen(na));
  let ukerPaaRad = 0;
  for (let u = uker.has(denne) ? denne : denne - 7; uker.has(u); u -= 7) ukerPaaRad++;
  let sisteRekord: Loft['sisteRekord'] = null;
  for (const o of okter) { for (const v of o.ovelser) { const r = v.sett.filter((s) => s.rekord).sort((a, b) => e1rm(b) - e1rm(a))[0]; if (r) { sisteRekord = { navn: v.navn, kg: r.kg, reps: r.reps, dato: o.start }; break; } } if (sisteRekord) break; }
  return {
    ovelser, okter: okter.length, styrkescore: styrkescore(okter, na), scoreUker: Array.from({ length: 12 }, (_, i) => styrkescore(okter, na - (11 - i) * 7 * DAG)), klarhet, forslag, muskelsett, sistTrent, neste, ukerPaaRad,
    totaltKg: Math.round(okter.reduce((x, o) => x + o.ovelser.reduce((y, v) => y + v.sett.reduce((z, s) => z + s.kg * s.reps, 0), 0), 0)), sisteRekord,
  };
}
