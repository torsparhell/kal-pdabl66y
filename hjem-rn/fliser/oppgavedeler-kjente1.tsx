import * as Haptics from 'expo-haptics';
import { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, StyleSheet, TextInput, View } from 'react-native';
import { LinearGradient } from 'expo-linear-gradient';
import { useRolig } from '../bevegelse';
import { FLISFARGE, Knapp, midnatt, type Props, Ring, Sym, Tx, useAngre, useTema } from './deler-kjente1';
import { type Gjoremal, useKilde, utfor } from './data';

// Det Gjøreliste- og Husarbeid-flisa deler: poengene, radene med avkryssing og Angre, og hurtigknappene.

export const GRONN = '#1F6B54', GRONN_MORK = '#3DB38C';
/** Gjørelistas eget regnestykke, når broen har det. Ellers regnes poengene av oppgavene som er krysset av i dag. */
export type Poeng = { idag: number; gjort: number; maal?: number; nadd?: boolean; hjemmePoeng?: number; hjemmeGjort?: number; hjemmeMaal?: number; personer?: { navn: string; idag: number; uka: number; siste?: string }[]; lagmaal?: number; premie?: string };
export type Steg = { id: string; navn: string; symbol: string; gjort?: boolean };
export type Gruppe = { id: string; navn: string; symbol: string; venter?: number; steg: Steg[] };

export function usePoeng(alle: Gjoremal[], na: number): Poeng {
  const k = useKilde('poeng'), egne = alle.filter((g) => g.gjort && midnatt(g.gjort) === midnatt(na)), hus = egne.filter((g) => g.husarbeid), sum = (a: Gjoremal[]) => a.reduce((s, g) => s + (g.poeng ?? 0), 0);
  return { idag: sum(egne), gjort: egne.length, hjemmePoeng: sum(hus), hjemmeGjort: hus.length, ...((k.data ?? {}) as Partial<Poeng>) };
}

/** Avkryssing: raden blir grønn, glir ut, og Angre står i boblen. Gikk det ikke, kommer raden tilbake. */
export function useKryss() {
  const angre = useAngre(), [nylig, settNylig] = useState<string[]>([]), [borte, settBorte] = useState<string[]>([]);
  const ut = (id: string) => { settNylig((x) => x.filter((y) => y !== id)); settBorte((x) => x.filter((y) => y !== id)); };
  const kryss = async (g: Gjoremal) => {
    if (nylig.includes(g.id)) return;
    Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    settNylig((x) => [...x, g.id]);
    const ferdig = setTimeout(() => settBorte((x) => [...x, g.id]), 650);
    if (!(await angre.gjor('gjoremal.kryss', { id: g.id }, `${g.tekst} er gjort`, () => ut(g.id)))) { clearTimeout(ferdig); ut(g.id); }
  };
  return { kryss, nylig, vis: angre.vis, gjor: angre.gjor, igjen: <X extends { id: string }>(a: X[]) => a.filter((x) => !borte.includes(x.id)) };
}
export type Kryss = ReturnType<typeof useKryss>;

