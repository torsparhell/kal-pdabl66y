import * as Haptics from 'expo-haptics';
import { Component, createContext, type ReactNode, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, Modal, PanResponder, Platform, Pressable, ScrollView, StyleSheet, Switch, Text, type TextProps, TextInput, useColorScheme, useWindowDimensions, View, type ViewStyle } from 'react-native';
import { useRolig } from '../bevegelse';
import { les, si } from '../bro';
import { Ikon } from '../felles';
import { angre, bobleB, meldBobleramme, skjulBoble, viktigB } from './butikk';
import { useTastatur } from './tastatur';
import { kl } from './tid';

// Byggeklossene i menyene. Arkene er Apples: grupperte lister, systemskrift og systemets egen arkvisning.

const NETT = Platform.OS === 'web';
export function useFarger() {
  const m = useColorScheme() === 'dark';
  return m ? { mork: true, bak: '#1C1C1E', rad: '#2C2C2E', tekst: '#fff', svak: '#98989F', strek: '#3D3D41', bla: '#4193FF', fyll: '#3A3A3E', valgt: '#636368' }
    : { mork: false, bak: '#F2F2F7', rad: '#fff', tekst: '#000', svak: '#6C6C70', strek: '#D8D8DC', bla: '#0066D6', fyll: '#E7E7EC', valgt: '#fff' };
}
export function Tk({ s = 17, svak, fet, style, ...p }: TextProps & { s?: number; svak?: boolean; fet?: boolean }) { const f = useFarger(); return <Text {...p} style={[{ fontSize: s, color: svak ? f.svak : f.tekst, fontWeight: fet ? '600' : '400' }, style]} />; }
export const tikk = () => { Haptics.selectionAsync().catch(() => {}); };

/** En feil i én flis eller side skal ikke ta med seg resten */
export class Vern extends Component<{ children: ReactNode; ved: ReactNode; navn: string }, { feil: boolean }> {
  state = { feil: false };
  static getDerivedStateFromError() { return { feil: true }; }
  componentDidCatch(e: Error) { si({ type: 'feil', tekst: `${this.props.navn}: ${e.message}\n${e.stack ?? ''}` }); }
  render() { return this.state.feil ? this.props.ved : this.props.children; }
}

// ---------- Arket, med sider inni ----------
type Side = { tittel: string; el: ReactNode; fast?: boolean };
type Nav = { aapne: (tittel: string, el: ReactNode, fast?: boolean) => void; tilbake: () => void; lukk: () => void; bredde: number; rull: (paa: boolean) => void };
const NavCtx = createContext<Nav>({ aapne: () => {}, tilbake: () => {}, lukk: () => {}, bredde: 700, rull: () => {} });
export const useNav = () => useContext(NavCtx);

