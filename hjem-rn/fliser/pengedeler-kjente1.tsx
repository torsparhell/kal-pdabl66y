import { Pressable, View } from 'react-native';
import Svg, { Circle, ClipPath, Defs, G, Line, Path, Rect } from 'react-native-svg';
import { Laast, Ring, Stolpe, Sym, Tx, useMykt, useTema } from './deler-kjente1';
import { type Penger, utfor } from './data';

// Tegningene pengeflisene deler: glass, termometer, fjell, planker og søyler. Alle får en andel fra 0 til 1.

/** Når skjermen er låst sender broen bare andelen, aldri beløpet. `perManed` og `dato` er valgfrie. */
export type Post = Penger & { andel?: number; perManed?: number; dato?: string };
export const andel = (m: Post) => m.andel ?? (m.mal ? Math.max(0, m.naa / m.mal) : 0);
export const pst = (a: number) => `${Math.round(a * 100)} %`;
export const symbol = (navn: string, slag: string) => {
  const s = navn.toLowerCase(), t: [string, string][] = [['platting', 'hammer.fill'], ['ferie', 'airplane'], ['reise', 'airplane'], ['buffer', 'shield.fill'], ['bil', 'car.fill'], ['hus', 'house.fill'], ['dagligvare', 'cart.fill'], ['mat', 'cart.fill'], ['strøm', 'bolt.fill'], ['klær', 'tshirt.fill'], ['gave', 'gift.fill'], ['diverse', 'sparkles']];
  return t.find(([n]) => s.includes(n))?.[1] ?? (slag === 'sparemal' ? 'target' : 'creditcard.fill');
};
export const PENGEFARGE = ['#34C98B', '#5AA9FF', '#C49BFF', '#3FD0D0', '#FF9CC2', '#FFC24B'];
let nr = 0;

export function Form({ form, a, str, farge, ikon }: { form: string; a: number; str: number; farge?: string; ikon: string }) {
  const t = useTema(), x = useMykt(Math.min(1, Math.max(0, a))), f = farge ?? t.tekst, spor = t.strek, id = `glass${(nr = (nr + 1) % 100000)}`;
  if (form === 'ring') return <Ring str={str} andel={a} farge={f} tykk={str / 9}><Sym navn={ikon} str={str * 0.3} farge={f} /></Ring>;
  if (form === 'termometer') return (
    <Svg width={str * 0.42} height={str} viewBox="0 0 42 100"><Rect x={13} y={3} width={16} height={72} rx={8} fill={spor} /><Circle cx={21} cy={82} r={15} fill={f} /><Rect x={16} y={74 - x * 66} width={10} height={x * 66 + 8} rx={5} fill={f} />{[0.25, 0.5, 0.75].map((q) => <Line key={q} x1={32} x2={38} y1={74 - q * 66} y2={74 - q * 66} stroke={t.svak} strokeWidth={2} strokeLinecap="round" />)}</Svg>
  );
  if (form === 'fjell') {
    const px = 8 + x * 44, py = 90 - x * 74;
    return <Svg width={str} height={str} viewBox="0 0 100 100"><Path d="M2 92L52 16L98 92Z" fill={spor} /><Path d="M40 34L52 16L63 34L57 30L51 37L46 31Z" fill={t.tekst === '#fff' ? '#fff' : '#C9D4DF'} /><Path d={`M6 92L${px} ${py}`} stroke={f} strokeWidth={5} strokeLinecap="round" /><Circle cx={px} cy={py} r={6} fill={f} /><Path d={`M${px} ${py}v-20l14 5l-14 5`} fill="#FFC24B" stroke="#FFC24B" strokeWidth={2} strokeLinejoin="round" /></Svg>;
  }
  if (form === 'planker') {
    const n = 10, ferdig = Math.floor(x * n + 0.001);
    return <Svg width={str} height={str} viewBox="0 0 100 100">{Array.from({ length: n }, (_, i) => <G key={i}><Rect x={6} y={90 - i * 9} width={88} height={7} rx={1.5} fill={i < ferdig ? '#E3B27C' : 'none'} stroke={i < ferdig ? '#8F5A28' : t.svak} strokeWidth={1} strokeDasharray={i < ferdig ? undefined : [3, 3]} />{i < ferdig ? <><Circle cx={12} cy={93.5 - i * 9} r={1} fill="#6B431C" /><Circle cx={88} cy={93.5 - i * 9} r={1} fill="#6B431C" /></> : null}</G>)}</Svg>;
  }
  // Glasset som fylles
  return (
    <Svg width={str * 0.78} height={str} viewBox="0 0 78 100"><Defs><ClipPath id={id}><Path d="M12 18h54v66a12 12 0 0 1 -12 12h-30a12 12 0 0 1 -12 -12z" /></ClipPath></Defs>
      <Path d="M12 18h54v66a12 12 0 0 1 -12 12h-30a12 12 0 0 1 -12 -12z" fill={spor} />{x > 0.005 ? <G clipPath={`url(#${id})`}><Path d={`M0 ${96 - x * 76}q20 -7 39 0t39 0v100h-78z`} fill={farge ?? '#FFC24B'} /></G> : null}
      <Path d="M12 18h54v66a12 12 0 0 1 -12 12h-30a12 12 0 0 1 -12 -12z" fill="none" stroke={t.tekst} strokeWidth={3} /><Rect x={8} y={8} width={62} height={10} rx={4} fill={t.tekst} /></Svg>
  );
}

