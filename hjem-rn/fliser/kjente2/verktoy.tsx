import * as Haptics from 'expo-haptics';
import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import { createContext, type ReactNode, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { ActivityIndicator, Animated, Easing, type LayoutChangeEvent, PanResponder, Pressable, ScrollView, type ScrollViewInstance, StyleSheet, Text, TextInput, type TextInputProps, type TextStyle, useColorScheme, View, type ViewStyle } from 'react-native';
import { useRolig } from '../../bevegelse';
import { Ikon } from '../../felles';
import { type Kilde, type Kvittering, utfor } from '../data';
import { Rulleliste } from '../rulleliste';
import type { FlisProps, Valg } from '../typer';

// Det flisene i gruppa «kjente2» deler: ramma, teksten, angre, hele rader og de store utseendene (papir, tavle, neon).

export { Ikon, useRolig };

// MARK: Farger og skrift

export type Blekk = { blekk: string; svak: string; felt: string; strek: string; motsatt: string; font: string; skala: number; mork: boolean; aksent: string; /** Fargen nederst i flisa, til toning */ bunn: string };
const FARGET = { blekk: '#fff', svak: 'rgba(255,255,255,.8)', felt: 'rgba(255,255,255,.17)', strek: 'rgba(255,255,255,.26)', motsatt: '#000', mork: true };
const LYS = { blekk: '#000', svak: 'rgba(60,60,67,.72)', felt: 'rgba(0,0,0,.06)', strek: 'rgba(0,0,0,.13)', motsatt: '#fff', mork: false };
const MORK = { blekk: '#fff', svak: 'rgba(235,235,245,.68)', felt: 'rgba(255,255,255,.11)', strek: 'rgba(255,255,255,.18)', motsatt: '#000', mork: true };

export const FONT = { rund: 'ui-rounded', system: 'System', hand: 'Noteworthy', kritt: 'Chalkduster', serif: 'Georgia', maskin: 'American Typewriter' };
export const FontCtx = createContext<Blekk>({ ...FARGET, font: FONT.rund, skala: 1, aksent: '#fff', bunn: '#000000' });
export const useBlekk = () => useContext(FontCtx);

/** Mørkere eller lysere utgave av en farge */
export function tone(hex: string, f: number, pluss = 0) {
  const n = parseInt(hex.slice(1), 16);
  return '#' + [16, 8, 0].map((d) => Math.max(0, Math.min(255, Math.round(((n >> d) & 255) * f + pluss))).toString(16).padStart(2, '0')).join('');
}

/** Fargen midt på nedre kant av en flis med overgang fra hjørne til hjørne */
const blandet = ([a, c]: [string, string]) => '#' + [1, 3, 5].map((i) => Math.round(parseInt(a.slice(i, i + 2), 16) * 0.25 + parseInt(c.slice(i, i + 2), 16) * 0.75).toString(16).padStart(2, '0')).join('');

export type TxProps = { children?: ReactNode; str?: number; v?: TextStyle['fontWeight']; svak?: boolean; farge?: string; midt?: boolean; tall?: boolean; stil?: TextStyle | (TextStyle | false | undefined)[]; font?: string; skjult?: boolean };
/** All tekst i flisene. Størrelsen følger «Skrift» bak blyanten. */
export function Tx({ children, str = 20, v = '400', svak, farge, midt, tall, stil, font, skjult }: TxProps) {
  const b = useBlekk();
  const s = str * b.skala;
  return (
    <Text maxFontSizeMultiplier={str > 34 ? 1 : 1.15} accessibilityElementsHidden={skjult}
      style={[{ color: farge ?? (svak ? b.svak : b.blekk), fontSize: s, lineHeight: s * 1.22, fontWeight: v, fontFamily: font ?? b.font }, midt && { textAlign: 'center' }, tall && { fontVariant: ['tabular-nums'] }, stil]}>
      {children}
    </Text>
  );
}

/** Skriften som får teksten inn på bredden, uten å dele ord. Regnes ut, så den er riktig fra første bilde. */
export function passe(tekst: string, bredde: number, maks: number, min = 15, linjer = 1) {
  const bokstav = 0.58;
  const lengst = Math.max(1, ...tekst.split(/\s+/).map((o) => o.length));
  const enLinje = bredde / (Math.max(1, tekst.length) * bokstav);
  const flere = Math.min(bredde / (lengst * bokstav), (enLinje * linjer) * 0.86);
  return Math.round(Math.max(min, Math.min(maks, linjer > 1 ? Math.max(enLinje, flere) : enLinje)));
}

// MARK: Ramma

export type Stil = { slag: 'system' } | { slag: 'farge'; farger: [string, string] } | { slag: 'papir'; farge?: string } | { slag: 'tavle' } | { slag: 'neon'; farge: string } | { slag: 'naken'; blekk?: string };

export const FELLES_VALG: Valg[] = [
  { id: 'navn', navn: 'Navn', slag: 'tekst', hint: 'Eget navn på flisa' },
  { id: 'ikon', navn: 'Symbol', slag: 'ett', standard: '', mulige: [{ v: '', navn: 'Som vanlig' }, { v: 'heart.fill', navn: 'Hjerte' }, { v: 'star.fill', navn: 'Stjerne' }, { v: 'cat.fill', navn: 'Katt' }, { v: 'tram.fill', navn: 'Tog' }, { v: 'house.fill', navn: 'Hus' }, { v: 'moon.stars.fill', navn: 'Måne' }, { v: 'leaf.fill', navn: 'Blad' }, { v: 'bolt.fill', navn: 'Lyn' }] },
  { id: 'farge', navn: 'Farge', slag: 'farge' },
  { id: 'skrift', navn: 'Skrift', slag: 'ett', standard: 'vanlig', mulige: [{ v: 'liten', navn: 'Liten' }, { v: 'vanlig', navn: 'Vanlig' }, { v: 'stor', navn: 'Stor' }] },
];

/** Fliser som sto på veggen fra før, ser ut som før til han velger noe annet. «Legg til» skriver STARTVALG på nye fliser. Samme felt som i kjente1. */
export const FYLL: Valg = { id: 'fyll', navn: 'Innhold', slag: 'ett', standard: 'for', mulige: [{ v: 'for', navn: 'Som før' }, { v: 'mer', navn: 'Fyll hele flisa' }] };
export const STARTVALG = { fyll: 'mer' };
/** Får flisa fylles med mer enn før? Ja i stor visning, når han har valgt det, og i utseender som ikke fantes før. */
export const erMer = (p: FlisProps, gamle: string[]) => p.stor || p.valg.fyll === 'mer' || (typeof p.valg.utseende === 'string' && p.valg.utseende !== '' && !gamle.includes(p.valg.utseende));

/** Mørk toning under tekst som ligger oppå et bilde eller et mønster */
export function Toning({ h, sterk = 0.86 }: { h: number; sterk?: number }) { return <LinearGradient pointerEvents="none" colors={['rgba(0,0,0,0)', `rgba(0,0,0,${sterk * 0.8})`, `rgba(0,0,0,${sterk})`]} locations={[0, 0.45, 1]} style={{ position: 'absolute', left: 0, right: 0, bottom: 0, height: h }} />; }

export const tekstValg = (v: unknown, standard = '') => (typeof v === 'string' && v ? v : standard);
export const paa = (v: unknown, standard = false) => (typeof v === 'boolean' ? v : standard);
/** Swift lagrer tall, «ett»-valgene lagrer tekst. Begge deler godtas. */
export const tallValg = (v: unknown, standard: number) => { const n = typeof v === 'string' && v.trim() ? Number(v) : v; return typeof n === 'number' && Number.isFinite(n) ? n : standard; };

const SKALA: Record<string, number> = { liten: 0.88, stor: 1.14 };

type RammeProps = {
  p: FlisProps; stil: Stil; tittel?: string; ikon?: string; aksent?: string;
  /** Knapp øverst til høyre */
  hoyre?: ReactNode; bak?: ReactNode; luft?: number; gap?: number; skrift?: string; under?: ReactNode; children?: ReactNode; ytre?: ViewStyle;
};

/** Flisa rundt innholdet. Samme hjørner, luft og tittel som de andre på veggen. */
export function Ramme({ p, stil, tittel, ikon, aksent, hoyre, bak, luft = 16, gap = 8, skrift, under, children, ytre }: RammeProps) {
  const mork = useColorScheme() === 'dark';
  const egen = tekstValg(p.valg.farge);
  // En egen farge gjelder også når flisa ellers er hvit eller svart
  const s: Stil = egen.startsWith('#') && (stil.slag === 'system' || stil.slag === 'farge') ? { slag: 'farge', farger: [tone(egen, 0.86), tone(egen, 1.12, 14)] } : stil;
  const skala = SKALA[tekstValg(p.valg.skrift)] ?? 1;
  const ctx: Blekk = useMemo(() => {
    const a = aksent ?? '#4193FF';
    switch (s.slag) {
      case 'system': return { ...(mork ? MORK : LYS), bunn: mork ? '#1C1C1E' : '#FFFFFF', font: skrift ?? FONT.system, skala, aksent: a };
      case 'papir': return { bunn: tone(s.farge ?? '#FFF3B0', 0.95), blekk: '#2B2620', svak: 'rgba(43,38,32,.72)', felt: 'rgba(43,38,32,.09)', strek: 'rgba(43,38,32,.2)', motsatt: '#fff', mork: false, font: skrift ?? FONT.hand, skala, aksent: '#2B2620' };
      case 'tavle': return { ...FARGET, bunn: '#22372D', blekk: '#F6F4EA', svak: 'rgba(246,244,234,.76)', font: skrift ?? FONT.kritt, skala: skala * 0.94, aksent: '#F6F4EA' };
      case 'neon': return { ...MORK, bunn: '#100C1A', blekk: tone(s.farge, 0.45, 140), svak: 'rgba(255,255,255,.74)', felt: 'rgba(255,255,255,.1)', font: skrift ?? FONT.rund, skala, aksent: s.farge };
      case 'naken': return { ...FARGET, bunn: '#000000', blekk: s.blekk ?? '#fff', font: skrift ?? FONT.rund, skala, aksent: a };
      default: return { ...FARGET, bunn: blandet(s.farger), font: skrift ?? FONT.rund, skala, aksent: '#fff' };
    }
  }, [JSON.stringify(s), mork, skala, skrift, aksent]);
  const navn = p.visTittel ? tekstValg(p.valg.navn, tittel) : '';
  const symbol = tekstValg(p.valg.ikon, ikon);
  const tittelFarge = s.slag === 'system' && aksent ? aksent : ctx.svak;
  return (
    <FontCtx.Provider value={ctx}>
      <View style={[{ flex: 1, borderRadius: 28, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: s.slag === 'system' ? (mork ? '#1C1C1E' : '#fff') : s.slag === 'papir' ? s.farge ?? '#FFF3B0' : s.slag === 'tavle' ? '#22372D' : s.slag === 'neon' ? '#100C1A' : '#000' }, ytre]}>
        {s.slag === 'farge' ? <LinearGradient colors={s.farger} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={StyleSheet.absoluteFill} /> : null}
        {s.slag === 'papir' ? <LinearGradient colors={['rgba(255,255,255,.35)', 'rgba(120,90,20,.10)']} style={StyleSheet.absoluteFill} /> : null}
        {s.slag === 'tavle' ? <View style={[StyleSheet.absoluteFill, { borderWidth: 7, borderColor: '#8A5A32', borderRadius: 28, borderCurve: 'continuous' }]} /> : null}
        {s.slag === 'neon' ? <View style={[StyleSheet.absoluteFill, { borderWidth: 2.5, borderColor: s.farge, borderRadius: 28, borderCurve: 'continuous', opacity: 0.85 }]} /> : null}
        {bak ? <View style={StyleSheet.absoluteFill} pointerEvents="none">{bak}</View> : null}
        <View style={{ flex: 1, padding: luft, gap }} pointerEvents="box-none">
          {navn || hoyre ? (
            <View style={[st.rad, { minHeight: 20 }]} pointerEvents="box-none">
              {navn && symbol ? <Ikon navn={symbol} str={16} farge={tittelFarge} /> : null}
              <View style={{ flex: 1 }}>{navn ? <Tx str={15} v="700" farge={tittelFarge}>{navn.toUpperCase()}</Tx> : null}</View>
              {hoyre}
            </View>
          ) : null}
          {children}
        </View>
        {under}
      </View>
    </FontCtx.Provider>
  );
}

/** Lyset rundt neonskrift */
export const glod = (farge: string): TextStyle => ({ textShadowColor: farge, textShadowRadius: 14, textShadowOffset: { width: 0, height: 0 } });

// MARK: Knapper

export const trykkLett = () => { Haptics.selectionAsync().catch(() => {}); };

export function Kn({ tekst, ikon, trykk, sterk, valgt, farge, av, bred, navn, str = 17 }: { tekst?: string; ikon?: string; trykk: () => void; sterk?: boolean; valgt?: boolean; farge?: string; av?: boolean; bred?: boolean; navn?: string; str?: number }) {
  const b = useBlekk();
  const fylt = sterk || valgt;
  const bak = fylt ? farge ?? b.blekk : b.felt;
  const blekk = fylt ? (farge ? '#fff' : b.motsatt) : b.blekk;
  return (
    <Pressable onPress={() => { trykkLett(); trykk(); }} disabled={av} accessibilityRole="button" accessibilityLabel={navn ?? tekst} accessibilityState={{ selected: !!valgt, disabled: !!av }}
      style={({ pressed }) => [st.knapp, !tekst && { width: 44, paddingHorizontal: 0 }, { backgroundColor: bak }, bred && { flex: 1 }, av && { opacity: 0.4 }, pressed && { opacity: 0.6, transform: [{ scale: 0.97 }] }]}>
      {ikon ? <Ikon navn={ikon} str={str} farge={blekk} /> : null}
      {tekst ? <Tx str={str} v="600" farge={blekk} midt stil={{ flexShrink: 1 }}>{tekst}</Tx> : null}
    </Pressable>
  );
}

/** Bare et symbol, som pluss øverst til høyre. Trykkflaten er 44 uten at linja blir høyere. */
export function Symbolknapp({ ikon, navn, trykk, str = 21, farge }: { ikon: string; navn: string; trykk: () => void; str?: number; farge?: string }) {
  const b = useBlekk();
  return (
    <Pressable onPress={() => { trykkLett(); trykk(); }} accessibilityRole="button" accessibilityLabel={navn}
      style={({ pressed }) => [{ width: 44, height: 44, margin: -12, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}>
      <Ikon navn={ikon} str={str} farge={farge ?? b.blekk} />
    </Pressable>
  );
}

/** Skrivefelt som tar sitt eget trykk, så flisa ikke minimeres */
export function Felt(p: TextInputProps & { str?: number }) {
  const b = useBlekk();
  const { str = 20, style, ...resten } = p;
  return <TextInput placeholderTextColor={b.svak} maxFontSizeMultiplier={1.15} {...resten} style={[{ minHeight: 44, minWidth: 0, paddingHorizontal: 14, paddingVertical: 8, borderRadius: 14, borderCurve: 'continuous', backgroundColor: b.felt, color: b.blekk, fontSize: str * b.skala, fontFamily: b.font }, style]} />;
}

/** Trykk her skal ikke maksimere eller minimere flisa */
export function Skjold({ children, stil }: { children: ReactNode; stil?: ViewStyle }) {
  return <Pressable accessible={false} onPress={() => {}} style={stil}>{children}</Pressable>;
}

// MARK: Dra for å stille

/** Vannrett skyver. Verdien 0–1 følger fingeren og sendes når han slipper. */
export function Skyver({ verdi, slipp, farge, navn, hoyde = 44, ikon, tekst, loddrett }: { verdi: number; slipp: (v: number) => void; farge?: string; navn: string; hoyde?: number; ikon?: string; tekst?: (v: number) => string; loddrett?: boolean }) {
  const b = useBlekk();
  const [drar, sett] = useState<number | null>(null);
  const mal = useRef({ b: 1, h: 1 });
  const siste = useRef({ start: 0, v: 0, slipp });
  siste.current.slipp = slipp;
  const klem = (x: number) => Math.min(1, Math.max(0, x));
  const pan = useMemo(() => PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onMoveShouldSetPanResponder: () => true,
    onPanResponderTerminationRequest: () => false,
    onPanResponderGrant: (e) => {
      const v = klem(loddrett ? 1 - e.nativeEvent.locationY / mal.current.h : e.nativeEvent.locationX / mal.current.b);
      siste.current.start = v; siste.current.v = v; sett(v);
    },
    onPanResponderMove: (_, g) => { siste.current.v = klem(siste.current.start + (loddrett ? -g.dy / mal.current.h : g.dx / mal.current.b)); sett(siste.current.v); },
    onPanResponderRelease: () => { trykkLett(); siste.current.slipp(siste.current.v); setTimeout(() => sett(null), 900); },
    onPanResponderTerminate: () => sett(null),
  }), [loddrett]);
  const v = drar ?? klem(verdi);
  const fyll = farge ?? b.blekk;
  return (
    <View {...pan.panHandlers} accessible accessibilityRole="adjustable" accessibilityLabel={navn} accessibilityValue={{ min: 0, max: 100, now: Math.round(v * 100) }}
      accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]} onAccessibilityAction={(e) => slipp(klem(verdi + (e.nativeEvent.actionName === 'increment' ? 0.1 : -0.1)))}
      onLayout={(e) => { mal.current = { b: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height }; }}
      style={{ height: loddrett ? undefined : hoyde, flex: loddrett ? 1 : undefined, borderRadius: 14, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: b.felt, justifyContent: 'center' }}>
      <View pointerEvents="none" style={[{ position: 'absolute', left: 0, bottom: 0, backgroundColor: fyll, opacity: 0.92 }, loddrett ? { right: 0, height: `${v * 100}%` } : { top: 0, width: `${v * 100}%` }]} />
      <View pointerEvents="none" style={[st.rad, { paddingHorizontal: 12 }]}>
        {ikon ? <Ikon navn={ikon} str={18} farge={v > 0.12 ? (farge ? '#000' : b.motsatt) : b.blekk} /> : null}
        <View style={{ flex: 1 }} />
        {tekst ? <Tx str={16} v="700" tall farge={v > 0.85 ? (farge ? '#000' : b.motsatt) : b.blekk}>{tekst(v)}</Tx> : null}
      </View>
    </View>
  );
}

