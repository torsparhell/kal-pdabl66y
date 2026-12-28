import { type ReactNode, useContext, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { AccessibilityInfo, Animated, Easing } from 'react-native';
import { StilleCtx } from './telefon/prov';

// Åpningene fra Innstillinger → «Animasjon» og vuggingen i Rediger, for det React Native tegner selv. De ekte flisene gjør
// det samme i Swift (RNFlisHylse i RNBro.swift, med ApneFlis og Vugging fra den vanlige veggen).

export type Runde = { nr: number; tid: number };

/** Fart (1 = som i dag), sprett (0–1) og rekkefølge fra «Overganger» i Innstillinger */
export type Overgangsvalg = { fart?: number; sprett?: number; rekke?: string };

/** Hvor lenge flisa venter, som Apning.venting i VeggNytt.swift */
function venting(stil: string, plass: number, rekke?: string) {
  const x = plass % 3, y = Math.floor(plass / 3);
  switch (rekke) {
    case 'samtidig': return 0;
    case 'midten': return (Math.abs(x - 1) + Math.abs(y - 1.5)) * 110;
    case 'bunn': return (3 - y) * 130;
    case 'tilfeldig': return ((plass * 7) % 12) * 45;
  }
  switch (stil) {
    case 'Gli opp': return plass * 40;
    case 'Bølge': return (x + y) * 110;
    case 'Gardin': return Math.abs(x - 1) * 160;
    case 'Kortstokk': return plass * 50;
    case 'Fokus': return 0;
    default: return (x + y) * 90;
  }
}

/** «Reduser bevegelse» i iPadens innstillinger */
export function useRolig() {
  const [rolig, sett] = useState(true), stille = useContext(StilleCtx);
  useEffect(() => {
    AccessibilityInfo.isReduceMotionEnabled().then(sett);
    const l = AccessibilityInfo.addEventListener('reduceMotionChanged', sett);
    return () => l.remove();
  }, []);
  return rolig || stille;
}

export function Bevegelse({ stil, runde, plass, midt, vugg, rolig, valg, children }: { valg?: Overgangsvalg; stil: string; runde: Runde; plass: number; midt: { x: number; y: number }; vugg: number; rolig: boolean; children: ReactNode }) {
  // En flis som kommer til i det veggen bytter, skal være skjult fra første bilde
  const p = useRef<Animated.Value>(undefined as never);
  p.current ??= new Animated.Value(runde.nr && !rolig && Date.now() - runde.tid < 500 ? 0 : 1);
  const v = useRef(new Animated.Value(0)).current;
  useLayoutEffect(() => {
    if (!runde.nr || rolig || Date.now() - runde.tid > 500) return;
    p.current.setValue(0);
    // Samme fjær som .smooth over 0,6 sekunder i Swift
    const f = valg?.fart ?? 1;
    const a = Animated.sequence([Animated.delay(venting(stil, plass, valg?.rekke) / f), Animated.spring(p.current, { toValue: 1, stiffness: 110 * f * f, damping: 21 * f * (1 - (valg?.sprett ?? 0) * 0.62), mass: 1, useNativeDriver: true })]);
    a.start();
    return () => { a.stop(); p.current.setValue(1); };
  }, [runde.nr]);
  useEffect(() => {
    if (!vugg || rolig) return;
    const til = (toValue: number, duration: number) => Animated.timing(v, { toValue, duration, easing: Easing.inOut(Easing.quad), useNativeDriver: true });
    const a = Animated.loop(Animated.sequence([til(vugg, 70), til(-vugg, 140), til(0, 70)]));
    a.start();
    return () => { a.stop(); v.setValue(0); };
  }, [vugg, rolig]);
  const fra = <X extends number | string>(a: X, b: X) => p.current.interpolate({ inputRange: [0, 1], outputRange: [a, b] as any });
  const synes = p.current.interpolate({ inputRange: [0, 1], outputRange: [0, 1], extrapolate: 'clamp' });
  const aapning = {
    'Gli opp': { opacity: synes, transform: [{ translateY: fra(260, 0) }] },
    'Bølge': { opacity: synes, transform: [{ scale: fra(0.3, 1) }] },
    Gardin: { transform: [{ scaleX: fra(0.001, 1) }] },
    Kortstokk: { transform: [{ translateX: fra(midt.x, 0) }, { translateY: fra(midt.y, 0) }, { rotate: fra(`${((plass % 5) - 2) * 6}deg`, '0deg') }] },
    Fokus: { opacity: synes, transform: [{ scale: fra(1.12, 1) }] },
  }[stil] ?? { transform: [{ perspective: 900 }, { rotateY: fra('90deg', '0deg') }] };
  return (
    <Animated.View pointerEvents="box-none" style={[{ flex: 1 }, aapning]}>
      <Animated.View pointerEvents="box-none" style={{ flex: 1, transform: [{ rotate: v.interpolate({ inputRange: [-1, 1], outputRange: ['-1deg', '1deg'] }) }] }}>{children}</Animated.View>
    </Animated.View>
  );
}
