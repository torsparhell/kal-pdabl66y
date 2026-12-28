import { View } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { FELLES, form, Ikon, kort, Kort, Mangler, maalt, nar, navnet, plass, Rad, Ramme, Ring, Stolpe, tall, tilhorer, Tx, useHus, valgt, velg } from './hus-felles';
import { Robot, type Tur, turer } from './hus-robot';
import type { FlisProps, FlisType } from './typer';

// Hermanns rekorder: turer, kvadratmeter og timer til sammen, med noe å måle det mot, og neste runde tall.

/** En fotballbane på 105 × 68 meter */
const BANE = 105 * 68;
const TRINN = [10, 25, 50, 100, 250, 500, 750, 1000, 1500, 2000, 2500, 3000, 4000, 5000, 7500, 10000, 15000, 20000, 30000, 50000];
const neste = (n: number) => TRINN.find((t) => t > n) ?? Math.ceil((n + 1) / 50000) * 50000;
const baner = (m2: number) => { const n = m2 / BANE; return n < 1 ? `${Math.round(n * 100)} % av en fotballbane` : `${kort(n)} fotballbaner`; };
const dogn = (min: number) => { const d = min / 1440; return d < 1 ? 'mindre enn et døgn i strekk' : `${kort(d)} døgn i strekk`; };
const best = (l: Tur[], f: (t: Tur) => number | undefined) => l.reduce<Tur | undefined>((b, t) => ((f(t) ?? 0) > ((b && f(b)) ?? 0) ? t : b), undefined);
const Stjerner = () => <Svg width="100%" height="100%" viewBox="0 0 350 170" preserveAspectRatio="xMaxYMid slice">{[[312, 26, 1], [262, 58, 0.6], [330, 96, 0.7], [228, 20, 0.5], [286, 138, 0.8], [180, 150, 0.5]].map(([x, y, s], i) => <Path key={i} d="M0-14L4-4 14 0 4 4 0 14-4 4-14 0-4-4z" transform={`translate(${x} ${y}) scale(${s})`} fill="#fff" opacity={0.16} />)}<Circle cx={350} cy={170} r={70} fill="#fff" opacity={0.05} /></Svg>;

