import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { dato, form, Ikon, isoDag, KobleTil, omDager, Plakat, Rad, Rader, Ramme, statusTekst, Tx, utseende, valgt } from './nye-felles';
import { bursdager as finn } from './nyregn';
import type { FlisProps, FlisType } from './typer';

// Bursdager: fra kalenderen hans, alt som heter «… bursdag». Står alderen ikke der, sier flisa den ikke.
function Flis(p: FlisProps) {
  const na = useNa(600000), k = useKilde('bursdager'), l = finn((k.data ?? []) as never[], na), f = form(p), x = l[0];
  const hoved = x ? <View><Tx str={p.stor ? 72 : f === 'liten' ? 32 : 46} vekt="800">{x.om === 0 ? 'I dag!' : omDager(x.om)}</Tx><Tx str={p.stor ? 28 : 20} vekt="700">{x.navn}</Tx>{f === 'liten' ? null : <Tx str={p.stor ? 20 : 16} svak>{dato(isoDag(x.tid))}</Tx>}</View> : null;
  const liste = <Rader p={p} rader={l.slice(1, p.stor ? 14 : 8).map((y) => ({ id: y.navn, rad: <Rad stil={{ minHeight: 36 }}><Tx str={p.stor ? 22 : 17} vekt="600" style={{ flex: 1 }}>{y.navn.replace(/\s*bursdag$/i, '')}</Tx><Tx str={p.stor ? 20 : 16} svak>{dato(isoDag(y.tid))}</Tx></Rad> }))} />;
  return (
    <Ramme p={p} farge="#8A2C50" til="#B84A70" ikon="birthday.cake.fill" tittel="Bursdager">
      {!x ? <KobleTil p={p} ikon="birthday.cake.fill" hva="De neste bursdagene" hvordan={statusTekst(k, 'Fant ingen avtaler som heter bursdag.')} />
        : valgt(p, 'utseende', 'liste') === 'plakat' && !p.stor ? <Plakat p={p} bilde={(b) => <Ikon navn="birthday.cake.fill" str={b * 0.75} farge="#FFD23F" />} over={x.navn} stort={x.om === 0 ? 'I dag!' : omDager(x.om)} under={dato(isoDag(x.tid))} />
        : f === 'liten' ? <View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View>
        : f === 'hoy' ? <>{hoved}<View style={{ flex: 1, marginTop: 8 }}>{liste}</View></>
        : <Rad stil={{ flex: 1, gap: 26, alignItems: 'stretch' }}><View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View><View style={{ flex: 1 }}>{liste}</View></Rad>}
    </Ramme>
  );
}
export const bursdager: FlisType = { type: 'bursdager', navn: 'Bursdager', ikon: 'birthday.cake.fill', farge: '#8A2C50', under: 'De neste, fra kalenderen din', kategori: 'Oss', b: 1, h: 2, populær: 76, kunTor: true, kilder: ['bursdager'], valg: [utseende(['liste', 'Med de neste'], ['plakat', 'Én bursdag, stort'])], Flis };
