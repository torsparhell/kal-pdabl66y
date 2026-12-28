import { useState } from 'react';
import { View } from 'react-native';
import { Flaggermus, isoDag, klokka, Kn, naar, pluss, Rad, Rader, Rolig, Spalte, Spalter, Stor, Tx, ukedag, useStil } from './elisabeth-felles';
import { DRAKT, Figur, form, Gjory, type GjoryKjoer, Hjerter, LITE_BLAD, PersonLapp, Tall, valgt } from './gjory-felles';
import { type Gjort, UKJENT } from './gjory-regning';
import type { FlisProps, FlisType } from './typer';

// Gjort: hvem som gjorde hva, og når. Uka som figurer eller som liste.
function Uka({ x, l, str, med }: { x: GjoryKjoer; l: Gjort[]; str: number; med: boolean }) {
  const s = useStil(), [h, sett] = useState(0), dager = Array.from({ length: 7 }, (_, i) => pluss(x.r.idag, i - 6)), plass = Math.max(1, Math.floor((h - (med ? 50 : 26)) / (str + 4)));
  return (
    <View style={{ flex: 1, flexDirection: 'row', gap: 6 }} onLayout={(e) => sett(e.nativeEvent.layout.height)}>
      {h ? dager.map((d) => { const her = l.filter((g) => x.r.dag(g) === d), hj = her.reduce((a, g) => a + x.r.vekt(g.innsats), 0); return (
        <View key={d} style={{ flex: 1, justifyContent: 'flex-end', alignItems: 'center', gap: 4 }} accessibilityLabel={`${ukedag(d)}: ${her.length} gjort`}>
          <View style={{ flexDirection: 'row', flexWrap: 'wrap-reverse', justifyContent: 'center', gap: 4 }}>{her.slice(0, plass * Math.max(1, Math.floor((str > 30 ? 100 : 40) / (str + 4)))).map((g) => { const y = x.r.person(g.person) ?? UKJENT; return <View key={g.id} style={[{ width: str, height: str, backgroundColor: y.farge, alignItems: 'center', justifyContent: 'center' }, LITE_BLAD]}><Figur figur={y.figur} str={str * 0.72} /></View>; })}</View>
          <View style={{ height: 1.5, alignSelf: 'stretch', backgroundColor: s.tekst }} />
          {med ? <Tx str={17} vekt="700">{hj}</Tx> : null}
          <Tx str={14} vekt={d === x.r.idag ? '700' : '500'} svak={d !== x.r.idag}>{Stor(ukedag(d).slice(0, 3))}</Tx>
        </View>); }) : null}
    </View>
  );
}

