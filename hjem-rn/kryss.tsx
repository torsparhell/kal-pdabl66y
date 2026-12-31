import * as Haptics from 'expo-haptics';
import { type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { AccessibilityInfo, Animated, Easing, type GestureResponderEvent, LayoutAnimation, StyleSheet, View, type StyleProp, type ViewStyle } from 'react-native';
import { useRolig } from './bevegelse';
import { Ikon } from './felles';

// Den ene animasjonen for alt som krysses av eller trykkes «Gjort» på (Tor 31.12.2026): haken spretter og spinner, et lysglimt
// med ringer og partikler der fingeren er. Raden står stille i PAUSE mens det spiller, og glir så ned til de andre avkryssede
// (eller ut nedover der de ikke vises). Nye toner inn. Nye fliser med avkryssing bruker det samme: feir(e) i trykket, <Hake>
// rundt symbolet, og useStaa() (raden blir i lista), useUt() (kilden tar den bort) eller useSenere() (kallet venter).
// Med «Reduser bevegelse» blir det bare haptikken.

let rolig = false;
AccessibilityInfo.isReduceMotionEnabled?.().then((r) => { rolig = r; });
AccessibilityInfo.addEventListener?.('reduceMotionChanged', (r) => { rolig = r; });

/** Så lenge en avkrysset rad står helt stille: animasjonen ferdig og litt til */
export const PAUSE = 1400;
/** Så lenge det går før en rad som skal ut, er borte: pausen og glidningen ned */
export const UT_TID = PAUSE + 450;

/** Neste oppsett glir på plass i stedet for å hoppe. Kalles rett før endringen. */
export function mykt() {
  if (rolig) return;
  LayoutAnimation.configureNext({
    duration: 600,
    create: { type: 'easeInEaseOut', property: 'opacity' },
    update: { type: 'easeInEaseOut' },
    delete: { type: 'easeOut', property: 'opacity', duration: 180 },
  });
}

/** Glir mykt når `nokkel` (hvilke rader som vises) endrer seg, uansett hvor endringen kom fra */
export function useMyktVed(nokkel: string) {
  const forrige = useRef(nokkel);
  if (forrige.current !== nokkel) { forrige.current = nokkel; mykt(); }
}

// MARK: Glimtet der fingeren er

type Glimt = { nr: number; x: number; y: number };
let nr = 0;
let lyttere: ((g: Glimt) => void)[] = [];

/** Noe er gjort: haptikk, og et glimt der han trykket */
export function feir(e?: GestureResponderEvent) {
  Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium).catch(() => {});
  setTimeout(() => { Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success).catch(() => {}); }, 120);
  const t = e?.nativeEvent;
  if (rolig || !t || typeof t.pageX !== 'number') return;
  const g = { nr: ++nr, x: t.pageX, y: t.pageY };
  lyttere.forEach((l) => l(g));
}

const FARGER = ['#FFD23F', '#34C759', '#FF5E5B', '#5DA9FF', '#FF8FD0', '#3BCEAC'];

/** Ligger øverst i appen og tegner glimtene. Tar aldri imot trykk. */
export function Feirlag() {
  const [glimt, sett] = useState<Glimt[]>([]), lag = useRef<any>(null), null0 = useRef({ x: 0, y: 0 });
  const maal = () => lag.current?.measure?.((_x: number, _y: number, _b: number, _h: number, x: number, y: number) => { if (typeof x === 'number') null0.current = { x, y }; });
  useEffect(() => {
    const l = (g: Glimt) => { maal(); sett((a) => [...a.slice(-4), g]); };
    lyttere.push(l);
    return () => { lyttere = lyttere.filter((x) => x !== l); };
  }, []);
  return (
    <View ref={lag} collapsable={false} pointerEvents="none" style={[StyleSheet.absoluteFill, st.lag]} onLayout={maal} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      {glimt.map((g) => <Smell key={g.nr} x={g.x - null0.current.x} y={g.y - null0.current.y} ferdig={() => sett((a) => a.filter((q) => q.nr !== g.nr))} />)}
    </View>
  );
}