/** Raden som i Gjøreliste: rommet i grått, hus for husarbeid og poengene i kapsel. Hele raden krysser av. */
export function Oppgave({ g, x, str = 17, poeng = true, hus = true }: { g: Gjoremal; x: Kryss; str?: number; poeng?: boolean; hus?: boolean }) {
  const t = useTema(), rolig = useRolig(), a = useRef(new Animated.Value(0)).current, gjort = x.nylig.includes(g.id), gronn = t.mork ? GRONN_MORK : GRONN;
  useEffect(() => { const u = Animated.timing(a, { toValue: gjort ? 1 : 0, duration: rolig ? 0 : 260, easing: Easing.out(Easing.cubic), useNativeDriver: true }); u.start(); return () => u.stop(); }, [gjort, rolig]);
  return (
    <Pressable onPress={() => { void x.kryss(g); }} accessibilityRole="checkbox" accessibilityState={{ checked: gjort }} accessibilityLabel={`${g.tekst}${g.poeng ? `, ${g.poeng} poeng` : ''}`} style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44 }, pressed && { opacity: 0.6 }]}>
      <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { marginHorizontal: -8, borderRadius: 14, backgroundColor: 'rgba(52,199,89,.35)', opacity: a, transform: [{ scaleX: a.interpolate({ inputRange: [0, 1], outputRange: [0.3, 1] }) }] }]} />
      <Sym navn={gjort ? 'checkmark.circle.fill' : 'circle'} str={str + 7} farge={gjort ? '#34C759' : t.svak} />
      <Tx s={str} w="500" style={{ flex: 1 }}>{g.tekst}{g.rom ? <Tx s={str} svak>{` ·\u00a0${g.rom.replace(/ /g, '\u00a0')}`}</Tx> : null}</Tx>
      {g.husarbeid && hus ? <Sym navn="house" str={13} farge={t.svak} /> : null}
      {poeng && g.poeng ? <View style={{ borderRadius: 12, paddingHorizontal: 9, paddingVertical: 3, backgroundColor: t.mork ? 'rgba(61,179,140,.2)' : 'rgba(31,107,84,.12)' }}><Tx s={14} w="700" fast farge={gronn} style={{ fontVariant: ['tabular-nums'] }}>{`+${g.poeng}`}</Tx></View> : null}
    </Pressable>
  );
}

export function HjemmeRing({ p, str = 70, farge }: { p: Poeng; str?: number; farge?: string }) {
  const t = useTema(), m = p.hjemmeMaal, g = p.hjemmeGjort ?? 0;
  if (!m) return null;
  return (
    <View accessible accessibilityLabel={g >= m ? 'Hjemme-målet er nådd' : `${g} av ${m} hjemme i dag`}>
      <Ring str={str} andel={g / m} farge={farge ?? (t.mork ? GRONN_MORK : GRONN)} tykk={str / 10}><Sym navn={g >= m ? 'house.fill' : 'house'} str={str * 0.22} farge={farge ?? (t.mork ? GRONN_MORK : GRONN)} /><Tx s={str * 0.19} w="600" fast farge={farge ?? (t.mork ? GRONN_MORK : GRONN)}>{`${Math.min(g, m)}/${m}`}</Tx></Ring>
    </View>
  );
}

/** Den grønne toppen med poengene stort */
export function Poengtopp({ tall, tekst, under, p, lav, kjempe }: { tall: number; tekst: string; under?: string; p: Poeng; lav?: boolean; kjempe?: boolean }) {
  return (
    <LinearGradient colors={[...FLISFARGE.gronn]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={{ borderRadius: 18, borderCurve: 'continuous', paddingHorizontal: 14, paddingVertical: lav ? 8 : 14, flexDirection: 'row', alignItems: 'center', gap: 12 }}>
      <View style={{ flex: 1 }}>
        <Tx s={kjempe ? 84 : lav ? 40 : 58} w="800" fast farge="#fff" style={{ fontVariant: ['tabular-nums'], lineHeight: kjempe ? 90 : lav ? 44 : 62 }}>{tall}</Tx>
        <Tx s={lav ? 16 : 18} w="700" farge="#fff">{tekst}</Tx>{under ? <Tx s={15} farge="rgba(255,255,255,.85)">{under}</Tx> : null}
      </View>
      <HjemmeRing p={p} farge="#fff" str={lav ? 62 : 74} />
    </LinearGradient>
  );
}

/** Oppvask, klær, søppel og fontenen. Et trykk viser stegene rett under, i flisa. */
export function Hurtig({ grupper, x, hvit, hoyde = 60 }: { grupper: Gruppe[]; x: Kryss; hvit?: boolean; hoyde?: number }) {
  const t = useTema(), [aapen, settAapen] = useState<string | null>(null), g = grupper.find((q) => q.id === aapen);
  if (!grupper.length) return null;
  const farge = hvit ? GRONN : t.mork ? GRONN_MORK : GRONN;
  return (
    <View style={{ gap: 8 }}>
      <View style={{ flexDirection: 'row', gap: 6 }}>
        {grupper.map((q) => (
          <Pressable key={q.id} onPress={() => { Haptics.selectionAsync(); settAapen(aapen === q.id ? null : q.id); }} accessibilityRole="button" accessibilityState={{ expanded: aapen === q.id }} accessibilityLabel={q.navn}
            style={({ pressed }) => [{ flex: 1, minHeight: hoyde, borderRadius: 14, alignItems: 'center', justifyContent: 'center', gap: 3, backgroundColor: aapen === q.id ? GRONN : hvit ? '#fff' : t.flate, borderWidth: hvit ? 1 : 0, borderColor: 'rgba(31,107,84,.25)' }, pressed && { opacity: 0.6 }]}>
            <Sym navn={q.symbol} str={21} farge={aapen === q.id ? '#fff' : farge} /><Tx s={12} w="600" fast farge={aapen === q.id ? '#fff' : farge}>{q.navn}</Tx>
            {q.venter ? <View style={{ position: 'absolute', right: -3, top: -4, minWidth: 21, height: 21, borderRadius: 11, alignItems: 'center', justifyContent: 'center', backgroundColor: '#FF9500' }}><Tx s={12} w="700" fast farge="#fff">{q.venter}</Tx></View> : null}
          </Pressable>
        ))}
      </View>
      {g ? <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6 }}>{g.steg.map((q) => <Knapp key={q.id} ikon={q.gjort ? 'checkmark' : q.symbol} tekst={q.navn} sterk={q.gjort} trykk={() => { settAapen(null); void x.gjor('gjoremal.steg', { id: q.id }, `${q.navn} er gjort`); }} />)}</View> : null}
    </View>
  );
}

