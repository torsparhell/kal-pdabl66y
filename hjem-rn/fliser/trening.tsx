import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { dagerFra, Delt, form, Hopp, Ikon, isoDag, klokka, Kn, KobleTil, Kolonne, Kolonner, Kort, lengde, mandag, naar, Plakat, pluss, Rad, Rader, Ramme, Ring, statusTekst, Stor, tall, Tx, uke, useGjor, utseende, valgt } from './nye-felles';
import { nesteVakt } from './nye-vakt';
import type { FlisProps, FlisType } from './typer';

// Trening: ukas økter og tre likestilte forslag som passer vaktene. Bare Tors egne tall. Øktene føres i Løft.
export type Okt = { id: string; navn: string; start: number; slutt?: number; slag?: 'styrke' | 'lop' | 'tur' | 'annet'; km?: number; sett?: number };
const IKON = { styrke: 'dumbbell.fill', lop: 'figure.run', tur: 'figure.walk', annet: 'figure.mixed.cardio' };

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), k = useKilde('okter'), v = nesteVakt(useKilde('vakter').data, na), kal = useKilde('kalender').data;
  if (!k.data) return <Ramme p={p} farge="#8A2F3E" til="#B0562F" ikon="figure.run" tittel="Trening"><KobleTil p={p} ikon="figure.run" hva="Ukas økter som ringer" hvordan={statusTekst(k, 'Øktene kommer fra Løft.')} /></Ramme>;
  const alle = [...(k.data as Okt[])].sort((a, b) => b.start - a.start), forste = mandag(isoDag(na)), uka = alle.filter((o) => isoDag(o.start) >= forste), maal = tall(p, 'maal', 3), siste = alle[0], km = uka.reduce((s, o) => s + (o.km ?? 0), 0);
  const ord = valgt(p, 'felles', 'PT').toLowerCase(), pt = ord ? kal?.filter((h) => h.start > na && h.tittel.toLowerCase().split(/\W+/).includes(ord)).sort((a, b) => a.start - b.start)[0] : undefined;
  // Kort tid til vakta, eller nettopp ferdig: da passer noe lett
  const kort = v ? v.start - na < 5 * 3600000 && v.slutt > na : false, forslag: [string, string, string][] = kort ? [['Rolig tur', '20 min', 'figure.walk'], ['Tøy og rull', '10 min', 'figure.flexibility'], ['Kort styrke', '20 min', 'dumbbell.fill']] : [['Styrke', '45 min', 'dumbbell.fill'], ['Rolig løp', '30 min', 'figure.run'], ['Lang tur', '60 min', 'figure.hiking']];
  const ringer = (str: number) => <Rad stil={{ gap: str * 0.16, flexWrap: 'wrap' }}>{Array.from({ length: Math.max(maal, uka.length) }, (_, i) => { const o = uka[uka.length - 1 - i]; return <Hopp key={i} ved={!!o}><Ring andel={o ? 1 : 0} str={str} tykk={str * 0.12} farge="#FFD166"><Ikon navn={o ? IKON[o.slag ?? 'annet'] : 'circle.dotted'} str={str * 0.4} farge={o ? '#FFD166' : 'rgba(255,255,255,.5)'} /></Ring></Hopp>; })}</Rad>;
  const hode = uka.length >= maal ? 'Uka er i mål!' : uka.length ? `${uka.length} av ${maal} økter` : 'Ny uke', sist = siste ? `Sist: ${siste.navn} ${naar(isoDag(siste.start), na)}` : 'Ingen økter ennå', start = <Kn ikon="play.fill" tekst="Åpne Løft" trykk={() => { g.kjor('Åpner Løft', 'app.aapne', { app: 'loft' }); }} />;
  const valgene = (stor: boolean) => forslag.map(([navn, tid, ikon]) => <Rad key={navn} stil={{ gap: 12, minHeight: stor ? 58 : 40, ...(stor ? { backgroundColor: 'rgba(255,255,255,.16)', borderRadius: 18, paddingHorizontal: 14 } : {}) }}><Ikon navn={ikon} str={stor ? 28 : 22} /><Tx str={stor ? 21 : 17} vekt="700" style={{ flex: 1 }}>{navn}</Tx><Tx str={stor ? 18 : 16} svak>{tid}</Tx></Rad>);
  const okt = (o: Okt) => <Rad stil={{ minHeight: 48, gap: 12 }}><Ikon navn={IKON[o.slag ?? 'annet']} str={24} farge="#FFD166" /><View style={{ flex: 1 }}><Tx str={19} vekt="700">{o.navn}</Tx><Tx str={16} svak>{[Stor(naar(isoDag(o.start), na)), o.slutt ? lengde(o.slutt - o.start) : '', o.km ? `${o.km.toFixed(1).replace('.', ',')} km` : '', o.sett ? `${o.sett} sett` : ''].filter(Boolean).join(' · ')}</Tx></View></Rad>;
  const uker = Array.from({ length: 8 }, (_, i) => pluss(forste, -7 * (7 - i))).map((m) => ({ m, n: alle.filter((o) => { const d = isoDag(o.start); return d >= m && d < pluss(m, 7); }).length })), topp = Math.max(maal, ...uker.map((x) => x.n));
  return (
    <Ramme p={p} farge="#8A2F3E" til="#A64F2B" ikon="figure.run" tittel="Trening" g={g}>
      {valgt(p, 'utseende', 'ringer') === 'plakat' && !p.stor ? <Plakat p={p} bilde={(b) => <Ring andel={uka.length / maal} str={b} tykk={b * 0.1} farge="#FFD166"><Ikon navn="figure.run" str={b * 0.42} /></Ring>} over="Økter denne uka" stort={`${uka.length} av ${maal}`} under={sist} knapp={start} />
        : f === 'liten' ? <View style={{ flex: 1, justifyContent: 'center', gap: 6 }}>{ringer(Math.min(56, (p.bredde - 28) / Math.max(maal, uka.length) / 1.16))}<Tx str={19} vekt="800">{hode}</Tx><Tx str={15} svak>{pt && dagerFra(na, isoDag(pt.start)) < 3 ? `Sammen ${naar(isoDag(pt.start), na)} ${klokka(pt.start)}` : sist}</Tx></View>
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 20 }}><View style={{ flex: 1, gap: 6 }}>{ringer(60)}<Tx str={20} vekt="800">{hode}</Tx><Tx str={15} svak>{sist}</Tx></View><View style={{ flex: 1 }}>{valgene(false)}</View></Rad>
        : f === 'stor' ? (
          <Kolonner>
            <Kolonne><Tx str={36} vekt="800">{hode}</Tx>{ringer(92)}{km ? <Tx str={20}>{`${km.toFixed(1).replace('.', ',')} km løpt denne uka`}</Tx> : null}
              <Tx str={18} vekt="700" svak>Åtte uker</Tx><Rad stil={{ alignItems: 'flex-end', height: 150, gap: 8 }}>{uker.map((x) => <View key={x.m} style={{ flex: 1, alignItems: 'center', gap: 4 }}><View style={{ width: '100%', height: Math.max(6, (x.n / topp) * 112), borderRadius: 8, backgroundColor: x.n >= maal ? '#FFD166' : 'rgba(255,255,255,.35)' }} /><Tx str={14} svak>{uke(x.m)}</Tx></View>)}</Rad></Kolonne>
            <Kolonne tittel={kort ? 'Lett, for vakta er snart' : 'Tre som passer nå'}>{valgene(true)}<Rad>{start}</Rad>{pt ? <Kort><Rad><Ikon navn="heart.fill" str={24} farge="#FFB3D1" /><View style={{ flex: 1 }}><Tx str={19} vekt="700">Trening sammen</Tx><Tx str={17}>{`${Stor(naar(isoDag(pt.start), na))} ${klokka(pt.start)}`}</Tx></View></Rad></Kort> : null}</Kolonne>
            <Kolonne tittel="Siste økter">{alle.slice(0, 8).map((o) => <View key={o.id}>{okt(o)}</View>)}</Kolonne>
          </Kolonner>
        ) : f === 'midt' ? <Delt venstre={<>{ringer(86)}<Tx str={32} vekt="800">{hode}</Tx><Tx str={17} svak>{sist}</Tx></>} hoyre={<View style={{ flex: 1, justifyContent: 'center', gap: 10 }}>{valgene(true)}<Rad>{start}</Rad></View>} />
        : <>{ringer(62)}<Tx str={24} vekt="800">{hode}</Tx><Tx str={16} svak>{sist}</Tx><Rader p={p} rader={forslag.map((x, i) => ({ id: x[0], rad: valgene(false)[i] }))} /><Rad>{start}</Rad></>}
    </Ramme>
  );
}

export const trening: FlisType = {
  type: 'trening', navn: 'Trening', ikon: 'figure.run', farge: '#8A2F3E', under: 'Ukas økter, og tre som passer vaktene', kategori: 'Hjemme', b: 1, h: 1, populær: 66, kunTor: true, kilder: ['okter'],
  valg: [utseende(['ringer', 'En ring per økt'], ['plakat', 'Én stor ring']), { id: 'maal', navn: 'Økter i uka', slag: 'tall', min: 1, maks: 7, standard: 3 }, { id: 'felles', navn: 'Ord for felles trening i kalenderen', slag: 'tekst', hint: 'PT', standard: 'PT' }], Flis,
};