/** `fast`: siden ordner rullingen selv */
export function Ark({ tittel, lukk, children, fast, venstre }: { /** Øverst til venstre på forsiden */ venstre?: ReactNode; tittel: string; lukk: () => void; children: ReactNode; fast?: boolean }) {
  const f = useFarger(), rolig = useRolig(), { width, height } = useWindowDimensions();
  const [sider, settSider] = useState<Side[]>([]), [bredde, settBredde] = useState(0), [hoyde, settHoyde] = useState(0), tast = useTastatur(), [rull, settRull] = useState(true);
  const x = useRef(new Animated.Value(0)).current;
  const gli = (fra: number) => { if (rolig) return; x.setValue(fra); Animated.timing(x, { toValue: 0, duration: 260, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start(); };
  const nav: Nav = {
    aapne: (t, el, s) => { settSider((l) => [...l, { tittel: t, el, fast: s }]); gli(bredde * 0.4); },
    tilbake: () => { settSider((l) => l.slice(0, -1)); gli(-bredde * 0.25); }, lukk, bredde, rull: settRull,
  };
  const topp = sider[sider.length - 1], forrige = sider.length > 1 ? sider[sider.length - 2].tittel : tittel;
  // I nettleserprøven og på Android finnes ikke systemets arkvisning. Der er arket vårt eget: trykk utenfor eller tilbake lukker det.
  const kant = Platform.OS === 'android' ? (les() as { kant?: { topp?: number } }).kant?.topp ?? 24 : 0;
  const prov: ViewStyle | null = NETT || Platform.OS === 'android' ? { width: Math.min(704, width), height: height - kant - (width > 720 ? 40 : 10), flex: undefined, alignSelf: 'center', marginTop: 'auto', borderTopLeftRadius: 36, borderTopRightRadius: 36, overflow: 'hidden' } : null;
  return (
    <Modal visible animationType={rolig ? 'none' : 'slide'} transparent={!!prov} presentationStyle={prov ? undefined : 'pageSheet'} onRequestClose={() => (topp ? nav.tilbake() : lukk())} statusBarTranslucent navigationBarTranslucent supportedOrientations={['portrait', 'landscape']}>
      {prov ? <Pressable style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(0,0,0,.4)' }]} onPress={lukk} accessibilityLabel="Lukk arket" /> : null}
      <View style={[{ flex: 1, backgroundColor: f.bak }, prov]} onLayout={(e) => { settBredde(e.nativeEvent.layout.width); settHoyde(e.nativeEvent.layout.height); }}>
        <View style={st.topp}>
          {topp ? (
            <Pressable onPress={nav.tilbake} accessibilityRole="button" accessibilityLabel={`Tilbake til ${forrige}`} style={[st.side, { flexDirection: 'row', gap: 4, alignItems: 'center', justifyContent: 'flex-start' }]}><Ikon navn="chevron.left" str={19} farge={f.bla} /><Text style={{ color: f.bla, fontSize: 17, flexShrink: 1 }}>{forrige}</Text></Pressable>
          ) : <View style={st.side}>{venstre}</View>}
          <Text accessibilityRole="header" style={[st.tittel, { color: f.tekst }]}>{topp?.tittel ?? tittel}</Text>
          <Pressable onPress={lukk} accessibilityRole="button" style={[st.side, { alignItems: 'flex-end' }]}><Text style={{ color: f.bla, fontSize: 17, fontWeight: '600' }}>Ferdig</Text></Pressable>
        </View>
        <NavCtx.Provider value={nav}>
          <Animated.View style={{ flex: 1, transform: [{ translateX: x }] }}>
            {/* Forsiden lever videre under, så rullingen og søket står der han slapp dem */}
            <View style={[{ flex: 1 }, topp && { display: 'none' }]}>{fast ? children : <Rull paa={rull}>{children}</Rull>}</View>
            {sider.map((s, i) => <View key={i} style={[StyleSheet.absoluteFill, i !== sider.length - 1 && { display: 'none' }]}>{s.fast ? s.el : <Rull paa={rull}>{s.el}</Rull>}</View>)}
          </Animated.View>
        </NavCtx.Provider>
        {/* Angre skal kunne trykkes også mens han søker. På iPaden står arket midt på skjermen. */}
        <Bobla bunn={22 + (tast === null ? 0 : Math.max(0, height - tast - (width > 700 && hoyde < height ? (height - hoyde) / 2 : 0)))} />
      </View>
    </Modal>
  );
}
export function Rull({ children, paa = true }: { children: ReactNode; paa?: boolean }) {
  return <ScrollView scrollEnabled={paa} contentContainerStyle={{ padding: 16, paddingBottom: 90, gap: 24 }} keyboardShouldPersistTaps="handled" automaticallyAdjustKeyboardInsets>{children}</ScrollView>;
}

/** Angre-bobla, som i Mail. Den samme på veggen, i flisene og i arkene. Den viktige er større og ligger øverst. */
export function Bobla({ bunn = 22, vegg = false }: { bunn?: number; vegg?: boolean }) {
  const l = [viktigB.bruk(), bobleB.bruk()].filter((b) => !!b), y = useRef(0), mal = useRef<Record<number, { x: number; y: number; b: number; h: number }>>({}), nrene = l.map((b) => b.nr).join();
  const meld = () => meldBobleramme(vegg, l.flatMap((b) => { const m = mal.current[b.nr]; return m ? [{ ...m, y: m.y + y.current }] : []; }));
  useEffect(() => { meld(); return () => meldBobleramme(vegg, []); }, [nrene, vegg]);
  if (!l.length) return null;
  return (
    <View pointerEvents="box-none" onLayout={(e) => { y.current = e.nativeEvent.layout.y; meld(); }} style={{ position: 'absolute', left: 0, right: 0, bottom: bunn, alignItems: 'center', gap: 10, zIndex: 60 }}>
      {l.map((b) => (
        <View key={b.nr} onLayout={(e) => { const m = e.nativeEvent.layout; mal.current = { ...mal.current, [b.nr]: { x: m.x, y: m.y, b: m.width, h: m.height } }; meld(); }} style={[st.boble, b.viktig && { minHeight: 72, borderRadius: 36, paddingLeft: 26, paddingRight: 14, gap: 20 }]} accessibilityLiveRegion={b.viktig ? 'assertive' : 'polite'}>
          <Text style={{ color: '#fff', fontSize: b.viktig ? 22 : 17, fontWeight: b.viktig ? '700' : '400', flexShrink: 1 }}>{b.tekst}</Text>
          {b.angre ? <Pressable onPress={() => { if (b.knapp) { skjulBoble(b.nr); b.angre?.(); } else angre(b.nr); }} accessibilityRole="button" style={({ pressed }) => [st.angre, b.viktig && { minHeight: 52, borderRadius: 26, paddingHorizontal: 20, backgroundColor: '#fff' }, pressed && { opacity: 0.6 }]}><Ikon navn={b.knapp ? 'arrow.clockwise' : 'arrow.uturn.backward'} str={b.viktig ? 19 : 16} farge={b.viktig ? '#1C1C1E' : '#fff'} /><Text style={{ color: b.viktig ? '#1C1C1E' : '#fff', fontSize: b.viktig ? 19 : 17, fontWeight: '600' }}>{b.knapp ?? 'Angre'}</Text></Pressable> : <View style={{ width: 10 }} />}
        </View>
      ))}
    </View>
  );
}

// ---------- Lister ----------
export function Gruppe({ navn, fot, children, luft }: { navn?: string; fot?: string; children: ReactNode; luft?: boolean }) {
  const f = useFarger(), barn = (Array.isArray(children) ? children.flat(3) : [children]).filter(Boolean);
  if (!barn.length) return null;
  return (
    <View style={{ gap: 7 }}>
      {navn ? <Tk s={15} fet svak style={{ paddingHorizontal: 16 }}>{navn}</Tk> : null}
      <View style={[{ backgroundColor: f.rad, borderRadius: 24, borderCurve: 'continuous', overflow: 'hidden' }, luft && { padding: 14, gap: 12 }]}>
        {luft ? children : barn.map((b, i) => <View key={(b as { key?: string }).key ?? i} style={i ? { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: f.strek } : null}>{b as ReactNode}</View>)}
      </View>
      {fot ? <Tk s={14} svak style={{ paddingHorizontal: 16 }}>{fot}</Tk> : null}
    </View>
  );
}
export function Merke({ ikon, farge = '#636366', str = 32 }: { ikon: string; farge?: string; str?: number }) {
  return <View style={{ width: str, height: str, borderRadius: str * 0.28, borderCurve: 'continuous', backgroundColor: farge, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={ikon} str={str * 0.56} /></View>;
}
export function Rad({ ikon, farge, navn, under, verdi, trykk, hoyre, pil, dempet }: { ikon?: string; farge?: string; navn: string; under?: string; verdi?: string; trykk?: () => void; hoyre?: ReactNode; pil?: boolean; dempet?: boolean }) {
  const f = useFarger();
  const inni = (
    <>
      {ikon ? <Merke ikon={ikon} farge={farge} /> : null}
      <View style={{ flex: 1, paddingVertical: 8 }}><Tk style={dempet && { color: f.svak }}>{navn}</Tk>{under ? <Tk s={15} svak>{under}</Tk> : null}</View>
      {verdi ? <Tk svak style={{ maxWidth: '45%', textAlign: 'right' }}>{verdi}</Tk> : null}
      {pil ? <Ikon navn="chevron.right" str={14} farge={f.svak} /> : null}
    </>
  );
  return <View style={st.rad}>{trykk ? <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={[navn, verdi].filter(Boolean).join(', ')} style={({ pressed }) => [st.radInni, pressed && { opacity: 0.5 }]}>{inni}</Pressable> : <View style={st.radInni}>{inni}</View>}{trykk && hoyre ? <Pressable onPress={trykk} accessible={false} style={({ pressed }) => [st.radHoyre, pressed && { opacity: 0.5 }]}>{hoyre}</Pressable> : hoyre}</View>;
}
export function Lenke({ tekst, ikon, trykk }: { tekst: string; ikon?: string; trykk: () => void }) {
  const f = useFarger();
  return <Pressable onPress={trykk} accessibilityRole="button" style={({ pressed }) => [st.rad, pressed && { opacity: 0.5 }]}>{ikon ? <Ikon navn={ikon} str={19} farge={f.bla} /> : null}<Text style={{ color: f.bla, fontSize: 17, flex: 1 }}>{tekst}</Text></Pressable>;
}
export function Bryterrad({ navn, under, paa, sett, ikon, farge }: { navn: string; under?: string; paa: boolean; sett: (v: boolean) => void; ikon?: string; farge?: string }) {
  return <View style={st.rad}>{ikon ? <Merke ikon={ikon} farge={farge} /> : null}<View style={{ flex: 1, paddingVertical: 8 }}><Tk>{navn}</Tk>{under ? <Tk s={15} svak>{under}</Tk> : null}</View><Switch value={paa} onValueChange={(v) => { tikk(); sett(v); }} accessibilityLabel={navn} trackColor={{ true: '#34A853' }} {...(NETT ? ({ thumbColor: '#fff', activeThumbColor: '#fff' } as object) : {})} /></View>;
}
/** Apples segmentvelger. Bare når alle får plass på én linje; ellers brikker. */
export function Segment({ mulige, valgt, sett, stil }: { mulige: { v: string; navn: string; ikon?: string }[]; valgt: string; sett: (v: string) => void; stil?: ViewStyle }) {
  const f = useFarger();
  return (
    <View accessibilityRole="tablist" style={[{ flexDirection: 'row', backgroundColor: f.fyll, borderRadius: 14, padding: 3 }, stil]}>
      {mulige.map((m) => (
        <Pressable key={m.v} accessibilityRole="tab" accessibilityLabel={m.navn} accessibilityState={{ selected: valgt === m.v }} onPress={() => { tikk(); sett(m.v); }} hitSlop={{ top: 4, bottom: 4 }}
          style={[{ flexGrow: 1, flexShrink: 1, flexBasis: 'auto', minHeight: 38, borderRadius: 11, flexDirection: 'row', gap: 6, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 10 }, valgt === m.v && { backgroundColor: f.valgt }]}>
          {m.ikon ? <Ikon navn={m.ikon} str={15} farge={f.tekst} /> : null}<Tk s={15} fet={valgt === m.v} style={{ textAlign: 'center' }}>{m.navn}</Tk>
        </Pressable>
      ))}
    </View>
  );
}
export function Brikke({ navn, valgt, trykk, ikon, farge, antall }: { navn: string; valgt?: boolean; trykk: () => void; ikon?: string; farge?: string; antall?: number }) {
  const f = useFarger();
  return (
    <Pressable onPress={() => { tikk(); trykk(); }} accessibilityRole="button" accessibilityState={{ selected: !!valgt }} hitSlop={3}
      style={({ pressed }) => [{ minHeight: 40, borderRadius: 20, paddingHorizontal: 14, flexDirection: 'row', alignItems: 'center', gap: 6, backgroundColor: valgt ? farge ?? f.bla : f.fyll }, pressed && { opacity: 0.6 }]}>
      {ikon ? <Ikon navn={ikon} str={16} farge={valgt ? '#fff' : f.tekst} /> : null}
      <Text style={{ fontSize: 16, fontWeight: valgt ? '600' : '400', color: valgt ? '#fff' : f.tekst }}>{navn}</Text>
      {antall != null ? <Text style={{ fontSize: 14, color: valgt ? 'rgba(255,255,255,.8)' : f.svak }}>{antall}</Text> : null}
    </Pressable>
  );
}
export function Brikker({ children }: { children: ReactNode }) { return <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>{children}</View>; }

export function Stepper({ verdi, sett, min, maks, steg = 1, vis }: { verdi: number; sett: (v: number) => void; min: number; maks: number; steg?: number; vis?: (v: number) => string }) {
  const f = useFarger(), siste = useRef(verdi), ur = useRef<ReturnType<typeof setInterval>>(undefined);
  siste.current = verdi;
  const g = (d: number) => { const v = Math.min(maks, Math.max(min, Math.round((siste.current + d) * 100) / 100)); if (v !== siste.current) { tikk(); siste.current = v; sett(v); } };
  const gj = useRef(g); gj.current = g;
  useEffect(() => () => clearInterval(ur.current), []);
  // Hold inne for å gå fort
  const knapp = (d: number, ikon: string, tekst: string) => <Pressable accessibilityRole="button" accessibilityLabel={tekst} onPress={() => g(d)} onLongPress={() => { ur.current = setInterval(() => gj.current(d), 110); }} onPressOut={() => clearInterval(ur.current)} delayLongPress={350} hitSlop={{ top: 4, bottom: 4 }} style={({ pressed }) => [{ width: 48, height: 40, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Ikon navn={ikon} str={16} farge={f.tekst} /></Pressable>;
  return <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10 }}><Tk svak style={{ fontVariant: ['tabular-nums'] }}>{vis ? vis(verdi) : String(verdi)}</Tk><View style={{ flexDirection: 'row', backgroundColor: f.fyll, borderRadius: 12 }}>{knapp(-steg, 'minus', 'Mindre')}<View style={{ width: 1, marginVertical: 9, backgroundColor: f.strek }} />{knapp(steg, 'plus', 'Mer')}</View></View>;
}
export function Skyver({ verdi, sett, min = 0, maks = 100, steg = 5, navn }: { verdi: number; sett: (v: number) => void; min?: number; maks?: number; steg?: number; navn: string }) {
  const f = useFarger(), nav = useNav(), b = useRef(1), fra = useRef(0), [naa, settNaa] = useState<number | null>(null), n = useRef({ sett, verdi, nav }), siste = useRef(verdi);
  n.current = { sett, verdi, nav };
  const pan = useMemo(() => {
    const til = (x: number) => { const v = Math.min(maks, Math.max(min, Math.round((min + (x / b.current) * (maks - min)) / steg) * steg)); if (v !== siste.current) { siste.current = v; tikk(); } settNaa(v); };
    const slutt = () => { n.current.nav.rull(true); settNaa(null); n.current.sett(siste.current); };
    return PanResponder.create({ onStartShouldSetPanResponder: () => true, onMoveShouldSetPanResponder: () => true, onPanResponderTerminationRequest: () => false, onPanResponderGrant: (e) => { n.current.nav.rull(false); siste.current = n.current.verdi; fra.current = e.nativeEvent.locationX; til(fra.current); }, onPanResponderMove: (_, g) => til(fra.current + g.dx), onPanResponderRelease: slutt, onPanResponderTerminate: slutt });
  }, [min, maks, steg]);
  const v = naa ?? verdi, k = ((v - min) / (maks - min)) * 100;
  return (
    <View {...pan.panHandlers} onLayout={(e) => { b.current = e.nativeEvent.layout.width; }} style={{ flex: 1, height: 44, justifyContent: 'center' }} accessibilityRole="adjustable" accessibilityLabel={navn} accessibilityValue={{ min, max: maks, now: v }}
      accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]} onAccessibilityAction={(e) => sett(Math.min(maks, Math.max(min, verdi + (e.nativeEvent.actionName === 'increment' ? steg : -steg))))}>
      <View pointerEvents="none" style={{ height: 6, borderRadius: 3, backgroundColor: f.fyll }}><View style={{ width: `${k}%`, height: 6, borderRadius: 3, backgroundColor: f.bla }} /></View>
      <View pointerEvents="none" style={{ position: 'absolute', left: `${k}%`, marginLeft: -14, width: 28, height: 28, borderRadius: 14, backgroundColor: '#fff', shadowColor: '#000', shadowOpacity: 0.25, shadowRadius: 4, shadowOffset: { width: 0, height: 2 } }} />
    </View>
  );
}
/** Lagres mens han skriver, og med en gang arket lukkes */
export function Tekstfelt({ navn, verdi, sett, hint, flere, fast, uten }: { navn: string; verdi: string; sett: (v: string) => void; hint?: string; flere?: boolean; fast?: boolean; /** Ingen etikett foran feltet */ uten?: boolean }) {
  const f = useFarger(), venter = useRef<string | null>(null), ur = useRef<ReturnType<typeof setTimeout>>(undefined), s = useRef(sett);
  s.current = sett;
  const skyll = () => { clearTimeout(ur.current); if (venter.current !== null) { s.current(venter.current); venter.current = null; } };
  useEffect(() => skyll, []);
  return (
    <View style={[st.rad, flere && { alignItems: 'flex-start' }]}>
      {uten ? null : <Tk style={[{ minWidth: 90 }, flere && { paddingTop: 12 }]}>{navn}</Tk>}
      <TextInput defaultValue={verdi} placeholder={hint} placeholderTextColor={f.svak} multiline={flere} autoCapitalize={fast ? 'none' : 'sentences'} autoCorrect={!fast} onBlur={skyll} accessibilityLabel={navn}
        onChangeText={(v) => { venter.current = v; clearTimeout(ur.current); ur.current = setTimeout(skyll, 500); }} style={[{ flex: 1, minWidth: 0, minHeight: 44, fontSize: 17, color: f.tekst }, flere && { minHeight: 110, paddingTop: 12 }]} />
    </View>
  );
}
export function Sokefelt({ verdi, sett, hint = 'Søk', fokus, vedFokus }: { fokus?: boolean; /** Tastaturet er oppe for dette feltet */ vedFokus?: (paa: boolean) => void; verdi: string; sett: (v: string) => void; hint?: string }) {
  const f = useFarger();
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, backgroundColor: f.fyll, borderRadius: 14, paddingLeft: 12, minHeight: 44 }}>
      <Ikon navn="magnifyingglass" str={17} farge={f.svak} />
      <TextInput value={verdi} onChangeText={sett} placeholder={hint} placeholderTextColor={f.svak} autoCorrect={false} returnKeyType="search" autoFocus={fokus} onFocus={() => vedFokus?.(true)} onBlur={() => vedFokus?.(false)} accessibilityLabel={hint} style={{ flex: 1, minWidth: 0, minHeight: 44, fontSize: 17, color: f.tekst }} />
      {verdi ? <Pressable onPress={() => sett('')} accessibilityRole="button" accessibilityLabel="Tøm søket" style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="xmark.circle.fill" str={18} farge={f.svak} /></Pressable> : null}
    </View>
  );
}
export const FLISFARGER = ['#5E3AA8', '#1F7A4D', '#8A6A00', '#A8432A', '#1C4E80', '#8E2F63', '#0F6E6E', '#3A3A3C', '#2F6FA8', '#4A6B24', '#7A2B5C', '#5E5040'];
export function Fargevalg({ valgt, sett, tom }: { valgt?: string; sett: (v: string | null) => void; tom?: string }) {
  const f = useFarger();
  return (
    <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12, alignItems: 'center' }}>
      {tom ? <Brikke navn={tom} valgt={!valgt} trykk={() => sett(null)} /> : null}
      {FLISFARGER.map((c, i) => <Pressable key={c} accessibilityRole="button" accessibilityLabel={`Farge ${i + 1}`} accessibilityState={{ selected: valgt === c }} onPress={() => { tikk(); sett(c); }} style={{ width: 44, height: 44, borderRadius: 22, backgroundColor: c, alignItems: 'center', justifyContent: 'center', borderWidth: valgt === c ? 3 : 0, borderColor: f.tekst }}>{valgt === c ? <Ikon navn="checkmark" str={18} /> : null}</Pressable>)}
    </View>
  );
}
export const klokkeslett = (n: number) => kl(new Date(2026, 0, 1, Math.floor(n), Math.round((n % 1) * 60)).getTime());
export function KlRad({ navn, verdi, sett }: { navn: string; verdi: number; sett: (v: number) => void }) {
  return <View style={st.rad}><Tk style={{ flex: 1 }}>{navn}</Tk><Stepper verdi={verdi} min={-0.5} maks={24} steg={0.5} vis={(v) => klokkeslett((v + 24) % 24)} sett={(v) => sett((v + 24) % 24)} /></View>;
}
export function Dager({ valgt, sett }: { valgt: number[]; sett: (v: number[]) => void }) {
  const f = useFarger();
  return <View style={{ flexDirection: 'row', gap: 8, flexWrap: 'wrap' }}>{['M', 'T', 'O', 'T', 'F', 'L', 'S'].map((d, i) => { const p = !valgt.length || valgt.includes(i); return <Pressable key={i} accessibilityRole="checkbox" accessibilityState={{ checked: p }} accessibilityLabel={['mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag', 'søndag'][i]} onPress={() => { tikk(); const alle = valgt.length ? valgt : [0, 1, 2, 3, 4, 5, 6], n = p ? alle.filter((x) => x !== i) : [...alle, i].sort(); sett(n.length === 7 || !n.length ? [] : n); }} style={{ width: 44, height: 44, borderRadius: 22, alignItems: 'center', justifyContent: 'center', backgroundColor: p ? f.bla : f.fyll }}><Text style={{ fontSize: 16, fontWeight: '600', color: p ? '#fff' : f.tekst }}>{d}</Text></Pressable>; })}</View>;
}

export const st = StyleSheet.create({
  topp: { flexDirection: 'row', alignItems: 'center', paddingHorizontal: 16, paddingTop: 10, minHeight: 58 },
  side: { width: 128, minHeight: 44, justifyContent: 'center' },
  tittel: { flex: 1, textAlign: 'center', fontSize: 17, fontWeight: '600' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 52, paddingHorizontal: 16 },
  radInni: { flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 52, flex: 1 },
  // Merket til høyre (haken, sirkelen) hører til raden og skal kunne trykkes. Knapper der vinner over denne.
  radHoyre: { flexDirection: 'row', alignItems: 'center', gap: 12, alignSelf: 'stretch' },
  boble: { maxWidth: '88%', flexDirection: 'row', alignItems: 'center', gap: 14, paddingLeft: 20, paddingRight: 10, minHeight: 56, borderRadius: 28, backgroundColor: 'rgba(44,44,46,.98)', borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(255,255,255,.2)' },
  angre: { flexDirection: 'row', alignItems: 'center', gap: 6, minHeight: 44, paddingHorizontal: 14, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.2)' },
});
