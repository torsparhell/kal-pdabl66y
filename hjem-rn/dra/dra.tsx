import * as Haptics from 'expo-haptics';
import { type ComponentRef, type ReactNode, useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { Animated, type GestureResponderEvent, PanResponder, StyleSheet, type StyleProp, View, type ViewStyle } from 'react-native';
import { Ikon, T } from '../felles';
import { FestetBoble } from './fest';
import { useDraValg } from './innstilling';
import { IKON, kanDras, mottaket, taImotTing, type Ting } from './ting';
import type { Plass } from './vegg';

// Hold på en rad i 0,35 sekunder, dra den til en flis som lyser, og slipp. Av som standard, og da legges ingen lyttere til:
// Drabar gir bare innholdet videre, og DraLag har ingen responder. Et kort trykk og rulling går alltid til flisa som før.

const HOLD = 350, SLINGRING = 8, LAPP = 260;
let drag: Ting | null = null, sluttet = 0;
const lyttere = new Set<() => void>();
const sted = new Animated.ValueXY();
let flytt: ((x: number, y: number) => void) | null = null, slipp: ((avbrutt: boolean) => void) | null = null;
const settDrag = (d: Ting | null) => { if (drag && !d) sluttet = Date.now(); drag = d; lyttere.forEach((l) => l()); };
const useDrag = () => useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, () => drag);
/** Sant mens noe dras og rett etterpå. Veggen skal da verken maksimere eller starte Rediger. */
export const draAktiv = () => !!drag || Date.now() - sluttet < 120;
/** Til ScrollView: scrollEnabled={!useDrar()}. Alltid usant når draging er av. */
export const useDrar = () => !!useDrag();

export function Drabar({ ting, children, stil }: { ting: Ting; children: ReactNode; stil?: StyleProp<ViewStyle> }) {
  const v = useDraValg();
  if (!kanDras(ting.slag, v)) return stil ? <View style={stil}>{children}</View> : <>{children}</>;
  return <Fanger ting={ting} stil={stil}>{children}</Fanger>;
}

const punkt = (e: GestureResponderEvent) => { const p = e.nativeEvent.changedTouches?.[0] ?? e.nativeEvent; return { x: p.pageX, y: p.pageY }; };
function Fanger({ ting, children, stil }: { ting: Ting; children: ReactNode; stil?: StyleProp<ViewStyle> }) {
  const ur = useRef<ReturnType<typeof setTimeout>>(undefined), start = useRef({ x: 0, y: 0 }), min = useRef(false), siste = useRef(ting);
  siste.current = ting;
  const slutt = (avbrutt: boolean) => { clearTimeout(ur.current); if (min.current) { min.current = false; slipp?.(avbrutt); } };
  useEffect(() => () => slutt(true), []);
  return (
    <View style={stil}
      onTouchStart={(e: GestureResponderEvent) => {
        const { x, y } = punkt(e), { touches } = e.nativeEvent;
        clearTimeout(ur.current);
        if (touches.length > 1 || drag || !flytt) return;
        start.current = { x, y };
        ur.current = setTimeout(() => {
          if (!flytt) return;
          min.current = true;
          Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium).catch(() => {});
          settDrag(siste.current);
          flytt(start.current.x, start.current.y);
        }, HOLD);
      }}
      onTouchMove={(e: GestureResponderEvent) => {
        const { x, y } = punkt(e);
        if (min.current) flytt?.(x, y);
        else if (Math.hypot(x - start.current.x, y - start.current.y) > SLINGRING) clearTimeout(ur.current);
      }}
      onTouchEnd={() => slutt(false)} onTouchCancel={() => slutt(true)}>
      {children}
    </View>
  );
}

