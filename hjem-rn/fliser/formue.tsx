import { View } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { bryter, Data, ett, FELLESVALG, farger, FLISFARGE, kr, krKort, Laast, MND, type Props, Ramme, Sym, Tx, useSynlig, useTema, v } from './deler-kjente1';
import { useKilde } from './data';
import type { FlisType } from './typer';

export type Punkt = { maned: string; sum: number };
const mnd = (s: string, lang?: boolean) => { const m = MND[Number(s.slice(5, 7)) - 1] ?? ''; return lang ? `${m} ${s.slice(0, 4)}` : m.slice(0, 3); };

function Kurve({ data, b, h, flate, prikk = true, soyler }: { data: Punkt[]; b: number; h: number; flate?: boolean; prikk?: boolean; soyler?: boolean }) {
  const t = useTema(), lav = Math.min(...data.map((x) => x.sum)), hoy = Math.max(...data.map((x) => x.sum)), sp = hoy - lav || 1, n = data.length;
  if (soyler) { const bb = b / n, gulv = lav - sp * 0.25; return <Svg width={b} height={h}>{data.map((x, i) => { const hh = ((x.sum - gulv) / (hoy - gulv || 1)) * h; return <Rect key={x.maned} x={i * bb + bb * 0.14} y={h - hh} width={bb * 0.72} height={hh} rx={Math.min(6, bb / 4)} fill={t.tekst} opacity={i === n - 1 ? 1 : 0.5} />; })}</Svg>; }
  const x = (i: number) => (n > 1 ? (i / (n - 1)) * (b - (prikk ? 10 : 0)) : b / 2), y = (s: number) => 8 + (1 - (s - lav) / sp) * (h - 16), d = data.map((q, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)} ${y(q.sum).toFixed(1)}`).join('');
  return <Svg width={b} height={h}>{flate ? <Path d={`${d}L${b} ${y(data[n - 1].sum)}L${b} ${h}L0 ${h}Z`} fill={t.tekst} opacity={0.18} /> : null}<Path d={d} stroke={t.tekst} strokeWidth={flate ? 3.5 : 2.5} fill="none" strokeLinejoin="round" strokeLinecap="round" />{prikk ? <Circle cx={x(n - 1)} cy={y(data[n - 1].sum)} r={6} fill={t.tekst} /> : null}</Svg>;
}

function Formue(p: Props) {
  const k = useKilde('formuehistorikk'), form = useKilde('formueretning'), synlig = useSynlig(p, k), maneder = v(p, 'maneder', 12);
  // Låst med «litt»: bare kurvens form, uten kroner
  const litt = ((form.data ?? k.data ?? []) as Punkt[]).slice(-maneder);
  return (
    <Ramme p={p} tittel="Formue" ikon="chart.line.uptrend.xyaxis" farger={FLISFARGE.formue} standard="livlig">
      {synlig === 'alt' ? <Data k={k} navn="formuehistorikk" p={p} ikon="chart.line.uptrend.xyaxis" viser="Formuen måned for måned" koble="Budsjett må kobles til flisa.">{(d: Punkt[]) => (d.length ? <Innhold p={p} alle={d} data={d.slice(-maneder)} utenKroner={v(p, 'retning', false)} /> : <Tx s={19} w="600">Kurven kommer når Budsjett har tall for en måned.</Tx>)}</Data>
        : synlig === 'litt' && litt.length > 1 ? <Innhold p={{ ...p, stor: false }} alle={litt} data={litt} utenKroner /> : <Laast prikk={false} rader={p.h === 1 && !p.stor ? 2 : 3} />}
    </Ramme>
  );
}

function Innhold({ p, alle, data, utenKroner }: { p: Props; alle: Punkt[]; data: Punkt[]; utenKroner: boolean }) {
  const t = useTema(), stil = v(p, 'stil', 'stor'), siste = data[data.length - 1], forste = data[0], endring = siste.sum - forste.sum, opp = endring >= 0, lav = p.h === 1 && !p.stor, W = p.bredde - 32, H = p.hoyde - 32 - (p.visTittel ? 28 : 0);
  const retning = opp ? 'Det går oppover' : 'Litt ned nå', tekst = utenKroner ? `Siste ${data.length} måneder` : `${opp ? '▲' : '▼'} ${kr(Math.abs(endring))} på ${data.length} mnd`;
  const tall = (s: number) => <Tx s={utenKroner ? s * 0.72 : s} w="800" fast numberOfLines={1} adjustsFontSizeToFit style={{ fontVariant: ['tabular-nums'] }}>{utenKroner ? retning : kr(siste.sum)}</Tx>;
  const merke = <View style={{ alignSelf: 'flex-start', borderRadius: 16, paddingHorizontal: 12, paddingVertical: 5, backgroundColor: t.flate }}><Tx s={p.stor ? 19 : 15} w="700" fast>{tekst}</Tx></View>;
  if (p.stor) {
    const aar = alle.slice(-13), i = aar.slice(1).map((x, j) => ({ maned: x.maned, sum: x.sum - aar[j].sum })), mest = Math.max(1, ...i.map((x) => Math.abs(x.sum))), best = [...i].sort((a, b) => b.sum - a.sum)[0];
    return (
      <View style={{ flex: 1, gap: 14 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 20 }}><View style={{ flex: 1 }}>{tall(68)}</View>{merke}</View>
        <Kurve data={data} b={W} h={H * 0.4} flate soyler={stil === 'soyler'} />
        <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}><Tx s={16} svak>{mnd(forste.maned, true)}</Tx><Tx s={16} svak>{mnd(siste.maned, true)}</Tx></View>
        {i.length > 1 ? <><Tx s={19} w="700">{utenKroner ? 'Endring hver måned' : `Endring hver måned. Best var ${mnd(best.maned, true)}.`}</Tx>
          <View style={{ flex: 1, flexDirection: 'row', alignItems: 'flex-end' }}>{i.map((x) => <View key={x.maned} style={{ flex: 1, alignItems: 'center', gap: 4 }}>{utenKroner ? null : <Tx s={14} w="600" fast>{`${x.sum >= 0 ? '+' : ''}${krKort(x.sum)}`}</Tx>}<View style={{ width: '58%', height: Math.max(4, (Math.abs(x.sum) / mest) * Math.max(20, H * 0.6 - 260)), borderRadius: 6, backgroundColor: x.sum >= 0 ? t.tekst : '#FFC24B' }} /><Tx s={14} svak fast>{mnd(x.maned)}</Tx></View>)}</View></> : null}
      </View>
    );
  }
  if (stil === 'retning') return <View style={{ flex: 1, flexDirection: lav || p.b > 1 ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: 16 }}><View style={{ width: lav ? 76 : 96, height: lav ? 76 : 96, borderRadius: 48, backgroundColor: t.flate, alignItems: 'center', justifyContent: 'center' }}><Sym navn={opp ? 'arrow.up.right' : 'arrow.down.right'} str={lav ? 38 : 48} /></View><View style={{ flexShrink: 1 }}><Tx s={lav ? 22 : 26} w="800">{retning}</Tx><Tx s={17} svak>{`Siste ${data.length} måneder`}</Tx></View></View>;
  if (stil === 'tall') return <View style={{ flex: 1, justifyContent: 'center', gap: 10 }}>{tall(Math.min(80, W / 6.4))}{merke}</View>;
  if (stil === 'soyler') return <>{tall(lav ? 30 : 38)}{lav ? null : merke}<Kurve data={data} b={W} h={H - (lav ? 46 : 96)} soyler /></>;
  if (stil === 'kompakt') return <>{tall(24)}<Tx s={14} svak>{tekst}</Tx><Kurve data={data} b={W} h={Math.max(30, H - 66)} /></>;
  return <>{tall(lav ? 32 : 42)}{lav ? <Tx s={15} w="700" fast>{tekst}</Tx> : merke}<View style={{ position: 'absolute', left: 0, bottom: 0 }} pointerEvents="none"><Kurve data={data} b={p.bredde} h={H - (lav ? 76 : 100) + 16} flate prikk={false} /></View></>;
}

const flis: FlisType = {
  type: 'formue', navn: 'Formue', ikon: 'chart.line.uptrend.xyaxis', farge: '#0A8278', under: 'Formuen måned for måned', kategori: 'Penger og post', b: 1, h: 2, populær: 28, kunTor: true, kunNaer: true, kilder: ['formuehistorikk'],
  valg: [
    ett('stil', 'Utseende', 'stor', [['stor', 'Stort'], ['kompakt', 'Kompakt'], ['soyler', 'Søyler'], ['tall', 'Bare tallet'], ['retning', 'Bare retning']]),
    { id: 'maneder', navn: 'Måneder', slag: 'tall', min: 6, maks: 24, steg: 6, standard: 12 }, bryter('retning', 'Aldri beløp'), farger('livlig'), ...FELLESVALG,
  ],
  Flis: Formue,
};
export default flis;
