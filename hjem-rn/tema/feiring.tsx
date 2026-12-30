import * as Haptics from 'expo-haptics';
import { useEffect, useMemo, useRef } from 'react';
import { Animated, Easing, StyleSheet, View } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { T } from '../felles';
import { feirB } from '../meny/feir';
import { visStil } from '../meny/vegg';
import { BLAD, FLAGGERMUS, HJERTE, Tog } from './motiv';
import { tema } from './temaer';

// Små feiringer oppå veggen. De går over av seg selv etter noen sekunder, og trykk går rett gjennom.

export const FEIRINGER = [{ v: '', navn: 'Temaets egen' }, { v: 'konfetti', navn: 'Konfetti' }, { v: 'tog', navn: 'Tog med flagg' }, { v: 'hjerter', navn: 'Hjerter' }, { v: 'flaggermus', navn: 'Flaggermus' }, { v: 'fyrverkeri', navn: 'Fyrverkeri' }, { v: 'sno', navn: 'Snø' }, { v: 'blader', navn: 'Blader' }, { v: 'rolig', navn: 'Bare teksten' }];
const TID = 4200, FARGER = ['#FF7A6B', '#FFD23F', '#3BCEAC', '#5DA9FF', '#FF8FD0'];

export function Feiringslag({ b, h, rolig }: { b: number; h: number; rolig: boolean }) {
  const f = feirB.bruk();
  if (!f || !b) return null;
  const s = visStil();
  return <En key={f.nr} tekst={f.tekst} slag={rolig ? 'rolig' : f.slag || s.feiring || tema(s.tema).feiring} b={b} h={h} />;
}

function En({ tekst, slag, b, h }: { tekst: string; slag: string; b: number; h: number }) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success).catch(() => {});
    const a = Animated.timing(v, { toValue: 1, duration: TID, easing: Easing.linear, useNativeDriver: true });
    a.start(({ finished }) => { if (finished) feirB.sett(null); });
    return () => a.stop();
  }, []);
  const fra = (i: number[], o: (number | string)[]) => v.interpolate({ inputRange: i, outputRange: o as number[], extrapolate: 'clamp' });
  return (
    <View pointerEvents="none" style={[StyleSheet.absoluteFill, { overflow: 'hidden', zIndex: 50 }]}>
      {slag === 'tog' ? <Animated.View style={{ position: 'absolute', bottom: 24, left: 0, transform: [{ translateX: fra([0, 1], [-900, b + 60]) }] }}><Svg width={860} height={190} viewBox="0 0 860 190">
        <Path d="M20 66Q240 20 440 60T840 84" stroke="#fff" strokeWidth={3} fill="none" />{Array.from({ length: 17 }, (_, i) => <Path key={i} d={`M${30 + i * 48} ${52 + Math.sin(i / 2.4) * 14}h28l-14 30z`} fill={['#BA3B46', '#fff', '#2B55A0'][i % 3]} />)}
        <Svg x={0} y={86} width={420} height={104} viewBox="0 0 420 104"><Tog /></Svg><Svg x={424} y={86} width={420} height={104} viewBox="0 0 420 104"><Tog /></Svg>
      </Svg></Animated.View> : slag === 'rolig' ? null : <Biter slag={slag} v={v} b={b} h={h} />}
      <Animated.View style={[st.midt, { opacity: fra([0, 0.06, 0.85, 1], [0, 1, 1, 0]), transform: [{ scale: slag === 'rolig' ? 1 : fra([0, 0.06, 0.1, 1], [0.6, 1.08, 1, 1]) }] }]}>
        <View style={st.boks}><T maxFontSizeMultiplier={1} style={st.tekst}>{tekst}</T></View>
      </Animated.View>
    </View>
  );
}

