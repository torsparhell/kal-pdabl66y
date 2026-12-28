import { useEffect, useRef } from 'react';
import { husk, les, si, useTilstand } from '../bro';
import { type Hendelse, type Laat, useKilde, utfor, type Vaersted, type Vakt } from '../fliser/data';
import { fliser as veggFliser, kjorStemning, oppsettFliser, settVisning, stemninger, visning, veggId, type VeggStil } from './vegg';
import type { TemaId } from '../tema/temaer';
import { TEMAER } from '../tema/temaer';
import { boble } from './butikk';
import { feir } from './feir';
import { finnType, katalog } from './katalog';
import { hent, lagButikk, skriv } from './lager';
import { lesOpp } from './lyd';
import { plasser } from './plass';
import { dagord, kl } from './tid';

// «Når – så»-regler Tor bygger selv. En regel går én gang når det den venter på begynner, og kan gå tilbake når det er over.

export type Felt = { id: string; navn: string; slag: 'ett' | 'tall' | 'dager' | 'kl' | 'flis' | 'stemning' | 'tema' | 'tekst' | 'liste' | 'oppsett'; mulige?: { v: string; navn: string }[]; standard: any; min?: number; maks?: number; steg?: number; enhet?: string };
export type Verdier = Record<string, any>;
export type Ktx = {
  naa: number; vakter: Vakt[]; kalender: Hendelse[]; vaer?: Vaersted; laat?: Laat; besok: boolean; naer: boolean; sistRort: number;
  sover: boolean; timer: boolean; forsteTrykk: number; enheter: { id: string; tilstand: string }[]; tast?: { nr: string; tid: number };
};
export type Naar = { id: string; navn: string; ikon: string; farge: string; felt: Felt[]; kilde?: string; tekst: (v: Verdier) => string; aktiv: (v: Verdier, k: Ktx) => boolean };
export type Saa = { id: string; navn: string; ikon: string; farge: string; felt: Felt[]; tekst: (v: Verdier) => string; /** Svarer med hvordan det går tilbake */ gjor: (v: Verdier, r: Regel) => Promise<(() => void) | void> | (() => void) | void };
export type Regel = { id: string; paa: boolean; naar: string; naarV: Verdier; saa: string; saaV: Verdier; tilbake: boolean; vegg: string };

const T = 3600000, dag = (t: number) => new Date(t).toDateString();
const SLAG = [{ v: 'alle', navn: 'En vakt' }, { v: 'tidlig', navn: 'Tidligvakt' }, { v: 'sen', navn: 'Senvakt' }, { v: 'natt', navn: 'Nattevakt' }];
const slagnavn = (v: string) => SLAG.find((s) => s.v === v)?.navn.toLowerCase() ?? 'vakt';
const passer = (v: Vakt, s: string) => s === 'alle' || v.slag === s;
export const UKE = ['M', 'T', 'O', 'T', 'F', 'L', 'S'], UKENAVN = ['mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag', 'søndag'];
export const dagtekst = (d?: number[]) => (!d?.length || d.length === 7 ? 'hver dag' : d.length === 5 && !d.includes(5) && !d.includes(6) ? 'hverdager' : d.length === 2 && d.includes(5) && d.includes(6) ? 'i helga' : [...d].sort().map((x) => UKENAVN[x]).join(', '));
const klt = (n: number) => `${String(Math.floor(n)).padStart(2, '0')}.${String(Math.round((n % 1) * 60)).padStart(2, '0')}`;

