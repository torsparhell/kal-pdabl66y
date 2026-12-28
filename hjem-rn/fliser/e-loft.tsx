import { useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import Svg, { Circle, Line, Path } from 'react-native-svg';
import { datoTekst, form, Hjerte, Kort, naar, Pynteskalle, Rad, Rader, Ring, Rolig, Spalte, Spalter, Stolper, Stor, tallTekst, Tx, uke, useStil, valgt } from './elisabeth-felles';
import { type PrivatFlis, Privat, PYNT, TEMAVALG } from './e-felles';
import type { FlisProps } from './typer';

// Løft: ukas økter, siste økt, tonnene og rekordene. Styrken måles mot henne selv, aldri mot noen andre.
export type Okt = { id: string; navn: string; dato: string; minutter?: number; kg: number; ovelser: { navn: string; sett: string[] }[] };
export type Rekord = { id: string; ovelse: string; /** «60 kg», «12 reps på 40 kg» */ tekst: string; slag: string; dato: string };
export type LoftData = {
  dato: string; ukesmaal: number; okterUke: number; ukerekke: number; nivaa?: { n: number; xp: number; krav: number }; /** Nyest først */ okter: Okt[]; /** Åtte uker, denne sist */ tonn: { mandag: string; kg: number }[];
  /** Nyest først */ rekorder: Rekord[]; fremgang: { id: string; ovelse: string; enhet: string; punkter: { dato: string; v: number }[] }[]; merker?: { navn: string; oppnaadd: boolean }[]; maaned?: string;
};
const tonn = (kg: number) => (kg >= 1000 ? `${tallTekst(kg / 1000)} t` : `${tallTekst(kg, 0)} kg`);
const Tom = ({ p, hode, under }: { p: FlisProps; hode: string; under: string }) => <Rolig p={p} bilde={<Pynteskalle str={p.h === 1 && !p.stor ? 80 : 130} />} hode={hode} under={under} />;

function Inni({ p, d }: { p: FlisProps; d: LoftData }) {
  const f = form(p), s = useStil(), [valgtOkt, velg] = useState<string | null>(null), siste = d.okter[0], visTonn = valgt(p, 'utseende', 'uka') === 'tonn';
  if (!siste) return <Tom p={p} hode="Ingen økter ennå" under="Den første økta i Løft vises her." />;
  const ring = (str: number) => <Ring str={str} tykk={str * 0.09} andel={d.okterUke / Math.max(1, d.ukesmaal)}><Tx str={str * 0.3} vekt="800">{`${d.okterUke}/${d.ukesmaal}`}</Tx><Tx str={Math.max(14, str * 0.1)} svak>denne uka</Tx></Ring>;
  const graf = <Stolper str={p.stor ? 17 : 14} alle={p.stor || p.b > 1} verdi={tonn} data={d.tonn.slice(p.b === 1 && !p.stor ? -6 : -8).map((t, i, l) => ({ id: t.mandag, navn: `${uke(t.mandag)}`, v: t.kg, naa: i === l.length - 1 }))} />;
  const info = (o: Okt) => [Stor(naar(o.dato, d.dato)), o.minutter ? `${o.minutter} min` : null, tonn(o.kg)].filter(Boolean).join(' · ');
  const hode = (str: number) => <View><Tx str={15} svak>Siste økt</Tx><Tx str={str} vekt="800">{siste.navn}</Tx><Tx str={Math.max(15, str * 0.7)} svak>{info(siste)}</Tx></View>;
  const rad = (o: Okt['ovelser'][0]) => <Rad stil={{ minHeight: 40, borderBottomWidth: 1, borderColor: s.linje, paddingVertical: 4 }}><Tx str={p.stor ? 21 : 17} vekt="600" style={{ flex: 1 }}>{o.navn}</Tx><Tx str={p.stor ? 19 : 16} svak>{p.stor ? o.sett.join('   ') : o.sett[o.sett.length - 1]}</Tx></Rad>;
  const ovelser = (o: Okt) => <Rader p={p} luft={0} rader={o.ovelser.map((x) => ({ id: x.navn, rad: rad(x) }))} />;
  const tittel = <Tx str={15} vekt="700" svak>Løftet per uke</Tx>;
  if (f === 'liten') return visTonn ? <View style={{ flex: 1 }}>{graf}</View> : <Rad stil={{ flex: 1, gap: 14 }}>{ring(108)}<View style={{ flex: 1 }}>{hode(20)}</View></Rad>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 20, alignItems: 'stretch' }}>{ring(112)}<View style={{ flex: 0.8, justifyContent: 'center' }}>{hode(21)}</View><View style={{ flex: 1.3 }}>{visTonn ? graf : ovelser(siste)}</View></Rad>;
  if (f === 'hoy') return <><Rad stil={{ gap: 14 }}>{ring(108)}<View style={{ flex: 1 }}>{hode(20)}</View></Rad>{visTonn ? <>{tittel}{graf}</> : ovelser(siste)}{p.h > 2 && !visTonn ? <>{tittel}{graf}</> : null}</>;
  if (f === 'midt') return <Spalter><Spalte del={0.85}><Rad stil={{ gap: 16 }}>{ring(124)}<View style={{ flex: 1 }}>{hode(22)}</View></Rad>{visTonn ? ovelser(siste) : <>{tittel}{graf}</>}</Spalte><Spalte>{visTonn ? <>{tittel}{graf}</> : ovelser(siste)}</Spalte></Spalter>;
  const o = d.okter.find((x) => x.id === valgtOkt) ?? siste, kort = (n: string, t: string) => <Kort stil={{ flex: 1, alignItems: 'center', gap: 0, paddingHorizontal: 8 }}><Tx str={32} vekt="800">{n}</Tx><Tx str={16} svak midt>{t}</Tx></Kort>;
  return (
    <Spalter>
      <Spalte del={0.8}><Rad stil={{ gap: 16 }}>{ring(150)}<View style={{ flex: 1, gap: 8 }}><Tx str={24} vekt="800">{d.ukerekke > 0 ? `${d.ukerekke} ${d.ukerekke === 1 ? 'uke' : 'uker'} på rad` : 'Ny uke'}</Tx>{d.maaned ? <Tx str={17} svak>{d.maaned}</Tx> : null}</View></Rad>
        <ScrollView style={{ flex: 1 }} contentContainerStyle={{ gap: 8 }} showsVerticalScrollIndicator={false}>{d.okter.slice(0, 12).map((x) => { const v = x.id === o.id; return <Pressable key={x.id} onPress={() => velg(x.id)} accessibilityRole="button" accessibilityState={{ selected: v }} style={({ pressed }) => [{ backgroundColor: v ? s.aksent : s.kort, borderRadius: 18, paddingHorizontal: 14, paddingVertical: 8, minHeight: 56 }, pressed && { opacity: 0.6 }]}><Tx str={19} vekt="700" farge={v ? s.paAksent : s.tekst}>{x.navn}</Tx><Tx str={16} farge={v ? s.paAksent : s.dempet}>{info(x)}</Tx></Pressable>; })}</ScrollView></Spalte>
      <Spalte del={1.25}><View style={{ flex: 1.1, gap: 6, minHeight: 0 }}><Tx str={24} vekt="800">{o.navn}</Tx>{ovelser(o)}</View><Tx str={18} vekt="700" svak>Løftet per uke</Tx><View style={{ flex: 0.9 }}>{graf}</View>
        {d.nivaa ? <Rad stil={{ gap: 12 }}>{kort(`Nivå ${d.nivaa.n}`, `${d.nivaa.krav - d.nivaa.xp} XP til neste`)}{d.merker ? kort(`${d.merker.filter((m) => m.oppnaadd).length} av ${d.merker.length}`, 'merker') : null}</Rad> : null}</Spalte>
    </Spalter>
  );
}

