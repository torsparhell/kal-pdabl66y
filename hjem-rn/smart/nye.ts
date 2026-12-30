import type { Gjoremal, Vaersted } from '../fliser/data';
import { billetter, bursdager, dagerTil, maskiner, type Rad, type Reisen, sesongen, toget, uka } from '../fliser/nyregn';
import { type Kort, type Lenke, meldInn, type Situasjon } from './kort';

// Kortene fra flisene som kom 29.12.2026. Ingen av dem sendes til Claude: de har navn, steder eller planer i seg.
// Strømprisen har ikke noe kort: Tor har fastpris. Huker han av for den, vises hele flisa.
const to = (n: number) => String(n).padStart(2, '0'), kl = (t: number) => `${to(new Date(t).getHours())}:${to(new Date(t).getMinutes())}`;
const UKE = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'], MND = ['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'];
const stor = (s: string) => s.charAt(0).toUpperCase() + s.slice(1), datoen = (t: number) => `${UKE[new Date(t).getDay()]} ${new Date(t).getDate()}. ${MND[new Date(t).getMonth()]}`;
const om = (n: number) => (n === 0 ? 'I dag' : n === 1 ? 'I morgen' : `Om ${n} dager`), app = (navn: string, maal?: Record<string, unknown>): Lenke => ({ navn: 'app.aapne', data: { app: navn, ...(maal ? { maal } : {}) } });

/** Bare på dagene de tar toget, og kvelden før */
export function togkort(r: Reisen | undefined, s: Situasjon): Kort[] {
  const t = r?.dag ? toget(r, s.naa) : null;
  if (!r?.dag || !t) return [];
  const idag = dagerTil(new Date(`${r.dag.dato}T12:00`).getTime(), s.naa) === 0;
  if (!idag && !(t.plan && ['kveld', 'natt'].includes(s.del))) return [];
  const naert = idag && t.om <= 90;
  return [{ id: 'tog:neste', flis: 'nestetog', motiv: { id: 'togtur', n: 0 }, tittel: 'Neste tog', vekt: naert ? (t.om <= 45 ? 94 : 82) : idag ? 60 : 61, grunn: `${r.dag.hvem} skal inn til byen.`,
    vis: { ikon: 'tram.fill', stort: naert ? (t.om < 1 ? 'Gå nå' : `${t.om} min`) : kl(t.tog.avgang), ...(naert ? { enhet: r.dag.hvem === 'Tor' ? 'til du må gå' : `til ${r.dag.hvem} må gå` } : { enhet: `${idag ? 'I dag' : 'I morgen'}, gå ${kl(t.gaa)}` }), under: `${r.dag.hvem}: ${r.dag.hva}`, punkter: [{ tekst: 'Toget går', hoyre: kl(t.tog.avgang) }, { tekst: `Framme ${r.til}`, hoyre: kl(t.tog.framme) }] } }];
}
export function bursdagskort(l: Rad[] | undefined, s: Situasjon): Kort[] {
  const f = Array.isArray(l) ? bursdager(l, s.naa) : [], x = f[0];
  if (!x || x.om > 14) return [];
  return [{ id: 'bursdag:neste', flis: 'bursdager', motiv: { id: 'bursdag' }, tittel: 'Bursdag', vekt: x.om === 0 ? 88 : x.om <= 3 ? 60 : x.om <= 7 ? 48 : 36, grunn: x.om === 0 ? 'Det er bursdag i dag.' : 'Det er snart bursdag.', vis: { ikon: 'birthday.cake.fill', stort: x.navn, enhet: om(x.om), under: stor(datoen(x.tid)), punkter: f.slice(1, 3).filter((y) => y.om <= 45).map((y) => ({ tekst: y.navn, hoyre: om(y.om) })) } }];
}
export function billettkort(l: Rad[] | undefined, s: Situasjon): Kort[] {
  const x = Array.isArray(l) ? billetter(l, s.naa)[0] : undefined;
  if (!x || x.om > 31) return [];
  return [{ id: 'billett:neste', flis: 'billetter', motiv: { tittel: /fly/i.test(x.navn) ? x.navn : `konsert ${x.navn}` }, tittel: 'Billetter', vekt: x.om <= 0 ? 86 : x.om <= 3 ? 58 : x.om <= 14 ? 40 : 33, grunn: 'Du har noe å glede deg til.', vis: { ikon: 'ticket.fill', lenke: app('almanakk'), stort: x.navn, enhet: om(Math.max(0, x.om)), under: `${stor(datoen(x.tid))}${x.heldag ? '' : ` ${kl(x.tid)}`}` } }];
}
export function maskinkort(hus: unknown[] | undefined): Kort[] {
  const l = (Array.isArray(hus) ? maskiner(hus as never[]) : []).filter((m) => m.tilstand === 'gaar' || m.tilstand === 'ferdig'), x = l[0], tid = (m: typeof x) => (m.tilstand === 'ferdig' ? 'Ferdig' : m.igjen ? `${m.igjen} min` : 'I gang');
  if (!x) return [];
  return [{ id: `maskin:${x.navn.toLowerCase()}`, flis: 'maskinene', motiv: { tittel: x.navn }, tittel: x.navn, vekt: x.tilstand === 'ferdig' ? 66 : 45, grunn: x.tilstand === 'ferdig' ? 'Maskinen er ferdig og kan tømmes.' : 'Maskinen går.', vis: { ikon: x.ikon, stort: tid(x), enhet: x.navn, punkter: l.slice(1).map((m) => ({ tekst: m.navn, hoyre: tid(m) })) } }];
}
/** Søndag kveld og mandag morgen */
export function ukekort(gjort: { done_at?: string }[] | undefined, okter: { start: number }[] | undefined, s: Situasjon): Kort[] {
  const d = new Date(s.naa), sondag = d.getDay() === 0 && d.getHours() >= 16;
  if (!Array.isArray(gjort) || !(sondag || (d.getDay() === 1 && s.del === 'morgen'))) return [];
  const u = uka(gjort, okter ?? [], s.naa);
  if (u.sum < 3) return [];
  return [{ id: 'uka:gikk', flis: 'ukasomgikk', motiv: { id: 'gjort' }, tittel: 'Uka som gikk', vekt: sondag ? 65 : 46, grunn: 'Det er dette du fikk til denne uka.', vis: { ikon: 'trophy.fill', stort: String(u.sum), enhet: 'ting gjort', ...(u.best ? { under: `Flest på ${UKE[new Date(u.best).getDay()]}` } : {}), serie: u.dager.map((x) => x.antall), ...(u.okter ? { punkter: [{ tekst: 'Trening', hoyre: `${u.okter} ${u.okter === 1 ? 'økt' : 'økter'}` }] } : {}) } }];
}
export function sesongkort(vaer: Vaersted[] | undefined, gjoremal: Gjoremal[] | undefined, s: Situasjon): Kort[] {
  const l = sesongen(Array.isArray(vaer) ? vaer[0] : undefined, Array.isArray(gjoremal) ? gjoremal : [], s.naa).filter((x) => x.naa), x = l[0];
  if (!x) return [];
  return [{ id: `sesong:${x.id}`, flis: 'sesongen', motiv: { tittel: /dekk/.test(x.id) ? 'dekkskift' : x.navn }, tittel: 'Sesongen', vekt: x.gm ? 47 : 39, passer: ['morgen', 'dag', 'kveld'], grunn: 'Årstida og varselet sier at det passer nå.', ...(x.gm ? { gjelder: ['gm:' + x.gm] } : {}), vis: { ikon: x.ikon, ...(x.gm ? { lenke: app('gjoreliste', { sted: 'task', felt: { id: x.gm } }) } : {}), stort: x.navn, under: x.hvorfor, punkter: l.slice(1, 3).map((y) => ({ tekst: y.navn })) } }];
}
type Maaler = { id: string; tilstand: string };
export function stromkort(hus: Maaler[] | undefined, bruk: { id: string; idag: number; naa?: number }[] | undefined): Kort[] {
  const m = Array.isArray(hus) ? hus.find((e) => /^sensor\.power_/.test(e.id) && !/production|factor/.test(e.id)) : undefined, b = Array.isArray(bruk) ? bruk.find((x) => x.naa !== undefined) : undefined, w = Number(m?.tilstand ?? NaN), v = Number.isFinite(w) && m?.tilstand !== '' ? w : b?.naa;
  if (v === undefined || !Number.isFinite(v)) return [];
  const mye = v >= 10000;
  return [{ id: 'strom:naa', lav: true, flis: 'husstrom', tittel: 'Strøm nå', vekt: mye ? 47 : 33, grunn: mye ? 'Huset bruker mye strøm akkurat nå.' : 'Så mye bruker huset akkurat nå.', vis: { ikon: 'bolt.fill', stort: `${(v / 1000).toFixed(1).replace('.', ',')} kW`, ...(b ? { under: `${b.idag.toFixed(b.idag < 10 ? 1 : 0).replace('.', ',')} kWh i dag` } : {}) } }];
}