export const NAAR: Naar[] = [
  { id: 'kl', navn: 'Klokka blir …', ikon: 'clock.fill', farge: '#1C4E80', felt: [{ id: 'kl', navn: 'Klokka', slag: 'kl', standard: 7 }, { id: 'dager', navn: 'Dager', slag: 'dager', standard: [] }], tekst: (v) => `klokka er ${klt(v.kl)} ${dagtekst(v.dager)}`,
    aktiv: (v, k) => { const d = new Date(k.naa), t = d.getHours() + d.getMinutes() / 60, u = (d.getDay() + 6) % 7; return t >= v.kl && t < v.kl + 1 && (!v.dager?.length || v.dager.includes(u)); } },
  { id: 'vakt', navn: 'Jeg har vakt i morgen', ikon: 'tram.fill', farge: '#5E3AA8', kilde: 'vakter', felt: [{ id: 'slag', navn: 'Vakt', slag: 'ett', mulige: SLAG, standard: 'tidlig' }, { id: 'fra', navn: 'Fra klokka kvelden før', slag: 'kl', standard: 18 }], tekst: (v) => `det er ${slagnavn(v.slag)} i morgen, fra kl. ${klt(v.fra)}`,
    aktiv: (v, k) => { const d = new Date(k.naa), m = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1).getTime(); return d.getHours() + d.getMinutes() / 60 >= v.fra && k.vakter.some((x) => dag(x.start) === dag(m) && passer(x, v.slag)); } },
  { id: 'forvakt', navn: 'Jeg skal snart på vakt', ikon: 'figure.walk.departure', farge: '#A85A14', kilde: 'vakter', felt: [{ id: 'slag', navn: 'Vakt', slag: 'ett', mulige: SLAG, standard: 'alle' }, { id: 'timer', navn: 'Tid før', slag: 'tall', min: 1, maks: 12, enhet: 't', standard: 2 }], tekst: (v) => `det er ${v.timer} t til ${slagnavn(v.slag)}`,
    aktiv: (v, k) => k.vakter.some((x) => passer(x, v.slag) && x.start > k.naa && x.start - k.naa <= v.timer * T) },
  { id: 'hjemme', navn: 'Jeg er nettopp hjemme', ikon: 'house.fill', farge: '#1F7A4D', kilde: 'vakter', felt: [{ id: 'timer', navn: 'Så lenge etter vakta', slag: 'tall', min: 1, maks: 8, enhet: 't', standard: 3 }], tekst: (v) => `vakta er over, i ${v.timer} t`,
    aktiv: (v, k) => k.vakter.some((x) => k.naa > x.slutt && k.naa - x.slutt < v.timer * T) },
  { id: 'fri', navn: 'Det er første fridag', ikon: 'sun.max.fill', farge: '#8A6A00', kilde: 'vakter', felt: [], tekst: () => 'det er første fridag',
    aktiv: (_, k) => { const d = new Date(k.naa), ig = new Date(d.getFullYear(), d.getMonth(), d.getDate() - 1).getTime(); return k.vakter.some((x) => dag(x.start) === dag(ig)) && !k.vakter.some((x) => dag(x.start) === dag(k.naa) || (x.slutt > k.naa && x.start < k.naa)); } },
  { id: 'avtale', navn: 'En avtale nærmer seg', ikon: 'calendar', farge: '#C2410C', kilde: 'kalender', felt: [{ id: 'min', navn: 'Tid før', slag: 'tall', min: 10, maks: 120, steg: 10, enhet: 'min', standard: 30 }], tekst: (v) => `en avtale starter om ${v.min} min`,
    aktiv: (v, k) => k.kalender.some((h) => !h.heldag && h.start > k.naa && h.start - k.naa <= v.min * 60000) },
  { id: 'vaer', navn: 'Været blir …', ikon: 'cloud.rain.fill', farge: '#2F6FA8', kilde: 'vaer', felt: [{ id: 'hva', navn: 'Vær', slag: 'ett', mulige: [{ v: 'regn', navn: 'Regn' }, { v: 'sno', navn: 'Snø' }, { v: 'kaldt', navn: 'Under null' }, { v: 'varmt', navn: 'Over 20°' }], standard: 'regn' }], tekst: (v) => ({ regn: 'det regner de neste tre timene', sno: 'det snør de neste tre timene', kaldt: 'det er under null ute', varmt: 'det er over 20 grader ute' }[v.hva as string] ?? ''),
    aktiv: (v, k) => { const w = k.vaer; if (!w) return false; if (v.hva === 'kaldt') return w.naa.temp < 0; if (v.hva === 'varmt') return w.naa.temp > 20; const n = w.timer.filter((t) => t.tid > k.naa - T && t.tid < k.naa + 3 * T && t.nedbor > 0.1); return v.hva === 'sno' ? n.some((t) => t.temp <= 0.5 || /snow|snø/.test(t.symbol)) : n.some((t) => t.temp > 0.5); } },
  { id: 'musikk', navn: 'Musikken spiller', ikon: 'music.note', farge: '#AE3D57', kilde: 'musikk', felt: [], tekst: () => 'musikken spiller', aktiv: (_, k) => !!k.laat?.spiller },
  { id: 'timer', navn: 'Timeren ringer', ikon: 'timer', farge: '#A8432A', felt: [], tekst: () => 'timeren ringer', aktiv: (_, k) => k.timer },
  { id: 'besok', navn: 'Vi har besøk', ikon: 'person.2.fill', farge: '#8E2F63', felt: [], tekst: () => 'Besøk er på', aktiv: (_, k) => k.besok },
  { id: 'naer', navn: 'Veggen åpnes', ikon: 'lock.open.fill', farge: '#0F6E6E', felt: [], tekst: () => 'veggen er åpen', aktiv: (_, k) => k.naer },
  { id: 'morgen', navn: 'Første trykk om morgenen', ikon: 'sunrise.fill', farge: '#B06A00', felt: [{ id: 'fra', navn: 'Tidligst', slag: 'kl', standard: 5 }], tekst: (v) => `noen rører veggen første gang etter kl. ${klt(v.fra)}`,
    aktiv: (v, k) => { const f = new Date(k.naa).setHours(Math.floor(v.fra), 0, 0, 0); return k.forsteTrykk >= f && k.naa - k.forsteTrykk < 10 * 60000; } },
  { id: 'rolig', navn: 'Ingen har rørt veggen', ikon: 'moon.zzz.fill', farge: '#3A3A3C', felt: [{ id: 'min', navn: 'På', slag: 'tall', min: 10, maks: 240, steg: 10, enhet: 'min', standard: 60 }], tekst: (v) => `ingen har rørt veggen på ${v.min} min`, aktiv: (v, k) => k.sistRort > 0 && k.naa - k.sistRort > v.min * 60000 },
  { id: 'sover', navn: 'Noen sover', ikon: 'bed.double.fill', farge: '#3B3A78', kilde: 'sover', felt: [], tekst: () => 'noen sover', aktiv: (_, k) => k.sover },
  { id: 'stovsuger', navn: 'Støvsugeren er i gang', ikon: 'fan.fill', farge: '#4E5A64', kilde: 'hus', felt: [], tekst: () => 'støvsugeren er i gang', aktiv: (_, k) => k.enheter.some((e) => /vacuum|stovsug/.test(e.id) && /cleaning|suger|på/.test(e.tilstand)) },
  { id: 'tast', navn: 'En tast på tastaturet', ikon: 'keyboard.fill', farge: '#40708C', kilde: 'tast', felt: [{ id: 'nr', navn: 'Tast', slag: 'ett', mulige: ['1', '2', '3', '4'].map((v) => ({ v, navn: v })), standard: '1' }], tekst: (v) => `noen trykker ${v.nr} på tastaturet`, aktiv: (v, k) => k.tast?.nr === v.nr && k.naa - k.tast!.tid < 5000 },
];

