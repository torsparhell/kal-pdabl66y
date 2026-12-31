import { GlidUt, PAUSE, useStaa, UT_TID } from '../kryss';
import { ScrollView, View } from 'react-native';
import { bryter, form, type Gjor, Hjerte, HjerteKryss, Ikon, Kn, Kort, Pynteskalle, Rad, Rader, Ring, Rolig, Stor, Tx, ukedag, useStil, valgt } from './elisabeth-felles';
import { type PrivatFlis, Privat, PYNT, TEMAVALG } from './e-felles';
import type { FlisProps } from './typer';

// Vaner i dag, med avkryssing. Samme regler som i appen: hoppet over teller ikke, og en teller uten mål blir aldri «ferdig».
export type Vane = { id: string; navn: string; ikon?: string; tid: 'MORGEN' | 'DAG' | 'KVELD' | 'NAAR'; rutine?: string; type: 'KRYSS' | 'TELL'; maal: number; enhet?: string; /** −1 = hoppet over */ verdi: number; rekke?: number };
export type VanerData = { dato: string; vaner: Vane[]; /** Sju dager, i dag sist. Andel 0–1, null = ingen vaner den dagen */ uke: { dato: string; andel: number | null }[]; dagpoeng?: number; langpoeng?: number };
const TID = { MORGEN: 'Morgen', DAG: 'Dag', KVELD: 'Kveld', NAAR: 'Når som helst' } as const;
// Ikonnavnene fra appen
const IKON: Record<string, string> = { spa: 'leaf.fill', vann: 'drop.fill', strekk: 'figure.flexibility', piller: 'pills.fill', gaa: 'figure.walk', lop: 'figure.run', trening: 'dumbbell.fill', bok: 'book.fill', maane: 'moon.fill', sol: 'sun.max.fill', hjerte: 'heart.fill', mat: 'fork.knife', eple: 'leaf.fill', tann: 'sparkles', skrive: 'pencil', musikk: 'music.note', telefon: 'iphone', hus: 'house.fill', penger: 'creditcard.fill', venner: 'person.2.fill', blomst: 'leaf.fill', kaffe: 'cup.and.saucer.fill', sykkel: 'bicycle', pust: 'wind' };
export const gjort = (v: Vane) => (v.type === 'TELL' ? v.maal > 0 && v.verdi >= v.maal : v.verdi >= 1);
export const telling = (d: VanerData) => { const l = d.vaner.filter((v) => v.verdi !== -1 && !(v.type === 'TELL' && v.maal <= 0)); return { n: l.filter(gjort).length, av: l.length }; };
export function trykkVane(g: Gjor, d: VanerData, v: Vane) {
  const ny = v.type === 'TELL' ? Math.max(0, v.verdi) + 1 : gjort(v) ? 0 : 1, sett = (verdi: number) => ({ id: v.id, dato: d.dato, verdi });
  g.kjor(v.type === 'TELL' ? `${v.navn}: ${ny}${v.maal > 0 ? ` av ${v.maal}` : ''}` : ny ? `${v.navn} er gjort` : `${v.navn} er ikke gjort`, 'elisabeth.vaner.sett', sett(ny), () => { g.kjor('', 'elisabeth.vaner.sett', sett(v.verdi)); });
}

function Rekka({ d, str }: { d: VanerData; str: number }) {
  const s = useStil();
  return <Rad stil={{ justifyContent: 'space-between' }}>{d.uke.map((u) => <View key={u.dato} style={{ alignItems: 'center', gap: 4 }} accessibilityLabel={`${ukedag(u.dato)}: ${u.andel === null ? 'ingen vaner' : `${Math.round(u.andel * 100)} prosent`}`}><View style={{ width: str, height: str, justifyContent: 'flex-end' }}><View style={{ position: 'absolute' }}><Hjerte str={str} farge={s.kort2} /></View><View style={{ height: str * (u.andel ?? 0), overflow: 'hidden', justifyContent: 'flex-end' }}><Hjerte str={str} farge={s.aksent} /></View></View><Tx str={15} svak={u.dato !== d.dato} vekt={u.dato === d.dato ? '700' : '500'}>{Stor(ukedag(u.dato).slice(0, 2))}</Tx></View>)}</Rad>;
}

/** En vane med hjerte. Tellere får pluss. */
export function VaneRad({ v, p, trykk }: { v: Vane; p: FlisProps; trykk?: () => void }) {
  const s = useStil();
  return <HjerteKryss tekst={v.navn} paa={gjort(v)} trykk={trykk} str={p.stor ? 20 : 17} merke={v.type === 'TELL' && !gjort(v) ? <Ikon navn="plus.circle.fill" str={25} farge={s.aksent2} /> : undefined}
    under={v.verdi === -1 ? 'Hoppet over' : v.type === 'TELL' ? `${Math.max(0, v.verdi)}${v.maal > 0 ? ` av ${v.maal}` : ''} ${v.enhet ?? ''}`.trim() : undefined} hoyre={(v.rekke ?? 0) > 5 && (p.stor || p.b > 1) ? <Tx str={15} vekt="700" farge={s.aksent2}>{`${v.rekke} på rad`}</Tx> : undefined} />;
}

