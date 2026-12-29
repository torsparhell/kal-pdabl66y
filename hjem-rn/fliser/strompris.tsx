import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { form, isoDag, KobleTil, klokka, Rad, Ramme, statusTekst, Tx } from './nye-felles';
import { billigst, type Pris } from './nyregn';
import type { FlisProps, FlisType } from './typer';

// Strømpris: spotprisen time for time, med moms. Tor har fastpris, så den er ikke med i Smartflisa (29.12.2026).
const T = 3600000, to = (t: number) => String(new Date(t).getHours()).padStart(2, '0');
function Flis(p: FlisProps) {
  const na = useNa(60000), k = useKilde('strompris'), l = (k.data ?? []) as Pris[], f = form(p), naa = l.find((x) => x.tid <= na && na < x.tid + T), b = billigst(l, na);
  const vis = p.stor ? l : l.filter((x) => isoDag(x.tid) === isoDag(na)), maks = Math.max(10, ...vis.map((x) => x.ore)), bunn = Math.min(0, ...vis.map((x) => x.ore));
  const graf = (H: number) => <View><View style={{ flexDirection: 'row', alignItems: 'flex-end', height: H, gap: p.stor ? 4 : 2 }}>{vis.map((x) => <View key={x.tid} style={{ flex: 1, height: Math.max(3, ((x.ore - bunn) / (maks - bunn)) * H), borderRadius: 3, backgroundColor: x.tid === naa?.tid ? '#fff' : b && x.tid >= b.fra && x.tid < b.til ? '#FFD23F' : 'rgba(255,255,255,.38)' }} />)}</View><Rad stil={{ justifyContent: 'space-between' }}>{[0, 0.5, 1].map((d) => { const x = vis[Math.min(vis.length - 1, Math.floor(d * vis.length))]; return x ? <Tx key={d} str={13} svak>{to(x.tid)}</Tx> : null; })}</Rad></View>;
  const stort = <View><Rad stil={{ alignItems: 'baseline' }}><Tx str={p.stor ? 80 : f === 'liten' ? 38 : 50} vekt="800">{naa ? String(Math.round(naa.ore)) : '–'}</Tx><Tx str={p.stor ? 30 : 20} vekt="700" svak>øre</Tx></Rad>{b ? <Tx str={p.stor ? 22 : 16} vekt="600">{`Billigst ${klokka(b.fra)} til ${klokka(b.til)}`}</Tx> : null}</View>;
  return (
    <Ramme p={p} farge="#0F5E4B" til="#1E8568" ikon="bolt.fill" tittel="Strømpris">
      {!naa ? <KobleTil p={p} ikon="bolt.fill" hva="Strømprisen time for time" hvordan={statusTekst(k, 'Fant ingen priser for i dag.')} />
        : p.b > 1 && !p.stor ? <Rad stil={{ flex: 1, gap: 26 }}><View style={{ flex: 1 }}>{stort}</View><View style={{ flex: 1.3 }}>{graf(p.h > 1 ? Math.min(240, p.hoyde - 110) : 74)}</View></Rad>
        : <View style={{ flex: 1, justifyContent: 'space-between' }}>{stort}{f === 'liten' ? null : graf(p.stor ? Math.max(180, p.hoyde - 330) : Math.min(240, p.hoyde - 210))}</View>}
    </Ramme>
  );
}
export const strompris: FlisType = { type: 'strompris', navn: 'Strømpris', ikon: 'bolt.fill', farge: '#0F5E4B', under: 'Spotprisen time for time', kategori: 'Hjemme', b: 1, h: 2, populær: 30, kilder: ['strompris'], valg: [], Flis };
