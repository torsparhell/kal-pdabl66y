import { useStaa } from '../kryss';
import type { ReactNode } from 'react';
import { View } from 'react-native';
import { form, type Gjor, Hjerte, Kn, Kort, Pynteskalle, Rad, Rader, Ring, Rolig, Spalter, Tx, useStil, valgt } from './elisabeth-felles';
import { type PrivatFlis, Privat, PYNT, TEMAVALG } from './e-felles';
import { type Hard75Data, punkter } from './e-hard75';
import type { LoftData } from './e-loft';
import { loggIgjen, type MatData } from './e-mat';
import { gjort, telling, trykkVane, VaneRad, type VanerData } from './e-vaner';
import { drikk, Flaske, glass, type VannData } from './e-vann';
import type { FlisProps } from './typer';

// Dagen min: en smakebit fra hver app hun bruker, med samme tall som i flisene for hver app. Det hun ikke bruker, er ikke med.
export type DagenData = { vaner?: VanerData; vann?: VannData; hard75?: Hard75Data; loft?: LoftData; mat?: MatData };
type Del = { id: string; navn: string; kort?: string; tall: string; under: string; andel: number; knapp?: ReactNode; ferdig: boolean };

function deler(d: DagenData, g: Gjor, kan: boolean): Del[] {
  const ut: Del[] = [];
  if (d.vaner?.vaner.length) { const t = telling(d.vaner), neste = d.vaner.vaner.find((v) => !gjort(v) && v.verdi !== -1 && !(v.type === 'TELL' && v.maal <= 0)); ut.push({ id: 'vaner', navn: 'Vaner', tall: `${t.n}/${t.av}`, under: t.n === t.av ? 'Alt gjort' : `${t.n} av ${t.av} gjort`, andel: t.av ? t.n / t.av : 0, ferdig: t.av > 0 && t.n === t.av, knapp: neste && kan ? <Kn gjort ikon="checkmark" tekst={neste.navn} trykk={() => trykkVane(g, d.vaner!, neste)} /> : undefined }); }
  if (d.vann) { const v = d.vann, n = glass(v.ml, v.glassMl), av = glass(v.maalMl, v.glassMl); ut.push({ id: 'vann', navn: 'Vann', tall: `${n}/${av}`, under: `${n} av ${av} glass`, andel: v.maalMl ? v.ml / v.maalMl : 0, ferdig: v.ml >= v.maalMl, knapp: kan ? <Kn ikon="plus" tekst="Ett glass" trykk={() => drikk(g, v, 1)} /> : undefined }); }
  if (d.hard75?.dagNr && !d.hard75.ferdig) { const h = d.hard75, l = punkter(h, g), n = l.filter((x) => x.ok).length, neste = l.find((x) => !x.ok && x.trykk && x.id !== 'vann'); ut.push({ id: 'hard75', navn: `Dag ${h.dagNr} av ${h.dager}`, kort: `Dag ${h.dagNr}`, tall: `${n}/${l.length}`, under: `${n} av ${l.length} i dag`, andel: l.length ? n / l.length : 0, ferdig: n === l.length, knapp: neste && kan ? <Kn gjort ikon="checkmark" tekst={neste.navn} trykk={neste.trykk!} /> : undefined }); }
  if (d.loft) { const l = d.loft; ut.push({ id: 'loft', navn: 'Løft', tall: `${l.okterUke}/${l.ukesmaal}`, under: `${l.okterUke} av ${l.ukesmaal} økter denne uka`, andel: l.okterUke / Math.max(1, l.ukesmaal), ferdig: l.okterUke >= l.ukesmaal }); }
  if (d.mat) { const m = d.mat, n = m.maaltider.length; ut.push({ id: 'mat', navn: 'Mat', tall: String(n), under: n === 1 ? '1 måltid i dag' : n ? `${n} måltider i dag` : 'Ikke logget ennå', andel: n ? 1 : 0, ferdig: n > 0, knapp: m.ofte[0] && kan ? <Kn ikon="plus" tekst={m.ofte[0].tittel} trykk={() => loggIgjen(g, m.ofte[0].id, m.ofte[0].tittel)} /> : undefined }); }
  return ut;
}

/** Like høye linjer med n kort i hver */
const Linjer = ({ l, n, gap, children }: { l: Del[]; n: number; gap: number; children: (x: Del) => ReactNode }) => <View style={{ flex: 1, gap }}>{Array.from({ length: Math.ceil(l.length / n) }, (_, i) => <View key={i} style={{ flex: 1, flexDirection: 'row', gap, minHeight: 0 }}>{l.slice(i * n, (i + 1) * n).map(children)}</View>)}</View>;