export function Biter({ slag, v, b, h }: { slag: string; v: Animated.Value; b: number; h: number }) {
  const l = useMemo(() => Array.from({ length: slag === 'flaggermus' ? 26 : 64 }, (_, i) => ({ x: Math.random(), y: Math.random(), s: 0.7 + Math.random() * 0.9, d: Math.random() * 0.35, r: Math.random() * 720 - 360, f: FARGER[i % 5], g: i })), []);
  return <>{l.map((q, i) => {
    const inn = [0, q.d, Math.min(1, q.d + 0.65), 1], str = 34 * q.s;
    const opp = slag === 'hjerter' || slag === 'flaggermus', fyr = slag === 'fyrverkeri', gruppe = i % 5, vinkel = (i / 64) * Math.PI * 2 * 5, avst = 90 + q.s * 110, mx = [0.2, 0.75, 0.45, 0.85, 0.12][gruppe] * b, my = [0.3, 0.25, 0.18, 0.5, 0.58][gruppe] * h, start = gruppe * 0.12;
    const stil = fyr
      ? { left: mx, top: my, opacity: v.interpolate({ inputRange: [0, start + 0.001, start + 0.3, start + 0.42, 1.01], outputRange: [0, 1, 1, 0, 0] }), transform: [{ translateX: v.interpolate({ inputRange: [0, start, start + 0.35, 1.01], outputRange: [0, 0, Math.cos(vinkel) * avst, Math.cos(vinkel) * avst] }) }, { translateY: v.interpolate({ inputRange: [0, start, start + 0.35, 1.01], outputRange: [0, 0, Math.sin(vinkel) * avst, Math.sin(vinkel) * avst + 60] }) }] }
      : { left: q.x * b, top: opp ? h + 40 : -40, opacity: v.interpolate({ inputRange: [0, 0.8, 1], outputRange: [1, 1, 0] }), transform: [{ translateY: v.interpolate({ inputRange: inn, outputRange: [0, 0, opp ? -(h * (0.7 + q.y * 0.5)) : h * (0.8 + q.y * 0.4), opp ? -(h * 1.3) : h * 1.3] }) }, { translateX: v.interpolate({ inputRange: [0, 0.3, 0.6, 1], outputRange: [0, 40 * q.s, -30 * q.s, 20] }) }, { rotate: opp ? `${(q.r / 360) * 16}deg` : v.interpolate({ inputRange: [0, 1], outputRange: ['0deg', `${q.r}deg`] }) }] };
    return (
      <Animated.View key={i} style={[{ position: 'absolute' }, stil]}>
        {slag === 'konfetti' ? <View style={{ width: 11 * q.s, height: i % 3 ? 18 * q.s : 11 * q.s, borderRadius: i % 3 ? 2 : 9, backgroundColor: q.f }} />
          : fyr ? <View style={{ width: 8, height: 8, borderRadius: 4, backgroundColor: FARGER[gruppe] }} />
            : <Svg width={str * 1.5} height={str * 1.5} viewBox={slag === 'flaggermus' ? '-42 -42 84 84' : '-14 -14 28 28'}>{slag === 'sno' ? <Circle r={6} fill="#fff" /> : <Path d={slag === 'hjerter' ? HJERTE : slag === 'flaggermus' ? FLAGGERMUS : BLAD} fill={slag === 'hjerter' ? ['#F3B6D5', '#E88FB4', '#FFD0E2'][i % 3] : slag === 'flaggermus' ? '#2E1638' : ['#93C873', '#D9792B', '#E3A53A'][i % 3]} stroke={slag === 'flaggermus' ? '#F3B6D5' : undefined} strokeWidth={1} />}</Svg>}
      </Animated.View>
    );
  })}</>;
}
const st = StyleSheet.create({
  midt: { ...StyleSheet.absoluteFill, alignItems: 'center', justifyContent: 'center' },
  boks: { paddingHorizontal: 44, paddingVertical: 22, borderRadius: 40, backgroundColor: 'rgba(20,20,28,.88)', maxWidth: '80%' },
  tekst: { fontSize: 56, fontWeight: '800', textAlign: 'center' },
});
