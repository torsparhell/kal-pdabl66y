import type { Kilde } from '../fliser/data';
import { type Beskrivelse, ekteDato, KATALOG, type Regel, type Sil, type Verdi, type Vilkaar } from './skjema/skjema';

// Regningen bak de egne flisene. Ren kode uten skjerm, så den kan prøves for seg (prove/prove.ts).

export type Gang = { id: string; t: string; n: number; tid: number; av?: string };
/** Det flisa husker. `for`: summen av gangene som er for gamle til å stå i loggen. */
export type Minne = { logg: Gang[]; for: Record<string, number>; kryss: Record<string, number> };
export type Celle = string | number | boolean | undefined;
export type Rad = { id: string } & Record<string, Celle>;
export type Alt = { naa: number; minne: Minne; data: Record<string, Kilde<unknown>> };
export type Svar = { tilstand: 'klar' | 'henter' | 'mangler' | 'feil' | 'laast'; v: number | string | null; slag?: 'tall' | 'tid' | 'tekst' | 'dager' };

export const LOGG_TAK = 300;
const DAG = 86400000;

export function minnet(valg: Record<string, unknown>): Minne {
  const o = (v: unknown) => (v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, number>) : {});
  const logg = (Array.isArray(valg.logg) ? valg.logg : []).filter((g): g is Gang => !!g && typeof g.id === 'string' && typeof g.t === 'string' && Number.isFinite(g.n) && Number.isFinite(g.tid));
  return { logg: [...logg].sort((a, b) => a.tid - b.tid), for: o(valg.for), kryss: o(valg.kryss) };
}
/** Legger til en gang. De eldste over taket slås sammen til et tall, så raden aldri vokser uten grense. */
export function medGang(m: Minne, g: Gang): Pick<Minne, 'logg' | 'for'> {
  const logg = [...m.logg, g].sort((a, b) => a.tid - b.tid), fr = { ...m.for };
  while (logg.length > LOGG_TAK) { const e = logg.shift()!; fr[e.t] = (fr[e.t] ?? 0) + e.n; }
  return { logg, for: fr };
}

export const dagstart = (ms: number, pluss = 0) => { const d = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + pluss).getTime(); };
export const ukestart = (ms: number, pluss = 0) => dagstart(ms, -((new Date(ms).getDay() + 6) % 7) + pluss * 7);
export const maanedstart = (ms: number, pluss = 0) => { const d = new Date(ms); return new Date(d.getFullYear(), d.getMonth() + pluss, 1).getTime(); };
/** Hele dager mellom to tidspunkter. Avrundes, for dagen klokka stilles er 23 eller 25 timer. */
export const dagerMellom = (fra: number, til: number) => Math.round((dagstart(til) - dagstart(fra)) / DAG);
export const fraDato = (s?: string) => { if (!s) return undefined; const d = s.slice(0, 10); if (!ekteDato(d)) return undefined; const [a, b, c] = d.split('-').map(Number); return new Date(a, b - 1, c).getTime(); };

const tall = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? v : undefined);
/** Radene i en kilde, med feltene fra KATALOG */
export function radene(kort: string, data: any, naa: number): Rad[] {
  const alle = (Array.isArray(data) ? data : data ? [data] : []) as any[];
  const tid = (r: Rad[], f: string) => r.sort((a, b) => Number(a[f] ?? 0) - Number(b[f] ?? 0));
  switch (kort) {
    case 'vakter': return tid(alle.filter((x) => x.slutt > naa).map((x) => ({ id: x.id, tittel: x.tittel, slag: x.slag, start: x.start, slutt: x.slutt })), 'start');
    case 'kalender': return tid(alle.filter((x) => x.slutt > naa).map((x) => ({ id: x.id, tittel: x.tittel, start: x.start, slutt: x.slutt, heldag: !!x.heldag, kalender: x.kalender, sted: x.sted })), 'start');
    case 'gjoremal': return alle.map((x) => ({ id: x.id, tekst: x.tekst, poeng: x.poeng, rom: x.rom, prosjekt: x.prosjekt, frist: fraDato(x.frist), minutter: x.minutter, husarbeid: !!x.husarbeid, gjort: !!x.gjort, gjortTid: x.gjort || undefined, av: x.av }));
    case 'handleliste': return alle.map((x) => ({ id: x.id, tekst: x.tekst, ferdig: !!x.ferdig, kategori: x.kategori, av: x.av }));
    case 'huskeliste': return alle.map((x) => ({ id: x.id, tekst: x.tekst, ferdig: !!x.ferdig, frist: fraDato(x.frist) }));
    case 'vaer': { const s = alle[0]; return s ? [s.naa, ...(s.timer ?? []).filter((x: any) => x.tid > naa)].filter(Boolean).map((x: any, i: number) => ({ id: String(i), tid: x.tid, temp: Math.round(x.temp), nedbor: x.nedbor, vind: x.vind })) : []; }
    case 'vaerdager': return (alle[0]?.dager ?? []).map((x: any) => ({ id: x.dato, dato: fraDato(x.dato), min: Math.round(x.min), maks: Math.round(x.maks), nedbor: x.nedbor }));
    case 'beskjeder': return alle.map((x) => ({ id: x.id, fra: x.fra, tekst: x.tekst ?? 'Tegning', tid: x.tid, sett: !!x.sett })).sort((a, b) => b.tid - a.tid);
    case 'hus': return alle.map((x) => ({ id: x.id, navn: x.navn, slag: x.slag, rom: x.rom, tilstand: x.tilstand, batteri: tall(x.attr?.batteri) ?? tall(x.attr?.battery_level) }));
    case 'musikk': return alle.map((x) => ({ id: 'na', navn: x.navn, artist: x.artist, spiller: !!x.spiller }));
    case 'moter': return tid(alle.map((x) => ({ id: x.id, navn: x.navn, start: x.start, sted: x.sted, saker: x.saker?.length ?? 0 })), 'start');
    case 'penger': return alle.map((x) => ({ id: x.id, navn: x.navn, slag: x.slag, naa: x.naa, mal: x.mal, prosent: x.mal ? Math.round((x.naa / x.mal) * 100) : undefined }));
    case 'post': return alle.map((x) => ({ id: x.id, fra: x.fra, emne: x.emne, tid: x.tid }));
    default: return [];
  }
}

