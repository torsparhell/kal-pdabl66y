import { Ton, useMyktVed, useNye } from '../kryss';
import { LinearGradient } from 'expo-linear-gradient';
import { type ReactNode, useEffect, useRef, useState } from 'react';
import { Animated, type LayoutChangeEvent, type ScrollViewInstance, StyleSheet, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { useKilde } from './data';
import type { Valg } from './typer';

// Lista alle flisene bruker (Tor 28.12.2026 kl. 12.46). Uten rulling vises bare hele rader. Med rulling er den siste raden
// kuttet omtrent på midten, så det synes at det står mer. Bruk: se KOBLE-kjente2.md. Avhenger ikke av gruppenes egne deler.

/** Valget bak blyanten. Den felles bryteren er kilden «lister» ({ rull }), av som standard. */
export const RULLVALG: Valg = { id: 'rull', navn: 'Rull i lista', slag: 'ett', standard: '', mulige: [{ v: '', navn: 'Som i Innstillinger' }, { v: 'paa', navn: 'På' }, { v: 'av', navn: 'Av' }] };
export function useRull(valg: Record<string, unknown>) {
  const felles = (useKilde('lister').data as { rull?: boolean } | undefined)?.rull === true;
  return valg.rull === 'paa' || (valg.rull !== 'av' && felles);
}

/** `n`: hvor mange ting raden rommer (to når lista har to kolonner) */
export type Listerad = { id: string; rad: ReactNode; n?: number };

const RESTEN = 22, PRESS = 12, TILBAKE = 60000;
const hoyden = (sett: (h: number) => void) => (e: LayoutChangeEvent) => sett(Math.ceil(e.nativeEvent.layout.height));
const klar = (hex: string) => (/^#[0-9a-f]{6}$/i.test(hex) ? hex : '#000000');

export function Rulleliste({ rader, rull, gap = 0, rest, bunn }: {
  rader: Listerad[];
  /** Fra useRull(valg) */
  rull: boolean;
  gap?: number;
  /** «og N til» når rulling er av. Bare Handleliste bruker den. Aldri N = 1: da gjøres det plass til den siste. */
  rest?: (n: number) => ReactNode;
  /** Fargen nederst i flisa (hex), til toningen. Uten den dempes raden som er kuttet. */
  bunn?: string;
}) {
  const [plass, settPlass] = useState(0), [hoyder, settHoyder] = useState<Record<string, number>>({});
  const ider = rader.map((r) => r.id), ny = useNye()(ider);
  useMyktVed(ider.join());
  const h = rader.map((r) => hoyder[r.id]), maalt = plass > 0 && h.every((x) => x !== undefined), hele = h.reduce((s, x, i) => s + (x ?? 0) + (i ? gap : 0), 0);
  const maal = (id: string) => hoyden((y) => settHoyder((f) => (f[id] === y ? f : { ...f, [id]: y })));
  if (rull && maalt && hele > plass + 1) return <Rull {...{ rader, h, plass, gap, bunn, maal, settPlass }} />;

  const faar = (tak: number) => { let n = 0; for (let sum = 0; n < h.length && sum + h[n] + (n ? gap : 0) <= tak + 1; n++) sum += h[n] + (n ? gap : 0); return n; };
  const ting = (fra: number) => rader.slice(fra).reduce((s, r) => s + (r.n ?? 1), 0);
  let n = maalt ? faar(plass) : 0, press = 0;
  if (maalt && rest && n < h.length) {
    n = faar(plass - RESTEN);
    if (ting(n) === 1) {
      // Bare én igjen: radene rykker litt sammen, så den også får plass. Er det for trangt, blir det «og 2 til».
      const p = (hele - plass) / Math.max(1, h.length - 1);
      if (p <= PRESS) { n = h.length; press = p; } else if (n > 0) n--;
    }
  }
  const igjen = maalt && rest ? ting(n) : 0;
  return (
    <View style={{ flex: 1, overflow: 'hidden' }} onLayout={hoyden(settPlass)} pointerEvents="box-none">
      {rader.map((r, i) => <View key={r.id} onLayout={maal(r.id)} style={i < n ? { marginTop: i ? gap - press : 0 } : st.skjult} pointerEvents={i < n ? 'box-none' : 'none'} accessibilityElementsHidden={i >= n}><Ton ny={ny(r.id)} synlig={i < n}>{r.rad}</Ton></View>)}
      {igjen ? <View style={{ height: RESTEN, justifyContent: 'center' }} pointerEvents="box-none">{rest!(igjen)}</View> : null}
    </View>
  );
}

/** Luft mellom radene så raden nederst er kuttet mellom 30 og 70 prosent. Da ser det ut som en liste som fortsetter, ikke som en feil. */
function luft(h: number[], plass: number, gap: number) {
  let i = 0, y = 0;
  while (i < h.length && y + h[i] <= plass) { y += h[i] + gap; i++; }
  if (i >= h.length) return 0;
  const del = (plass - y) / h[i];
  if (del >= 0.3 && del <= 0.7) return 0;
  if (del > 0.7) return i ? ((del - 0.7) * h[i]) / i : 0;
  // Så vidt begynt på en ny rad: skyv den ut, og la raden over bli den som er kuttet
  return i > 1 ? (plass - (y - gap - h[i - 1]) - 0.7 * h[i - 1]) / (i - 1) : 0;
}

function Rull({ rader, h, plass, gap, bunn, maal, settPlass }: { rader: Listerad[]; h: number[]; plass: number; gap: number; bunn?: string; maal: (id: string) => (e: LayoutChangeEvent) => void; settPlass: (h: number) => void }) {
  const ny = useNye()(rader.map((r) => r.id));
  const rolig = useRolig(), ref = useRef<ScrollViewInstance>(null), y = useRef(new Animated.Value(0)).current, ur = useRef<ReturnType<typeof setTimeout>>(undefined);
  const g = gap + luft(h, plass, gap), innhold = h.reduce((s, x) => s + x, 0) + g * (h.length - 1), slutt = Math.max(1, innhold - plass);
  // Tilbake til toppen når ingen har rørt lista på ett minutt
  const vent = () => { clearTimeout(ur.current); ur.current = setTimeout(() => ref.current?.scrollTo({ y: 0, animated: !rolig }), TILBAKE); };
  useEffect(() => () => clearTimeout(ur.current), []);
  const topper = h.map((_, i) => h.slice(0, i).reduce((s, x) => s + x + g, 0)), f = bunn ? klar(bunn) : '';
  const nede = y.interpolate({ inputRange: [Math.max(0, slutt - 24), slutt], outputRange: [1, 0], extrapolate: 'clamp' }), oppe = y.interpolate({ inputRange: [0, 24], outputRange: [0, 1], extrapolate: 'clamp' });
  return (
    <View style={{ flex: 1, overflow: 'hidden' }} onLayout={hoyden(settPlass)} pointerEvents="box-none">
      {/* Systemets egen rulling: et trykk går videre til raden eller flisa, og først når fingeren har flyttet seg loddrett, tar lista over */}
      <Animated.ScrollView ref={ref as never} style={{ flex: 1 }} showsVerticalScrollIndicator={false} directionalLockEnabled alwaysBounceHorizontal={false} keyboardShouldPersistTaps="handled" scrollEventThrottle={16}
        onScroll={Animated.event([{ nativeEvent: { contentOffset: { y } } }], { useNativeDriver: true, listener: vent })} onTouchStart={vent} onTouchEnd={vent}>
        {rader.map((r, i) => {
          // Uten farge å tone mot: raden som er på vei ut nederst, dempes
          const inn = topper[i] + h[i] - plass;
          return <Animated.View key={r.id} onLayout={maal(r.id)} style={[{ marginTop: i ? g : 0 }, !f && { opacity: y.interpolate({ inputRange: [inn - h[i], inn], outputRange: [0.25, 1], extrapolate: 'clamp' }) }]}><Ton ny={ny(r.id)}>{r.rad}</Ton></Animated.View>;
        })}
      </Animated.ScrollView>
      {f ? (
        <>
          <Animated.View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, bottom: 0, height: 34, opacity: nede }}><LinearGradient colors={[`${f}00`, `${f}E0`]} style={{ flex: 1 }} /></Animated.View>
          <Animated.View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, top: 0, height: 22, opacity: oppe }}><LinearGradient colors={[`${f}D0`, `${f}00`]} style={{ flex: 1 }} /></Animated.View>
        </>
      ) : null}
    </View>
  );
}

const st = StyleSheet.create({ skjult: { position: 'absolute', left: 0, right: 0, bottom: 0, opacity: 0 } });
