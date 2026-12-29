import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { form, Ikon, isoDag, KobleTil, klokka, naar, omDager, Plakat, Rad, Rader, Ramme, statusTekst, Stor, Tx, utseende, valgt } from './nye-felles';
import { billetter as finn } from './nyregn';
import type { FlisProps, FlisType } from './typer';

// Billetter: konserter, forestillinger og reiser som står i kalenderen. Ordene det letes etter, ligger i «hjem.tillatt».
function Flis(p: FlisProps) {
  const na = useNa(600000), k = useKilde('billetter'), l = finn((k.data ?? []) as never[], na), f = form(p), x = l[0], tid = (y: typeof l[0]) => `${Stor(naar(isoDag(y.tid), na))}${y.heldag ? '' : ` ${klokka(y.tid)}`}`;
  const hoved = x ? <View style={{ gap: 2 }}><Tx str={p.stor ? 52 : f === 'liten' ? 24 : 32} vekt="800">{x.navn}</Tx><Tx str={p.stor ? 24 : 18} vekt="600">{tid(x)}</Tx>{f === 'liten' ? null : <Tx str={p.stor ? 20 : 16} svak>{x.om > 1 ? `Om ${x.om} dager` : omDager(x.om)}</Tx>}</View> : null;
  const liste = <Rader p={p} rader={l.slice(1, 9).map((y) => ({ id: y.navn + y.tid, rad: <View style={{ paddingVertical: 5 }}><Tx str={p.stor ? 22 : 17} vekt="700">{y.navn}</Tx><Tx str={p.stor ? 18 : 15} svak>{tid(y)}</Tx></View> }))} />;
  return (
    <Ramme p={p} farge="#6B1F3C" til="#9A3A5C" ikon="ticket.fill" tittel="Billetter">
      {!x ? <KobleTil p={p} ikon="ticket.fill" hva="Neste konsert eller reise" hvordan={statusTekst(k, 'Ingen konserter eller reiser i kalenderen nå.')} />
        : (valgt(p, 'utseende', 'liste') === 'plakat' || (f === 'hoy' && l.length < 4)) && !p.stor ? <Plakat p={p} bilde={(b) => <Ikon navn="ticket.fill" str={b * 0.75} farge="#FFB3D1" />} over={x.navn} stort={omDager(x.om)} under={l[1] && f === 'hoy' ? `${tid(x)}\n\nSå: ${l[1].navn}\n${tid(l[1])}` : tid(x)} />
        : f === 'liten' ? <View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View>
        : f === 'hoy' ? <>{hoved}<View style={{ flex: 1, marginTop: 10 }}>{liste}</View></>
        : <Rad stil={{ flex: 1, gap: 26, alignItems: 'stretch' }}><View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View><View style={{ flex: 1 }}>{liste}</View></Rad>}
    </Ramme>
  );
}
export const billetter: FlisType = { type: 'billetter', navn: 'Billetter', ikon: 'ticket.fill', farge: '#6B1F3C', under: 'Neste konsert, forestilling eller reise', kategori: 'Oss', b: 1, h: 2, populær: 68, kunTor: true, kilder: ['billetter'], valg: [utseende(['liste', 'Med de neste'], ['plakat', 'Den neste, stort'])], Flis };