function Linje({ pkt, enkel }: { pkt: { dato: string; v: number }[]; enkel?: boolean }) {
  const s = useStil(), [m, sett] = useState({ b: 0, h: 0 }), v = pkt.map((x) => x.v), min = Math.min(...v), maks = Math.max(...v), sp = maks - min || 1, bunn = m.h - (enkel ? 8 : 26), topp = enkel ? 8 : 26, x = (i: number) => 10 + (pkt.length > 1 ? (i * (m.b - 20)) / (pkt.length - 1) : (m.b - 20) / 2), y = (n: number) => bunn - 6 - ((bunn - topp - 12) * (n - min)) / sp;
  const d = pkt.map((q, i) => `${i ? 'L' : 'M'}${x(i)} ${y(q.v)}`).join('');
  return (
    <View style={{ flex: 1, minHeight: 0 }} onLayout={(e) => sett({ b: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height })}>
      {m.b ? <><Svg width={m.b} height={m.h} style={{ position: 'absolute' }}><Line x1={0} x2={m.b} y1={bunn} y2={bunn} stroke={s.dempet} strokeWidth={1.2} /><Path d={`${d}L${x(pkt.length - 1)} ${bunn}L${x(0)} ${bunn}Z`} fill={s.aksent2} opacity={0.25} /><Path d={d} stroke={s.aksent2} strokeWidth={3} fill="none" strokeLinejoin="round" />{pkt.map((q, i) => <Circle key={i} cx={x(i)} cy={y(q.v)} r={i === pkt.length - 1 ? 7 : 4} fill={i === pkt.length - 1 ? s.aksent : s.aksent2} />)}</Svg>
        {enkel ? null : <><Tx str={15} svak style={{ position: 'absolute', left: 0, top: bunn + 4 }}>{datoTekst(pkt[0].dato)}</Tx><Tx str={15} svak style={{ position: 'absolute', right: 0, top: bunn + 4 }}>{datoTekst(pkt[pkt.length - 1].dato)}</Tx></>}</> : null}
    </View>
  );
}