// MARK: Hele rader

const hoyden = (sett: (h: number) => void) => (e: LayoutChangeEvent) => sett(Math.ceil(e.nativeEvent.layout.height));
const RESTEN = 22;

/** Bare hele rader, så mange som får plass. Overskriften sier hvor mange det er, og trykk på flisa viser alle. */
export function HeleRader({ rader, gap = 0, midt }: { rader: { id: string; rad: ReactNode }[]; gap?: number; midt?: boolean }) {
  const [plass, settPlass] = useState(0);
  const [hoyder, settHoyder] = useState<Record<string, number>>({});
  const alle = rader.map((r) => hoyder[r.id]);
  let n = 0;
  if (plass > 0 && alle.every((h) => h !== undefined)) for (let sum = 0; n < alle.length && sum + alle[n] + (n ? gap : 0) <= plass + 1; n++) sum += alle[n] + (n ? gap : 0);
  return (
    <View style={{ flex: 1, overflow: 'hidden', justifyContent: midt ? 'center' : 'flex-start' }} onLayout={hoyden(settPlass)} pointerEvents="box-none">
      {rader.map((r, i) => (
        <View key={r.id} onLayout={hoyden((h) => settHoyder((f) => (f[r.id] === h ? f : { ...f, [r.id]: h })))}
          style={i < n ? { marginTop: i ? gap : 0 } : st.skjult} pointerEvents={i < n ? 'box-none' : 'none'} accessibilityElementsHidden={i >= n}>{r.rad}</View>
      ))}
    </View>
  );
}