function Inni({ p, d, g, kan }: { p: FlisProps; d: VanerData; g: Gjor; kan: boolean }) {
  const f = form(p), s = useStil(), { n, av } = telling(d), brikker = valgt(p, 'utseende', 'liste') === 'brikker', ferdig = av > 0 && n === av;
  const skjul = bryter(p, 'skjulGjort', false), nede = (v: Vane) => (gjort(v) || v.verdi === -1 ? 1 : 0);
  const { vis, holdt } = useStaa(d.vaner, (v) => !!nede(v), (a) => { const o = [...a].sort((x, y) => nede(x) - nede(y)); return skjul ? o.filter((v) => !gjort(v)) : o; }, skjul ? UT_TID : PAUSE);
  if (!d.vaner.length) return <Rolig p={p} bilde={<Pynteskalle str={p.h === 1 && !p.stor ? 80 : 130} />} hode="Ingen vaner i dag" under="Vanene lages i appen Vaner." />;
  const ring = (str: number) => <Ring str={str} tykk={str * 0.09} andel={av ? n / av : 0}><Tx str={str * 0.27} vekt="800">{`${n}/${av}`}</Tx><Tx str={Math.max(14, str * 0.1)} svak>{ferdig ? 'alt gjort' : 'i dag'}</Tx></Ring>;
  const rad = (v: Vane) => <VaneRad v={v} p={p} trykk={kan ? () => trykkVane(g, d, v) : undefined} />;
  const brikke = (v: Vane) => { const x = gjort(v); return <Kn gjort={!x} paa={x} av={!kan} ikon={IKON[v.ikon ?? ''] ?? 'heart.fill'} tekst={v.type === 'TELL' ? `${v.navn} ${Math.max(0, v.verdi)}${v.maal > 0 ? `/${v.maal}` : ''}` : v.navn} trykk={() => trykkVane(g, d, v)} stil={{ justifyContent: 'flex-start', flexGrow: 1 }} />; };
  const liste = (kol: number) => <Rader p={p} kol={kol} rader={vis.map((v) => ({ id: v.id, rad: <GlidUt ut={skjul && holdt(v.id)}>{brikker ? brikke(v) : rad(v)}</GlidUt> }))} />;
  if (f === 'liten') return <Rad stil={{ flex: 1, gap: 14, alignItems: 'center' }}>{ring(106)}<View style={{ flex: 1, height: '100%' }}>{liste(1)}</View></Rad>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 18, alignItems: 'center' }}>{ring(110)}<View style={{ flex: 1, height: '100%' }}>{liste(2)}</View></Rad>;
  if (f === 'hoy') return <><Rad stil={{ gap: 14 }}>{ring(92)}<View style={{ flex: 1 }}><Rekka d={d} str={21} /></View></Rad>{liste(1)}</>;
  if (f === 'midt') return <Rad stil={{ flex: 1, gap: 22, alignItems: 'stretch' }}><View style={{ flex: 0.62, alignItems: 'center', justifyContent: 'space-between' }}>{ring(196)}<View style={{ alignSelf: 'stretch' }}><Rekka d={d} str={26} /></View></View><View style={{ flex: 1 }}>{liste(1)}</View></Rad>;
  const deler = (Object.keys(TID) as (keyof typeof TID)[]).map((t) => ({ t, l: d.vaner.filter((v) => v.tid === t) })).filter((x) => x.l.length);
  return (
    <>
      <Rad stil={{ gap: 28 }}>{ring(150)}<View style={{ flex: 1.3 }}><Rekka d={d} str={46} /></View>
        {d.dagpoeng !== undefined ? <Rad stil={{ gap: 12 }}><Kort stil={{ alignItems: 'center', gap: 0 }}><Tx str={36} vekt="800">{d.dagpoeng}</Tx><Tx str={16} svak>poeng i dag</Tx></Kort>{d.langpoeng !== undefined ? <Kort stil={{ alignItems: 'center', gap: 0 }}><Tx str={36} vekt="800" farge={s.aksent2}>{String(d.langpoeng).replace('-', '−')}</Tx><Tx str={16} svak>langtidspoeng</Tx></Kort> : null}</Rad> : null}</Rad>
      <View style={{ flex: 1, flexDirection: 'row', gap: 16, minHeight: 0 }}>{deler.map((x) => <View key={x.t} style={{ flex: 1, gap: 10 }}><Tx str={19} vekt="700" svak>{TID[x.t]}</Tx><ScrollView style={{ flex: 1 }} contentContainerStyle={{ gap: 8, flexGrow: 1 }} showsVerticalScrollIndicator={false}>{x.l.map((v) => <View key={v.id} style={{ flexGrow: 1, maxHeight: 110 }}>{brikker ? brikke(v) : rad(v)}</View>)}</ScrollView></View>)}</View>
    </>
  );
}

export const eVaner: PrivatFlis = {
  type: 'e-vaner', navn: 'Vaner', ikon: 'heart.fill', farge: '#C4263F', under: 'Dagens vaner, med avkryssing', kategori: 'Hjemme', b: 1, h: 2, populær: 66, kunNaer: true, naarLaast: 'skjul', bareProfil: 'Elisabeth', kilder: ['elisabeth.vaner'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'liste', mulige: [{ v: 'liste', navn: 'Hjerter' }, { v: 'brikker', navn: 'Brikker med ikon' }] }, TEMAVALG, PYNT, { id: 'skjulGjort', navn: 'Skjul det som er gjort', slag: 'bryter', standard: false }],
  Flis: (p) => <Privat<VanerData> p={p} app="vaner" tittel="Vaner" hva="Vanene dine i dag">{(d, o) => <Inni p={p} d={d} {...o} />}</Privat>,
};
