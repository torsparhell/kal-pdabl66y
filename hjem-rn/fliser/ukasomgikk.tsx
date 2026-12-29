import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { form, Ikon, KobleTil, Rad, Ramme, statusTekst, Tx, UKEDAG } from './nye-felles';
import { uka as regn } from './nyregn';
import type { FlisProps, FlisType } from './typer';

// Uka som gikk: det han fikk til de siste sju dagene. Aldri det som ikke ble gjort, og aldri mot uka før (Tor 29.12.2026).
function Flis(p: FlisProps) {
  const na = useNa(600000), k = useKilde('uka.gjort'), okter = (useKilde('okter').data ?? []) as { start: number }[], u = regn((k.data ?? []) as never[], okter, na), f = form(p), maks = Math.max(1, ...u.dager.map((d) => d.antall));
  const hoved = <View><Rad stil={{ alignItems: 'baseline' }}><Tx str={p.stor ? 88 : f === 'liten' ? 40 : 54} vekt="800">{u.sum}</Tx><Tx str={p.stor ? 28 : 20} vekt="700">ting gjort</Tx></Rad>{u.best && f !== 'liten' ? <Tx str={p.stor ? 22 : 17} vekt="600">{`Flest på ${UKEDAG[new Date(u.best).getDay()]}`}</Tx> : null}{u.okter ? <Rad stil={{ marginTop: f === 'liten' ? 0 : 6 }}><Ikon navn="dumbbell.fill" str={18} farge="#FFD23F" /><Tx str={p.stor ? 22 : 17} vekt="600">{`${u.okter} ${u.okter === 1 ? 'treningsøkt' : 'treningsøkter'}`}</Tx></Rad> : null}</View>;
  const graf = (H: number) => <Rad stil={{ alignItems: 'flex-end', gap: 8 }}>{u.dager.map((d) => <View key={d.tid} style={{ flex: 1, alignItems: 'center', gap: 3 }}>{p.stor ? <Tx str={17} vekt="700">{d.antall || ''}</Tx> : null}<View style={{ width: '100%', height: Math.max(4, (d.antall / maks) * H), borderRadius: 6, backgroundColor: d.tid === u.best ? '#FFD23F' : 'rgba(255,255,255,.5)' }} /><Tx str={14} svak>{UKEDAG[new Date(d.tid).getDay()].charAt(0).toUpperCase()}</Tx></View>)}</Rad>;
  return (
    <Ramme p={p} farge="#0F6E56" til="#2C9A78" ikon="trophy.fill" tittel="Uka som gikk">
      {!u.sum && !u.okter ? <KobleTil p={p} ikon="trophy.fill" hva="Det du har fått til" hvordan={statusTekst(k, 'Kommer når du har krysset av noe.')} />
        : f === 'liten' ? <View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View>
        : p.b > 1 && !p.stor ? <Rad stil={{ flex: 1, gap: 26 }}><View style={{ flex: 1 }}>{hoved}</View><View style={{ flex: 1.2 }}>{graf(p.h > 1 ? Math.min(220, p.hoyde - 120) : 70)}</View></Rad>
        : <View style={{ flex: 1, justifyContent: 'space-between' }}>{hoved}{graf(p.stor ? Math.max(160, p.hoyde - 360) : Math.min(220, Math.max(50, p.hoyde - 260)))}</View>}
    </Ramme>
  );
}
export const ukasomgikk: FlisType = { type: 'ukasomgikk', navn: 'Uka som gikk', ikon: 'trophy.fill', farge: '#0F6E56', under: 'Det du fikk til de siste sju dagene', kategori: 'Hjemme', b: 1, h: 2, populær: 64, kunTor: true, kilder: ['uka.gjort', 'okter'], valg: [], Flis };