/** Kort som aldri klippes: hele kort fordeles på sider under hverandre. Får ikke alle plass, står det nederst hva som kommer. */
export function KortRull({ kort, b, h, kol = 1, gap = 14 }: { kort: { id: string; navn: string; del: ReactNode }[]; b: number; h: number; kol?: number; gap?: number }) {
  const f = useBlekk(), [hoyder, sett] = useState<Record<string, number>>({}), [side, settSide] = useState(0), rull = useRef<ScrollViewInstance>(null), bredde = (b - (kol - 1) * gap) / kol;
  const klar = kort.every((k) => hoyder[k.id] !== undefined);
  const fordel = (H: number) => {
    const sider: (typeof kort)[][] = [[...Array(kol)].map(() => [])]; let i = 0, brukt = 0;
    for (const k of kort) { const y = hoyder[k.id] ?? 0; if (brukt && brukt + gap + y > H) { i++; brukt = 0; if (i === kol) { sider.push([...Array(kol)].map(() => [])); i = 0; } } sider[sider.length - 1][i].push(k); brukt += (brukt ? gap : 0) + y; }
    return sider;
  };
  let sider = fordel(h), H = h;
  if (sider.length > 1) { H = h - 52; sider = fordel(H); }
  const til = side + 1 < sider.length ? side + 1 : 0, neste = sider[til]?.flat() ?? [];
  return (
    <View style={{ width: b, height: h }}>
      <ScrollView ref={rull} style={{ height: H }} pagingEnabled scrollEnabled={sider.length > 1} showsVerticalScrollIndicator={false} onMomentumScrollEnd={(e) => settSide(Math.round(e.nativeEvent.contentOffset.y / H))}>
        {sider.map((s, i) => <View key={i} style={{ minHeight: H, flexDirection: 'row', gap, opacity: klar ? 1 : 0 }}>{s.map((kolonne, j) => <View key={j} style={{ width: bredde, gap }}>{kolonne.map((k) => <View key={k.id} onLayout={hoyden((y) => sett((g) => (g[k.id] === y ? g : { ...g, [k.id]: y })))}>{k.del}</View>)}</View>)}</View>)}
      </ScrollView>
      {sider.length > 1 ? (
        <Pressable onPress={() => { trykkLett(); rull.current?.scrollTo({ y: til * H, animated: true }); settSide(til); }} accessibilityRole="button" accessibilityLabel={`Vis ${neste.map((k) => k.navn).join(', ')}`} style={({ pressed }) => [st.rad, { height: 44, marginTop: 8, justifyContent: 'center', borderRadius: 22, backgroundColor: f.felt }, pressed && { opacity: 0.6 }]}>
          <Ikon navn={til ? 'chevron.down' : 'chevron.up'} str={16} farge={f.blekk} /><Tx str={17} v="600">{neste.map((k) => k.navn).join(', ')}</Tx>
        </Pressable>
      ) : null}
    </View>
  );
}