function Inni({ p, d, g, kan }: { p: FlisProps; d: DagenData; g: Gjor; kan: boolean }) {
  const f = form(p), s = useStil(), l = deler(d, g, kan), hjerter = valgt(p, 'utseende', 'ringer') === 'hjerter';
  const vaner = useStaa(d.vaner?.vaner ?? [], (x) => gjort(x), (a) => [...a].sort((x, y) => Number(gjort(x)) - Number(gjort(y)))).vis;
  if (!l.length) return <Rolig p={p} bilde={<Pynteskalle str={p.h === 1 && !p.stor ? 80 : 130} />} hode="Ny dag" under="Det du logger i appene dine, samles her." />;
  const Merke = ({ x, str }: { x: Del; str: number }) => hjerter
    ? <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}><View style={{ position: 'absolute' }}><Hjerte str={str} farge={s.kort2} /></View><View style={{ position: 'absolute', bottom: str * 0.04, left: 0, right: 0, height: str * 0.92 * Math.min(1, x.andel), overflow: 'hidden', justifyContent: 'flex-end' }}><Hjerte str={str} farge={s.aksent} /></View><Tx str={str * 0.23} vekt="800" farge={x.andel > 0.5 ? s.paAksent : s.tekst} style={{ marginBottom: str * 0.12 }}>{x.tall}</Tx></View>
    : <Ring str={str} tykk={Math.max(6, str * 0.09)} andel={x.andel} farge={x.ferdig ? s.aksent2 : s.aksent}><Tx str={Math.max(14, str * 0.27)} vekt="800">{x.tall}</Tx></Ring>;
  const rad = (x: Del, str: number) => <Rad stil={{ gap: 12, minHeight: str }}><Merke x={x} str={str} /><View style={{ flex: 1 }}><Tx str={18} vekt="700">{x.navn}</Tx><Tx str={15} svak>{x.under}</Tx></View></Rad>;
  if (f === 'liten') return <Rad stil={{ flex: 1, justifyContent: 'space-evenly', gap: 4 }}>{l.slice(0, 4).map((x) => <View key={x.id} style={{ flex: 1, alignItems: 'center', gap: 4 }}><Merke x={x} str={70} /><Tx str={14} vekt="600" midt>{x.kort ?? x.navn}</Tx></View>)}</Rad>;
  if (f === 'bred') return <Rad stil={{ flex: 1, justifyContent: 'space-evenly', gap: 8 }}>{l.map((x) => <View key={x.id} style={{ flex: 1, alignItems: 'center', gap: 4 }}><Merke x={x} str={84} /><Tx str={16} vekt="600" midt>{x.navn}</Tx></View>)}</Rad>;
  if (f === 'hoy') return <Rader p={p} rader={l.map((x, i) => ({ id: x.id, rad: p.h > 2 && x.knapp && i < 2 ? <View style={{ gap: 6 }}>{rad(x, 60)}<Rad stil={{ marginLeft: 72 }}>{x.knapp}</Rad></View> : rad(x, p.h > 2 ? 60 : 52) }))} />;
  if (f === 'midt') return <Linjer l={l} n={l.length > 4 ? 3 : 2} gap={10}>{(x) => <Kort key={x.id} stil={{ flex: 1, padding: 11, gap: 6, justifyContent: 'space-evenly' }}>{rad(x, 62)}{x.knapp ? <Rad>{x.knapp}</Rad> : null}</Kort>}</Linjer>;
  // Stor: vanene til venstre kan krysses av her, resten som kort ved siden av
  const v = d.vaner, andre = l.filter((x) => x.id !== 'vaner');
  return (
    <Spalter>
      {v?.vaner.length ? <View style={{ flex: 1, gap: 12 }}>{rad(l[0], 92)}<Rader p={p} hele rader={vaner.map((x) => ({ id: x.id, rad: <VaneRad v={x} p={p} trykk={kan ? () => trykkVane(g, v, x) : undefined} /> }))} /></View> : null}
      <View style={{ flex: 1.5 }}><Linjer l={andre} n={2} gap={14}>{(x) => <Kort key={x.id} stil={{ flex: 1, justifyContent: 'space-between' }}><Rad stil={{ gap: 14 }}><View style={{ flex: 1 }}><Tx str={26} vekt="800">{x.navn}</Tx><Tx str={18} svak>{x.under}</Tx></View></Rad><View style={{ alignItems: 'center' }}>{x.id === 'vann' ? <Flaske andel={x.andel} str={128} /> : <Merke x={x} str={124} />}</View>{x.knapp ? <Rad>{x.knapp}</Rad> : <View style={{ height: 1 }} />}</Kort>}</Linjer></View>
    </Spalter>
  );
}

export const eDagen: PrivatFlis = {
  type: 'e-dagen', navn: 'Dagen min', ikon: 'moon.stars.fill', farge: '#18234F', under: 'Vaner, vann, trening og mat samlet', kategori: 'Hjemme', b: 2, h: 2, populær: 67, kunNaer: true, naarLaast: 'skjul', bareProfil: 'Elisabeth', kilder: ['elisabeth.dagen'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'ringer', mulige: [{ v: 'ringer', navn: 'Ringer' }, { v: 'hjerter', navn: 'Hjerter' }] }, TEMAVALG, PYNT],
  Flis: (p) => <Privat<DagenData> p={p} app="dagen" tittel="Dagen min" hva="Hele dagen din på ett sted">{(d, o) => <Inni p={p} d={d} {...o} />}</Privat>,
};