export function Soyler({ poster, h, tekst, farge }: { poster: Post[]; h: number; tekst: (m: Post) => string; farge?: (m: Post, i: number) => string }) {
  const t = useTema(), sh = Math.max(30, h - 48);
  return <View style={{ flexDirection: 'row', gap: 14, height: h }}>{poster.map((m, i) => <View key={m.id} style={{ flex: 1, alignItems: 'center', gap: 3 }}><Tx s={16} w="700" fast numberOfLines={1} adjustsFontSizeToFit>{tekst(m)}</Tx><View style={{ width: '100%', maxWidth: 74, height: sh, borderRadius: 12, backgroundColor: t.strek, justifyContent: 'flex-end', overflow: 'hidden' }}><View style={{ height: `${Math.min(1, andel(m)) * 100}%`, borderRadius: 12, backgroundColor: farge?.(m, i) ?? PENGEFARGE[i % PENGEFARGE.length] }} /></View><Tx s={14} svak fast numberOfLines={1} adjustsFontSizeToFit style={{ textAlign: 'center' }}>{m.navn}</Tx></View>)}</View>;
}

/** «Litt» når veggen er låst: framdrift uten beløp. Har ikke broen sendt andelen, vises de grå strekene. */
export function Litt({ poster, lav, bred }: { poster: Post[]; lav: boolean; bred: boolean }) {
  const n = (lav ? 3 : 4) * (bred ? 2 : 1);
  if (!poster.length) return <Laast prikk={false} rader={lav ? 2 : 3} />;
  return (
    <Pressable onPress={() => { void utfor('skjerm.laasOpp'); }} accessibilityRole="button" accessibilityLabel="Framdrift uten beløp. Lås opp med fingeren" style={{ flex: 1, justifyContent: 'center' }}>
      {lav ? <View style={{ flexDirection: 'row', justifyContent: 'space-around' }}>{poster.slice(0, n).map((m) => <View key={m.id} style={{ alignItems: 'center', gap: 4 }}><Form form="ring" a={andel(m)} str={64} ikon={symbol(m.navn, m.slag)} /><Tx s={14} svak fast>{m.navn}</Tx></View>)}</View>
        : <View style={{ gap: 18 }}>{poster.slice(0, n).map((m) => <View key={m.id} style={{ gap: 7 }}><View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><Sym navn={symbol(m.navn, m.slag)} str={18} /><Tx s={18} w="600">{m.navn}</Tx></View><Stolpe andel={andel(m)} /></View>)}</View>}
    </Pressable>
  );
}
