import { useEffect, useRef } from 'react';
import { Animated, Easing, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { kl, langDato, type Props, Ramme, Tx } from './deler-kjente1';

// Klokka i festantrekk (Tor 31.12.2026: «klokken er brun og kjedelig»). Går av sammen med festmodusen i Smartflisa (smart/fest.tsx).
// Midlertidig: kan slettes etter nyttår.

const FYLL_ALT = { position: 'absolute', left: 0, top: 0, right: 0, bottom: 0 } as const;
const MIDNATT = new Date(2027, 0, 1).getTime();
const FARGER = ['#FFD23F', '#FF8FD0', '#5DE0C0', '#7FC4FF', '#C9A2FF'];
/** Plass (andel av bredde og høyde), størrelse og forsinkelse for hvert fyrverkeri */
const SMELL = [[0.1, 0.2, 1, 0], [0.88, 0.16, 1.2, 700], [0.93, 0.72, 0.8, 1500], [0.07, 0.8, 0.9, 2100], [0.55, 0.08, 0.7, 2700]];

function Smell({ x, y, k, vent, farge }: { x: number; y: number; k: number; vent: number; farge: string }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(0.6)).current;
  useEffect(() => {
    if (rolig) return;
    v.setValue(0);
    const a = Animated.loop(Animated.sequence([Animated.delay(vent), Animated.timing(v, { toValue: 1, duration: 1600, easing: Easing.out(Easing.cubic), useNativeDriver: true }), Animated.delay(2800 - vent)]));
    a.start();
    return () => { a.stop(); v.setValue(0.6); };
  }, [rolig]);
  return (
    <Animated.View style={{ position: 'absolute', left: x, top: y, opacity: v.interpolate({ inputRange: [0, 0.1, 0.7, 1], outputRange: [0, 1, 0.8, 0] }), transform: [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [0.2 * k, k] }) }] }}>
      {[0, 45, 90, 135, 180, 225, 270, 315].map((g) => <View key={g} style={{ position: 'absolute', left: -2, top: -28, width: 4, height: 56, transform: [{ rotate: `${g}deg` }] }}><View style={{ width: 4, height: 14, borderRadius: 2, backgroundColor: farge }} /></View>)}
    </Animated.View>
  );
}

/** Ett siffer i egen farge som hopper i bølge */
function Siffer({ tegn, i, str }: { tegn: string; i: number; str: number }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (rolig) return;
    const en = (til: number) => Animated.timing(v, { toValue: til, duration: 260, easing: Easing.inOut(Easing.quad), useNativeDriver: true });
    const a = Animated.loop(Animated.sequence([Animated.delay(i * 120), en(1), en(0), Animated.delay(3200 - i * 120)]));
    a.start();
    return () => { a.stop(); v.setValue(0); };
  }, [rolig]);
  return (
    <Animated.View style={{ transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [0, -str * 0.14] }) }, { rotate: i % 2 ? '4deg' : '-4deg' }] }}>
      <Tx s={str} w="800" fast farge={tegn === ':' ? '#FFFFFF' : FARGER[i % FARGER.length]} style={{ lineHeight: str * 1.15, fontVariant: ['tabular-nums'] }}>{tegn}</Tx>
    </Animated.View>
  );
}

export function FestKlokke({ p, na }: { p: Props; na: number }) {
  const W = p.bredde - 32, H = p.hoyde - 32, str = Math.min(W / 3.2, H * 0.52), min = Math.max(0, Math.ceil((MIDNATT - na) / 60000));
  const for_ = na < MIDNATT, morgen = !for_ && new Date(na).getHours() >= 6;
  const linje = for_ ? `🎉 ${min >= 60 ? `${Math.floor(min / 60)} t ${min % 60} min` : `${min} min`} til 2027 🥂` : morgen ? '🥤 Forsiktig. 2027 er her 😵‍💫' : '🎆 Godt nytt år! 🎆';
  return (
    <Ramme p={p} farger={['#4B1C78', '#141B45']} standard="livlig" bak={
      <View pointerEvents="none" style={[FYLL_ALT, { backgroundColor: morgen ? '#274B57' : '#1D1646', overflow: 'hidden' }]}>
        {morgen ? null : SMELL.map(([x, y, k, vent], i) => <Smell key={i} x={x * p.bredde} y={y * p.hoyde} k={k} vent={vent} farge={FARGER[(i + 1) % FARGER.length]} />)}
      </View>}>
      <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 4 }} accessibilityLabel={`Klokka er ${kl(na)}`}>
        <View style={{ flexDirection: 'row' }}>{kl(na).split('').map((t, i) => <Siffer key={i} tegn={t} i={i} str={str} />)}</View>
        <Tx s={Math.max(16, Math.min(28, str * 0.22))} w="700" farge="#FFFFFF" numberOfLines={1} adjustsFontSizeToFit>{linje}</Tx>
        {H > 170 ? <Tx s={17} farge="#C9D1F0">{langDato(na)}</Tx> : null}
      </View>
    </Ramme>
  );
}
