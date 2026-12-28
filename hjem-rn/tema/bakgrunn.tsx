import { Image } from 'expo-image';
import { memo, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, StyleSheet, useColorScheme, View } from 'react-native';
import Svg, { Circle, Defs, G, LinearGradient, Path, RadialGradient, Rect, Stop } from 'react-native-svg';
import { type Bilde, type Laat, useKilde, type Vaersted } from '../fliser/data';
import type { Bak } from '../meny/vegg';
import { type Aarstid, aarstid, himmelfarger, maane, sol, vaerslag } from './himmel';
import { BLAD, fro, gran, Motiv, Stjerner } from './motiv';
import { tema, type TemaId } from './temaer';

// Bakgrunnen bak flisene. Den regner ut alt selv av klokka og været, og står stille når «Reduser bevegelse» er på.

export type Hull = { x: number; y: number; b: number; h: number };

export const Bakgrunn = memo(function Bakgrunn({ temaId, bak, b, h, naa, rolig, hull = [], liten }: {
  temaId: TemaId; bak?: Bak; b: number; h: number; naa: number; rolig: boolean;
  /** Plassen til flisene Swift tegner under React Native: der skal ingenting males */
  hull?: Hull[];
  /** Forhåndsvisning: ingen bevegelse, og ingen henting */
  liten?: boolean;
}) {
  if (!b || !h) return null;
  const tegn = (r: boolean) => <Innhold temaId={temaId} bak={bak} b={b} h={h} naa={naa} rolig={r || !!liten} liten={liten} />;
  if (!hull.length) return <View pointerEvents="none" style={[StyleSheet.absoluteFill, { overflow: 'hidden' }]}>{tegn(rolig)}</View>;
  return <>{fritt(hull, b, h).map((r) => <View key={`${r.x},${r.y}`} pointerEvents="none" style={{ position: 'absolute', left: r.x, top: r.y, width: r.b, height: r.h, overflow: 'hidden' }}><View style={{ position: 'absolute', left: -r.x, top: -r.y, width: b, height: h }}>{tegn(true)}</View></View>)}</>;
});

/** Flaten utenom hullene, delt i rektangler */
export function fritt(hull: Hull[], b: number, h: number): Hull[] {
  const ys = [...new Set([0, h, ...hull.flatMap((r) => [r.y, r.y + r.h])])].filter((y) => y >= 0 && y <= h).sort((a, c) => a - c), ut: Hull[] = [];
  for (let i = 0; i + 1 < ys.length; i++) {
    const y = ys[i], hh = ys[i + 1] - y;
    let x = 0;
    const legg = (til: number) => {
      if (til - x < 0.5 || hh < 0.5) return;
      const o = ut.find((r) => r.x === x && r.b === til - x && Math.abs(r.y + r.h - y) < 0.01);
      if (o) o.h += hh; else ut.push({ x, y, b: til - x, h: hh });
    };
    for (const r of hull.filter((q) => q.y < y + hh - 0.01 && q.y + q.h > y + 0.01).sort((a, c) => a.x - c.x)) { legg(r.x); x = Math.max(x, r.x + r.b); }
    legg(b);
  }
  return ut;
}

