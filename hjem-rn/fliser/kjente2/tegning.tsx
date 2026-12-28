import { useEffect, useMemo, useRef, useState } from 'react';
import { PanResponder, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';

// Tegning med fingeren. Samme form som beskjedene i appen: punktene er 0–1 av bredden og høyden.

export type Strek = { c: string; w: number; p: number[][] };
export type Tegning = { w: number; h: number; strokes: Strek[] };

export function bane(p: number[][], b: number, h: number) {
  if (!p.length) return '';
  const q = p.map(([x, y]) => [x * b, y * h]);
  let d = `M${q[0][0].toFixed(1)} ${q[0][1].toFixed(1)}`;
  if (q.length < 3) return d + `L${(q[q.length - 1][0] + 0.1).toFixed(1)} ${q[q.length - 1][1].toFixed(1)}`;
  for (let i = 1; i < q.length - 1; i++) d += `Q${q[i][0].toFixed(1)} ${q[i][1].toFixed(1)} ${((q[i][0] + q[i + 1][0]) / 2).toFixed(1)} ${((q[i][1] + q[i + 1][1]) / 2).toFixed(1)}`;
  return d + `L${q[q.length - 1][0].toFixed(1)} ${q[q.length - 1][1].toFixed(1)}`;
}

export function Streker({ streker, b, h, blekk }: { streker: Strek[]; b: number; h: number; blekk?: (c: string) => string }) {
  return (
    <Svg width={b} height={h} pointerEvents="none">
      {streker.map((s, i) => <Path key={i} d={bane(s.p, b, h)} stroke={blekk ? blekk(s.c) : s.c} strokeWidth={Math.max(1.5, (s.w * b) / 1000)} strokeLinecap="round" strokeLinejoin="round" fill="none" />)}
    </Svg>
  );
}

/** Flata han tegner på. `ferdig` får hver hele strek. */
export function Tegneflate({ streker, farge, tykkelse, ferdig, blekk }: { streker: Strek[]; farge: string; tykkelse: number; ferdig: (s: Strek) => void; blekk?: (c: string) => string }) {
  const [mal, settMal] = useState({ b: 0, h: 0 });
  const [naa, settNaa] = useState<number[][] | null>(null);
  const r = useRef({ farge, tykkelse, ferdig, mal, start: [0, 0], p: [] as number[][] });
  Object.assign(r.current, { farge, tykkelse, ferdig, mal });
  // Streken blir stående til lista har fått den, så den ikke blinker
  useEffect(() => { settNaa(null); }, [streker]);
  const pan = useMemo(() => {
    const til = (x: number, y: number) => [Math.round((x / (r.current.mal.b || 1)) * 1000) / 1000, Math.round((y / (r.current.mal.h || 1)) * 1000) / 1000];
    const slutt = () => { const { p, farge: c, tykkelse: w } = r.current; r.current.p = []; if (p.length) r.current.ferdig({ c, w, p }); };
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true,
      onMoveShouldSetPanResponder: () => true,
      onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: (e) => { r.current.start = [e.nativeEvent.locationX, e.nativeEvent.locationY]; r.current.p = [til(r.current.start[0], r.current.start[1])]; settNaa(r.current.p); },
      onPanResponderMove: (_, g) => {
        const n = til(r.current.start[0] + g.dx, r.current.start[1] + g.dy), s = r.current.p[r.current.p.length - 1];
        // Under en halv prosent flytting tegnes ikke: færre punkter å lagre, samme strek
        if (Math.hypot(n[0] - s[0], n[1] - s[1]) < 0.005) return;
        r.current.p = [...r.current.p, n];
        settNaa(r.current.p);
      },
      onPanResponderRelease: slutt, onPanResponderTerminate: slutt,
    });
  }, []);
  return (
    <View {...pan.panHandlers} accessibilityLabel="Tegneflate" style={{ flex: 1 }} onLayout={(e) => settMal({ b: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height })}>
      {mal.b ? <Streker streker={naa ? [...streker, { c: farge, w: tykkelse, p: naa }] : streker} b={mal.b} h={mal.h} blekk={blekk} /> : null}
    </View>
  );
}
