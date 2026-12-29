import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { type Gjoremal, useKilde, utfor, type Vaersted } from './data';
import { Boks, form, Ikon, Kn, Plakat, Rad, Rader, Ramme, Tx } from './nye-felles';
import { type Sesong, sesongen as finn } from './nyregn';
import type { FlisProps, FlisType } from './typer';

// Sesongen: det årstida og varselet sier er på tide. Aldri at noe er for sent (Tor 29.12.2026).
function Flis(p: FlisProps) {
  const na = useNa(3600000), vaer = (useKilde('vaer').data ?? []) as Vaersted[], gjoremal = (useKilde('gjoremal').data ?? []) as Gjoremal[], l = finn(vaer[0], gjoremal, na), f = form(p), x = l[0];
  const aapne = (s: Sesong) => { void utfor('app.aapne', { app: 'gjoreliste', maal: { sted: 'task', felt: { id: s.gm } } }); };
  const hoved = x ? <Rad stil={{ gap: 14 }}><Ikon navn={x.ikon} str={p.stor ? 96 : f === 'liten' ? 44 : 58} farge="#FFE08A" /><View style={{ flex: 1 }}><Tx str={p.stor ? 48 : f === 'liten' ? 24 : 30} vekt="800">{x.navn}</Tx><Tx str={p.stor ? 22 : 16} vekt="600">{x.hvorfor}</Tx></View></Rad> : null;
  return (
    <Ramme p={p} farge="#7A4A0C" til="#A8701E" ikon="leaf.fill" tittel="Sesongen">
      {!x ? <View style={{ flex: 1, justifyContent: 'center' }}><Tx str={24} vekt="800">Rolig sesong</Tx><Tx str={16} svak>Ingenting årstida maser om nå</Tx></View>
        : f === 'hoy' && l.length < 3 && !x.gm ? <Plakat p={p} bilde={(b) => <Ikon navn={x.ikon} str={b * 0.8} farge="#FFE08A" />} stort={x.navn} under={l[1] ? `${x.hvorfor}\n\nSå: ${l[1].navn}` : x.hvorfor} />
        : f === 'liten' ? <View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View>
        : <View style={{ flex: 1, flexDirection: p.b > 1 ? 'row' : 'column', gap: 16 }}><View style={[{ gap: 12 }, p.b > 1 ? { flex: 1, justifyContent: 'center' } : null]}>{hoved}{x.gm ? <Rad><Kn ikon="checklist" tekst="Gjøremålet" trykk={() => aapne(x)} /></Rad> : null}</View><View style={{ flex: 1 }}><Rader p={p} rader={l.slice(1).map((s) => ({ id: s.id, rad: <Rad stil={{ minHeight: 48, gap: 10 }}><Boks str={34} farge={s.naa ? '#FFE08A' : 'rgba(255,255,255,.2)'} rund><Ikon navn={s.ikon} str={18} farge={s.naa ? '#4A3000' : '#fff'} /></Boks><View style={{ flex: 1 }}><Tx str={17} vekt="700">{s.navn}</Tx><Tx str={15} svak>{s.hvorfor}</Tx></View></Rad> }))} /></View></View>}
    </Ramme>
  );
}
export const sesongen: FlisType = { type: 'sesongen', navn: 'Sesongen', ikon: 'leaf.fill', farge: '#7A4A0C', under: 'Det været og årstida sier er på tide', kategori: 'Hjemme', b: 1, h: 2, populær: 58, kilder: ['vaer', 'gjoremal'], valg: [], Flis };