function Innhold({ temaId, bak, b, h, naa, rolig, liten }: { temaId: TemaId; bak?: Bak; b: number; h: number; naa: number; rolig: boolean; liten?: boolean }) {
  const mork = useColorScheme() === 'dark';
  switch (bak?.slag) {
    case 'himmel': return liten ? <Himmel b={b} h={h} naa={naa} rolig /> : <HimmelMedVaer b={b} h={h} naa={naa} rolig={rolig} />;
    case 'aarstid': return <Landskap b={b} h={h} naa={naa} rolig={rolig} />;
    case 'flyt': return <Flyt farger={flytfarger(temaId)} b={b} h={h} rolig={rolig} />;
    case 'bilde': return bak.bilde ? <Bildebak kilde={bak.bilde} /> : <Motiv t={tema(temaId)} mork={mork} b={b} h={h} />;
    case 'album': return liten ? <Flyt farger={['#5B6E80', '#8A5F4B', '#49606B']} b={b} h={h} rolig /> : <Album navn={bak.album} b={b} h={h} rolig={rolig} />;
    case 'omslag': return liten ? <Flyt farger={['#AE3D57', '#5E3AA8', '#B06A00']} b={b} h={h} rolig /> : <Omslag temaId={temaId} b={b} h={h} rolig={rolig} />;
    default: return (
      <>
        <Motiv t={tema(temaId)} mork={mork} b={b} h={h} />
        {rolig ? null : temaId === 'jul' ? <Fall slag="sno" n={46} b={b} h={h} /> : temaId === 'mai17' ? <Fall slag="blad" n={12} b={b} h={h} farger={['#93C873', '#7DB464']} /> : null}
      </>
    );
  }
}
const flytfarger = (id: TemaId) => { const t = tema(id); return t.farger.length ? [t.farger[1], t.farger[4], t.farger[6]] : ['#2F6FA8', '#7A3E8E', '#1F7A6A']; };

function HimmelMedVaer(p: { b: number; h: number; naa: number; rolig: boolean }) {
  const v = useKilde('vaer').data as Vaersted[] | undefined;
  const time = v?.[0]?.timer.reduce<Vaersted['naa'] | undefined>((a, t) => (Math.abs(t.tid - p.naa) < Math.abs((a?.tid ?? 0) - p.naa) ? t : a), undefined) ?? v?.[0]?.naa;
  return <Himmel {...p} symbol={time?.symbol} temp={time?.temp} />;
}

/** Himmelen ute akkurat nå */
export function Himmel({ b, h, naa, rolig, symbol, temp }: { b: number; h: number; naa: number; rolig: boolean; symbol?: string; temp?: number }) {
  // Nytt bilde hvert femte minutt er nok
  const t = Math.round(naa / 300000) * 300000, s = sol(t), v = vaerslag(symbol, temp), [topp, bunn] = himmelfarger(s.hoyde, v.skyer > 0.5 ? 1 : 0);
  const natt = Math.min(1, Math.max(0, (-s.hoyde - 3) / 9)), x = 90 + s.bue * 900, y = 560 - Math.min(1, Math.max(0, s.hoyde / 50)) * 430;
  const f = maane(t), k = Math.cos(f * 2 * Math.PI) * 44, hoyre = f < 0.5;
  const land = s.hoyde > -4 ? '#3E5A52' : '#101C22', snoland = (temp ?? 5) < 0 && v.fall === 'sno';
  return (
    <>
      <Svg width={b} height={h} viewBox="0 0 1080 760" preserveAspectRatio="xMidYMid slice">
        <Defs>
          <LinearGradient id="him" x1="0" y1="0" x2="0" y2="1"><Stop offset="0" stopColor={topp} /><Stop offset="1" stopColor={bunn} /></LinearGradient>
          <RadialGradient id="solglo"><Stop offset="0" stopColor="#FFF3C4" stopOpacity={0.85} /><Stop offset="1" stopColor="#FFE08A" stopOpacity={0} /></RadialGradient>
        </Defs>
        <Rect width={1080} height={760} fill="url(#him)" />
        {natt > 0 && v.skyer < 0.9 ? <G opacity={natt}><Stjerner n={120} h={520} farge="#fff" /></G> : null}
        {s.hoyde > -3 && v.skyer < 0.9 ? <><Circle cx={x} cy={y} r={190} fill="url(#solglo)" /><Circle cx={x} cy={y} r={44} fill="#FFE9A6" /></> : null}
        {natt > 0.3 && v.skyer < 0.9 ? <G transform="translate(790 170)"><Circle r={44} fill="#fff" opacity={0.08} /><Path d={`M0 -44A44 44 0 0 ${hoyre ? 1 : 0} 0 44A${Math.abs(k)} 44 0 0 ${(f < 0.25 || (f >= 0.5 && f < 0.75)) ? 0 : 1} 0 -44z`} fill="#F4F1E1" /></G> : null}
        {v.skyer ? <Skyer lys={s.hoyde > -4} n={v.skyer > 0.5 ? 9 : 4} /> : null}
        <Path d="M0 650C180 600 320 640 500 616S840 590 1080 640V760H0z" fill={snoland ? '#D5E2EA' : land} />
        <Path d={[30, 80, 118, 700, 742, 800, 990, 1040].map((q, i) => gran(q, 654 - (i % 3) * 6, 50 + (i % 4) * 16)).join('')} fill={s.hoyde > -4 ? '#2B433C' : '#0A1317'} />
      </Svg>
      {!rolig && v.fall ? <Fall slag={v.fall} n={v.fall === 'regn' ? 60 : 50} b={b} h={h} /> : null}
    </>
  );
}
const Skyer = memo(function Skyer({ lys, n }: { lys: boolean; n: number }) {
  const r = fro(n * 3);
  return <G fill={lys ? '#fff' : '#55637A'}>{Array.from({ length: n }, (_, i) => { const x = r() * 1000 - 40, y = 50 + r() * 300, s = 0.8 + r() * 1.5; return <Path key={i} transform={`translate(${x} ${y}) scale(${s})`} opacity={0.35 + r() * 0.4} d="M20 60a24 24 0 0 1 4 -47a34 34 0 0 1 62 -4a26 26 0 0 1 36 22a19 19 0 0 1 -2 29z" />; })}</G>;
});