/** Rullelista med fargen fra flisa rundt */
export function Liste(p: Omit<Parameters<typeof Rulleliste>[0], 'bunn'>) { return <Rulleliste {...p} bunn={useBlekk().bunn} />; }

/** Deler en liste på kolonner: én rad per rekke */
export function iKolonner<T extends { id: string }>(alle: T[], kol: number, rad: (x: T) => ReactNode) {
  if (kol < 2) return alle.map((x) => ({ id: x.id, n: 1, rad: rad(x) }));
  return Array.from({ length: Math.ceil(alle.length / kol) }, (_, i) => alle.slice(i * kol, i * kol + kol)).map((r) => ({ id: r[0].id, n: r.length, rad: <View style={{ flexDirection: 'row', gap: 16 }}>{r.map((x) => <View key={x.id} style={{ flex: 1 }}>{rad(x)}</View>)}{Array.from({ length: kol - r.length }, (_, i) => <View key={i} style={{ flex: 1 }} />)}</View> }));
}

export function Resten({ tekst, trykk }: { tekst: string; trykk: () => void }) {
  return (
    <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={`${tekst}. Viser alt`} hitSlop={12} style={({ pressed }) => [{ height: RESTEN, justifyContent: 'center' }, pressed && { opacity: 0.6 }]}>
      <Tx str={16} v="600" svak>{tekst}</Tx>
    </Pressable>
  );
}