export type DraFlis = { id: string; type: string; ramme: Plass };
/** Ligger rundt veggen. `fliser` og `tomme` er rammene slik veggen tegner dem, i samme mål. */
export function DraLag({ fliser, tomme, sperret, children }: { fliser: DraFlis[]; tomme: { plass: Plass; ramme: Plass }[]; /** Rediger, en maksimert flis eller et ark */ sperret?: boolean; children: ReactNode }) {
  const v = useDraValg(), d = useDrag(), paa = v.paa && !sperret;
  const lag = useRef<ComponentRef<typeof View>>(null), maal = useRef({ x: 0, y: 0, b: 0 }), finger = useRef({ x: 0, y: 0 });
  const [over, settOver] = useState<string | null>(null);
  const steder = d ? [
    ...fliser.flatMap((f) => { const m = mottaket(f.type, d.slag, v); return m ? [{ n: f.id, r: f.ramme, m, plass: undefined as Plass | undefined }] : []; }),
    ...tomme.flatMap((t) => { const m = mottaket('tom', d.slag, v); return m ? [{ n: `tom${t.plass.x}.${t.plass.y}`, r: t.ramme, m, plass: t.plass as Plass | undefined }] : []; }),
  ] : [];
  const naa = useRef({ steder, over });
  naa.current = { steder, over };
  useEffect(() => {
    if (!paa) return;
    const treff = () => { const { x, y } = finger.current; return naa.current.steder.find(({ r }) => x >= r.x && x <= r.x + r.b && y >= r.y && y <= r.y + r.h); };
    flytt = (px, py) => {
      const x = px - maal.current.x, y = py - maal.current.y;
      finger.current = { x, y };
      sted.setValue({ x: Math.max(8, Math.min(maal.current.b - LAPP - 8, x - LAPP / 2)), y: Math.max(8, y - 96) });
      const n = treff()?.n ?? null;
      if (n !== naa.current.over) { naa.current.over = n; settOver(n); if (n) Haptics.selectionAsync().catch(() => {}); }
    };
    slipp = (avbrutt) => {
      const t = drag, m = avbrutt ? undefined : treff();
      if (!t) return;
      settDrag(null); settOver(null);
      if (!m) return;
      Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => {});
      taImotTing(m.m, t, m.n, m.plass);
    };
    return () => { slipp?.(true); flytt = null; slipp = null; };
  }, [paa]);
  const mal = () => lag.current?.measure((_x, _y, b, _h, x, y) => { maal.current = { x: x ?? 0, y: y ?? 0, b: b ?? 0 }; });
  useEffect(() => { if (paa) mal(); }, [paa]);
  // Når noe dras, tar laget over fingeren fra flisa under, så rulling og trykk stopper der
  const pan = useMemo(() => PanResponder.create({ onMoveShouldSetPanResponderCapture: () => !!drag, onPanResponderTerminationRequest: () => false, onPanResponderRelease: () => slipp?.(false) }), []);
  return (
    <View ref={lag} style={{ flex: 1 }} pointerEvents="box-none" onLayout={paa ? mal : undefined} {...(paa ? pan.panHandlers : null)}>
      {children}
      {d ? (
        <View style={[StyleSheet.absoluteFill, { zIndex: 5 }]} pointerEvents="none">
          <View style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(0,0,0,.35)' }]} />
          {steder.map((s) => {
            const p = over === s.n;
            return (
              <View key={s.n} style={[st.mottak, { left: s.r.x, top: s.r.y, width: s.r.b, height: s.r.h }, p && { backgroundColor: 'rgba(65,147,255,.6)', borderColor: '#fff' }]}>
                <View style={[st.merke, p && { backgroundColor: '#fff' }]}><Ikon navn={s.m.ikon} str={20} farge={p ? '#0A5FC4' : '#fff'} /><T style={{ fontSize: 19, fontWeight: '700', color: p ? '#0A5FC4' : '#fff', flexShrink: 1 }}>{s.m.tekst}</T></View>
              </View>
            );
          })}
          <Animated.View style={[st.lapp, { transform: sted.getTranslateTransform() }]}>
            <Ikon navn={IKON[d.slag]} str={22} farge="#0A5FC4" />
            <View style={{ flex: 1 }}>{d.under ? <T style={{ fontSize: 14, color: '#5F5F65' }}>{d.under}</T> : null}<T style={{ fontSize: 17, lineHeight: 21, fontWeight: '700', color: '#111' }}>{d.tekst}</T></View>
          </Animated.View>
        </View>
      ) : null}
      <FestetBoble />
    </View>
  );
}

const st = StyleSheet.create({
  mottak: { position: 'absolute', borderRadius: 28, borderCurve: 'continuous', borderWidth: 4, borderColor: '#6FB1FF', backgroundColor: 'rgba(65,147,255,.25)', alignItems: 'center', justifyContent: 'center', padding: 10 },
  merke: { flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: 16, minHeight: 44, borderRadius: 22, backgroundColor: 'rgba(20,40,70,.94)' },
  lapp: { position: 'absolute', left: 0, top: 0, width: LAPP, minHeight: 60, flexDirection: 'row', alignItems: 'center', gap: 10, padding: 12, borderRadius: 18, backgroundColor: '#fff', shadowColor: '#000', shadowOpacity: 0.35, shadowRadius: 14, shadowOffset: { width: 0, height: 6 } },
});
