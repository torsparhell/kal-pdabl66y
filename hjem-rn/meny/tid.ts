import { createContext, useContext, useEffect, useMemo, useState } from 'react';
import type { Kilde, Vaersted } from '../fliser/data';
import type { FlisType } from '../fliser/typer';
import { lagButikk } from './lager';
import { veggvalg } from './veggvalg';

// «Spol fram» (Tor 28.12.2026 kl. 11.47): én felles tid for hele veggen. Flisene spør useTid() i stedet for Date.now().
// Bare visningen spoles. Regler, timere, lyder og alt som lagres, bruker alltid den ekte klokka.

export type Tid = {
  /** Tiden flisa skal vise, i millisekunder */
  naa: number;
  /** Sann mens veggen viser noe annet enn nå. Da kan ingenting krysses av eller endres. */
  framtid: boolean;
};
type Spol = { paa: boolean; til: number | null };
const spol = lagButikk<Spol>({ paa: false, til: null });
export const LENGST = 7 * 86400000;
let ur: ReturnType<typeof setTimeout> | undefined;
/** Så lenge veggen blir stående etter siste drag. 0: til han lukker. */
function vent() { clearTimeout(ur); const s = veggvalg().spolTid; if (s) ur = setTimeout(tilbakeTilNaa, s * 1000); }

export const useSpol = spol.bruk;
/** Settes av RNFlis for flisene som har noe å vise fram i tid. De andre (timere, spill) får alltid den ekte klokka, så ingenting ringer mens han spoler. */
export const SpolCtx = createContext(false);
export const erSpolt = () => spol.les().til !== null;
export function visSpol() { spol.sett({ paa: true, til: null }); vent(); }
export function spolTil(tid: number) {
  const til = Math.min(Date.now() + LENGST, tid);
  spol.sett({ paa: true, til: til <= Date.now() + 60000 ? null : til }); vent();
}
/** Tilbake til nå, og linja bort */
export function tilbakeTilNaa() { clearTimeout(ur); spol.sett({ paa: false, til: null }); }

/** `ms`: hvor ofte flisa trenger ny tid når den viser nå */
export function useTid(ms = 60000): Tid {
  const kan = useContext(SpolCtx), s = spol.bruk(), til = kan ? s.til : null;
  const [naa, sett] = useState(Date.now());
  useEffect(() => {
    if (til !== null) return;
    sett(Date.now());
    let u: ReturnType<typeof setTimeout>;
    const neste = () => { u = setTimeout(() => { sett(Date.now()); neste(); }, ms - (Date.now() % ms) + 5); };
    neste();
    return () => clearTimeout(u);
  }, [ms, til]);
  return til !== null ? { naa: til, framtid: true } : { naa, framtid: false };
}

/** Kildene som vet noe om dagene som kommer */
const FRAM = new Set(['vakter', 'kalender', 'vaer', 'moter', 'middag', 'tomming', 'soppel', 'avfall', 'hentes', 'oss', 'elisabethLedig', 'vaer.ferie', 'sol', 'himmel', 'ferie', 'fritid', 'frikjop']);
const ALLTID = new Set(['klokke', 'nedtelling']);
/** Har flisa noe å vise fram i tid? Ellers dempes den mens veggen er spolt. */
export const kanSpoles = (t?: FlisType) => !!t && (ALLTID.has(t.type) || t.kilder.some((k) => FRAM.has(k.replace('lager.', ''))));

const DAG = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'];
const to = (n: number) => String(n).padStart(2, '0');
export const kl = (t: number) => { const d = new Date(t); return `${to(d.getHours())}.${to(d.getMinutes())}`; };
const midt = (t: number) => new Date(t).setHours(12, 0, 0, 0);
export function dagord(t: number, fra = Date.now()) { const n = Math.round((midt(t) - midt(fra)) / 86400000); return n === 0 ? 'i dag' : n === 1 ? 'i morgen' : DAG[new Date(t).getDay()]; }
export function omord(t: number, fra = Date.now()) {
  const m = Math.round((t - fra) / 60000), h = Math.round(m / 60);
  return m < 60 ? `om ${m} min` : h < 36 ? `om ${h} ${h === 1 ? 'time' : 'timer'}` : `om ${Math.round(h / 24)} dager`;
}
export const stor = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);

export type Hurtig = { navn: string; ikon: string; tid: number };
export function hurtigvalg(naa: number, vakter?: { start: number }[]): Hurtig[] {
  const kveld = new Date(naa).setHours(19, 0, 0, 0), d = new Date(naa), ut: Hurtig[] = [];
  const paaDag = (dager: number, time: number) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + dager, time).getTime();
  ut.push(naa < kveld - 1800000 ? { navn: 'I kveld', ikon: 'moon.fill', tid: kveld } : { navn: 'I morgen kveld', ikon: 'moon.fill', tid: paaDag(1, 19) });
  const v = vakter?.map((x) => x.start).filter((x) => x - 90 * 60000 > naa && x < naa + LENGST).sort((a, b) => a - b)[0];
  if (v) ut.push({ navn: 'Før neste vakt', ikon: 'tram.fill', tid: v - 90 * 60000 });
  const u = d.getDay();
  ut.push(u !== 0 && u !== 6 ? { navn: 'Helga', ikon: 'sun.max.fill', tid: paaDag(6 - u, 11) } : { navn: 'Mandag', ikon: 'briefcase.fill', tid: paaDag(u === 0 ? 1 : 2, 8) });
  return ut;
}

/** Været slik varselet sier det blir på tidspunktet veggen viser. Uten spoling: det samme som kom inn. */
export function useVaerVed(k: Kilde<Vaersted[]>, naa: number): Kilde<Vaersted[]> {
  const { framtid } = useTid();
  return useMemo(() => {
    if (!framtid || !k.data) return k;
    return { ...k, data: k.data.map((s) => { const t = s.timer.filter((x) => x.tid >= naa - 3600000), n = t[0]; 
      if (n && n.tid - naa < 7 * 3600000) return { ...s, naa: n, timer: t };
      // Lenger fram enn timene rekker: dagen, og ingen timer
      const d = s.dager.find((x) => { const [a, m, dd] = x.dato.split('-').map(Number); return new Date(a, m - 1, dd).toDateString() === new Date(naa).toDateString(); });
      return d ? { ...s, naa: { tid: naa, temp: d.maks, nedbor: d.nedbor, symbol: d.symbol }, timer: [] } : s; }) };
  }, [k, naa, framtid]);
}