/** Alt som gjelder veggen, legges oppå. Regelens eget oppsett tas bort igjen når den går tilbake. */
function oppaa(r: Regel, navn: string, ikon: string, e: { fliser?: ReturnType<typeof veggFliser>; stil?: Partial<VeggStil>; stor?: string }) {
  const for_ = visning(), fra = 'regel:' + r.id;
  // Ingen boble: stripa på veggen forklarer hvorfor, og har «Gå tilbake» og «Slå av regelen»
  settVisning({ navn, ikon, fra, grunn: grunnFor(r, navn), stor: e.stor, fliser: e.fliser ?? for_?.fliser, stil: { ...for_?.stil, ...e.stil }, til: for_?.til, for_: for_?.fra === fra ? for_.for_ : for_ });
  return () => { if (visning()?.fra === fra) settVisning(visning()?.for_ ?? null); };
}
const grunnFor = (r: Regel, navn: string) => `${navn} fordi ${NAAR.find((n) => n.id === r.naar)?.tekst(r.naarV) ?? 'en regel er på'}`;
const flisnavn = (t: string) => finnType(t)?.navn ?? les().typer.find((x) => x.type === t)?.navn ?? 'flisa';

export const SAA: Saa[] = [
  { id: 'stemning', navn: 'Bytt stemning', ikon: 'sparkles', farge: '#5E3AA8', felt: [{ id: 'stemning', navn: 'Stemning', slag: 'stemning', standard: 'morgen' }], tekst: (v) => `bytt til ${stemninger().find((s) => s.id === v.stemning)?.navn ?? ''}`, gjor: (v, r) => kjorStemning(v.stemning, { grunn: grunnFor(r, stemninger().find((s) => s.id === v.stemning)?.navn ?? 'Veggen'), fra: 'regel:' + r.id, kalender: sist.kalender }) },
  { id: 'overst', navn: 'Legg en flis øverst', ikon: 'arrow.up.to.line', farge: '#1C4E80', felt: [{ id: 'flis', navn: 'Flis', slag: 'flis', standard: '' }], tekst: (v) => `legg ${flisnavn(v.flis)} øverst`, gjor: (v, r) => { const l = veggFliser(), f = l.find((x) => x.type === v.flis || x.id === v.flis); if (!f || (f.x === 0 && f.y === 0)) return; const etter = plasser(l, { ...f, x: 0, y: 0 }); if (etter) return oppaa(r, `${flisnavn(f.type)} ligger øverst`, 'arrow.up.to.line', { fliser: etter }); } },
  { id: 'stor', navn: 'Gjør en flis stor', ikon: 'arrow.up.left.and.arrow.down.right', farge: '#0F6E6E', felt: [{ id: 'flis', navn: 'Flis', slag: 'flis', standard: '' }], tekst: (v) => `gjør ${flisnavn(v.flis)} stor`, gjor: (v, r) => { const f = veggFliser().find((x) => x.type === v.flis || x.id === v.flis); if (f) return oppaa(r, `${flisnavn(f.type)} er stor`, 'arrow.up.left.and.arrow.down.right', { stor: f.id }); } },
  { id: 'oppsett', navn: 'Vis en lagret vegg', ikon: 'bookmark.fill', farge: '#1F7A4D', felt: [{ id: 'oppsett', navn: 'Vegg', slag: 'oppsett', standard: '' }], tekst: (v) => (v.oppsett ? `vis ${hent<{ navn?: string } | null>(v.oppsett.replace(':', '.'), null)?.navn ?? 'veggen'}` : 'vis en lagret vegg'), gjor: (v, r) => { const f = oppsettFliser(v.oppsett); if (f) return oppaa(r, hent<{ navn?: string } | null>('lagret.' + v.oppsett.slice(7), null)?.navn ?? 'Veggen', 'bookmark.fill', { fliser: f }); } },
  { id: 'tema', navn: 'Bytt tema', ikon: 'paintpalette.fill', farge: '#7A2B5C', felt: [{ id: 'tema', navn: 'Tema', slag: 'tema', standard: 'lokforer' }], tekst: (v) => `bytt tema til ${TEMAER.find((t) => t.id === v.tema)?.navn ?? ''}`, gjor: (v, r) => oppaa(r, TEMAER.find((t) => t.id === v.tema)?.navn ?? 'Tema', 'paintpalette.fill', { stil: { tema: v.tema as TemaId } }) },
  { id: 'omslag', navn: 'Farg veggen etter omslaget', ikon: 'photo.artframe', farge: '#AE3D57', felt: [], tekst: () => 'farg veggen etter omslaget', gjor: (_, r) => oppaa(r, 'Veggen følger musikken', 'music.note', { stil: { bak: { slag: 'omslag' }, glass: true } }) },
  { id: 'lys', navn: 'Endre lyset', ikon: 'lightbulb.fill', farge: '#8A6A00', felt: [{ id: 'prosent', navn: 'Lysstyrke', slag: 'tall', min: 0, maks: 100, steg: 10, enhet: '%', standard: 40 }], tekst: (v) => (v.prosent ? `sett lyset på ${v.prosent} %` : 'slå av lyset'), gjor: async (v) => { const k = await utfor('hus.lysnivaa', { prosent: v.prosent }); boble(k.ok ? (v.prosent ? `Lyset er på ${v.prosent} %` : 'Lyset er av') : 'Lyset svarte ikke', k.angre); return k.angre; } },
  { id: 'musikk', navn: 'Start eller stopp musikk', ikon: 'play.fill', farge: '#8E2F63', felt: [{ id: 'gjor', navn: 'Musikken', slag: 'ett', mulige: [{ v: 'spill', navn: 'Start' }, { v: 'pause', navn: 'Stopp' }], standard: 'spill' }, { id: 'liste', navn: 'Spilleliste', slag: 'liste', standard: '' }], tekst: (v) => (v.gjor === 'pause' ? 'stopp musikken' : 'start musikken'), gjor: async (v) => { const k = await utfor(v.gjor === 'pause' ? 'musikk.pause' : 'musikk.spill', { liste: v.liste || undefined }); if (!k.ok) boble('Musikken svarte ikke'); return k.angre; } },
  { id: 'dag', navn: 'Les opp dagen', ikon: 'speaker.wave.2.fill', farge: '#A85A14', felt: [], tekst: () => 'les opp dagen', gjor: () => { lesOpp(dagenITekst(sist)); } },
  { id: 'les', navn: 'Les opp en setning', ikon: 'text.bubble.fill', farge: '#2F6FA8', felt: [{ id: 'tekst', navn: 'Setning', slag: 'tekst', standard: '' }], tekst: (v) => (v.tekst ? `si «${v.tekst}»` : 'si en setning'), gjor: (v) => { if (v.tekst) lesOpp(v.tekst); } },
  { id: 'feir', navn: 'Feir', ikon: 'party.popper.fill', farge: '#A8432A', felt: [{ id: 'tekst', navn: 'Tekst', slag: 'tekst', standard: 'Hurra!' }], tekst: () => 'feir', gjor: (v) => { feir(v.tekst || 'Hurra!'); } },
  { id: 'demp', navn: 'Demp skjermen', ikon: 'sun.min.fill', farge: '#3A3A3C', felt: [{ id: 'prosent', navn: 'Lysstyrke', slag: 'tall', min: 5, maks: 100, steg: 5, enhet: '%', standard: 20 }], tekst: (v) => `sett skjermen på ${v.prosent} %`, gjor: (v) => { si({ type: 'lysstyrke', v: v.prosent / 100 }); return () => si({ type: 'lysstyrke', v: 1 }); } },
];