function Flis(p: FlisProps) {
  const hus = useHus(), f = form(p), na = useNa(3600000), { H } = plass(p), v = velg(p, hus.alle.filter((e) => e.slag === 'stovsuger')), del = (n: string) => maalt(tilhorer(hus.alle, v, n)), stort = valgt<string>(p, 'stort', 'turer');
  const antallTurer = del('cleaning_count'), m2 = del('total_cleaned_area'), min = del('total_cleaning_time'), l = turer(hus.alle, v), storst = best(l, (t) => t.m2), lengst = best(l, (t) => t.min);
  const tallene = [
    { id: 'turer', n: antallTurer, vis: (n: number) => tall(n), enhet: 'turer', mot: (n: number) => `${tall(neste(n) - n)} igjen til ${tall(neste(n))}`, ikon: 'trophy.fill' },
    { id: 'm2', n: m2, vis: (n: number) => tall(n), enhet: 'm²', mot: baner, ikon: 'square.grid.2x2.fill' }, { id: 'timer', n: min, vis: (n: number) => tall(n / 60), enhet: 'timer', mot: dogn, ikon: 'clock.fill' },
  ].filter((t): t is typeof t & { n: number } => t.n !== undefined).sort((a, b) => Number(b.id === stort) - Number(a.id === stort)), en = tallene[0];
  const boks = (t: (typeof tallene)[number], str: number, midt?: boolean) => <View key={t.id} style={[{ flex: 1 }, midt && { alignItems: 'center' }]}><Rad stil={{ alignItems: 'baseline', gap: 6 }}><Tx str={str} vekt="800">{t.vis(t.n)}</Tx><Tx str={Math.max(16, str * 0.4)} vekt="700" svak>{t.enhet}</Tx></Rad><Tx str={p.stor ? 18 : 15} vekt="600" svak midt={midt}>{t.mot(t.n)}</Tx></View>;
  const maal = antallTurer === undefined ? null : <View style={{ gap: 5 }}><Stolpe andel={antallTurer / neste(antallTurer)} farge="#FFE08A" tykk={12} /></View>;
  // Hvor langt det er til neste runde tall, som ringer
  const ringer = (str: number, l = tallene) => <View style={{ flex: 1, flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'space-evenly', gap: 8 }}>{l.map((t) => { const n = t.id === 'timer' ? t.n / 60 : t.n; return <Ring key={t.id} str={str} tykk={str * 0.08} andel={n / neste(n)} farge="#FFE08A"><Tx str={str * (t.vis(t.n).length > 5 ? 0.18 : 0.24)} vekt="800">{t.vis(t.n)}</Tx><Tx str={Math.max(14, str * 0.11)} vekt="600" svak>{t.enhet}</Tx></Ring>; })}</View>, somRinger = valgt<string>(p, 'utseende', 'hermann') === 'ringer';
  const inni = !v || !en ? <Mangler p={p} hus={hus} ikon="trophy.fill" hva="Turer, kvadratmeter og timer til sammen" finner={v ? 'Støvsugeren sender ikke disse tallene nå' : 'Fant ingen støvsuger i Home Assistant'} />
    : somRinger && !p.stor ? ringer(f === 'hoy' ? Math.min(150, (H - 16) / (p.h > 2 ? 3 : 2)) : Math.min(H, plass(p).B / tallene.length - 10))
    : p.stor ? (
      <View style={{ flex: 1, gap: 20 }}>
        {somRinger ? <View style={{ height: 210 }}>{ringer(205)}</View> : <Rad stil={{ gap: 26 }}><Robot str={170} stemning="glad" /><View style={{ flex: 1, gap: 12 }}><Rad stil={{ gap: 20 }}>{tallene.map((t) => boks(t, 50))}</Rad>{maal}</View></Rad>}
        <Rad stil={{ gap: 16, alignItems: 'stretch' }}>{[storst?.m2 ? ['Største tur', `${tall(storst.m2)} m²`, nar(storst.tid, na)] : null, lengst?.min ? ['Lengste tur', `${tall(lengst.min)} min`, nar(lengst.tid, na)] : null, m2 && antallTurer ? ['Vanlig tur', `${tall(m2 / antallTurer)} m²`, min ? `${tall(min / antallTurer)} min` : ''] : null].filter((x): x is string[] => !!x).map(([n, a, u]) => <Kort key={n} stil={{ flex: 1 }}><Tx str={17} vekt="700" svak>{n}</Tx><Tx str={34} vekt="800">{a}</Tx><Tx str={16} svak>{u}</Tx></Kort>)}</Rad>
        {l.length > 1 ? <View style={{ flex: 1, gap: 8 }}><Tx str={18} vekt="700" svak>De siste turene, i kvadratmeter</Tx><View style={{ flex: 1, flexDirection: 'row', alignItems: 'flex-end', gap: 8 }}>{l.slice(0, 14).reverse().map((t) => { const topp = t.m2 === storst?.m2; return <View key={t.tid} style={{ flex: 1, alignItems: 'center', gap: 4 }}><Tx str={15} vekt="700">{tall(t.m2 ?? 0)}</Tx><View style={{ alignSelf: 'stretch', height: Math.max(6, ((t.m2 ?? 0) / (storst?.m2 || 1)) * Math.max(60, H - (somRinger ? 500 : 460))), borderRadius: 8, backgroundColor: topp ? '#FFE08A' : 'rgba(255,255,255,.45)' }} /><Tx str={13} svak>{new Date(t.tid).getDate()}.</Tx></View>; })}</View></View> : null}
      </View>
    )
    : f === 'liten' ? <Rad stil={{ flex: 1, gap: 14 }}><Robot str={Math.min(92, H)} stemning="glad" /><View style={{ flex: 1, gap: 8 }}><View style={{ flex: 0, height: 66, justifyContent: 'center' }}>{boks(en, 40)}</View>{en.id === 'turer' ? maal : null}</View></Rad>
    : f === 'bred' ? <Rad stil={{ flex: 1, gap: 22 }}><Robot str={Math.min(108, H)} stemning="glad" />{tallene.map((t) => boks(t, 38))}</Rad>
    : f === 'hoy' ? <View style={{ flex: 1, justifyContent: 'space-between' }}>{p.h > 2 ? <View style={{ alignItems: 'center' }}><Robot str={130} stemning="glad" /></View> : null}{tallene.map((t) => <Rad key={t.id} stil={{ gap: 14 }}><View style={{ width: 48, height: 48, borderRadius: 24, backgroundColor: 'rgba(255,255,255,.18)', alignItems: 'center', justifyContent: 'center' }}><Ikon navn={t.ikon} str={24} farge="#FFE08A" /></View>{boks(t, 34)}</Rad>)}{maal}</View>
    : <View style={{ flex: 1, justifyContent: 'space-between' }}><Rad stil={{ gap: 24 }}><Robot str={H - 110} stemning="glad" /><View style={{ flex: 1, height: 100 }}>{boks(en, 64)}</View></Rad>{maal}<Rad stil={{ gap: 20 }}>{tallene.slice(1).map((t) => boks(t, 34))}</Rad></View>;
  return <Ramme p={p} farge="#5A2F7D" til="#B0507E" ikon="trophy.fill" tittel={v ? `${navnet(v)}s rekorder` : 'Hermanns rekorder'} bak={<Stjerner />}>{inni}</Ramme>;
}

export const hermannrekord: FlisType = {
  type: 'hermannrekord', navn: 'Hermanns rekorder', ikon: 'trophy.fill', farge: '#5A2F7D', under: 'Turer, kvadratmeter og timer til sammen', kategori: 'Moro', b: 1, h: 1, populær: 35, kilder: ['hus'], Flis,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'hermann', mulige: [{ v: 'hermann', navn: 'Hermann' }, { v: 'ringer', navn: 'Ringer' }] }, { id: 'stort', navn: 'Størst på flisa', slag: 'ett', standard: 'turer', mulige: [{ v: 'turer', navn: 'Turer' }, { v: 'm2', navn: 'Kvadratmeter' }, { v: 'timer', navn: 'Timer' }] }, { id: 'enhet', navn: 'Støvsuger', slag: 'fra', kilde: 'hus.stovsuger' }, ...FELLES],
};