/** Lang tekst krymper før den deles. Får den ikke plass da heller, vises hele linjer og «Les resten». */
export function Krymp({ tekst, storrelser, v, maksimer, midt, stil, font }: { tekst: string; storrelser: number[]; v?: TextStyle['fontWeight']; maksimer?: () => void; midt?: boolean; stil?: TextStyle; font?: string }) {
  const b = useBlekk();
  const [plass, settPlass] = useState(0), [bredde, settBredde] = useState(0);
  const [maal, settMaal] = useState<Record<number, number>>({});
  // Et ord skal aldri deles på to linjer
  const lengst = Math.max(1, ...tekst.split(/\s+/).map((o) => o.length));
  const str = storrelser.find((s, i) => (maal[s] ?? Infinity) <= plass + 1 && (lengst * s * b.skala * 0.6 <= bredde || i === storrelser.length - 1));
  const minst = storrelser[storrelser.length - 1], linje = minst * b.skala * 1.22;
  const hele = Math.max(1, Math.floor((plass - RESTEN) / linje)) * linje;
  return (
    <View style={{ flex: 1, overflow: 'hidden', justifyContent: midt ? 'center' : 'flex-start' }} onLayout={(e) => { settPlass(Math.ceil(e.nativeEvent.layout.height)); settBredde(e.nativeEvent.layout.width); }} pointerEvents="box-none">
      {storrelser.map((s) => <View key={s} style={st.skjult} pointerEvents="none" accessibilityElementsHidden onLayout={hoyden((h) => settMaal((f) => (f[s] === h ? f : { ...f, [s]: h })))}><Tx str={s} v={v} midt={midt} stil={stil} font={font} skjult>{tekst}</Tx></View>)}
      {str ? <Tx str={str} v={v} midt={midt} stil={stil} font={font}>{tekst}</Tx> : plass && maal[minst] ? (
        maksimer
          ? <><View style={{ height: hele, overflow: 'hidden' }}><Tx str={minst} v={v} stil={stil} font={font}>{tekst}</Tx></View><Resten tekst="Les resten" trykk={maksimer} /></>
          : <ScrollView showsVerticalScrollIndicator={false}><Tx str={minst} v={v} stil={stil} font={font}>{tekst}</Tx></ScrollView>
      ) : null}
    </View>
  );
}