function Inni({ p, x }: { p: FlisProps; x: GjoryKjoer }) {
  const f = form(p), { r } = x, s = useStil(), [bare, velg] = useState<string | null>(null), uka = valgt(p, 'utseende', 'uka') === 'uka', fra = pluss(r.idag, -6);
  const alle = [...r.d.historikk].filter((g) => !p.stor || !bare || g.person === bare).sort((a, b) => Date.parse(b.tid) - Date.parse(a.tid)), l = alle.filter((g) => r.dag(g) >= fra), sum = l.reduce((a, g) => a + r.vekt(g.innsats), 0);
  if (!alle.length && !bare) return <Rolig p={p} bilde={<Flaggermus str={p.h === 1 && !p.stor ? 66 : 110} farge={s.aksent2} />} hode="Ikke gjort ennå" under="Det første dere krysser av, vises her." />;
  const rad = (g: Gjort) => { const o = r.oppgave(g.oppgave_id), y = r.person(g.person), tid = isoDag(Date.parse(g.tid)); return (
    <Rad stil={{ minHeight: p.stor ? 60 : 50, borderBottomWidth: 1, borderColor: s.linje, gap: 10, paddingVertical: 4 }}>
      {y ? <PersonLapp x={y} navn={p.stor || p.b > 1} /> : null}
      <View style={{ flex: 1 }}><Tx str={p.stor ? 20 : 17} vekt="600">{o?.navn ?? 'Slettet oppgave'}</Tx><Tx str={p.stor ? 16 : 14} svak>{[p.b === 1 && !p.stor ? null : o && r.romFor(o)?.navn, `${naar(tid, r.idag)} ${klokka(Date.parse(g.tid))}`].filter(Boolean).join(' · ')}</Tx></View>
      {r.innsats ? <Hjerter n={g.innsats} /> : null}
      {p.stor ? <Kn ikon="xmark" navn={`Ta bort ${o?.navn ?? ''}`} trykk={() => x.taBort(g)} /> : null}
    </Rad>); };
  const hode = <Tall n={sum} ord="på sju dager" hjerte={r.innsats} str={20} />, liste = <Rader p={p} luft={0} kol={p.b > 1 && !p.stor ? 2 : 1} rader={alle.slice(0, 80).map((g) => ({ id: g.id, rad: rad(g) }))} />;
  if (f === 'liten') return uka ? <Uka x={x} l={l} str={20} med={false} /> : liste;
  if (f === 'bred') return uka ? <Rad stil={{ flex: 1, gap: 20, alignItems: 'stretch' }}><View style={{ flex: 0.5, justifyContent: 'center', gap: 8 }}>{hode}<Rad>{r.personer.map((y) => <PersonLapp key={y.id} x={y} />)}</Rad></View><View style={{ flex: 1 }}><Uka x={x} l={l} str={24} med={false} /></View></Rad> : liste;
  if (f !== 'stor') return <>{hode}{uka ? p.b > 1 ? <Spalter><Spalte><Uka x={x} l={l} str={30} med /></Spalte><Spalte><Rader p={p} luft={0} rader={alle.slice(0, 20).map((g) => ({ id: g.id, rad: rad(g) }))} /></Spalte></Spalter> : <><View style={{ flex: 1 }}><Uka x={x} l={l} str={30} med /></View>{p.h > 2 ? <View style={{ flex: 1.2 }}>{liste}</View> : null}</> : liste}</>;
  return (
    <>
      <Rad><Kn tekst="Alle" paa={!bare} trykk={() => velg(null)} />{r.personer.map((y) => <Kn key={y.id} tekst={y.navn} paa={bare === y.id} trykk={() => velg(y.id)} />)}<View style={{ flex: 1 }} />{hode}</Rad>
      <Spalter>
        <Spalte del={1.1}>{alle.length ? liste : <Tx str={20}>Ikke gjort noe ennå.</Tx>}</Spalte>
        <Spalte tittel="Uka"><View style={{ flex: 1.2 }}><Uka x={x} l={l} str={38} med /></View>
          <Tx str={18} vekt="700" svak>Gjort oftest siste 30 dager</Tx>
          <Rader p={p} hele rader={oftest(alle, pluss(r.idag, -29), x).map(([o, n]) => ({ id: o, rad: <Rad stil={{ minHeight: 34 }}><Tx str={19} style={{ flex: 1 }}>{r.oppgave(o)?.navn}</Tx><Tx str={19} vekt="700">{n === 1 ? '1 gang' : `${n} ganger`}</Tx></Rad> }))} />
        </Spalte>
      </Spalter>
    </>
  );
}
function oftest(l: Gjort[], fra: string, x: GjoryKjoer) { const n = new Map<string, number>(); for (const g of l) if (x.r.dag(g) >= fra && x.r.oppgave(g.oppgave_id)) n.set(g.oppgave_id, (n.get(g.oppgave_id) ?? 0) + 1); return [...n].sort((a, b) => b[1] - a[1]).slice(0, 8); }

export const gjoryGjort: FlisType = {
  type: 'gjory-gjort', navn: 'Gjøry: gjort', ikon: 'checkmark.circle.fill', farge: '#574285', under: 'Hvem gjorde hva denne uka', kategori: 'Hjemme', b: 1, h: 1, populær: 70, kilder: ['gjory'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'uka', mulige: [{ v: 'uka', navn: 'Uka i figurer' }, { v: 'liste', navn: 'Liste' }] }, DRAKT],
  Flis: (p) => <Gjory p={p} tittel="Gjort" liste hva="Hvem som gjorde hva">{(x) => <Inni p={p} x={x} />}</Gjory>,
};