function Rekordene({ p, d, pynt }: { p: FlisProps; d: LoftData; pynt: boolean }) {
  const f = form(p), s = useStil(), [id, velg] = useState<string | null>(null), r = d.rekorder[0], graf = valgt(p, 'utseende', 'rekord') === 'graf', med = d.fremgang.filter((x) => x.punkter.length > 1), x = med.find((y) => y.id === id) ?? med.find((y) => y.ovelse === r?.ovelse) ?? med[0];
  if (!r && !x) return <Tom p={p} hode="Ingen rekorder ennå" under="Slår du deg selv i Løft, vises det her." />;
  const naaer = x?.punkter[x.punkter.length - 1].v ?? 0, opp = x ? naaer - x.punkter[0].v : 0, frem = x ? <View><Tx str={p.stor ? 28 : 18} vekt="800">{x.ovelse}</Tx><Tx str={p.stor ? 20 : 15} svak>{`${tallTekst(naaer)} ${x.enhet} nå${opp > 0 ? `, ${tallTekst(opp)} ${x.enhet} opp` : ''}`}</Tx></View> : null;
  const feiret = (stor: boolean) => r ? <View style={{ flex: 1, backgroundColor: s.aksent, borderRadius: 22, paddingHorizontal: stor ? 24 : 14, paddingVertical: 8, flexDirection: 'row', alignItems: 'center', gap: 12 }}><View style={{ flex: 1 }}><Tx str={stor ? 18 : 15} farge={s.paAksent}>{`${r.slag} · ${naar(r.dato, d.dato)}`}</Tx><Tx str={stor ? 24 : 18} vekt="700" farge={s.paAksent}>{r.ovelse}</Tx><Tx str={stor ? 38 : 24} vekt="800" farge={s.paAksent}>{r.tekst}</Tx></View>{pynt ? <Pynteskalle str={stor ? 120 : 64} sloyfe={s.aksent2} /> : null}</View> : null;
  const rad = (y: Rekord) => <Rad stil={{ minHeight: 48, borderBottomWidth: 1, borderColor: s.linje, gap: 10, paddingVertical: 4 }}><Hjerte str={18} farge={s.aksent} /><View style={{ flex: 1 }}><Tx str={18} vekt="600">{y.ovelse}</Tx><Tx str={15} svak>{`${y.slag} · ${naar(y.dato, d.dato)}`}</Tx></View><Tx str={18} vekt="800">{y.tekst}</Tx></Rad>;
  const liste = (fra = 0) => <Rader p={p} luft={0} rader={d.rekorder.slice(fra).map((y) => ({ id: y.id, rad: rad(y) }))} />, kurve = (enkel?: boolean) => x ? <Linje pkt={x.punkter} enkel={enkel} /> : null, vis = graf && !!x;
  if (f === 'liten') return vis ? <Rad stil={{ flex: 1, gap: 12, alignItems: 'stretch' }}><View style={{ flex: 0.8 }}>{frem}</View><View style={{ flex: 1 }}>{kurve(true)}</View></Rad> : feiret(false) ?? frem;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 18, alignItems: 'stretch' }}>{vis ? <View style={{ flex: 0.6 }}>{frem}</View> : <View style={{ flex: 1 }}>{feiret(false)}</View>}<View style={{ flex: 1 }}>{x ? kurve() : liste(1)}</View></Rad>;
  if (f === 'hoy') return <>{vis ? <>{frem}{kurve()}</> : <View style={{ height: 110 }}>{feiret(false)}</View>}{p.h > 2 || !vis ? liste(vis ? 0 : 1) : null}{p.h > 2 && !vis ? <>{frem}{kurve()}</> : null}</>;
  if (f === 'midt') return <Spalter><Spalte>{vis ? liste() : <><View style={{ height: 124 }}>{feiret(false)}</View>{liste(1)}</>}</Spalte><Spalte>{frem}{kurve()}</Spalte></Spalter>;
  return <Spalter><Spalte del={0.9}>{r ? <View style={{ height: 170 }}>{feiret(true)}</View> : null}{liste(1)}</Spalte><Spalte del={1.1}>{frem}<View style={{ flex: 1 }}>{kurve()}</View><Rad stil={{ flexWrap: 'wrap' }}>{med.map((y) => { const v = y.id === x?.id; return <Pressable key={y.id} onPress={() => velg(y.id)} accessibilityRole="button" accessibilityState={{ selected: v }} style={{ minHeight: 46, borderRadius: 23, paddingHorizontal: 16, justifyContent: 'center', backgroundColor: v ? s.aksent : s.kort2 }}><Tx str={18} vekt="700" farge={v ? s.paAksent : s.tekst}>{y.ovelse}</Tx></Pressable>; })}</Rad></Spalte></Spalter>;
}