export function sil(rader: Rad[], hvor: Sil[] | undefined, naa: number): Rad[] {
  const lik = (a: Celle, b: Celle) => (typeof a === 'string' && typeof b === 'string' ? a.toLowerCase() === b.toLowerCase() : a === b);
  return rader.filter((r) => (hvor ?? []).every((s) => {
    const v = r[s.felt], t = Number(v);
    switch (s.er) {
      case 'lik': return lik(v, s.verdi);
      case 'ikke': return !lik(v, s.verdi);
      case 'over': return typeof v === 'number' && v > Number(s.verdi);
      case 'under': return typeof v === 'number' && v < Number(s.verdi);
      case 'inneholder': return typeof v === 'string' && v.toLowerCase().includes(String(s.verdi).toLowerCase());
      default: if (v === undefined) return false;
    }
    if (s.er === 'fremover') return t >= naa;
    const [fra, til] = s.er === 'idag' ? [dagstart(naa), dagstart(naa, 1)] : s.er === 'imorgen' ? [dagstart(naa, 1), dagstart(naa, 2)] : [ukestart(naa), ukestart(naa, 1)];
    return t >= fra && t < til;
  }));
}

export function hentRader(kort: string, hvor: Sil[] | undefined, a: Alt): { tilstand: Svar['tilstand']; rader: Rad[] } {
  const k = a.data[KATALOG[kort].fra];
  // Har kilden levert før, vises det mens den henter på nytt
  if (!k || (k.data === undefined && k.status !== 'klar')) return { tilstand: k?.status === 'klar' ? 'henter' : k?.status ?? 'mangler', rader: [] };
  if (k.status === 'laast' || k.status === 'mangler') return { tilstand: k.status, rader: [] };
  try { return { tilstand: 'klar', rader: sil(radene(kort, k.data, a.naa), hvor, a.naa) }; } catch { return { tilstand: 'feil', rader: [] }; }
}

export function regn(v: Verdi, a: Alt): Svar {
  const klar = (x: number | string | null, slag: Svar['slag'] = 'tall'): Svar => ({ tilstand: 'klar', v: x, slag });
  switch (v.slag) {
    case 'fast': return klar(v.tall);
    case 'dato': { const d = fraDato(v.dato)!; return klar(v.hva === 'til' ? dagerMellom(a.naa, d) : dagerMellom(d, a.naa), 'dager'); }
    case 'teller': {
      const mine = a.minne.logg.filter((g) => g.t === v.teller);
      if (v.hva === 'dagerSiden') return klar(mine.length ? Math.max(0, dagerMellom(mine[mine.length - 1].tid, a.naa)) : null, 'dager');
      const p = v.periode ?? 'alt', d = new Date(a.naa);
      const fra = p === 'idag' ? dagstart(a.naa) : p === 'uke' ? ukestart(a.naa) : p === 'maaned' ? maanedstart(a.naa) : p === 'aar' ? new Date(d.getFullYear(), 0, 1).getTime() : -Infinity;
      return klar(mine.filter((g) => g.tid >= fra).reduce((s, g) => s + g.n, 0) + (p === 'alt' ? a.minne.for[v.teller] ?? 0 : 0));
    }
    case 'kilde': {
      const { tilstand, rader } = hentRader(v.kilde, v.hvor, a);
      if (tilstand !== 'klar') return { tilstand, v: null };
      if (v.hva === 'antall') return klar(rader.length);
      const felt = KATALOG[v.kilde].felt[v.felt!];
      if (v.hva === 'forste') {
        const x = rader.find((r) => r[v.felt!] !== undefined)?.[v.felt!];
        return typeof x === 'boolean' ? klar(x ? 'Ja' : 'Nei', 'tekst') : klar(x ?? null, felt.slag === 'tid' ? 'tid' : felt.slag === 'tall' ? 'tall' : 'tekst');
      }
      const t = rader.map((r) => r[v.felt!]).filter((x): x is number => typeof x === 'number');
      if (!t.length) return klar(v.hva === 'sum' ? 0 : null);
      const sum = t.reduce((s, x) => s + x, 0);
      return klar(v.hva === 'sum' ? sum : v.hva === 'snitt' ? sum / t.length : v.hva === 'minst' ? Math.min(...t) : Math.max(...t));
    }
  }
}

