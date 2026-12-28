import { useState } from 'react';
import { ScrollView, View } from 'react-native';
import { Flaggermus, Kn, nr, pluss, Rad, Rader, Rolig, Spalte, Spalter, StilPaa, Tx } from './elisabeth-felles';
import { BLAD, bryter, DRAKT, form, GjortKnapp, Gjory, type GjoryKjoer, gjortIDag, Hjerter, Hvem, hvemKort, OppgaveRader, PersonLapp, paaRom, romFarge, Tall, valgt } from './gjory-felles';
import type { MedStatus } from './gjory-regning';
import type { FlisProps, FlisType } from './typer';

// «Å gjøre» i Gjøry: det som trengs mest, med måler og avkryssing. Den som er profil på veggen, krysser av.
const INNEN = [[0, 'I dag'], [1, '1 dag'], [2, '2 dager'], [7, '1 uke'], [30, '1 måned']] as const;

function Kortet({ x, m, stor }: { x: GjoryKjoer; m: MedStatus; stor?: boolean }) {
  const rom = x.r.romFor(m.o), s = paaRom(romFarge(x.r.romNr(m.o.rom_id)));
  return (
    <StilPaa stil={s}><View style={[{ backgroundColor: s.bak, paddingHorizontal: 13, paddingVertical: 9, gap: 8, flexGrow: 1 }, BLAD]}>
      <Rad><View style={{ flex: 1 }}><Tx str={stor ? 21 : 18} vekt="700">{m.o.navn}</Tx><Tx str={15} svak>{[rom?.navn, hvemKort(x.r, m.o)].filter(Boolean).join(' · ')}</Tx></View>{x.r.innsats ? <Hjerter n={m.o.innsats} str={14} /> : null}</Rad>
      <GjortKnapp x={x} m={m} />
    </View></StilPaa>
  );
}

