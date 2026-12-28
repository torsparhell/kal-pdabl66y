import * as Haptics from 'expo-haptics';
import { useEffect, useMemo, useState } from 'react';
import { AccessibilityInfo, Animated, Easing, Pressable, StyleSheet, useWindowDimensions } from 'react-native';
import { T } from './felles';

const FARGER = ['#FF5E5B', '#FFD23F', '#3BCEAC', '#5DA9FF', '#FF8FD0'];

/** Dagen er her: konfetti over hele skjermen. Trykk for å lukke. */
export function Konfetti({ tekst, lukk }: { tekst: string; lukk: () => void }) {
  const { width, height } = useWindowDimensions();
  const [rolig, settRolig] = useState<boolean | null>(null);
  useEffect(() => {
    AccessibilityInfo.isReduceMotionEnabled().then(settRolig);
    Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  }, []);
  // Rikelig stor flate: på iPhone er veggen tegnet i iPadens mål
  const B = Math.max(width, 1400), H = Math.max(height, 1100);
  const biter = useMemo(() => Array.from({ length: 90 }, (_, i) => ({
    x: Math.random() * B, str: 10 + Math.random() * 14, farge: FARGER[i % 5], rund: i % 3 === 0,
    tid: 3200 + Math.random() * 3000, vent: Math.random() * 3000, sving: 40 + Math.random() * 80, fall: new Animated.Value(0),
  })), []);
  useEffect(() => {
    if (rolig !== false) return;
    const a = Animated.parallel(biter.map((b) => Animated.loop(Animated.sequence([
      Animated.delay(b.vent), Animated.timing(b.fall, { toValue: 1, duration: b.tid, easing: Easing.linear, useNativeDriver: true }),
    ]))));
    a.start();
    return () => a.stop();
  }, [rolig]);
  return (
    <Pressable style={st.alt} onPress={lukk} accessibilityRole="button" accessibilityLabel={`${tekst} Trykk for å lukke.`}>
      {rolig === false ? biter.map((b, i) => (
        <Animated.View key={i} style={{
          position: 'absolute', left: b.x, top: -30, width: b.str, height: b.rund ? b.str : b.str * 1.6, borderRadius: b.rund ? b.str : 2, backgroundColor: b.farge,
          transform: [
            { translateY: b.fall.interpolate({ inputRange: [0, 1], outputRange: [0, H + 60] }) },
            { translateX: b.fall.interpolate({ inputRange: [0, 0.25, 0.5, 0.75, 1], outputRange: [0, b.sving, 0, -b.sving, 0] }) },
            { rotate: b.fall.interpolate({ inputRange: [0, 1], outputRange: ['0deg', '900deg'] }) },
          ],
        }} />
      )) : null}
      <T style={st.stor} maxFontSizeMultiplier={1}>{tekst}</T>
      <T style={{ color: 'rgba(255,255,255,.75)' }}>Trykk for å lukke</T>
    </Pressable>
  );
}

const st = StyleSheet.create({
  alt: { ...StyleSheet.absoluteFill, backgroundColor: 'rgba(27,16,48,.94)', alignItems: 'center', justifyContent: 'center', gap: 12, overflow: 'hidden' },
  stor: { fontSize: 76, fontWeight: '800', textAlign: 'center', paddingHorizontal: 40 },
});
