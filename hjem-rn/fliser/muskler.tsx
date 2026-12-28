import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { Kropp, LOFT, LoftTom, trinn, useLoft } from './loft-deler';
import { MUSKLER } from './loft-regn';
import { Delt, form, isoDag, Kn, Kolonne, Kolonner, Kort, naar, Rad, Rader, Ramme, Stolpe, Stor, Tx, useGjor, useK, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Musklene: hva som er trent de siste sju dagene, på samme figur som i Løft. Det som mangler, sies vennlig.
function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), kk = useK(), { l } = useLoft(), aapne = () => { g.kjor('Åpner Løft', 'app.aapne', { app: 'loft' }); };
  if (!l?.okter) return <Ramme p={p} farge={LOFT.farge} til={LOFT.til} ikon="figure.arms.open" tittel="Musklene" g={g}><LoftTom p={p} ikon="figure.arms.open" hva="Hva du har trent denne uka" aapne={aapne} /></Ramme>;
  const sett = (m: string) => l.muskelsett[m] ?? 0, trent = MUSKLER.filter((m) => sett(m) > 0), mangler = MUSKLER.filter((m) => !sett(m)), topp = Math.max(10, ...MUSKLER.map(sett)), sorter = [...MUSKLER].sort((a, b) => sett(b) - sett(a));
  const antall = (m: string) => { const n = sett(m); return n ? `${Math.round(n)} sett` : 'Hviler'; }, hode = `${trent.length} av ${MUSKLER.length}`, neste = mangler.length ? `Neste kan være ${mangler.slice(0, 2).join(' og ')}` : 'Hele kroppen er med';
  const kropp = (str: number) => <Kropp str={str} farge={(m) => trinn(sett(m))} />;
  const rad = (m: string) => <View style={{ gap: 4 }}><Rad><Tx str={p.stor ? 18 : 16} vekt="700" style={{ flex: 1 }}>{Stor(m)}</Tx><Tx str={p.stor ? 17 : 15} svak>{antall(m)}</Tx></Rad><Stolpe andel={sett(m) / topp} farge={trinn(sett(m))} tykk={(p.stor ? 10 : 7) * kk} /></View>, rader = sorter.map((m) => ({ id: m, rad: rad(m) })), stolper = valgt(p, 'utseende', 'kropp') === 'stolper';
  return (
    <Ramme p={p} farge={LOFT.farge} til={LOFT.til} ikon="figure.arms.open" tittel="Musklene denne uka" g={g}>
      {f === 'stor' ? (
        <Kolonner>
          <Kolonne del={1.2} fast><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{kropp(410)}</View></Kolonne>
          <Kolonne><Tx str={30} vekt="800">{`${hode} er trent`}</Tx><Tx str={18}>{neste}</Tx>{sorter.map((m) => <View key={m}>{rad(m)}</View>)}</Kolonne>
          <Kolonne tittel="Hvor uthvilt">{l.forslag.navn ? <Kort><Tx str={22} vekt="800">{l.forslag.navn}</Tx>{l.forslag.hvorfor ? <Tx str={17}>{`${l.forslag.hvorfor}.`}</Tx> : null}</Kort> : null}{sorter.filter((m) => l.klarhet[m] !== undefined).sort((a, b) => l.klarhet[b] - l.klarhet[a]).map((m) => <Rad key={m}><Tx str={17} style={{ flex: 1 }}>{Stor(m)}</Tx><Tx str={17} vekt="700">{`${l.klarhet[m]} %`}</Tx></Rad>)}<Rad><Kn ikon="arrow.up.forward.app.fill" tekst="Åpne Løft" trykk={aapne} /></Rad></Kolonne>
        </Kolonner>
      ) : p.h === 1 ? <Rad stil={{ flex: 1, gap: 16 }}>{stolper ? null : kropp(p.visTittel ? 102 : 122)}<View style={{ flex: 1 }}><Tx str={30} vekt="800">{hode}</Tx><Tx str={16}>{neste}</Tx></View>{f === 'bred' || stolper ? <View style={{ flex: 1.2, alignSelf: 'stretch' }}><Rader p={p} rader={rader} luft={6} /></View> : null}</Rad>
        : f === 'midt' ? <Delt venstre={stolper ? <><Tx str={60} vekt="800">{hode}</Tx><Tx str={20}>{neste}</Tx></> : <View style={{ alignItems: 'center' }}>{kropp(262)}</View>} hoyre={<>{stolper ? null : <Tx str={18} vekt="700">{neste}</Tx>}<Rader p={p} rader={rader} luft={6} /></>} />
        : stolper ? <><Tx str={17} vekt="700">{neste}</Tx><Rader p={p} rader={rader} luft={6} /></>
        : <><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{kropp(p.h > 2 ? 300 : 206)}</View><Tx str={24} vekt="800" midt>{hode}</Tx><Tx str={16} midt>{neste}</Tx>{p.h > 2 && l.sistTrent[mangler[0]] ? <Tx str={15} svak midt>{`${Stor(mangler[0])} sist ${naar(isoDag(l.sistTrent[mangler[0]]), na)}`}</Tx> : null}</>}
    </Ramme>
  );
}

export const muskler: FlisType = { type: 'muskler', navn: 'Musklene', ikon: 'figure.arms.open', farge: LOFT.farge, under: 'Hva du har trent de siste sju dagene', kategori: 'Hjemme', b: 1, h: 2, populær: 57, kunTor: true, kilder: ['loft'], valg: [utseende(['kropp', 'Kroppen'], ['stolper', 'Stolper'])], Flis };