/** «Ny oppgave» skrives rett i flisa. Går han ut av feltet, legges den til. */
export function NyOppgave({ x }: { x: Kryss }) {
  const t = useTema(), [skriver, sett] = useState(false), [tekst, settTekst] = useState('');
  const ferdig = () => { const s = tekst.trim(); settTekst(''); sett(false); if (s) void x.gjor('gjoremal.ny', { tekst: s }, `${s} er lagt til`); };
  if (!skriver) return <Knapp ikon="plus" tekst="Ny oppgave" trykk={() => sett(true)} />;
  return <Pressable onPress={() => {}} accessible={false} style={{ flex: 1 }}><TextInput autoFocus value={tekst} onChangeText={settTekst} onSubmitEditing={ferdig} onBlur={ferdig} placeholder="Hva skal gjøres?" placeholderTextColor={t.svak} returnKeyType="done" maxFontSizeMultiplier={1.2} accessibilityLabel="Ny oppgave" style={{ minHeight: 44, borderRadius: 14, paddingHorizontal: 14, backgroundColor: t.flate, color: t.tekst, fontSize: 18 }} /></Pressable>;
}

export const useGrupper = (p: Props, valgte: string[]) => { const k = useKilde('kjeder'); const a = (k.data ?? []) as Gruppe[]; return valgte.length ? a.filter((g) => valgte.includes(g.id)) : a; };
export const aapneListe = () => { void utfor('gjoremal.aapneApp'); };
const ORD = ['', 'én', 'to', 'tre', 'fire', 'fem', 'seks'];
export const tallord = (n: number) => ORD[n] || String(n);

/** Spilleautomaten bak «Vis tre andre»: hver rad ruller og stopper etter tur */
export function Hjul({ tekster, h, nr }: { tekster: string[]; h: number; nr: number }) {
  const a = useRef(new Animated.Value(0)).current;
  useEffect(() => { const u = Animated.timing(a, { toValue: 1, duration: 800 + nr * 300, easing: Easing.bezier(0.2, 0.7, 0.3, 1.06), useNativeDriver: true }); u.start(); return () => u.stop(); }, []);
  return (
    <View style={{ height: h, overflow: 'hidden' }}>
      <Animated.View style={{ transform: [{ translateY: a.interpolate({ inputRange: [0, 1], outputRange: [-h * (tekster.length - 1), 0] }) }] }}>
        {tekster.map((s, i) => <View key={i} style={{ height: h, justifyContent: 'center' }}><Tx s={17} w="600">{s}</Tx></View>)}
      </Animated.View>
    </View>
  );
}