export function stemmer(v: Vilkaar, a: Alt): boolean {
  const d = new Date(a.naa), min = d.getHours() * 60 + d.getMinutes();
  if ('dager' in v) return v.dager.includes(((d.getDay() + 6) % 7) + 1);
  if ('klokka' in v) {
    const m = (s: string) => Number(s.slice(0, 2)) * 60 + Number(s.slice(3));
    const f = m(v.klokka.fra), t = m(v.klokka.til);
    return f <= t ? min >= f && min < t : min >= f || min < t;
  }
  const { v: x } = regn(v.verdi, a);
  if (typeof x !== 'number') return false;
  return v.er === 'over' ? x > v.tall : v.er === 'under' ? x < v.tall : v.er === 'minst' ? x >= v.tall : v.er === 'hoyst' ? x <= v.tall : x === v.tall;
}

export function utseendet(b: Beskrivelse, a: Alt): { farge: string; symbol: string; tekst?: string } {
  return b.regler.filter((r: Regel) => r.naar.every((v) => stemmer(v, a))).reduce<{ farge: string; symbol: string; tekst?: string }>((u, r) => ({ farge: r.farge ?? u.farge, symbol: r.symbol ?? u.symbol, tekst: r.tekst ?? u.tekst }), { farge: b.farge, symbol: b.symbol });
}
/** Vises flisa nå? Vet vi det ikke ennå, vises den. */
export const vises = (b: Beskrivelse, a: Alt) => b.vis.every((v) => ('verdi' in v && regn(v.verdi, a).tilstand !== 'klar' ? true : stemmer(v, a)));

/** Punktene i en kurve, i rekkefølgen de står i kilden, og hvilke som er høyest og lavest. Merkene tegnes ved disse. */
export function kurve(rader: Rad[], felt: string, antall: number): { rader: Rad[]; v: number[]; hoyest: number; lavest: number } {
  const r = rader.filter((x) => typeof x[felt] === 'number').slice(0, antall), v = r.map((x) => Number(x[felt]));
  return { rader: r, v, hoyest: v.indexOf(Math.max(...v)), lavest: v.indexOf(Math.min(...v)) };
}

/** Søylene i en graf over en teller, eldst først */
export function soyler(teller: string, per: 'dag' | 'uke' | 'maaned', antall: number, a: Alt): { navn: string; n: number }[] {
  const start = per === 'dag' ? dagstart : per === 'uke' ? ukestart : maanedstart;
  return Array.from({ length: antall }, (_, i) => {
    const fra = start(a.naa, i - antall + 1), til = start(a.naa, i - antall + 2), d = new Date(fra);
    return { navn: per === 'dag' ? ['sø', 'ma', 'ti', 'on', 'to', 'fr', 'lø'][d.getDay()] : per === 'uke' ? `${d.getDate()}.${d.getMonth() + 1}` : MND[d.getMonth()], n: a.minne.logg.filter((g) => g.t === teller && g.tid >= fra && g.tid < til).reduce((s, g) => s + g.n, 0) };
  });
}

const UKE = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'];
const MND = ['jan', 'feb', 'mars', 'april', 'mai', 'juni', 'juli', 'aug', 'sep', 'okt', 'nov', 'des'];
export function naarTekst(ms: number, naa: number, klokke = true): string {
  const d = new Date(ms), n = dagerMellom(naa, ms), kl = `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
  const dag = n === 0 ? 'I dag' : n === 1 ? 'I morgen' : n === -1 ? 'I går' : n > 1 && n < 7 ? UKE[d.getDay()][0].toUpperCase() + UKE[d.getDay()].slice(1) : `${d.getDate()}. ${MND[d.getMonth()]}${d.getFullYear() === new Date(naa).getFullYear() ? '' : ` ${d.getFullYear()}`}`;
  return klokke && kl !== '00:00' ? `${dag} ${kl}` : dag;
}
export const tallTekst = (n: number) => { const r = Math.abs(n) >= 100 ? Math.round(n) : Math.round(n * 10) / 10; return (r < 0 ? '−' : '') + String(Math.abs(r)).replace('.', ',').replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0'); };
export function celleTekst(kort: string, felt: string, r: Rad, naa: number): string {
  const v = r[felt];
  if (v === undefined || v === '') return '';
  const slag = KATALOG[kort].felt[felt]?.slag;
  return typeof v === 'boolean' ? (v ? 'Ja' : 'Nei') : slag === 'tid' ? naarTekst(Number(v), naa, !r.heldag) : typeof v === 'number' ? tallTekst(v) + (kort === 'vaer' && felt === 'temp' || kort === 'vaerdager' && (felt === 'min' || felt === 'maks') ? '°' : '') : v;
}
