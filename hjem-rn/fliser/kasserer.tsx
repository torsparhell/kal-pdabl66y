import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { bryter, Fast, form, Ikon, isoDag, Kn, KobleTil, Midt, naar, Plakat, Rad, Rader, Ramme, statusTekst, Stor, Tx, useAapent, useGjor, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Kasserer-kø: bilagene som venter på Tor. «Litt»: bare antallet. Hvem, hva og beløp vises når veggen er åpen. Alt gjøres i Regnskap.
export type Bilag = { id: string; navn: string; fra?: string; hvorfor?: string; belop?: number; dato: string };
const kr = (n: number) => `${Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0')}\u00a0kr`;

/** En bunke som krymper etter hvert som det blir gjort */
function Bunke({ antall, str }: { antall: number; str: number }) {
  const n = Math.min(4, antall);
  return <View style={{ width: str, height: str }}>{Array.from({ length: Math.max(1, n) }, (_, i) => <View key={i} style={{ position: 'absolute', left: str * 0.1 + i * 4, top: str * 0.16 - i * 5, width: str * 0.66, height: str * 0.8, borderRadius: str * 0.1, backgroundColor: i === n - 1 || !n ? '#fff' : `rgba(255,255,255,${0.35 + i * 0.15})`, transform: [{ rotate: `${(i - n / 2) * 3}deg` }], alignItems: 'center', justifyContent: 'center' }}>{i === n - 1 || !n ? n ? <Tx str={str * 0.36} vekt="800" style={{ color: '#2F4E46' }}>{antall}</Tx> : <Ikon navn="checkmark" str={str * 0.36} farge="#2F7D55" /> : null}</View>)}</View>;
}

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), k = useKilde('bilag'), aapent = useAapent(p, 'skjul'), alle = [...((k.data ?? []) as Bilag[])].sort((a, b) => a.dato.localeCompare(b.dato)), n = alle.length;
  if (!k.data) return <Ramme p={p} farge="#2F4E46" til="#456C5E" ikon="doc.text.fill" tittel="Bilag"><KobleTil p={p} ikon="doc.text.fill" hva="Bilag som venter på deg" hvordan={statusTekst(k, 'Bilagene kommer fra Regnskap.')} /></Ramme>;
  const app = (id?: string) => { g.kjor('Åpner Regnskap', 'app.aapne', { app: 'regnskap', id }); };
  const hode = n ? (n === 1 ? 'Ett bilag venter' : `${n} bilag venter`) : 'Alt er i orden', belop = bryter(p, 'belop', true);
  const rad = (b: Bilag) => <Rad stil={{ minHeight: p.stor ? 60 : 46, gap: 12 }}><View style={{ flex: 1 }}><Tx str={p.stor ? 21 : 17} vekt="700">{b.navn}</Tx><Tx str={p.stor ? 17 : 15} svak>{[b.fra, Stor(naar(b.dato, na)), p.stor ? b.hvorfor : ''].filter(Boolean).join(' · ')}</Tx></View>{belop && b.belop != null ? <Tx str={p.stor ? 21 : 17} vekt="800">{kr(b.belop)}</Tx> : null}{p.stor ? <Kn ikon="arrow.up.forward.app.fill" navn={`Åpne ${b.navn} i Regnskap`} trykk={() => app(b.id)} /> : null}</Rad>;
  return (
    <Ramme p={p} farge="#2F4E46" til="#456C5E" ikon="doc.text.fill" tittel="Bilag" g={g}>
      {valgt(p, 'utseende', 'liste') === 'plakat' && !p.stor && n ? <Plakat p={p} bilde={(b) => <Ikon navn="doc.text.fill" str={b * 0.8} />} over="Bilag som venter" stort={String(n)} under={aapent ? `Eldst: ${alle[0].navn}` : undefined} />
        : f === 'liten' || f === 'bred' ? <Rad stil={{ flex: 1, gap: 16 }}><Bunke antall={n} str={100} /><View style={{ flex: 1 }}><Tx str={22} vekt="800">{hode}</Tx>{aapent && n ? <Tx str={16}>{`Eldst: ${alle[0].navn}`}</Tx> : null}</View>{f === 'bred' ? <Kn ikon="arrow.up.forward.app.fill" tekst="Åpne Regnskap" trykk={() => app()} /> : null}</Rad>
        : !p.stor && (!aapent || !n) ? <Midt bilde={<Bunke antall={n} str={140} />} hode={hode} />
        : <><Rad stil={{ gap: 16 }}><Fast><Bunke antall={n} str={p.stor ? 120 : 84} /></Fast><Tx str={p.stor ? 38 : 22} vekt="800" style={{ flex: 1 }}>{hode}</Tx>{p.stor ? <Kn sterk ikon="arrow.up.forward.app.fill" tekst="Åpne Regnskap" trykk={() => app()} /> : null}</Rad>
          {aapent ? <Rader p={p} luft={p.stor ? 8 : 4} rader={alle.map((b) => ({ id: b.id, rad: rad(b) }))} /> : n ? <Tx str={17} svak>Bilagene vises når veggen er låst opp.</Tx> : null}</>}
    </Ramme>
  );
}

export const kasserer: FlisType = { type: 'kasserer', navn: 'Bilag som venter', ikon: 'doc.text.fill', farge: '#2F4E46', under: 'Foreningens bilag til godkjenning', kategori: 'Penger og post', b: 1, h: 1, populær: 50, kunTor: true, kunNaer: true, kilder: ['bilag'], valg: [utseende(['liste', 'Bunke og liste'], ['plakat', 'Bare antallet']), { id: 'belop', navn: 'Vis beløp', slag: 'bryter', standard: true }], Flis };
