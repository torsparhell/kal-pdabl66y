import { type ComponentRef, type ReactNode, type RefObject, useEffect, useMemo, useRef, useState } from 'react';
import { PanResponder, ScrollView, View } from 'react-native';
import { Ikon } from '../felles';
import { tikk, useFarger } from './deler';

// Rader han drar dit han vil. Lista ruller selv når fingeren er nær kanten.

export type Rull = { ref: RefObject<ComponentRef<typeof ScrollView> | null>; y: RefObject<number>; topp: RefObject<number>; hoyde: RefObject<number> };
export function Dralist<T>({ data, nokkel, navn, rad, hoyde, flyttet, rull, laas }: { data: T[]; nokkel: (t: T) => string; navn: (t: T) => string; rad: (t: T) => ReactNode; hoyde: number; flyttet: (ny: T[]) => void; rull?: Rull; laas: (av: boolean) => void }) {
  const f = useFarger(), [dra, settDra] = useState<{ i: number; til: number; dy: number } | null>(null);
  const til = dra ? dra.til : -1;
  const flytt = (i: number, j: number) => { const n = [...data], [x] = n.splice(i, 1); n.splice(j, 0, x); flyttet(n); };
  return (
    <View style={{ height: data.length * hoyde, backgroundColor: f.rad, borderRadius: 24, borderCurve: 'continuous', overflow: dra ? 'visible' : 'hidden' }}>
      {data.map((t, i) => {
        const her = dra?.i === i, skift = !dra || her ? 0 : i > dra.i && i <= til ? -hoyde : i < dra.i && i >= til ? hoyde : 0;
        return (
          <View key={nokkel(t)} style={[{ position: 'absolute', left: 0, right: 0, height: hoyde, top: i * hoyde + (her ? dra.dy : skift), flexDirection: 'row', alignItems: 'center', borderTopWidth: i && !her ? 0.5 : 0, borderTopColor: f.strek }, her && { zIndex: 5, backgroundColor: f.mork ? '#3E3E42' : '#fff', borderRadius: 16, boxShadow: '0px 6px 20px 0px rgba(0,0,0,.3)' } as object]}>
            <View style={{ flex: 1 }}>{rad(t)}</View>
            <Grep i={i} n={data.length} hoyde={hoyde} navn={navn(t)} rull={rull} laas={laas} settDra={settDra} flytt={flytt} />
          </View>
        );
      })}
    </View>
  );
}
function Grep({ i, n, hoyde, navn, rull, laas, settDra, flytt }: { i: number; n: number; hoyde: number; navn: string; rull?: Rull; laas: (av: boolean) => void; settDra: (d: { i: number; til: number; dy: number } | null) => void; flytt: (i: number, j: number) => void }) {
  const f = useFarger(), a = useRef({ i, n, flytt, laas, settDra }), ur = useRef<ReturnType<typeof setInterval>>(undefined);
  a.current = { i, n, flytt, laas, settDra };
  useEffect(() => () => clearInterval(ur.current), []);
  const pan = useMemo(() => {
    let start = 0, dy = 0, side = 0, til = 0;
    const oppdater = () => { const d = dy + ((rull?.y.current ?? 0) - start), j = Math.min(a.current.n - 1, Math.max(0, Math.round(a.current.i + d / hoyde))); if (j !== til) { til = j; tikk(); } a.current.settDra({ i: a.current.i, til, dy: d }); };
    const slutt = (gjor: boolean) => { clearInterval(ur.current); a.current.laas(false); a.current.settDra(null); if (gjor && til !== a.current.i) a.current.flytt(a.current.i, til); };
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true, onMoveShouldSetPanResponder: () => true, onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: (e) => {
        start = rull?.y.current ?? 0; dy = 0; til = a.current.i; side = e.nativeEvent.pageY; tikk(); a.current.laas(true); oppdater();
        ur.current = setInterval(() => {
          if (!rull) return;
          const t = rull.topp.current ?? 0, h = rull.hoyde.current ?? 0, v = side < t + 70 ? -14 : side > t + h - 90 ? 14 : 0;
          if (v) { rull.ref.current?.scrollTo({ y: Math.max(0, (rull.y.current ?? 0) + v), animated: false }); oppdater(); }
        }, 24);
      },
      onPanResponderMove: (_, g) => { dy = g.dy; side = g.moveY; oppdater(); },
      onPanResponderRelease: () => slutt(true), onPanResponderTerminate: () => slutt(false),
    });
  }, [hoyde]);
  return (
    <View {...pan.panHandlers} style={{ width: 56, height: hoyde, alignItems: 'center', justifyContent: 'center' }} accessibilityRole="adjustable" accessibilityLabel={`Flytt ${navn}`} accessibilityActions={[{ name: 'increment', label: 'Flytt opp' }, { name: 'decrement', label: 'Flytt ned' }]}
      onAccessibilityAction={(e) => { const j = i + (e.nativeEvent.actionName === 'increment' ? -1 : 1); if (j >= 0 && j < n) flytt(i, j); }}>
      <Ikon navn="line.3.horizontal" str={20} farge={f.svak} />
    </View>
  );
}
