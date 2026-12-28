import { fraNr, isoDag, MND, nr } from './elisabeth-felles';

// Reglene i Gjøry, regnet likt som i appen (e1-android/…/Modell.kt og Handling.kt). Endres de der, må de endres her.
// Radene har samme navn på feltene som tabellene gjory_*.
export type Person = { id: string; navn: string; figur: string; farge: string; rekkefolge: number };
export type Rom = { id: string; navn: string; type: string; rekkefolge: number; arkivert?: boolean };
export type Oppgave = {
  id: string; rom_id: string; navn: string; type: 'fast' | 'nar_som_helst' | 'faste_maneder'; hver: number; enhet: 'dager' | 'uker' | 'maneder'; maneder?: number[] | null; innsats: number;
  hvem?: string[]; pa_omgang?: boolean; tur?: string | null; forfall?: string | null; forfall_satt?: string | null; pause_siden?: string | null; arkivert?: boolean;
};
export type Gjort = { id: string; oppgave_id: string; person: string; tid: string; innsats: number };
export type Oppsett = { innsats_pa: boolean; noyaktighet: string; ferie_fra?: string | null; ferie_til?: string | null; ferier?: { fra: string; til: string }[] };
export type GjoryData = { personer: Person[]; rom: Rom[]; oppgaver: Oppgave[]; historikk: Gjort[]; oppsett?: Oppsett | null };
export type Tilstand = 'nar_som_helst' | 'pause' | 'utenfor' | 'ferie' | 'venter' | 'idag' | 'over';
export type Status = { t: Tilstand; igjen: number; ruter: number; bor: boolean };
export type MedStatus = { o: Oppgave; s: Status };
export const UKJENT: Person = { id: 'ukjent', navn: 'Uten navn', figur: '', farge: '#D8CCD4', rekkefolge: 99 };

const mnd = (n: number) => Number(fraNr(n).slice(5, 7));
const forste = (n: number) => n - Number(fraNr(n).slice(8, 10)) + 1;
/** Den første i måneden k måneder unna måneden til n */
const flytt = (n: number, k: number) => { const [a, m] = fraNr(n).split('-').map(Number); return Math.round(Date.UTC(a, m - 1 + k, 1) / 86400000); };

export class Regn {
  readonly rom: Rom[]; readonly aktive: Oppgave[]; readonly personer: Person[]; readonly innsats: boolean;
  private per = new Map<string, Gjort[]>(); private oppsett: Oppsett;
  constructor(readonly d: GjoryData, readonly idag: string) {
    this.oppsett = d.oppsett ?? { innsats_pa: true, noyaktighet: 'vanlig' };
    this.innsats = this.oppsett.innsats_pa !== false;
    this.personer = [...d.personer].sort((a, b) => a.rekkefolge - b.rekkefolge);
    this.rom = d.rom.filter((r) => !r.arkivert).sort((a, b) => a.rekkefolge - b.rekkefolge || a.navn.localeCompare(b.navn, 'nb'));
    const med = new Set(this.rom.map((r) => r.id));
    this.aktive = d.oppgaver.filter((o) => !o.arkivert && med.has(o.rom_id));
    for (const g of d.historikk) { const l = this.per.get(g.oppgave_id); if (l) l.push(g); else this.per.set(g.oppgave_id, [g]); }
    for (const l of this.per.values()) l.sort((a, b) => Date.parse(b.tid) - Date.parse(a.tid));
  }
  gjort(id: string) { return this.per.get(id) ?? []; }
  oppgave(id: string) { return this.d.oppgaver.find((o) => o.id === id); }
  romFor(o: Oppgave) { return this.d.rom.find((r) => r.id === o.rom_id); }
  romNr(id: string) { return Math.max(0, this.rom.findIndex((r) => r.id === id)); }
  person(id?: string | null) { return this.personer.find((x) => x.id === id); }
  dag(g: Gjort) { return isoDag(Date.parse(g.tid)); }
  sist(id: string) { const g = this.gjort(id)[0]; return g ? nr(this.dag(g)) : null; }
  vekt(innsats: number) { return this.innsats ? innsats : 1; }

  dager(o: Oppgave) { return o.type === 'faste_maneder' ? Math.floor(360 / Math.max(1, o.maneder?.length ?? 1)) : o.enhet === 'uker' ? o.hver * 7 : o.enhet === 'maneder' ? o.hver * 30 : o.hver; }
  intervall(o: Oppgave) { const d = this.dager(o); return Math.max(1, this.oppsett.noyaktighet === 'rolig' ? Math.ceil(d * 1.25) : this.oppsett.noyaktighet === 'grundig' ? Math.floor(d * 0.8) : d); }