export const regler = () => hent<Regel[]>('regler', []);
export const settRegler = (r: Regel[]) => skriv('regler', r);
/** «Slå av denne regelen» fra stripa på veggen */
export function slaaAvRegel(id: string) {
  const for_ = regler(), v = visning();
  settRegler(for_.map((r) => (r.id === id ? { ...r, paa: false } : r)));
  if (v?.fra === 'regel:' + id) settVisning(v.for_ ?? null);
  boble('Regelen er av', () => { settRegler(for_); if (v) settVisning(v); });
}
export const standardV = (f: Felt[]): Verdier => Object.fromEntries(f.map((x) => [x.id, x.slag === 'flis' ? veggFliser()[0]?.type ?? katalog()[0]?.type ?? '' : x.standard]));
/** Forslag han kan slå på med ett trykk */
export const FORSLAG: Omit<Regel, 'id' | 'paa' | 'vegg'>[] = [
  { naar: 'vakt', naarV: { slag: 'tidlig', fra: 18 }, saa: 'overst', saaV: { flis: 'jobb' }, tilbake: true },
  { naar: 'musikk', naarV: {}, saa: 'omslag', saaV: {}, tilbake: true },
  { naar: 'timer', naarV: {}, saa: 'stor', saaV: { flis: 'timer' }, tilbake: true },
  { naar: 'morgen', naarV: { fra: 5 }, saa: 'dag', saaV: {}, tilbake: false },
  { naar: 'fri', naarV: {}, saa: 'stemning', saaV: { stemning: 'ferie' }, tilbake: true },
  { naar: 'forvakt', naarV: { slag: 'alle', timer: 2 }, saa: 'stemning', saaV: { stemning: 'morgen' }, tilbake: true },
];

