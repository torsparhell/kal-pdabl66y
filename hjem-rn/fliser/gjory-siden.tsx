import { useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import Svg, { G, Line, Path } from 'react-native-svg';
import { FLAGGERMUS, Flaggermus, fraNr, Hjerte, Kn, naar, nr, Rad, Ring, Rolig, Spalte, Spalter, Stor, StilPaa, Tx, useStil } from './elisabeth-felles';
import { BLAD, DRAKT, form, GjortKnapp, Gjory, type GjoryKjoer, Hvem, paaRom, PersonLapp, romFarge, useHusket, valgt } from './gjory-felles';
import { maaned, maanedNavn, type Oppgave } from './gjory-regning';
import type { FlisProps, FlisType } from './typer';

// «Dager siden sist» for én oppgave: stiger til den blir gjort, og faller da til null. Den stiplede streken er målet.
function Graf({ x, o, enkel, dager }: { x: GjoryKjoer; o: Oppgave; enkel?: boolean; dager: number }) {
  const s = useStil(), [m, sett] = useState({ b: 0, h: 0 }), i = nr(x.r.idag), fra = i - dager + 1, pkt = x.r.dagerSiden(o.id, fra, i), mal = x.r.intervall(o), topp = Math.max(mal + 1, ...pkt.map((y) => y.n ?? 0)) * 1.08;
  const bunn = m.h - 22, h = bunn - (enkel ? 4 : 20), b = m.b / dager, y = (n: number) => bunn - (h * n) / topp;
  let d = '', sist = 0; const mus: number[] = [];
  pkt.forEach((q, k) => { const px = (k + 0.5) * b; if (q.n !== null) { d += `${d ? 'L' : `M${px} ${bunn}L`}${px} ${y(q.n)}`; sist = px; } if (q.gjort) { d += `${d ? 'L' : 'M'}${px} ${bunn}`; sist = px; mus.push(px); } });
  const maaneder = [...new Set(Array.from({ length: dager }, (_, k) => fraNr(fra + k).slice(0, 7)))].map((v) => ({ v, px: Math.max(0, (nr(`${v}-01`) - fra) * b) })).filter((v, k, l) => m.b - v.px > 76 && (!l[k + 1] || l[k + 1].px - v.px > 80));
  return (
    <View style={{ flex: 1, minHeight: 0 }} onLayout={(e) => sett({ b: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height })} accessibilityLabel="Dager siden sist">
      {m.b ? <><Svg width={m.b} height={m.h} style={{ position: 'absolute' }}>
        {d ? <><Path d={`${d}L${sist} ${bunn}Z`} fill={s.aksent2} opacity={0.35} /><Path d={d} stroke={s.aksent2} strokeWidth={2.2} fill="none" /></> : null}
        <Line x1={0} x2={m.b} y1={y(mal)} y2={y(mal)} stroke={s.tekst} strokeWidth={1.4} strokeDasharray="7 6" /><Line x1={0} x2={m.b} y1={bunn} y2={bunn} stroke={s.tekst} strokeWidth={1.5} />
        {mus.map((v, k) => <G key={k} transform={`translate(${Math.max(0, v - 10)} ${bunn - 7}) scale(.67)`}><Path d={FLAGGERMUS} fill={s.aksent} /></G>)}
      </Svg>
      {enkel ? null : <Tx str={14} vekt="600" style={{ position: 'absolute', left: 4, top: y(mal) - 21, backgroundColor: s.bak, borderRadius: 6, paddingHorizontal: 5, overflow: 'hidden' }}>{`Mål ${mal}`}</Tx>}
      {maaneder.map((v) => <Tx key={v.v} str={14} svak style={{ position: 'absolute', left: v.px, top: bunn + 4 }}>{maanedNavn(v.v, false)}</Tx>)}</> : null}
    </View>
  );
}

function Inni({ p, x }: { p: FlisProps; x: GjoryKjoer }) {
  const f = form(p), { r } = x, s = useStil(), fast = valgt(p, 'oppgave', ''), [id, velg] = useHusket(p, fast), l = r.sortert(r.aktive.filter((o) => o.type !== 'nar_som_helst' && r.gjort(o.id).length)).filter((m) => m.s.t !== 'pause');
  const m = l.find((y) => y.o.id === (p.stor ? id || fast : fast)) ?? l[0], ring = valgt(p, 'utseende', 'graf') === 'ring';
  if (!m) return <Rolig p={p} bilde={<Flaggermus str={p.h === 1 && !p.stor ? 66 : 110} farge={s.aksent2} />} hode="Ikke gjort ennå" under="Kryss av en oppgave i Gjøry, så begynner grafen." />;
  const n = nr(r.idag) - r.sist(m.o.id)!, mal = r.intervall(m.o), dager = n === 1 ? 'dag siden' : 'dager siden';
  const stort = (str: number) => <Rad stil={{ alignItems: 'baseline', gap: 6 }}><Tx str={str} vekt="800">{n}</Tx><Tx str={Math.max(15, str * 0.4)}>{dager}</Tx></Rad>;
  const sirkel = (str: number) => <Ring str={str} tykk={str * 0.09} andel={n / mal} farge={s.aksent2}><Tx str={str * 0.34} vekt="800">{n}</Tx><Tx str={Math.max(14, str * 0.1)} svak>{str < 130 ? (n === 1 ? 'dag' : 'dager') : dager}</Tx></Ring>;
  const knapp = <StilPaa stil={paaRom(romFarge(r.romNr(m.o.rom_id)))}><View style={[{ backgroundColor: romFarge(r.romNr(m.o.rom_id)), padding: 6 }, BLAD]}><GjortKnapp x={x} m={m} /></View></StilPaa>;
  if (f === 'liten') return ring ? <Rad stil={{ flex: 1, gap: 14 }}>{sirkel(108)}<View style={{ flex: 1, gap: 4 }}><Tx str={19} vekt="700">{m.o.navn}</Tx><Tx str={15} svak>{`Mål: ${mal} dager`}</Tx></View></Rad> : <View style={{ flex: 1 }}><Rad><Tx str={18} vekt="700" style={{ flex: 1 }}>{m.o.navn}</Tx>{stort(24)}</Rad><Graf x={x} o={m.o} enkel dager={45} /></View>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 20, alignItems: 'stretch' }}><View style={{ flex: 0.7, justifyContent: 'space-between' }}><Rad><Tx str={20} vekt="700" style={{ flex: 1 }}>{m.o.navn}</Tx>{ring ? null : stort(26)}</Rad>{knapp}</View><View style={{ flex: 1, alignItems: ring ? 'center' : undefined }}>{ring ? sirkel(114) : <Graf x={x} o={m.o} dager={60} />}</View></Rad>;
  if (f === 'hoy' || f === 'midt') { const bred = f === 'midt'; return <View style={{ flex: 1, flexDirection: bred ? 'row' : 'column', gap: bred ? 22 : 10 }}><View style={{ flex: bred ? 0.7 : undefined, gap: 6, justifyContent: 'space-between' }}><View><Tx str={22} vekt="700">{m.o.navn}</Tx>{ring ? <Tx str={16} svak>{`Mål: ${mal} dager`}</Tx> : stort(bred ? 60 : 38)}</View>{bred ? knapp : null}</View><View style={{ flex: 1, alignItems: ring ? 'center' : undefined, justifyContent: 'center' }}>{ring ? sirkel(p.h > 2 ? 260 : bred ? 260 : 160) : <Graf x={x} o={m.o} dager={60} />}</View>{bred ? null : knapp}</View>; }
  const gjort = r.gjort(m.o.id), snitt = gjort.length > 1 ? Math.round((nr(r.dag(gjort[0])) - nr(r.dag(gjort[Math.min(6, gjort.length - 1)]))) / Math.min(6, gjort.length - 1)) : null;
  const perM = Array.from({ length: 6 }, (_, k) => maaned(r.idag.slice(0, 7), k - 5)).map((v) => ({ v, n: gjort.filter((g) => r.dag(g).startsWith(v)).length }));
  return (
    <Spalter>
      <Spalte del={0.62} tittel="Velg oppgave"><ScrollView style={{ flex: 1 }} contentContainerStyle={{ gap: 6 }} showsVerticalScrollIndicator={false}>{l.map((y) => { const v = y.o.id === m.o.id; return <Pressable key={y.o.id} onPress={() => velg(y.o.id)} accessibilityRole="button" accessibilityState={{ selected: v }} style={({ pressed }) => [{ minHeight: 50, paddingHorizontal: 13, paddingVertical: 7, backgroundColor: v ? s.aksent : s.kort, justifyContent: 'center' }, BLAD, pressed && { opacity: 0.6 }]}><Tx str={18} vekt="600" farge={v ? s.paAksent : s.tekst}>{y.o.navn}</Tx><Tx str={15} farge={v ? s.paAksent : s.dempet}>{Stor(naar(fraNr(r.sist(y.o.id)!), r.idag))}</Tx></Pressable>; })}</ScrollView></Spalte>
      <Spalte del={1.6}>
        <Rad stil={{ gap: 16 }}><View style={{ flex: 1 }}><Tx str={28} vekt="700">{m.o.navn}</Tx><Tx str={18} svak>{[r.romFor(m.o)?.navn, `mål ${mal} dager`, snitt ? `i snitt hver ${snitt}. dag` : null].filter(Boolean).join(' · ')}</Tx></View>{stort(54)}</Rad>
        <View style={{ flex: 1.5 }}><Graf x={x} o={m.o} dager={90} /></View>
        <Spalter>
          <Spalte tittel="Siste ganger"><View style={{ gap: 6 }}>{gjort.slice(0, 3).map((g) => <Rad key={g.id} stil={{ minHeight: 36 }}>{r.person(g.person) ? <PersonLapp x={r.person(g.person)!} /> : null}<Tx str={18} style={{ flex: 1 }}>{Stor(naar(r.dag(g), r.idag))}</Tx></Rad>)}</View></Spalte>
          <Spalte tittel="Ganger per måned"><Rad stil={{ alignItems: 'flex-start', justifyContent: 'space-between' }}>{perM.map((v) => <View key={v.v} style={{ alignItems: 'center', gap: 4 }}><Tx str={24} vekt="700">{v.n}</Tx><Hjerte str={16} farge={s.aksent2} tom={!v.n} /><Tx str={15} svak>{maanedNavn(v.v, false).slice(0, 3)}</Tx></View>)}</Rad></Spalte>
        </Spalter>
        <Rad><Hvem x={x} /><View style={{ flex: 1 }}>{knapp}</View>{fast === m.o.id ? <Kn ikon="arrow.uturn.backward" tekst="Vis det som trengs mest" trykk={() => p.settValg({ oppgave: '' })} /> : <Kn ikon="pin.fill" tekst="Vis alltid denne" trykk={() => p.settValg({ oppgave: m.o.id })} />}</Rad>
      </Spalte>
    </Spalter>
  );
}

export const gjorySiden: FlisType = {
  type: 'gjory-siden', navn: 'Gjøry: dager siden sist', ikon: 'chart.line.uptrend.xyaxis', farge: '#7A3563', under: 'Én oppgave som graf', kategori: 'Hjemme', b: 1, h: 1, populær: 68, kilder: ['gjory'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'graf', mulige: [{ v: 'graf', navn: 'Graf' }, { v: 'ring', navn: 'Ring' }] }, { id: 'oppgave', navn: 'Oppgave', slag: 'fra', kilde: 'gjory.oppgaver' }, DRAKT],
  Flis: (p) => <Gjory p={p} tittel="Siden sist" hva="Hvor lenge det er siden sist">{(x) => <Inni p={p} x={x} />}</Gjory>,
};