  private fastFrist(o: Oppgave, i: number) {
    const m = (o.maneder ?? []).filter((x) => x >= 1 && x <= 12);
    if (!m.length) return i;
    const sist = this.sist(o.id);
    let s = forste(i); while (!m.includes(mnd(s))) s = flytt(s, -1);
    const denne = s === forste(i);
    if (sist === null ? denne : sist < s) return denne ? i : flytt(s, 1) - 1;
    let n = flytt(s, 1); while (!m.includes(mnd(n))) n = flytt(n, 1);
    return n;
  }
  private frist(o: Oppgave) {
    const i = nr(this.idag);
    if (o.type === 'faste_maneder' && !o.forfall) return this.fastFrist(o, i);
    const sist = this.sist(o.id), forfall = o.forfall ? nr(o.forfall) : null;
    let frist = forfall ?? (sist !== null ? sist + this.intervall(o) : i);
    const start = forfall !== null ? (o.forfall_satt ? nr(o.forfall_satt) : i) : sist ?? i;
    let neste = start + 1;
    const f = this.oppsett, ferier = [...(f.ferier ?? []), ...(f.ferie_fra && f.ferie_til ? [{ fra: f.ferie_fra, til: f.ferie_til }] : [])].map((x) => ({ fra: nr(x.fra), til: nr(x.til) })).sort((a, b) => a.fra - b.fra);
    for (const x of ferier) {
      if (x.til <= start) continue;
      const fra = Math.max(x.fra, neste), til = x.fra <= frist ? x.til : Math.min(x.til, i);
      if (til >= fra) { frist += til - fra + 1; neste = til + 1; }
    }
    const m = o.maneder;
    if (o.type === 'fast' && m?.length && m.length < 12 && m.includes(mnd(i))) { let s = forste(i), n = 0; while (n++ < 12 && m.includes(mnd(flytt(s, -1)))) s = flytt(s, -1); frist = Math.max(frist, s); }
    return frist;
  }
  status(o: Oppgave): Status {
    const ro = (t: Tilstand): Status => ({ t, igjen: 0, ruter: 0, bor: false }), i = nr(this.idag);
    if (o.type === 'nar_som_helst') return ro('nar_som_helst');
    if (o.pause_siden) return ro('pause');
    if (o.type === 'fast' && o.maneder?.length && !o.maneder.includes(mnd(i))) return ro('utenfor');
    const igjen = this.frist(o) - i, f = this.oppsett;
    if (f.ferie_fra && f.ferie_til && i >= nr(f.ferie_fra) && i <= nr(f.ferie_til)) return { t: 'ferie', igjen, ruter: 0, bor: false };
    const del = 1 - igjen / this.intervall(o);
    const ruter = igjen < 0 ? Math.max(7, Math.min(10, 6 + Math.ceil((del - 1) * 6))) : Math.max(0, Math.min(6, Math.floor(del * 6 + 1e-9)));
    return { t: igjen < 0 ? 'over' : igjen === 0 ? 'idag' : 'venter', igjen, ruter, bor: igjen <= 0 };
  }
  /** Mest trengende først. Det som gjøres når som helst, kommer etter det som har frist her på veggen. */
  sortert(l: Oppgave[]): MedStatus[] {
    const r = (s: Status) => (s.t === 'nar_som_helst' ? 1 : s.t === 'pause' || s.t === 'utenfor' ? 2 : 0);
    return l.map((o) => ({ o, s: this.status(o) })).sort((a, b) => r(a.s) - r(b.s) || b.s.ruter - a.s.ruter || a.s.igjen - b.s.igjen || a.o.navn.localeCompare(b.o.navn, 'nb'));
  }
  gjelder(o: Oppgave, person: string | null) { return person === null ? true : o.pa_omgang && o.tur ? o.tur === person : !o.hvem?.length || o.hvem.includes(person); }
  hvemTekst(o: Oppgave) { const t = o.pa_omgang ? this.person(o.tur) : undefined; return t ? `${t.navn} sin tur` : o.hvem?.length ? o.hvem.map((x) => this.person(x)?.navn).filter(Boolean).join(' og ') : 'Alle'; }
  nesteTur(o: Oppgave, person: string) {
    if (!o.pa_omgang) return o.tur ?? null;
    const med = this.personer.map((x) => x.id).filter((x) => !o.hvem?.length || o.hvem.includes(x)), i = med.indexOf(person);
    return !med.length ? null : i < 0 ? o.tur ?? null : med[(i + 1) % med.length];
  }