function Inni({ p, x }: { p: FlisProps; x: GjoryKjoer }) {
  const f = form(p), { r } = x, [innen, settInnen] = useState(0), [alle, settAlle] = useState(!bryter(p, 'bareMeg', false)), kort = valgt(p, 'utseende', 'liste') === 'kort';
  const hvem = (p.stor ? !alle : bryter(p, 'bareMeg', false)) ? x.hvem?.id ?? null : null, med = r.sortert(r.aktive.filter((o) => r.gjelder(o, hvem))).filter((m) => m.s.bor || m.s.t === 'venter');
  const l = med.filter((m) => m.s.igjen <= (p.stor ? innen : 0)), igjen = med.filter((m) => m.s.bor).reduce((a, m) => a + r.vekt(m.o.innsats), 0);
  const gjort = gjortIDag(r, r.idag, (g) => hvem === null || g.person === hvem), sum = <><Tall n={gjort} ord="gjort i dag" hjerte={r.innsats} str={18} /><Tall n={igjen} ord="igjen" hjerte={r.innsats} str={18} /></>;
  const kommer = med.filter((m) => m.s.t === 'venter')[0];
  const ferdig = <Rolig p={p} bilde={<Flaggermus str={p.h === 1 ? 70 : 110} farge="#F6A985" />} hode="Alt er gjort" under={kommer ? `Neste er ${kommer.o.navn.toLowerCase()}, ${kommer.s.igjen === 1 ? 'i morgen' : `om ${kommer.s.igjen} dager`}.` : 'Så fint.'} />;
  if (f === 'liten') { const m = l[0]; return !m ? ferdig : <View style={{ flex: 1, justifyContent: 'space-between' }}><Rad><View style={{ flex: 1 }}><Tx str={20} vekt="700">{m.o.navn}</Tx><Tx str={15} svak>{[r.romFor(m.o)?.navn, hvemKort(r, m.o)].filter(Boolean).join(' · ')}</Tx></View><Hvem x={x} navn={false} /></Rad><GjortKnapp x={x} m={m} /></View>; }
  const liste = kort ? <Rader p={p} kol={p.stor ? 2 : p.b === 1 ? 1 : 2} luft={10} rader={l.map((m) => ({ id: m.o.id, rad: <Kortet x={x} m={m} stor={p.stor} /> }))} /> : <OppgaveRader x={x} p={p} l={l} kol={p.b === 1 || p.stor ? 1 : 2} />;
  if (f === 'bred') return l.length ? <Rad stil={{ flex: 1, gap: 14, alignItems: 'stretch' }}><View style={{ flex: 1 }}>{liste}</View><View style={{ justifyContent: 'flex-end' }}><Hvem x={x} navn={false} /></View></Rad> : ferdig;
  if (f !== 'stor') return <><View style={{ flex: 1 }}>{l.length ? liste : ferdig}</View><Rad stil={{ justifyContent: 'space-between', flexWrap: 'wrap' }}><Hvem x={x} navn={p.b > 1} />{sum}</Rad></>;
  const siste = r.d.historikk.filter((g) => r.dag(g) === r.idag && (hvem === null || g.person === hvem)).sort((a, b) => Date.parse(b.tid) - Date.parse(a.tid));
  const uke = Array.from({ length: 7 }, (_, i) => pluss(r.idag, i + 1)).map((d) => ({ d, l: med.filter((m) => m.s.t === 'venter' && m.s.igjen === nr(d) - nr(r.idag)) })).filter((y) => y.l.length);
  const DAGNAVN = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'];
  return (
    <>
      <Rad stil={{ flexWrap: 'wrap' }}>{INNEN.map(([n, t]) => <Kn key={n} tekst={t} paa={innen === n} trykk={() => settInnen(n)} />)}<View style={{ flex: 1 }} /><Kn tekst="Alle" paa={alle} trykk={() => settAlle(true)} />{x.hvem ? <Kn tekst={`Bare ${x.hvem.navn}`} paa={!alle} trykk={() => settAlle(false)} /> : null}<Hvem x={x} /></Rad>
      <Spalter>
        <Spalte del={1.7}>{l.length ? liste : ferdig}</Spalte>
        <Spalte tittel="Gjort i dag">
          <ScrollView style={{ flex: 1 }} contentContainerStyle={{ gap: 6 }} showsVerticalScrollIndicator={false}>
            {siste.map((g) => <Rad key={g.id} stil={{ minHeight: 48 }}>{r.person(g.person) ? <PersonLapp x={r.person(g.person)!} navn={false} /> : null}<Tx str={18} style={{ flex: 1 }}>{r.oppgave(g.oppgave_id)?.navn}</Tx><Kn ikon="xmark" navn={`Ta bort ${r.oppgave(g.oppgave_id)?.navn ?? ''}`} trykk={() => x.taBort(g)} /></Rad>)}
            {siste.length ? null : <Tx str={18}>Ikke gjort noe ennå. Trykk på måleren når noe er gjort.</Tx>}
            {uke.length ? <Tx str={18} vekt="700" svak style={{ marginTop: 14 }}>Kommer denne uka</Tx> : null}
            {uke.map((y) => <View key={y.d} style={{ paddingVertical: 4 }}><Tx str={15} svak>{nr(y.d) - nr(r.idag) === 1 ? 'I morgen' : DAGNAVN[new Date(`${y.d}T12:00`).getDay()].replace(/^./, (c) => c.toUpperCase())}</Tx><Tx str={18}>{y.l.map((m) => m.o.navn).join(', ')}</Tx></View>)}
          </ScrollView>
          <Rad stil={{ justifyContent: 'space-between' }}>{sum}</Rad>
        </Spalte>
      </Spalter>
    </>
  );
}

export const gjoryNeste: FlisType = {
  type: 'gjory-neste', navn: 'Gjøry: neste', ikon: 'list.bullet', farge: '#5B3A86', under: 'Det som trengs mest, med måler', kategori: 'Hjemme', b: 1, h: 2, populær: 82, kilder: ['gjory'],
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'liste', mulige: [{ v: 'liste', navn: 'Liste' }, { v: 'kort', navn: 'Blader i romfargen' }] },
    { id: 'bareMeg', navn: 'Bare det som gjelder den som er her', slag: 'bryter', standard: false }, DRAKT,
  ],
  Flis: (p) => <Gjory p={p} tittel="Neste" liste hva="Det som trengs mest hjemme">{(x) => <Inni p={p} x={x} />}</Gjory>,
};