function Smell({ x, y, ferdig }: { x: number; y: number; ferdig: () => void }) {
  const a = useRef(new Animated.Value(0)).current, hake = useRef(new Animated.Value(0)).current;
  const biter = useMemo(() => Array.from({ length: 16 }, (_, i) => {
    const v = (i / 16) * 2 * Math.PI + Math.random() * 0.35, lengde = 55 + Math.random() * 55;
    return { x: Math.cos(v) * lengde, y: Math.sin(v) * lengde, str: 7 + Math.random() * 8, farge: FARGER[i % FARGER.length], rund: i % 2 === 0, snurr: (Math.random() - 0.5) * 720 };
  }), []);
  useEffect(() => {
    Animated.timing(a, { toValue: 1, duration: 850, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start(ferdig);
    Animated.spring(hake, { toValue: 1, friction: 4, tension: 110, useNativeDriver: true }).start();
  }, []);
  const ved = (inn: number[], ut: number[]) => a.interpolate({ inputRange: inn, outputRange: ut });
  return (
    <View style={{ position: 'absolute', left: x, top: y, width: 0, height: 0 }}>
      {/* Lysglimtet */}
      <Animated.View style={[st.midt, { width: 90, height: 90, left: -45, top: -45, borderRadius: 45, backgroundColor: '#FFF6C2', opacity: ved([0, 0.12, 0.45, 1], [0, 0.75, 0, 0]), transform: [{ scale: ved([0, 0.45, 1], [0.2, 1.6, 1.6]) }] }]} />
      {/* To ringer */}
      <Animated.View style={[st.midt, st.ring, { borderColor: '#34C759', opacity: ved([0, 0.1, 0.7, 1], [0, 1, 0, 0]), transform: [{ scale: ved([0, 0.7, 1], [0.2, 1.7, 1.8]) }] }]} />
      <Animated.View style={[st.midt, st.ring, { borderColor: '#FFD23F', opacity: ved([0, 0.2, 0.35, 0.9, 1], [0, 0, 1, 0, 0]), transform: [{ scale: ved([0, 0.2, 1], [0.2, 0.2, 1.4]) }] }]} />
      {biter.map((b, i) => (
        <Animated.View key={i} style={{
          position: 'absolute', left: -b.str / 2, top: -b.str / 2, width: b.str, height: b.rund ? b.str : b.str * 0.5, borderRadius: b.rund ? b.str : 2, backgroundColor: b.farge,
          opacity: ved([0, 0.05, 0.6, 1], [0, 1, 1, 0]),
          transform: [{ translateX: ved([0, 1], [0, b.x]) }, { translateY: ved([0, 0.5, 1], [0, b.y * 0.85, b.y + 34]) }, { rotate: a.interpolate({ inputRange: [0, 1], outputRange: ['0deg', `${b.snurr}deg`] }) }, { scale: ved([0, 0.2, 1], [0.4, 1.2, 0.5]) }],
        }} />
      ))}
      {/* Haken spinner inn, står et øyeblikk og stiger */}
      <Animated.View style={[st.midt, { width: 52, height: 52, left: -26, top: -26, alignItems: 'center', justifyContent: 'center', opacity: ved([0, 0.6, 1], [1, 1, 0]), transform: [{ translateY: ved([0, 0.5, 1], [0, -10, -46]) }] }]}>
        <Animated.View style={{ width: 46, height: 46, borderRadius: 23, backgroundColor: '#34C759', alignItems: 'center', justifyContent: 'center', transform: [{ scale: hake }, { rotate: hake.interpolate({ inputRange: [0, 1], outputRange: ['-200deg', '0deg'] }) }] }}>
          <Ikon navn="checkmark" str={26} farge="#fff" />
        </Animated.View>
      </Animated.View>
    </View>
  );
}

// MARK: Haken i raden

/** Rundt symbolet i en rad: spretter og spinner en runde når den blir krysset av, og et lite nikk når krysset tas bort */
export function Hake({ paa, children, stil }: { paa: boolean; children: ReactNode; stil?: StyleProp<ViewStyle> }) {
  const stille = useRolig(), v = useRef(new Animated.Value(1)).current, s = useRef(new Animated.Value(0)).current, forrige = useRef(paa);
  useEffect(() => {
    if (forrige.current === paa) return;
    forrige.current = paa;
    if (stille) return;
    v.setValue(paa ? 0.4 : 0.8); s.setValue(paa ? 0 : 1);
    const a = Animated.parallel([
      Animated.spring(v, { toValue: 1, friction: 3, tension: 140, useNativeDriver: true }),
      Animated.timing(s, { toValue: 1, duration: 520, easing: Easing.out(Easing.back(1.4)), useNativeDriver: true }),
    ]);
    a.start();
    return () => { a.stop(); v.setValue(1); s.setValue(1); };
  }, [paa, stille]);
  return <Animated.View style={[stil, { transform: [{ scale: v }, { rotate: s.interpolate({ inputRange: [0, 1], outputRange: ['0deg', '360deg'] }) }] }]}>{children}</Animated.View>;
}

// MARK: Raden ut og inn

/** For rader som skal bort: står stille i pausen, og glir så ned og ut */
export function GlidUt({ ut, children, stil }: { ut: boolean; children: ReactNode; stil?: StyleProp<ViewStyle> }) {
  const stille = useRolig(), a = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (!ut || stille) { a.setValue(0); return; }
    const u = Animated.sequence([Animated.delay(PAUSE), Animated.timing(a, { toValue: 1, duration: UT_TID - PAUSE, easing: Easing.inOut(Easing.quad), useNativeDriver: true })]);
    u.start();
    return () => u.stop();
  }, [ut, stille]);
  return <Animated.View style={[stil, { opacity: a.interpolate({ inputRange: [0, 0.5, 1], outputRange: [1, 0.8, 0] }), transform: [{ translateY: a.interpolate({ inputRange: [0, 1], outputRange: [0, 70] }) }] }]}>{children}</Animated.View>;
}