let sist: Ktx = { naa: 0, vakter: [], kalender: [], besok: false, naer: false, sistRort: 0, sover: false, timer: false, forsteTrykk: 0, enheter: [] };
export const forsteTrykkB = lagButikk(0);
/** Kalles av veggen ved hvert trykk */
export function rort() { const f = forsteTrykkB.les(); if (new Date(f).toDateString() !== new Date().toDateString() || new Date(f).getHours() < 4) forsteTrykkB.sett(Date.now()); }

export function dagenITekst(k: Ktx): string {
  const h = new Date(k.naa).getHours(), ut = [h < 11 ? 'God morgen.' : h < 18 ? 'Hei.' : 'God kveld.', `Klokka er ${kl(k.naa).replace('.', ' ')}.`];
  if (k.vaer) { const ned = k.vaer.timer.filter((t) => t.tid > k.naa && t.tid < k.naa + 12 * T).reduce((a, t) => a + t.nedbor, 0); ut.push(`Det er ${Math.round(k.vaer.naa.temp)} grader ute${ned > 0.5 ? ', og det kommer nedbør i dag' : ''}.`); }
  const v = k.vakter.filter((x) => x.start > k.naa).sort((a, b) => a.start - b.start)[0];
  if (v && v.start - k.naa < 36 * T) ut.push(`Neste vakt er ${dagord(v.start, k.naa)} klokka ${kl(v.start).replace('.', ' ')}.`);
  const a = k.kalender.filter((x) => !x.heldag && x.start > k.naa && dag(x.start) === dag(k.naa)).sort((x, y) => x.start - y.start);
  if (a.length) ut.push(`Du har ${a.length} ${a.length === 1 ? 'avtale' : 'avtaler'} igjen i dag. Den første er klokka ${kl(a[0].start).replace('.', ' ')}.`);
  return ut.join(' ');
}

