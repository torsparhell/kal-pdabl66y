import * as Haptics from 'expo-haptics';
import { useEffect, useRef, useState } from 'react';
import { AccessibilityInfo, Animated, Easing, StyleSheet, useWindowDimensions, View } from 'react-native';
import { hor, si, useTilstand } from '../bro';
import { useRolig } from '../bevegelse';
import { Ikon, T } from '../felles';
import { Biter } from '../tema/feiring';

// Samleplakaten etter trykk på de fysiske knappene (Tor 30.12.2026, skisse): stor grønn plakat som står 7 sekunder etter
// siste trykk, summerer poengene og lister det som er gjort. Tar aldri imot trykk.
type Trykk = { id: string; label: string | null; feires: number };
const STAAR = 7000;

export function Plakat() {
  const t = useTilstand(), rolig = useRolig(), { width: b, height: h } = useWindowDimensions();
  const [rader, settRader] = useState<Trykk[]>([]), sett = useRef(new Set<string>()), v = useRef(new Animated.Value(0)).current, fest = useRef(new Animated.Value(0)).current;
  const paa = t.klar && (t.bro ?? 0) >= 6;
  useEffect(() => {
    if (!paa) return;
    const si_ = () => si({ type: 'plakat', paa: true });
    si_();
    const av = hor('hendelse', (o) => {
      if (o.hva === 'plakat?') si_();
      if (o.hva !== 'trykk') return;
      const nye = (o.rader as Trykk[]).filter((r) => !sett.current.has(r.id));
      if (!nye.length) return;
      nye.forEach((r) => sett.current.add(r.id));
      settRader((l) => [...[...nye].reverse(), ...l]);
    });
    return () => { av(); si({ type: 'plakat', paa: false }); };
  }, [paa]);
  const antall = rader.length, sum = rader.reduce((a, r) => a + r.feires, 0);
  useEffect(() => {
    if (!antall) return;
    Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success).catch(() => {});
    AccessibilityInfo.announceForAccessibility(`${rader[0].label ?? 'Gjort'}, ${sum} poeng`);
    fest.setValue(0);
    const a = Animated.parallel([
      Animated.spring(v, { toValue: 1, stiffness: 180, damping: 18, mass: 1, useNativeDriver: true }),
      Animated.timing(fest, { toValue: 1, duration: 3500, easing: Easing.linear, useNativeDriver: true }),
    ]);
    a.start();
    const tid = setTimeout(() => Animated.timing(v, { toValue: 0, duration: 450, useNativeDriver: true }).start(({ finished }) => { if (finished) settRader([]); }), STAAR);
    return () => { clearTimeout(tid); a.stop(); };
  }, [antall]);
  if (!antall) return null;
  const m = Math.min(b, h), stor = m * 0.26, rh = Math.max(44, m * 0.085), skrift = Math.max(18, m * 0.042);
  const plass = Math.max(1, Math.floor((h * 0.86 - stor * 1.9) / (rh + 8))), viser = antall > plass ? plass - 1 : antall;
  return (
    <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, st.flate, { opacity: v.interpolate({ inputRange: [0, 1], outputRange: [0, 1], extrapolate: 'clamp' }) }]}>
      {rolig ? null : <Biter key={antall} slag="konfetti" v={fest} b={b} h={h} />}
      <Animated.View style={[st.midt, { transform: [{ scale: rolig ? 1 : v.interpolate({ inputRange: [0, 1], outputRange: [0.8, 1] }) }] }]}>
        <Ikon navn="checkmark.circle.fill" str={m * 0.12} farge="#FFFFFF" />
        <T maxFontSizeMultiplier={1} style={{ color: '#fff', fontSize: stor, lineHeight: stor * 1.15, fontWeight: '800', fontVariant: ['tabular-nums'] }}>{`+${sum}`}</T>
        <T maxFontSizeMultiplier={1} style={[st.under, { fontSize: skrift * 1.3 }]}>{antall > 1 ? `${antall} ting gjort` : rader[0].label ?? 'Gjort'}</T>
        {antall > 1 ? (
          <View style={{ width: Math.min(b - 48, 560), gap: 8, marginTop: 20 }}>
            {rader.slice(0, viser).map((r) => (
              <View key={r.id} style={[st.rad, { minHeight: rh }]}>
                <T maxFontSizeMultiplier={1} style={{ flex: 1, color: '#fff', fontSize: skrift, fontWeight: '600' }}>{r.label ?? 'Gjort'}</T>
                <T maxFontSizeMultiplier={1} style={{ color: '#fff', fontSize: skrift, fontWeight: '800', fontVariant: ['tabular-nums'] }}>{`+${r.feires}`}</T>
              </View>
            ))}
            {antall > viser ? <T maxFontSizeMultiplier={1} style={[st.under, { fontSize: skrift }]}>{`og ${antall - viser} til`}</T> : null}
          </View>
        ) : null}
      </Animated.View>
    </Animated.View>
  );
}
const st = StyleSheet.create({
  flate: { backgroundColor: '#1F6B54', alignItems: 'center', justifyContent: 'center', overflow: 'hidden', zIndex: 60 },
  midt: { alignItems: 'center', paddingHorizontal: 24 },
  under: { color: '#fff', fontWeight: '700', textAlign: 'center' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 18, paddingVertical: 8, borderRadius: 14, backgroundColor: 'rgba(255,255,255,0.14)' },
});
