import { View } from 'react-native';
import { useKilde } from './data';
import { form, Ikon, KobleTil, Plakat, Rad, Rader, Ramme, statusTekst, Tx } from './nye-felles';
import { type Maskin, maskiner } from './nyregn';
import type { FlisProps, FlisType } from './typer';

// Maskinene: hva som går, og hvor lenge det er igjen. Trenger Miele i Home Assistant.
const ORD: Record<Maskin['tilstand'], string> = { gaar: 'I gang', ferdig: 'Ferdig', venter: 'Venter', av: 'Av' };
const tid = (m: Maskin) => (m.igjen === undefined ? ORD[m.tilstand] : m.igjen < 60 ? `${m.igjen} min` : `${Math.floor(m.igjen / 60)} t ${m.igjen % 60} min`);
function Flis(p: FlisProps) {
  const k = useKilde('hus'), l = maskiner((k.data ?? []) as never[]), f = form(p), x = l[0];
  const hoved = x ? <Rad stil={{ gap: 14 }}><Ikon navn={x.ikon} str={p.stor ? 96 : f === 'liten' ? 46 : 60} farge="#CFE6FF" /><View style={{ flex: 1 }}><Tx str={p.stor ? 60 : f === 'liten' ? 28 : 36} vekt="800">{tid(x)}</Tx><Tx str={p.stor ? 24 : 18} vekt="600">{x.navn}</Tx></View></Rad> : null;
  return (
    <Ramme p={p} farge="#185FA5" til="#2F86CF" ikon="washer.fill" tittel="Maskinene">
      {!x ? <KobleTil p={p} ikon="washer.fill" hva="Hvor lenge det er igjen av vasken" hvordan={k.status === 'klar' ? 'Miele må kobles til Home Assistant.' : statusTekst(k, 'Miele må kobles til Home Assistant.')} />
        : f === 'hoy' && l.length < 3 ? <Plakat p={p} bilde={(b) => <Ikon navn={x.ikon} str={b * 0.8} farge="#CFE6FF" />} over={x.navn} stort={tid(x)} under={l[1] ? `${l[1].navn}: ${tid(l[1])}` : undefined} />
        : f === 'liten' ? <View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View>
        : <View style={{ flex: 1, flexDirection: p.b > 1 ? 'row' : 'column', gap: 16 }}><View style={p.b > 1 ? { flex: 1, justifyContent: 'center' } : undefined}>{hoved}</View><View style={{ flex: 1 }}><Rader p={p} rader={l.slice(1).map((m) => ({ id: m.id, rad: <Rad stil={{ minHeight: 40 }}><Ikon navn={m.ikon} str={20} /><Tx str={18} vekt="600" style={{ flex: 1 }}>{m.navn}</Tx><Tx str={17} svak>{tid(m)}</Tx></Rad> }))} /></View></View>}
    </Ramme>
  );
}
export const maskinene: FlisType = { type: 'maskinene', navn: 'Maskinene', ikon: 'washer.fill', farge: '#185FA5', under: 'Hvor lenge det er igjen av vasken', kategori: 'Hjemme', b: 1, h: 1, populær: 50, kilder: ['hus'], valg: [], Flis };