/** Toner inn: en ny rad (`ny` ved første tegning), eller en som får plass først nå (`synlig`) */
export function Ton({ ny, synlig = true, children, stil }: { ny?: boolean; synlig?: boolean; children: ReactNode; stil?: StyleProp<ViewStyle> }) {
  const a = useRef(new Animated.Value(ny && !rolig ? 0 : 1)).current, var_ = useRef(ny ? false : synlig), fodt = useRef(Date.now());
  useEffect(() => {
    const foer = var_.current;
    var_.current = synlig;
    // Ikke når lista måles første gang: bare det som kommer til etterpå
    if (!synlig || foer || rolig || (!ny && Date.now() - fodt.current < 700)) { a.setValue(1); return; }
    a.setValue(0);
    const u = Animated.timing(a, { toValue: 1, duration: 450, delay: 100, easing: Easing.out(Easing.back(1.4)), useNativeDriver: true });
    u.start();
    return () => { u.stop(); a.setValue(1); };
  }, [synlig]);
  return <Animated.View style={[stil, { opacity: a.interpolate({ inputRange: [0, 1], outputRange: [0, 1], extrapolate: 'clamp' }), transform: [{ translateX: a.interpolate({ inputRange: [0, 1], outputRange: [-36, 0] }) }] }]}>{children}</Animated.View>;
}

/** Hvilke id-er som har kommet til etter at lista ble tegnet første gang */
export function useNye() {
  const sett = useRef<Set<string> | null>(null), nye = useRef(new Set<string>());
  return (ider: string[]) => {
    if (sett.current) { for (const id of ider) if (!sett.current.has(id)) { nye.current.add(id); sett.current.add(id); } } else if (ider.length) sett.current = new Set(ider);
    return (id: string) => nye.current.has(id);
  };
}

/** Det som er krysset av: står igjen i pausen med haken (`paa`), glir ned (GlidUt) og er så borte. Så lenge noe står,
 *  flytter ingen rad seg, heller ikke når det kommer nye data. `ider` er det kilden har nå, så det kommer
 *  tilbake hvis han angrer. Raden blir stående ut animasjonen selv om kilden alt har tatt den bort. */