  /** Avkryssing, nøyaktig som i appen: én ny rad i historikken, og fristen, pausen og turen på oppgaven nullstilles. */
  avkryss(o: Oppgave, person: string) {
    const gjort: Gjort = { id: uuid(), oppgave_id: o.id, person, tid: new Date().toISOString(), innsats: o.innsats };
    const nyest = !this.gjort(o.id).some((g) => Date.parse(g.tid) > Date.parse(gjort.tid));
    const ny: Partial<Oppgave> = nyest ? { forfall: null, forfall_satt: null, pause_siden: null, tur: this.nesteTur(o, person) } : {};
    return { gjort, endre: ulikt(o, ny), tilbake: ulikt({ ...o, ...ny }, { forfall: o.forfall ?? null, forfall_satt: o.forfall_satt ?? null, pause_siden: o.pause_siden ?? null, tur: o.tur ?? null }) };
  }
  /** Ta bort noe som er gjort. Var det siste gang, er turen tilbake hos den som ble krysset av. */
  taBort(g: Gjort) {
    const o = this.oppgave(g.oppgave_id), siste = this.gjort(g.oppgave_id)[0]?.id === g.id, tur = o?.pa_omgang && siste ? g.person : o?.tur ?? null;
    return { endre: o ? ulikt(o, { tur }) : {}, tilbake: o ? ulikt({ ...o, tur }, { tur: o.tur ?? null }) : {} };
  }

  iMaaned(m: string, person?: string) { return this.d.historikk.filter((g) => this.dag(g).startsWith(m) && (!person || g.person === person)); }
  /** Personene, og «Uten navn» når noe i lista ikke har noen av dem */
  personerI(l: Gjort[]) { return l.some((g) => !this.person(g.person)) ? [...this.personer, UKJENT] : this.personer; }
  /** Innsatsen per person og dag: [person][dag - 1] */
  perDag(m: string, personer: Person[]) {
    const n = dagerI(m), ut = personer.map(() => Array<number>(n).fill(0)), hvor = new Map(personer.map((x, i) => [x.id, i]));
    for (const g of this.iMaaned(m)) { const i = hvor.get(this.person(g.person) ? g.person : 'ukjent'); if (i !== undefined) ut[i][Number(this.dag(g).slice(8, 10)) - 1] += this.vekt(g.innsats); }
    return ut;
  }
  /** Dager siden sist, dag for dag */
  dagerSiden(id: string, fra: number, til: number) {
    const sett = new Set(this.gjort(id).map((g) => nr(this.dag(g)))); let sist: number | null = null;
    for (const x of sett) if (x < fra && (sist === null || x > sist)) sist = x;
    const ut: { n: number | null; gjort: boolean }[] = [];
    for (let d = fra; d <= til; d++) { ut.push({ n: sist === null ? null : d - sist, gjort: sett.has(d) }); if (sett.has(d)) sist = d; }
    return ut;
  }
}
const ulikt = <X extends object>(foer: X, ny: Partial<X>) => Object.fromEntries(Object.entries(ny).filter(([k, v]) => ((foer as any)[k] ?? null) !== v)) as Partial<X>;
/** gjory_historikk.id er en uuid */
export const uuid = () => 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => { const r = (Math.random() * 16) | 0; return (c === 'x' ? r : (r & 3) | 8).toString(16); });
export const dagerI = (m: string) => new Date(Date.UTC(Number(m.slice(0, 4)), Number(m.slice(5, 7)), 0)).getUTCDate();
export const maaned = (m: string, k: number) => { const d = new Date(Date.UTC(Number(m.slice(0, 4)), Number(m.slice(5, 7)) - 1 + k, 1)); return d.toISOString().slice(0, 7); };
export const maanedNavn = (m: string, aar = true) => { const n = MND[Number(m.slice(5, 7)) - 1]; return aar ? `${n} ${m.slice(0, 4)}` : n; };
export const rundtOpp = (n: number) => [4, 8, 12, 20, 40, 60, 80, 100, 160, 200, 300, 400, 600, 800, 1000].find((x) => x >= n) ?? (Math.floor(n / 500) + 1) * 500;
export const statusTekst = (s: Status) => s.t === 'nar_som_helst' ? 'Når som helst' : s.t === 'pause' ? 'På pause' : s.t === 'utenfor' ? 'Utenfor sesong' : s.t === 'ferie' ? 'Ferie' : s.t === 'idag' ? 'I dag' : s.t === 'over' ? (s.igjen === -1 ? '1 dag over' : `${-s.igjen} dager over`) : s.igjen === 1 ? 'Om 1 dag' : `Om ${s.igjen} dager`;