// MARK: Angre

type Boble = { tekst: string; angre?: () => void; feil?: boolean };

/** Gjør noe og viser boblen med «Angre» nederst i flisa. Feil sies samme sted, uten rødt. */
export function useAngre() {
  const [boble, settBoble] = useState<Boble | null>(null);
  useEffect(() => {
    if (!boble) return;
    const u = setTimeout(() => settBoble(null), boble.feil ? 9000 : 6000);
    return () => clearTimeout(u);
  }, [boble]);
  const vis = (tekst: string, angre?: () => void) => settBoble({ tekst, angre });
  const gjor = async (handling: string, data: Record<string, unknown>, tekst?: string, angre?: () => void): Promise<Kvittering> => {
    const k = await utfor(handling, data);
    if (!k.ok) settBoble({ tekst: k.feil ?? 'Det gikk ikke nå', feil: true });
    else if (tekst) settBoble({ tekst, angre: k.angre ?? angre });
    return k;
  };
  const bobla = boble ? (
    <View style={{ position: 'absolute', left: 10, right: 10, bottom: 10, alignItems: 'center' }} pointerEvents="box-none">
      <Pressable accessible={false} onPress={() => settBoble(null)} style={{ flexDirection: 'row', alignItems: 'center', gap: 4, maxWidth: 520, minHeight: 44, paddingLeft: 16, paddingRight: boble.angre ? 4 : 16, borderRadius: 22, backgroundColor: 'rgba(28,28,30,.96)', borderWidth: StyleSheet.hairlineWidth, borderColor: 'rgba(255,255,255,.3)' }}>
        <View style={{ flexShrink: 1, paddingVertical: 6 }}><Tx str={16} v="500" farge="#fff" font={FONT.rund}>{boble.tekst}</Tx></View>
        {boble.angre ? (
          <Pressable onPress={() => { boble.angre?.(); settBoble(null); }} accessibilityRole="button" accessibilityLabel="Angre" style={{ minHeight: 44, paddingHorizontal: 12, justifyContent: 'center' }}>
            <Tx str={16} v="700" farge="#6FB1FF" font={FONT.rund}>Angre</Tx>
          </Pressable>
        ) : null}
      </Pressable>
    </View>
  ) : null;
  return { gjor, vis, bobla };
}