const ny = (flis: string, navn: string, farge: string, ikon: string, kilder: string[], kort: (d: Record<string, any>, s: Situasjon) => Kort[], kunTor = true) => meldInn({ flis, navn, farge, ikon, kilder, kunTor, kort });
ny('nestetog', 'Neste tog', '#6F4FB8', 'tram.fill', ['reise'], (d, s) => togkort(d.reise, s));
ny('bursdager', 'Bursdager', '#B84A70', 'birthday.cake.fill', ['bursdager'], (d, s) => bursdagskort(d.bursdager, s));
ny('billetter', 'Billetter', '#9A3A5C', 'ticket.fill', ['billetter'], (d, s) => billettkort(d.billetter, s));
ny('maskinene', 'Maskinene', '#2F86CF', 'washer.fill', ['hus'], (d) => maskinkort(d.hus), false);
ny('ukasomgikk', 'Uka som gikk', '#2C9A78', 'trophy.fill', ['uka.gjort', 'okter'], (d, s) => ukekort(d['uka.gjort'], d.okter, s));
ny('sesongen', 'Sesongen', '#A8701E', 'leaf.fill', ['vaer', 'gjoremal'], (d, s) => sesongkort(d.vaer, d.gjoremal, s), false);
ny('husstrom', 'Strømbruk', '#2F7FA8', 'bolt.fill', ['hus', 'hus.strom'], (d) => stromkort(d.hus, d['hus.strom']), false);
