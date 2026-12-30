import { memo, useEffect, useMemo, useRef } from 'react';
import { Animated, Easing, View } from 'react-native';
import Svg from 'react-native-svg';
import { useRolig } from '../../bevegelse';
import { SCENER, togtur } from './scener';
import type { Bevegelse, Scene } from './tegn';

// Motivet under teksten i den øverste delen av Smartflisa (Tor 29.12.2026). Det beveger seg noen sekunder når det dukker opp, og så
// en gang hvert femte minutt, også om natta. Ellers står det stille og koster ingenting. Aldri bak tekst.

export const B = 320, H = 96, IGJEN = 5 * 60000;
export const finnesMotiv = (id?: string | null) => !!id && (id === 'togtur' || Object.hasOwn(SCENER, id));

export const Motiv = memo(function Motiv({ id, n, bredde, hoyde }: { id: string; /** Toget: dager igjen */ n?: number; bredde: number; hoyde: number }) {
  const sc: Scene | undefined = useMemo(() => (id === 'togtur' ? togtur(n ?? 1) : SCENER[id]), [id, n]), rolig = useRolig(), k = Math.max(bredde / B, hoyde / H);
  if (!sc) return null;
  return (
    <View pointerEvents="none" accessible={false} importantForAccessibility="no-hide-descendants" style={{ width: bredde, height: hoyde, borderRadius: 16, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: sc.bg }}>
      <View style={{ position: 'absolute', left: (bredde - B * k) / 2, bottom: 0, width: B * k, height: H * k }}>
        {sc.lag.map((l, i) => l.b && !rolig ? <Levende key={`${id}${i}`} b={l.b} k={k}><Flate k={k}>{l.t}</Flate></Levende>
          : l.b?.slag === 'opp' ? null : <View key={`${id}${i}`} style={FYLL}><Flate k={k}>{l.t}</Flate></View>)}
      </View>
    </View>
  );
});
const FYLL = { position: 'absolute', left: 0, top: 0, right: 0, bottom: 0 } as const;
const Flate = memo(function Flate({ k, children }: { k: number; children: React.ReactNode }) { return <Svg width={B * k} height={H * k} viewBox={`0 0 ${B} ${H}`}>{children}</Svg>; });

/** Alt ender i ro på p = 1, slik motivet er tegnet */
function Levende({ b, k, children }: { b: Bevegelse; k: number; children: React.ReactNode }) {
  const p = useRef(new Animated.Value(0)).current; // loop() går tilbake til verdien den ble laget med
  useEffect(() => {
    let a: Animated.CompositeAnimation | undefined;
    const jevn = b.slag === 'fall' || b.slag === 'damp' || b.slag === 'opp', en = () => Animated.timing(p, { toValue: 1, duration: b.ms ?? 1600, easing: jevn ? Easing.linear : b.slag === 'gli' ? Easing.out(Easing.cubic) : Easing.inOut(Easing.quad), useNativeDriver: true });
    const start = () => { a?.stop(); if (b.slag === 'gli' || b.slag === 'voks' || b.slag === 'smell') p.setValue(0); a = Animated.sequence([Animated.delay(b.vent ?? 0), Animated.loop(en(), { iterations: b.ganger ?? 1, resetBeforeIteration: true })]); a.start(({ finished }) => { if (finished) p.setValue(1); }); };
    start();
    const t = setInterval(start, IGJEN);
    return () => { clearInterval(t); a?.stop(); p.setValue(1); };
  }, [b]);
  const n = (b.n ?? 10) * k, vei = (inn: number[], ut: number[]) => p.interpolate({ inputRange: inn, outputRange: ut }), stil = (() => {
    switch (b.slag) {
      case 'opp': return { opacity: vei([0, 0.08, 0.35, 0.45, 1], [0, 1, 1, 0, 0]), transform: [{ translateY: vei([0, 0.42, 1], [0, -n, -n]) }] };
      case 'smell': return { opacity: vei([0, 0.38, 0.45, 1], [0, 0, 1, 1]), transform: [{ scale: vei([0, 0.38, 0.8, 1], [0.1, 0.1, 1, 1]) }] };
      case 'fall': return { opacity: vei([0, 0.25, 1], [0, 1, 1]), transform: [{ translateY: vei([0, 1], [-n, 0]) }] };
      case 'gli': return { transform: [{ translateX: vei([0, 1], [-n, 0]) }] };
      case 'vugg': return { transform: [{ rotate: p.interpolate({ inputRange: [0, 0.25, 0.75, 1], outputRange: ['0deg', `${b.n ?? 6}deg`, `${-(b.n ?? 6)}deg`, '0deg'] }) }] };
      case 'puls': return { transform: [{ scale: vei([0, 0.5, 1], [1, 1.07, 1]) }] };
      case 'blink': return { opacity: vei([0, 0.5, 1], [1, 0.25, 1]) };
      case 'damp': return { opacity: vei([0, 0.4, 0.8, 0.81, 1], [1, 0.7, 0, 0, 1]), transform: [{ translateY: vei([0, 0.8, 0.81, 1], [0, -n, 0, 0]) }] };
      case 'sprett': return { transform: [{ translateY: vei([0, 0.5, 1], [0, -n, 0]) }] };
      case 'voks': return { opacity: vei([0, 0.2, 1], [0, 1, 1]), transform: [{ scale: vei([0, 0.6, 1], [0.05, 1, 1]) }] };
    }
  })();
  return <Animated.View style={[FYLL, b.o && { transformOrigin: [b.o[0] * k, b.o[1] * k, 0] }, stil]}>{children}</Animated.View>;
}