/** Det som er krysset av, forsvinner med en gang og kommer tilbake hvis det ikke gikk eller han angrer */
export function useBorte(ider: string[]) {
  const [borte, sett] = useState<string[]>([]);
  const nokkel = ider.join('|');
  // Kilden er oppdatert: glem dem som er ute av lista
  useEffect(() => { sett((b) => { const n = b.filter((x) => ider.includes(x)); return n.length === b.length ? b : n; }); }, [nokkel]);
  return { erBorte: (id: string) => borte.includes(id), ta: (id: string) => sett((b) => [...b, id]), tilbake: (id: string) => sett((b) => b.filter((x) => x !== id)) };
}

// MARK: Kilden mangler

/** Er kilden ikke klar, sier flisa hva den skal vise. Aldri oppdiktede tall. Gir null når alt er klart. */
export function Vent({ kilde, navn, ikon, tekst, p, koble }: { kilde: Kilde<any>; navn: string; ikon: string; tekst: string; p: FlisProps; koble?: string }) {
  const b = useBlekk();
  if (kilde.status === 'klar') return null;
  if (kilde.status === 'henter') return <View style={st.midt}><ActivityIndicator color={b.blekk} /></View>;
  const lav = p.hoyde < 220;
  const feil = kilde.status === 'feil';
  const overskrift = feil ? `Fikk ikke hentet ${navn}` : kilde.status === 'laast' ? 'Vises når veggen er åpen' : `Koble til ${navn}`;
  return (
    <View style={{ flex: 1, flexDirection: lav ? 'row' : 'column', alignItems: lav ? 'center' : 'flex-start', gap: 12, justifyContent: lav ? 'flex-start' : 'center' }} pointerEvents="box-none">
      <View style={{ width: lav ? 52 : 64, height: lav ? 52 : 64, borderRadius: 18, borderCurve: 'continuous', backgroundColor: b.felt, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={kilde.status === 'laast' ? 'lock.fill' : ikon} str={lav ? 26 : 32} farge={b.blekk} /></View>
      <View style={{ flexShrink: 1, gap: 2 }} pointerEvents="box-none">
        <Tx str={lav ? 18 : 22} v="700">{overskrift}</Tx>
        {feil && lav ? null : <Tx str={16} svak>{feil ? kilde.feil ?? 'Tjenesten svarer ikke' : tekst}</Tx>}
        {feil ? <View style={{ flexDirection: 'row', marginTop: 6 }}><Kn tekst="Prøv igjen" ikon="arrow.clockwise" trykk={() => { utfor('hent', { kilde: koble ?? navn }); }} /></View> : null}
      </View>
    </View>
  );
}

export function Tomt({ tekst, ikon }: { tekst: string; ikon?: string }) {
  return <View style={{ flex: 1, justifyContent: 'center', gap: 6 }}>{ikon ? <Ikon navn={ikon} str={30} farge={useBlekk().svak} /> : null}<Tx str={22} svak>{tekst}</Tx></View>;
}

// MARK: Tid

export function useNa(ms: number, paa = true) {
  const [na, sett] = useState(Date.now());
  useEffect(() => {
    if (!paa) return;
    let u: ReturnType<typeof setTimeout>;
    const neste = () => { u = setTimeout(() => { sett(Date.now()); neste(); }, ms - (Date.now() % ms) + 5); };
    sett(Date.now());
    neste();
    return () => clearTimeout(u);
  }, [ms, paa]);
  return na;
}

const to = (n: number) => String(n).padStart(2, '0');
export const dagnokkel = (t: number | Date) => { const d = new Date(t); return `${d.getFullYear()}-${to(d.getMonth() + 1)}-${to(d.getDate())}`; };
export const fraDag = (s: string) => { const [a, m, d] = s.split('-').map(Number); return new Date(a, m - 1, d, 12); };
export const dagerMellom = (fra: string, til: string) => Math.round((fraDag(til).getTime() - fraDag(fra).getTime()) / 86400000);
export const klokke = (t: number | Date) => { const d = new Date(t); return `${to(d.getHours())}.${to(d.getMinutes())}`; };
export const UKEDAG = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'];
export const MND = ['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'];
export const storBokstav = (s: string) => s.slice(0, 1).toUpperCase() + s.slice(1);
export const datoTekst = (s: string, aar = false) => { const d = fraDag(s.slice(0, 10)); return `${d.getDate()}. ${MND[d.getMonth()]}${aar ? ' ' + d.getFullYear() : ''}`; };
export const kortDato = (s: string, aar = false) => { const d = fraDag(s.slice(0, 10)); const m = MND[d.getMonth()]; return `${d.getDate()}. ${m.length > 4 ? m.slice(0, 3) + '.' : m}${aar ? ' ' + d.getFullYear() : ''}`; };
export function fristTekst(f: string, idag: string) {
  const n = dagerMellom(idag, f);
  if (n <= 0) return 'I dag';
  if (n === 1) return 'I morgen';
  if (n < 7) return storBokstav(UKEDAG[fraDag(f).getDay()]);
  return kortDato(f, n > 90 && f.slice(0, 4) !== idag.slice(0, 4));
}
export function naar(t: number, na: number) {
  const n = dagerMellom(dagnokkel(t), dagnokkel(na));
  if (n === 0) return `i dag ${klokke(t)}`;
  if (n === 1) return `i går ${klokke(t)}`;
  return `${UKEDAG[new Date(t).getDay()].slice(0, 3)}. ${kortDato(dagnokkel(t))}`;
}
export const nedtelling = (ms: number) => {
  const s = Math.max(0, Math.ceil(ms / 1000)), t = Math.floor(s / 3600);
  return t ? `${t}:${to(Math.floor((s % 3600) / 60))}:${to(s % 60)}` : `${to(Math.floor(s / 60))}:${to(s % 60)}`;
};
export const varighet = (sek: number) => { const m = Math.max(0, Math.round(sek / 60)), t = Math.floor(m / 60); return t ? `${t} t${m % 60 ? ` ${m % 60} min` : ''}` : `${m} min`; };

// MARK: Bevegelse

/** Et lite sprett når tallet øker. Står stille med «Reduser bevegelse». */
export function Sprett({ nr, children, stil }: { nr: number; children: ReactNode; stil?: ViewStyle }) {
  const rolig = useRolig();
  const v = useRef(new Animated.Value(1)).current;
  const forst = useRef(true);
  useEffect(() => {
    if (forst.current) { forst.current = false; return; }
    if (rolig) return;
    v.setValue(0.82);
    Animated.spring(v, { toValue: 1, friction: 4, tension: 160, useNativeDriver: true }).start();
  }, [nr]);
  return <Animated.View style={[stil, { transform: [{ scale: v }] }]}>{children}</Animated.View>;
}

/** Går rundt eller fram og tilbake så lenge flisa vises. 0–1. */
export function useLokke(ms: number, gaar = true, framOgTilbake = false) {
  const rolig = useRolig();
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (!gaar || rolig) return;
    const til = (toValue: number) => Animated.timing(v, { toValue, duration: ms, easing: framOgTilbake ? Easing.inOut(Easing.quad) : Easing.linear, useNativeDriver: true });
    const a = framOgTilbake ? Animated.loop(Animated.sequence([til(1), til(0)])) : Animated.loop(til(1));
    a.start();
    return () => a.stop();
  }, [ms, gaar, rolig, framOgTilbake]);
  return v;
}