const felles = { kategori: 'Hjemme' as const, kunNaer: true, naarLaast: 'skjul' as const, bareProfil: 'Elisabeth' as const, kilder: ['elisabeth.loft'] };
export const eLoft: PrivatFlis = {
  type: 'e-loft', navn: 'Økter', ikon: 'dumbbell.fill', farge: '#3E4D93', under: 'Ukas økter og siste økt i Løft', b: 1, h: 1, populær: 62, ...felles,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'uka', mulige: [{ v: 'uka', navn: 'Uka og siste økt' }, { v: 'tonn', navn: 'Løftet per uke' }] }, TEMAVALG, PYNT],
  Flis: (p) => <Privat<LoftData> p={p} app="loft" tittel="Løft" hva="Øktene dine denne uka">{(d) => <Inni p={p} d={d} />}</Privat>,
};
export const eRekorder: PrivatFlis = {
  type: 'e-rekorder', navn: 'Rekorder', ikon: 'trophy.fill', farge: '#C4263F', under: 'Siste rekord, og fremgangen per øvelse', b: 1, h: 1, populær: 60, ...felles,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'rekord', mulige: [{ v: 'rekord', navn: 'Siste rekord' }, { v: 'graf', navn: 'Fremgang' }] }, TEMAVALG, PYNT],
  Flis: (p) => <Privat<LoftData> p={p} app="loft" tittel="Rekorder" hva="Rekordene dine i Løft">{(d, o) => <Rekordene p={p} d={d} pynt={o.pynt} />}</Privat>,
};