export function useUt(ider?: string[]) {
  const [paa, settPaa] = useState<string[]>([]), [borte, settBorte] = useState<string[]>([]);
  const ur = useRef<Record<string, ReturnType<typeof setTimeout>>>({}), forsvant = useRef(new Set<string>()), naa = useRef(ider), forrige = useRef<Record<string, { id: string }[]>>({});
  naa.current = ider;
  const tilbake = (id: string) => { clearTimeout(ur.current[id]); delete ur.current[id]; forsvant.current.delete(id); mykt(); settPaa((a) => a.filter((x) => x !== id)); settBorte((a) => a.filter((x) => x !== id)); };
  const nokkel = ider?.join('|');
  useEffect(() => {
    if (!ider) return;
    // Borte fra kilden og så tilbake mens den står: han har angret
    for (const id of Object.keys(ur.current)) { if (!ider.includes(id)) forsvant.current.add(id); else if (forsvant.current.has(id)) tilbake(id); }
    settBorte((b) => { const n = b.filter((x) => ider.includes(x)); return n.length === b.length ? b : n; });
  }, [nokkel]);
  useEffect(() => () => { Object.values(ur.current).forEach(clearTimeout); }, []);
  const ta = (id: string) => {
    if (ur.current[id]) return false;
    settPaa((a) => [...a, id]);
    ur.current[id] = setTimeout(() => {
      delete ur.current[id];
      mykt();
      settPaa((a) => a.filter((x) => x !== id));
      if (!naa.current || naa.current.includes(id)) settBorte((a) => [...a, id]);
      forsvant.current.delete(id);
    }, UT_TID);
    return true;
  };
  /** Lista som skal tegnes. `liste` skiller to lister i samme flis. */
  const vis = <X extends { id: string }>(a: X[], liste = 'a'): X[] => {
    const foer = (forrige.current[liste] ?? []) as X[], na = new Map(a.map((x) => [x.id, x]));
    const ut = (paa.length && foer.length ? foer.map((x) => na.get(x.id) ?? x) : a).filter((x) => !borte.includes(x.id));
    forrige.current[liste] = ut;
    return ut;
  };
  return { paa, ta, tilbake, vis, erPaa: (id: string) => paa.includes(id) };
}

/** Lister der avkryssede blir stående i lista: `ordne` gir rekkefølgen (avkryssede nederst). Den som nettopp ble krysset av
 *  (her eller av den andre) holder hele lista stille i `tid`, og så glir den ned. `tid` er UT_TID når raden skal ut av lista. */
export function useStaa<X extends { id: string }>(alle: X[], ferdig: (x: X) => boolean, ordne: (a: X[]) => X[], tid: number = PAUSE) {
  const [, tegn] = useState(0);
  const ur = useRef(new Map<string, ReturnType<typeof setTimeout>>()), var_ = useRef(new Map<string, boolean>()), forrige = useRef<X[]>([]);
  useEffect(() => () => { ur.current.forEach(clearTimeout); }, []);
  const vistFoer = new Set(forrige.current.map((x) => x.id));
  for (const x of alle) {
    const d = ferdig(x);
    if (d && var_.current.get(x.id) === false && vistFoer.has(x.id)) ur.current.set(x.id, setTimeout(() => { ur.current.delete(x.id); mykt(); tegn((n) => n + 1); }, tid));
    else if (!d && ur.current.has(x.id)) { clearTimeout(ur.current.get(x.id)); ur.current.delete(x.id); }
    var_.current.set(x.id, d);
  }
  const na = new Map(alle.map((x) => [x.id, x]));
  const vis = ur.current.size ? forrige.current.map((x) => na.get(x.id) ?? x) : ordne(alle);
  forrige.current = vis;
  return { vis, holdt: (id: string) => ur.current.has(id) };
}

/** Knapper der selve kallet venter til pausen er over, så ingenting flytter seg før det. Går også om flisa lukkes imens.
 *  `etter`: så lenge raden holdes borte etterpå, der det tar litt før kilden svarer. */
export function useSenere() {
  const [venter, sett] = useState<string[]>([]), tatt = useRef(new Set<string>());
  const ta = (id: string, gjor: () => void, tid: number = UT_TID, etter = 0) => {
    if (tatt.current.has(id)) return false;
    tatt.current.add(id); sett((a) => [...a, id]);
    const slipp = () => { tatt.current.delete(id); mykt(); sett((a) => a.filter((x) => x !== id)); };
    setTimeout(() => { mykt(); gjor(); if (etter) setTimeout(slipp, etter); else slipp(); }, tid);
    return true;
  };
  return { ta, venter: (id: string) => venter.includes(id) };
}

const st = StyleSheet.create({
  lag: { zIndex: 100 },
  midt: { position: 'absolute' },
  ring: { width: 76, height: 76, left: -38, top: -38, borderRadius: 38, borderWidth: 5 },
});