/** Motoren. `ekte`: bare veggskjermen selv kjører regler, ikke speilet på telefonen, ellers går lyset to ganger. */
export function useRegler(naa: number, ekte: boolean) {
  const t = useTilstand() as ReturnType<typeof les> & { besok?: boolean; aapen?: boolean };
  const l = regler().filter((r) => r.paa && r.vegg === veggId() && NAAR.some((n) => n.id === r.naar) && SAA.some((s) => s.id === r.saa));
  // Bare kildene reglene trenger, hentes
  const br = (k: string) => (ekte && l.some((r) => NAAR.find((n) => n.id === r.naar)?.kilde === k || (r.saa === 'dag' && ['vakter', 'kalender', 'vaer'].includes(k))) ? k : '§');
  const vakter = useKilde(br('vakter')).data as Vakt[] | undefined, kalender = useKilde(br('kalender')).data as Hendelse[] | undefined, vaer = useKilde(br('vaer')).data as Vaersted[] | undefined;
  const laat = useKilde(br('musikk')).data as Laat | undefined, sover = useKilde(br('sover')).data as { paa?: boolean; til?: number } | undefined, hus = useKilde(br('hus')).data as Ktx['enheter'] | undefined;
  const skjerm = useKilde('skjerm').data, tast = useKilde(br('tast')).data as Ktx['tast'], forste = forsteTrykkB.bruk();
  const timer = Object.values(t.rader).some((v) => v?.type === 'timer' && typeof v.slutt === 'number' && v.slutt <= naa && naa - v.slutt < 120000);
  const k: Ktx = { naa, vakter: vakter ?? [], kalender: kalender ?? [], vaer: vaer?.[0], laat, besok: t.besok ?? !!skjerm?.besok, naer: t.aapen ?? t.naer, sistRort: skjerm?.sistRort ?? 0, sover: !!sover && (sover.paa ?? (sover.til ?? 0) > naa), timer, forsteTrykk: forste, enheter: hus ?? [], tast };
  sist = k;
  const angrer = useRef<Record<string, (() => void) | undefined>>({});
  const paa = ekte ? l.filter((r) => { try { return NAAR.find((n) => n.id === r.naar)!.aktiv(r.naarV, k); } catch { return false; } }).map((r) => r.id).sort().join() : '';
  useEffect(() => {
    if (!ekte) return;
    for (const r of l) {
      const naaPaa = paa.split(',').includes(r.id), var_ = les().husk['regel.' + r.id] === 'paa';
      if (naaPaa === var_) continue;
      husk('regel.' + r.id, naaPaa ? 'paa' : 'av');
      if (naaPaa) Promise.resolve(SAA.find((s) => s.id === r.saa)!.gjor(r.saaV, r)).then((a) => { angrer.current[r.id] = a || undefined; }).catch(() => {});
      // Etter en omstart er angre borte; da tas bare det regelen la oppå veggen bort
      else if (r.tilbake) { const a = angrer.current[r.id]; if (a) a(); else if (visning()?.fra === 'regel:' + r.id) settVisning(visning()?.for_ ?? null); delete angrer.current[r.id]; }
    }
  }, [paa, ekte, l.map((r) => r.id).join()]);
}
