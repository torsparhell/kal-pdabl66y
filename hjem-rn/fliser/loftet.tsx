import { View } from 'react-native';
import Svg, { ClipPath, Circle, Defs, G, Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { kg, LOFT, LoftTom, tusen, useLoft } from './loft-deler';
import { Delt, form, Ikon, isoDag, Kn, Kolonne, Kolonner, naar, Plakat, Rad, Ramme, Stor, Tx, useGjor, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Løftet i alt: alt han har løftet, som noe man kan se for seg. Vektene er omtrentlige.
const TING: [en: string, flere: string, vekt: number][] = [['en katt', 'katter', 5], ['en sykkel', 'sykler', 14], ['et kjøleskap', 'kjøleskap', 70], ['et piano', 'pianoer', 250], ['ei ku', 'kyr', 600], ['en bil', 'biler', 1900], ['en elefant', 'elefanter', 6000], ['en buss', 'busser', 13000], ['et fly', 'fly', 41000], ['et lokomotiv', 'lokomotiver', 85000], ['en blåhval', 'blåhvaler', 140000], ['et godstog', 'godstog', 1000000]];
const TALLORD = ['', 'én', 'to', 'tre', 'fire', 'fem', 'seks', 'sju', 'åtte', 'ni', 'ti'];
export function somTing(kilo: number) {
  let i = 0;
  while (i < TING.length - 1 && TING[i + 1][2] <= kilo) i++;
  const [en, flere, vekt] = TING[i], n = Math.floor(kilo / vekt), neste = TING[i + 1];
  return { tekst: kilo < vekt ? `på vei til ${en}` : n === 1 ? en : `${TALLORD[n] ?? n} ${flere}`, neste: neste ? { navn: neste[0], andel: kilo / neste[2] } : null };
}

/** Lokomotivet fylles med farge etter hvor langt det er til neste ting */
function Lok({ str, andel }: { str: number; andel: number }) {
  const kropp = 'M10 26 Q10 14 22 14 H124 Q146 16 150 44 V58 H10Z';
  return (
    <Svg width={str} height={str * 0.5} viewBox="0 0 160 80">
      <Defs><ClipPath id="lok"><Path d={kropp} /></ClipPath></Defs>
      <Path d="M36 14 L52 4 L68 14" stroke="#fff" strokeOpacity={0.7} strokeWidth={2.5} fill="none" /><Path d={kropp} fill="rgba(255,255,255,.2)" />
      <G clipPath="url(#lok)"><Rect x={8} y={0} width={144 * Math.max(0.03, Math.min(1, andel))} height={80} fill={LOFT.kurve} /></G>
      <Path d="M118 22 H128 Q138 24 141 38 H118Z" fill="#123F3B" />{[24, 44, 64, 84].map((x) => <Rect key={x} x={x} y={24} width={13} height={10} rx={2} fill="#123F3B" opacity={0.55} />)}
      {[30, 50, 104, 124].map((x) => <Circle key={x} cx={x} cy={64} r={8} fill="#E9EEF5" />)}<Rect x={2} y={73} width={156} height={3} rx={1.5} fill="#fff" opacity={0.5} />
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), { l } = useLoft(), aapne = () => { g.kjor('Åpner Løft', 'app.aapne', { app: 'loft' }); };
  if (!l?.totaltKg) return <Ramme p={p} farge={LOFT.farge} til={LOFT.til} ikon="trophy.fill" tittel="Løftet i alt" g={g}><LoftTom p={p} ikon="trophy.fill" hva="Alt du har løftet til sammen" aapne={aapne} /></Ramme>;
  const t = somTing(l.totaltKg), kilo = `${tusen(l.totaltKg)} kg`, veien = t.neste ? `${Math.round(t.neste.andel * 100)} % av ${t.neste.navn}` : '', r = l.sisteRekord, uker = l.ukerPaaRad ? `${l.ukerPaaRad} ${l.ukerPaaRad === 1 ? 'uke' : 'uker'} på rad` : 'Ny rekke starter nå';
  const rekord = r ? `${r.navn} ${kg(r.kg)} kg × ${r.reps}` : '', linje = (ikon: string, a: string, b: string) => <Rad stil={{ gap: 12, minHeight: 44 }}><Ikon navn={ikon} str={26} farge={LOFT.rekord} /><View style={{ flex: 1 }}><Tx str={18} vekt="800">{a}</Tx>{b ? <Tx str={16} svak>{b}</Tx> : null}</View></Rad>;
  const rl = r ? linje('trophy.fill', rekord, `Rekord ${naar(isoDag(r.dato), na)}`) : null, ul = linje('flame.fill', uker, `${l.okter} økter i alt`), topp = Math.max(1, ...l.scoreUker);
  return (
    <Ramme p={p} farge={LOFT.farge} til={LOFT.til} ikon="trophy.fill" tittel="Løftet i alt" g={g}>
      {valgt(p, 'utseende', 'ting') === 'rekord' && !p.stor && r ? <Plakat p={p} bilde={(b) => <Ikon navn="trophy.fill" str={b * 0.8} farge={LOFT.rekord} />} over={`Siste rekord, ${naar(isoDag(r.dato), na)}`} stort={`${kg(r.kg)} kg × ${r.reps}`} under={r.navn} />
        : f === 'liten' ? <Rad stil={{ flex: 1, gap: 12 }}><Lok str={132} andel={t.neste?.andel ?? 1} /><View style={{ flex: 1 }}><Tx str={21} vekt="800">{Stor(t.tekst)}</Tx><Tx str={16}>{kilo}</Tx></View></Rad>
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 20 }}><Lok str={210} andel={t.neste?.andel ?? 1} /><View style={{ flex: 1 }}><Tx str={28} vekt="800">{Stor(t.tekst)}</Tx><Tx str={17}>{kilo}</Tx><Tx str={15} svak>{veien}</Tx></View><View style={{ flex: 1 }}>{rl}{ul}</View></Rad>
        : f === 'midt' ? <Delt venstre={<><Lok str={300} andel={t.neste?.andel ?? 1} /><Tx str={17} svak>{veien}</Tx></>} hoyre={<View style={{ flex: 1, justifyContent: 'center', gap: 10 }}><Tx str={36} vekt="800">{Stor(t.tekst)}</Tx><Tx str={20}>{kilo}</Tx>{rl}{ul}</View>} />
        : f === 'hoy' ? <View style={{ flex: 1, justifyContent: 'space-evenly' }}><View style={{ alignItems: 'center' }}><Lok str={280} andel={t.neste?.andel ?? 1} /></View><View><Tx str={27} vekt="800">{Stor(t.tekst)}</Tx><Tx str={17}>{kilo}</Tx></View>{rl}{p.h > 2 ? ul : null}{p.h > 2 ? <Tx str={16} svak>{veien}</Tx> : null}</View>
        : (
          <Kolonner>
            <Kolonne del={1.3}><View style={{ alignItems: 'center' }}><Lok str={500} andel={t.neste?.andel ?? 1} /></View><Tx str={48} vekt="800">{Stor(t.tekst)}</Tx><Tx str={24}>{`${kilo}, omtrent`}</Tx><Tx str={19} svak>{veien}</Tx></Kolonne>
            <Kolonne>{rl}{ul}<Tx str={18} vekt="700" svak>{`Styrkescore ${l.styrkescore}, tolv uker`}</Tx><Rad stil={{ alignItems: 'flex-end', height: 140, gap: 6 }}>{l.scoreUker.map((v, i) => <View key={i} style={{ flex: 1, height: Math.max(5, (v / topp) * 140), borderRadius: 5, backgroundColor: i === 11 ? LOFT.kurve : 'rgba(125,227,195,.45)' }} />)}</Rad><Rad><Kn ikon="arrow.up.forward.app.fill" tekst="Åpne Løft" trykk={aapne} /></Rad></Kolonne>
          </Kolonner>
        )}
    </Ramme>
  );
}

export const loftet: FlisType = { type: 'loftet', navn: 'Løftet i alt', ikon: 'trophy.fill', farge: LOFT.farge, under: 'Så mye som et lokomotiv, siste rekord og uker på rad', kategori: 'Moro', b: 1, h: 1, populær: 53, kunTor: true, kilder: ['loft'], valg: [utseende(['ting', 'Lokomotivet'], ['rekord', 'Siste rekord'])], Flis };
