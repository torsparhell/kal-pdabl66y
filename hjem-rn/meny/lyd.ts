import { les as tilstand, si, V } from '../bro';
import { hent } from './lager';

// Lydene og stille tider. En vegg har sine egne lyder; stille tider gjelder alltid foran.

export type Hendelse = 'trykk' | 'ferdig' | 'beskjed' | 'timer' | 'feiring' | 'dor';
export const HENDELSER: { id: Hendelse; navn: string; ikon: string; standard: string }[] = [
  { id: 'timer', navn: 'Timeren er ferdig', ikon: 'timer', standard: 'ring' },
  { id: 'beskjed', navn: 'Ny beskjed', ikon: 'message.fill', standard: 'pling' },
  { id: 'ferdig', navn: 'Noe er krysset av', ikon: 'checkmark.circle.fill', standard: 'ferdig' },
  { id: 'feiring', navn: 'Feiring', ikon: 'party.popper', standard: 'ferdig' },
  { id: 'dor', navn: 'Noen er ved døra', ikon: 'bell.fill', standard: 'ring' },
  { id: 'trykk', navn: 'Trykk på veggen', ikon: 'hand.tap.fill', standard: '' },
];
/** Lydene som finnes i appen i dag. Flere kommer fra kilden «lyder» (treklikk, stasjonspling …). */
export const LYDER = [{ v: '', navn: 'Ingen' }, { v: 'pling', navn: 'Pling' }, { v: 'ferdig', navn: 'Ferdig' }, { v: 'ring', navn: 'Ring' }, { v: 'tikk', navn: 'Tikk' }];
export type Lydvalg = { valg?: Partial<Record<Hendelse, string>>; stille?: boolean; fra?: number; til?: number; naarSover?: boolean; timerLikevel?: boolean; stemme?: string };
export const LYDSTANDARD = { stille: true, fra: 22, til: 7, naarSover: true, timerLikevel: true };
export const lydrad = () => `lyd.${tilstand().vegg ?? 'felles'}`;
const valgene = () => ({ ...LYDSTANDARD, ...hent<Lydvalg>(lydrad(), {}) });

export const innenfor = (time: number, fra: number, til: number) => (fra === til ? true : fra < til ? time >= fra && time < til : time >= fra || time < til);
let sover = false;
export function settSover(s: boolean) { sover = s; }
/** Skal veggen være stille nå? */
export function erStille(naa = new Date()) { const l = valgene(); return (l.naarSover && sover) || (l.stille && innenfor(naa.getHours(), l.fra, l.til)); }
export function spill(h: Hendelse) {
  const l = valgene();
  // Timeren kan få ringe i stille tid, men aldri når noen sover
  if (erStille() && !(h === 'timer' && l.timerLikevel && !(l.naarSover && sover))) return;
  const v = l.valg?.[h] ?? HENDELSER.find((x) => x.id === h)!.standard;
  lydNaa(v);
}
/** En lyd appen lager selv, eller en over nett (kilden «lyder» med `adresse`) */
function lydNaa(v: string) {
  if (!v) return;
  const adresse = (tilstand().rader[V + 'lyder'] as { v: string; adresse?: string }[] | undefined)?.find?.((x) => x.v === v)?.adresse;
  si({ type: 'lyd', navn: v, ...(adresse ? { adresse } : {}) });
}
/** Prøver en lyd fra Innstillinger, også i stille tid: han trykket selv */
export const prov = lydNaa;
export function lesOpp(tekst: string) { if (!erStille()) si({ type: 'les_opp', tekst: tekst.slice(0, 500), stemme: valgene().stemme }); }
