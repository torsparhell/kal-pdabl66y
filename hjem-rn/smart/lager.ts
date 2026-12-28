import { husk, les } from '../bro';
import type { Kilde } from '../fliser/data';
import { boble } from '../meny/butikk';
import { hent, skriv, useLager } from '../meny/lager';
import { alleGivere, erHelseflis, type Kort, samle, type Situasjon } from './kort';
import { type Laert, lesLaert, type Minne, sjeldnere, tilRegi, TOMT, trykket } from './motor';
import { type Dagen, kanSendes, lesKiValg, lesRegi, type Sendekort, vask } from './regi/regi';

// Det smartflisene husker. Lært, valgene og planen er felles for alle veggene; hva som står nå, er for hver skjerm.

export const laert = (): Laert => lesLaert(hent('smart.laert', null));
export const settLaert = (l: Laert) => skriv('smart.laert', l);
export const likte = (id: string) => settLaert(trykket(laert(), id, Date.now()));
export function visSjeldnere(k: Kort) { const for_ = laert(); settLaert(sjeldnere(for_, k.id, Date.now())); boble(`«${k.tittel}» kommer sjeldnere`, () => settLaert(for_)); }
export function glemAlt() { const for_ = laert(); settLaert({}); boble('Den har glemt hva du liker', () => settLaert(for_)); }

export function minnet(flis: string): Minne { try { const m = JSON.parse(les().husk['smart.' + flis] ?? '') as Minne; return m && typeof m.siden === 'number' && m.stod && typeof m.stod === 'object' ? m : TOMT; } catch { return TOMT; } }
export const settMinne = (flis: string, m: Minne) => husk('smart.' + flis, JSON.stringify(m));

/** Det som ligger klart, men ikke vises i menyene ennå (Tor 28.12.2026 kl. 12.32: begynn med ÉN Smartflis). Slås på i raden «smart.brytere». */
export type Brytere = { /** «Smart» som utseende på de enkelte flisene */ utseende: boolean; /** «Foreslå oppsett for veggen» */ vegg: boolean };
export const brytere = (): Brytere => { const b = hent<Partial<Brytere> | null>('smart.brytere', null); return { utseende: b?.utseende === true, vegg: b?.vegg === true }; };

export const kiValg = () => { const v = lesKiValg(hent('ki', null)); return { ...v, forslagVegg: v.forslagVegg && brytere().vegg }; };
export const settKiValg = (e: object) => skriv('ki', { ...lesKiValg(hent('ki', null)), ...e });
export function useKiValg() { useLager(); return kiValg(); }
/** Planen gjelder bare når bryteren er på og svaret er ferskt */
export const regien = (naa: number) => (kiValg().paa ? lesRegi(hent('smart.regi', null), naa) : null);

const UKE = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'], to = (n: number) => String(n).padStart(2, '0');
export function dagen(s: Situasjon): Dagen {
  const d = new Date(s.naa), midt = (t: number) => new Date(t).setHours(12, 0, 0, 0), har = (n: number) => s.vakter.some((v) => v.start > s.naa && Math.round((midt(v.start) - midt(s.naa)) / 86400000) === n);
  return { ukedag: UKE[d.getDay()], kl: `${to(d.getHours())}:${to(d.getMinutes())}`, vakt: s.paaVakt ? 'pågår' : har(0) ? 'i dag' : har(1) ? 'i morgen' : 'ingen' };
}
/** Raden «smart.kort»: det serveren sender videre når klokka er der. Ferdig vasket. */
export type Meldt = { tid: number; dagen: Dagen; kort: Sendekort[]; typer: string[] };
let sist = { merke: '', tid: 0 };
/** Skrives bare når Claude er slått på, og høyst hvert tiende minutt. `straks`: han trykket «Tenk på nytt nå». */
export function meldKort(d: Record<string, Kilde<unknown>>, s: Situasjon, typer: string[], straks = false): boolean {
  if (!kiValg().paa) return false;
  const kort = vask(tilRegi(samle(alleGivere().map((g) => g.flis).filter((f) => kanSendes(f) && !erHelseflis(f)), d, s), laert(), s.naa)), merke = JSON.stringify(kort);
  if (!kort.length) return false;
  if (!straks && (s.naa - sist.tid < 600000 || (merke === sist.merke && s.naa - sist.tid < 3 * 3600000))) return true;
  sist = { merke, tid: s.naa };
  skriv('smart.kort', { tid: s.naa, dagen: dagen(s), kort, typer: kiValg().forslagVegg ? typer.filter(kanSendes).slice(0, 40) : [] } satisfies Meldt);
  return true;
}