const LAND: Record<Aarstid, { topp: string; bunn: string; f: string[]; tre: string; sol: string }> = {
  vinter: { topp: '#7FA3C4', bunn: '#E9DCE0', f: ['#C7D8E4', '#DCE8F0', '#F3F8FB'], tre: '#3F5E5A', sol: '#FFE3B8' },
  vaar: { topp: '#7DB8DE', bunn: '#E4F1DC', f: ['#A9C98B', '#8FBC6C', '#76AA55'], tre: '#5F9A48', sol: '#FFF0A8' },
  sommer: { topp: '#4C9FDB', bunn: '#CDEBF5', f: ['#7FB877', '#5BA05E', '#3F8449'], tre: '#2E6B3C', sol: '#FFE27A' },
  host: { topp: '#8A9CB0', bunn: '#F0CFA0', f: ['#C98F4E', '#B06F34', '#8A5228'], tre: '#7A4A22', sol: '#FFD28A' },
};
/** Et landskap som skifter med årstiden, og mørkner om kvelden */
export function Landskap({ b, h, naa, rolig, tid }: { b: number; h: number; naa: number; rolig: boolean; tid?: Aarstid }) {
  const a = tid ?? aarstid(new Date(naa)), L = LAND[a], mork = tid ? 0 : Math.min(0.62, Math.max(0, (2 - sol(naa).hoyde) / 14)), r = fro(31), kroner = a === 'host' ? ['#D9792B', '#C2502A', '#E3A53A'] : [L.tre, L.f[1], L.f[2]];
  return (
    <>
      <Svg width={b} height={h} viewBox="0 0 1080 760" preserveAspectRatio="xMidYMid slice">
        <Defs><LinearGradient id={'aar' + a} x1="0" y1="0" x2="0" y2="1"><Stop offset="0" stopColor={L.topp} /><Stop offset="1" stopColor={L.bunn} /></LinearGradient></Defs>
        <Rect width={1080} height={760} fill={`url(#aar${a})`} />
        <Circle cx={820} cy={a === 'vinter' ? 380 : 190} r={62} fill={L.sol} />
        <Path d="M0 460C150 330 280 420 420 360S660 300 800 400S1000 380 1080 350V760H0z" fill={L.f[0]} />
        <Path d="M0 540C220 450 420 540 640 480S940 470 1080 530V760H0z" fill={L.f[1]} />
        {a === 'sommer' ? <Path d="M420 760C500 640 640 610 860 566C700 640 720 690 760 760z" fill="#8FD0EE" /> : null}
        <Path d="M0 640C260 560 480 650 720 600S1000 600 1080 630V760H0z" fill={L.f[2]} />
        {a === 'vinter' ? <Path d={[60, 120, 190, 860, 930, 1010].map((x, i) => gran(x, 650 - (i % 2) * 10, 130 + (i % 3) * 36)).join('')} fill={L.tre} />
          : [70, 160, 250, 890, 980].map((x, i) => <G key={x}><Path d={`M${x - 5} 660V560h10V660z`} fill="#5B4632" />{Array.from({ length: 9 }, (_, k) => <Circle key={k} cx={x + (r() - 0.5) * 80} cy={540 + (r() - 0.5) * 80} r={20 + r() * 16} fill={kroner[(i + k) % 3]} />)}</G>)}
        {a === 'vaar' || a === 'sommer' ? Array.from({ length: 40 }, (_, i) => <Circle key={i} cx={r() * 1080} cy={660 + r() * 90} r={4} fill={['#fff', '#FFE27A', '#F2A7C3'][i % 3]} />) : null}
        {mork ? <Rect width={1080} height={760} fill="#0A1024" opacity={mork} /> : null}
      </Svg>
      {rolig ? null : a === 'vinter' ? <Fall slag="sno" n={30} b={b} h={h} /> : a === 'host' ? <Fall slag="blad" n={14} b={b} h={h} farger={['#D9792B', '#C2502A', '#E3A53A']} /> : null}
    </>
  );
}

