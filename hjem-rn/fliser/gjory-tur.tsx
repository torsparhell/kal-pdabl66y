import { ScrollView, View } from 'react-native';
import { Flaggermus, Kn, Rad, Rolig, StilPaa, Tx, useStil } from './elisabeth-felles';
import { BLAD, DRAKT, Figur, form, GjortKnapp, Gjory, type GjoryKjoer, Hvem, OppgaveRader, paaRom, PersonLapp, valgt } from './gjory-felles';
import type { MedStatus, Person } from './gjory-regning';
import type { FlisProps, FlisType } from './typer';

// På omgang: hvem sin tur det er. Gjør den ene det, går turen videre av seg selv, som i Gjøry.
function Inni({ p, x }: { p: FlisProps; x: GjoryKjoer }) {
  const f = form(p), { r } = x, s = useStil(), sider = valgt(p, 'utseende', 'sider') === 'sider';
  const l = r.sortert(r.aktive.filter((o) => o.pa_omgang && r.person(o.tur))).filter((m) => m.s.t !== 'pause' && m.s.t !== 'utenfor'), til = (y: Person) => l.filter((m) => m.o.tur === y.id);
  if (!l.length) return <Rolig p={p} bilde={<Flaggermus str={p.h === 1 && !p.stor ? 66 : 110} farge={s.aksent2} />} hode="Ingenting går på omgang" under="Slå på «På omgang» på en oppgave i Gjøry." />;
  const bytt = (m: MedStatus) => { const ny = r.nesteTur(m.o, m.o.tur!), navn = r.person(ny)?.navn ?? ''; x.g.kjor(`${m.o.navn} er ${navn} sin tur`, 'gjory.endre', { oppgave: m.o.id, endre: { tur: ny } }, () => { x.g.kjor('', 'gjory.endre', { oppgave: m.o.id, endre: { tur: m.o.tur } }); }); };
  const en = (m: MedStatus) => { const y = r.person(m.o.tur)!; return <View style={{ flex: 1, justifyContent: 'space-between', gap: 6 }}><Rad stil={{ gap: 12 }}><View style={[{ width: 54, height: 54, alignItems: 'center', justifyContent: 'center', backgroundColor: y.farge }, BLAD]}><Figur figur={y.figur} str={36} /></View><View style={{ flex: 1 }}><Tx str={16}>{`${y.navn} sin tur`}</Tx><Tx str={20} vekt="700">{m.o.navn}</Tx></View></Rad><StilPaa stil={paaRom('#7A3563')}><View style={[{ backgroundColor: '#96477A', padding: 4 }, BLAD]}><GjortKnapp x={x} m={m} /></View></StilPaa></View>; };
  if (f === 'liten') return en(l[0]);
  const personer = r.personer.filter((y) => til(y).length || y.id === x.hvem?.id);
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 24, alignItems: 'stretch' }}>{(sider ? personer.map((y) => til(y)[0]).filter(Boolean) : l).slice(0, 2).map((m) => <View key={m.o.id} style={{ flex: 1 }}>{en(m)}</View>)}</Rad>;
  if (!sider || (p.b === 1 && !p.stor)) return p.stor
    ? <><Rad stil={{ gap: 14 }}>{personer.map((y) => <PersonLapp key={y.id} x={y} ekstra={`har ${til(y).length}`} />)}<View style={{ flex: 1 }} /><Hvem x={x} /></Rad><StilPaa stil={paaRom('#7A3563')}><View style={[{ flex: 1, backgroundColor: '#7A3563', padding: 18 }, BLAD]}><OppgaveRader x={x} p={p} l={l} /></View></StilPaa></>
    : <StilPaa stil={paaRom('#7A3563')}><View style={[{ flex: 1, backgroundColor: '#7A3563', paddingHorizontal: 12, paddingVertical: 4 }, BLAD]}><OppgaveRader x={x} p={p} l={l} kol={p.b === 1 ? 1 : 2} /></View></StilPaa>;
  return (
    <View style={{ flex: 1, flexDirection: 'row', gap: p.stor ? 20 : 12 }}>
      {personer.map((y, i) => (
        <StilPaa key={y.id} stil={paaRom(i % 2 ? '#574285' : '#96477A')}>
          <View style={[{ flex: 1, backgroundColor: i % 2 ? '#574285' : '#96477A', padding: p.stor ? 20 : 12, gap: 8 }, BLAD]}>
            <Rad stil={{ gap: 10 }}><View style={[{ width: p.stor ? 70 : 40, height: p.stor ? 70 : 40, alignItems: 'center', justifyContent: 'center', backgroundColor: y.farge }, BLAD]}><Figur figur={y.figur} str={p.stor ? 46 : 28} /></View><Tx str={p.stor ? 28 : 20} vekt="700" style={{ flex: 1 }}>{`${y.navn} sin tur`}</Tx></Rad>
            {!til(y).length ? <View style={{ flex: 1, justifyContent: 'center' }}><Tx str={18} midt>Ingenting akkurat nå</Tx></View>
              : p.stor ? <ScrollView style={{ flex: 1 }} contentContainerStyle={{ flexGrow: 1 }} showsVerticalScrollIndicator={false}>{til(y).map((m) => <View key={m.o.id} style={{ gap: 8, paddingVertical: 12, flexGrow: 1, maxHeight: 190, justifyContent: 'center', borderBottomWidth: 1, borderColor: 'rgba(255,255,255,.35)' }}><View><Tx str={21} vekt="600">{m.o.navn}</Tx><Tx str={16} svak>{r.romFor(m.o)?.navn}</Tx></View><Rad><View style={{ flex: 1 }}><GjortKnapp x={x} m={m} hoy /></View><Kn ikon="arrow.triangle.2.circlepath" tekst="Bytt tur" trykk={() => bytt(m)} /></Rad></View>)}</ScrollView>
              : <OppgaveRader x={x} p={p} l={til(y)} hvem={false} />}
          </View>
        </StilPaa>
      ))}
    </View>
  );
}

export const gjoryTur: FlisType = {
  type: 'gjory-tur', navn: 'Gjøry: hvem sin tur', ikon: 'arrow.triangle.2.circlepath', farge: '#7F4488', under: 'Det som går på omgang', kategori: 'Hjemme', b: 1, h: 1, populær: 74, kilder: ['gjory'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'sider', mulige: [{ v: 'sider', navn: 'Hver sin side' }, { v: 'liste', navn: 'Én liste' }] }, DRAKT],
  Flis: (p) => <Gjory p={p} tittel="Hvem sin tur" hva="Det som går på omgang">{(x) => <Inni p={p} x={x} />}</Gjory>,
};