export function Bakbilde({ adresse, mork = 0.45, uskarp = 0 }: { adresse: string; mork?: number; uskarp?: number }) {
  return (
    <>
      <Image source={{ uri: adresse }} style={StyleSheet.absoluteFill} contentFit="cover" blurRadius={uskarp} transition={600} />
      <LinearGradient colors={[`rgba(0,0,0,${mork * 0.7})`, `rgba(0,0,0,${Math.min(0.92, mork * 1.35)})`]} style={StyleSheet.absoluteFill} />
    </>
  );
}

/** Navn og farge til dem som bor her. Gjester får farge etter navnet. */
const PERSON: Record<string, string> = { Tor: '#2F7FE0', Elisabeth: '#D4589B' };
export const personFarge = (n?: string) => (n ? PERSON[n] ?? ['#2E9E6B', '#C9731A', '#7A5AD0', '#1C8C93'][[...n].reduce((a, c) => a + c.charCodeAt(0), 0) % 4] : '#8E8E93');
export function Person({ navn, str = 26 }: { navn: string; str?: number }) {
  return <View accessibilityLabel={navn} style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: personFarge(navn), alignItems: 'center', justifyContent: 'center' }}><Tx str={str * 0.52} v="700" farge="#fff" font={FONT.rund}>{navn.slice(0, 1)}</Tx></View>;
}

export const st = StyleSheet.create({
  rad: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  midt: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  skjult: { position: 'absolute', left: 0, right: 0, top: 0, opacity: 0 },
  knapp: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 6, paddingHorizontal: 14, minHeight: 44, borderRadius: 22, borderCurve: 'continuous' },
  brikker: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
});