/** Snø, regn eller blader som faller. Én verdi per lag, så iPaden slipper å regne på hvert fnugg. */
export function Fall({ slag, n, b, h, farger = ['#fff'] }: { slag: 'sno' | 'regn' | 'blad'; n: number; b: number; h: number; farger?: string[] }) {
  const lag = 3;
  return <>{Array.from({ length: lag }, (_, l) => <Fallag key={l} slag={slag} n={Math.ceil(n / lag)} b={b} h={h} fro_={l * 13 + 3} tid={(slag === 'regn' ? 900 : slag === 'sno' ? 14000 : 20000) * (1 + l * 0.35)} farger={farger} str={1 - l * 0.22} />)}</>;
}
function Fallag({ slag, n, b, h, fro_, tid, farger, str }: { slag: string; n: number; b: number; h: number; fro_: number; tid: number; farger: string[]; str: number }) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { v.setValue(0); const a = Animated.loop(Animated.timing(v, { toValue: 1, duration: tid, easing: Easing.linear, useNativeDriver: true })); a.start(); return () => a.stop(); }, [tid]);
  const biter = useMemo(() => { const r = fro(fro_); return Array.from({ length: n }, (_, i) => ({ x: r() * b, y: r() * h, s: 0.7 + r() * 0.8, v: r() * 360, f: farger[i % farger.length] })); }, [n, b, h]);
  // To like felter over hverandre: når det øverste har falt en hel høyde, er bildet det samme som i starten
  const felt = (topp: number) => (
    <Svg key={topp} width={b} height={h} style={{ position: 'absolute', left: 0, top: topp }}>
      {biter.map((q, i) => (slag === 'regn' ? <Path key={i} d={`M${q.x} ${q.y}l-4 ${22 * str}`} stroke="#DCEBFA" strokeOpacity={0.5} strokeWidth={1.6 * str} strokeLinecap="round" />
        : slag === 'sno' ? <Circle key={i} cx={q.x} cy={q.y} r={3.6 * q.s * str} fill="#fff" opacity={0.85} />
          : <Path key={i} d={BLAD} transform={`translate(${q.x} ${q.y}) rotate(${q.v}) scale(${q.s * str})`} fill={q.f} />))}
    </Svg>
  );
  return <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [0, h] }) }, { translateX: slag === 'regn' ? 0 : v.interpolate({ inputRange: [0, 0.25, 0.75, 1], outputRange: [0, 18, -18, 0] }) }] }]}>{felt(0)}{felt(-h)}</Animated.View>;
}

/** Store, myke fargefelt som flyter sakte */
export function Flyt({ farger, b, h, rolig }: { farger: string[]; b: number; h: number; rolig: boolean }) {
  return <View style={[StyleSheet.absoluteFill, { backgroundColor: '#14141C', overflow: 'hidden' }]}>{farger.map((f, i) => <Felt key={i} i={i} farge={f} b={b} h={h} rolig={rolig} />)}</View>;
}
function Felt({ i, farge, b, h, rolig }: { i: number; farge: string; b: number; h: number; rolig: boolean }) {
  const v = useRef(new Animated.Value(0)).current, s = Math.max(b, h) * 1.15;
  useEffect(() => {
    if (rolig) return;
    const til = (toValue: number) => Animated.timing(v, { toValue, duration: 26000 + i * 7000, easing: Easing.inOut(Easing.sin), useNativeDriver: true });
    const a = Animated.loop(Animated.sequence([til(1), til(0)])); a.start();
    return () => a.stop();
  }, [rolig, i]);
  const p = [[-0.3, -0.45], [0.3, 0.05], [-0.1, 0.35]][i % 3], g = [[0.4, 0.2], [-0.45, -0.3], [0.5, -0.25]][i % 3], fra = (n: number, m: number) => v.interpolate({ inputRange: [0, 1], outputRange: [n, n + m] });
  return <Animated.View style={{ position: 'absolute', width: s, height: s, transform: [{ translateX: fra(p[0] * b, g[0] * b) }, { translateY: fra(p[1] * h, g[1] * h) }] }}><Svg width={s} height={s}><Defs><RadialGradient id={'flyt' + i + farge.slice(1)}><Stop offset="0" stopColor={farge} stopOpacity={0.95} /><Stop offset="0.55" stopColor={farge} stopOpacity={0.45} /><Stop offset="1" stopColor={farge} stopOpacity={0} /></RadialGradient></Defs><Circle cx={s / 2} cy={s / 2} r={s / 2} fill={`url(#flyt${i}${farge.slice(1)})`} /></Svg></Animated.View>;
}

function Bildebak({ kilde, uklar, tid = 900 }: { kilde: string; uklar?: number; tid?: number }) {
  return <View style={StyleSheet.absoluteFill}><Image source={kilde} style={{ flex: 1 }} contentFit="cover" blurRadius={uklar} transition={tid} /><View style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(0,0,0,.18)' }]} /></View>;
}
/** Et nytt bilde fra albumet hvert femte minutt */
function Album({ navn, b, h, rolig }: { navn?: string; b: number; h: number; rolig: boolean }) {
  const l = useKilde('bilder').data as (Bilde & { album?: string })[] | undefined;
  const [n, sett] = useState(0);
  useEffect(() => { const u = setInterval(() => sett((x) => x + 1), 300000); return () => clearInterval(u); }, []);
  const mine = navn ? l?.filter((x) => x.album === navn) : l, x = mine?.length ? mine[n % mine.length] : undefined;
  return x ? <Bildebak kilde={x.adresse} tid={rolig ? 0 : 1800} /> : <Flyt farger={['#5B6E80', '#8A5F4B', '#49606B']} b={b} h={h} rolig={rolig} />;
}
/** Omslaget til det som spilles, uskarpt over hele veggen */
function Omslag({ temaId, b, h, rolig }: { temaId: TemaId; b: number; h: number; rolig: boolean }) {
  const l = useKilde('musikk').data as Laat | undefined;
  return l?.omslag && l.spiller ? <Bildebak kilde={l.omslag} uklar={60} /> : <Flyt farger={flytfarger(temaId)} b={b} h={h} rolig={rolig} />;
}
