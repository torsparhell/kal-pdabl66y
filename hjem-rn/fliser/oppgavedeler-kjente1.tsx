import * as Haptics from 'expo-haptics';
import { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, ScrollView, StyleSheet, TextInput, View } from 'react-native';
import { LinearGradient } from 'expo-linear-gradient';
import Svg, { Circle, Line } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { FLISFARGE, midnatt, Knapp, Stolpe, type Props, Ring, Sym, Tx, useMykt, useAngre, useTema } from './deler-kjente1';
import { type Gjoremal, useKilde, utfor } from './data';

// Det Gjøreliste- og Husarbeid-flisa deler: poengene, radene med avkryssing og Angre, og hurtigknappene.

export const GRONN = '#1F6B54', GRONN_MORK = '#3DB38C';
/** Gjørelistas eget regnestykke, når broen har det. Ellers regnes poengene av oppgavene som er krysset av i dag. */
export type Poeng = {
  idag: number; gjort: number; maal?: { verdi: number; maal: number; enhet: 'oppgaver' | 'poeng'; tekst: string }; nadd?: boolean; hjemmePoeng?: number; hjemmeGjort?: number; hjemmeMaal?: number;
  /** Brikkene i toppen: «Ajour 12. jan», andre ting fra de andre appene, og det som kom mens han var borte */
  ajour?: { tekst: string; trend?: number; linje?: string }; andre?: number; sidenSist?: { tekst: string; pluss: number; ny: boolean }; ukasBeste?: number;
  /** Toppen han har valgt i Gjøreliste: poengtavla eller «Dagens strekning» */
  topp?: 'tavle' | 'strekning';
  personer?: { navn: string; idag: number; uka: number; siste?: string }[]; lagmaal?: number; premie?: string;
};
export type Steg = { id: string; navn: string; symbol: string; poeng?: number; gjort?: boolean; /** «Elisabeth» eller «ikke aktuelt» i stedet for poengene */ merke?: string };
export type Gruppe = { id: string; navn: string; symbol: string; venter?: number; steg: Steg[]; bonus?: { tekst: string; tatt: boolean }[] };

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

/** Tittelen og rommet i grått. Får ikke rommet plass på linja, står det under, uten prikk foran. */
function Tittel({ tekst, rom, str }: { tekst: string; rom?: string; str: number }) {
  const [under, sett] = useState(false);
  return (
    <View style={{ flex: 1, flexDirection: 'row', flexWrap: 'wrap', columnGap: str * 0.28 }}>
      <Tx s={str} w="500">{tekst}</Tx>
      {rom ? <View style={under && { width: '100%' }} onLayout={(h) => { if (h.nativeEvent.layout.y > 4) sett(true); }}><Tx s={under ? str - 1 : str} svak>{under ? rom : `· ${rom}`}</Tx></View> : null}
    </View>
  );
}

/** Raden som i Gjøreliste: rommet i grått, hus for husarbeid og poengene i kapsel. Hele raden krysser av. */
export function Oppgave({ g, x, str = 17, poeng = true, hus = true }: { g: Gjoremal; x: Kryss; str?: number; poeng?: boolean; hus?: boolean }) {
  const t = useTema(), rolig = useRolig(), a = useRef(new Animated.Value(0)).current, gjort = x.nylig.includes(g.id), gronn = t.mork ? GRONN_MORK : GRONN;
  useEffect(() => { const u = Animated.timing(a, { toValue: gjort ? 1 : 0, duration: rolig ? 0 : 260, easing: Easing.out(Easing.cubic), useNativeDriver: true }); u.start(); return () => u.stop(); }, [gjort, rolig]);
  return (
    <Pressable onPress={() => { void x.kryss(g); }} accessibilityRole="checkbox" accessibilityState={{ checked: gjort }} accessibilityLabel={`${g.tekst}${g.poeng ? `, ${g.poeng} poeng` : ''}`} style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44 }, pressed && { opacity: 0.6 }]}>
      <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { marginHorizontal: -8, borderRadius: 14, backgroundColor: 'rgba(52,199,89,.35)', opacity: a, transform: [{ scaleX: a.interpolate({ inputRange: [0, 1], outputRange: [0.3, 1] }) }] }]} />
      <Sym navn={gjort ? 'checkmark.circle.fill' : 'circle'} str={str + 7} farge={gjort ? '#34C759' : t.svak} />
      <Tittel key={`${g.tekst}${g.rom ?? ''}`} tekst={g.tekst} rom={g.rom} str={str} />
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
      {g ? (
        <View style={{ gap: 6 }}>
          <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6 }}>
            {/* Ingen sperre: et nytt trykk på et steg som er gjort, starter en ny runde (Tor 15.12.2026) */}
            {g.steg.map((q) => (
              <Pressable key={q.id} onPress={() => { Haptics.selectionAsync(); void x.gjor('gjoremal.steg', { id: q.id }, `${q.navn} er gjort`); }} accessibilityRole="button" accessibilityLabel={`${q.navn}${q.gjort ? ', gjort' : ''}`}
                style={({ pressed }) => [{ minWidth: 72, flexGrow: 1, minHeight: 64, borderRadius: 12, paddingHorizontal: 6, alignItems: 'center', justifyContent: 'center', gap: 2, backgroundColor: q.gjort ? 'rgba(52,199,89,.2)' : hvit ? '#fff' : t.flate }, pressed && { opacity: 0.6 }]}>
                <Sym navn={q.gjort ? 'checkmark.circle.fill' : q.merke ? 'minus.circle' : q.symbol} str={21} farge={q.gjort ? '#249A46' : farge} />
                <Tx s={13} w="600" fast farge={hvit ? '#14352B' : undefined}>{q.navn}</Tx>
                {q.gjort || q.merke || q.poeng ? <Tx s={12} w="700" fast farge={q.gjort ? '#249A46' : hvit ? '#5B6B65' : t.svak}>{q.gjort ? 'gjort' : q.merke ?? `+${q.poeng}`}</Tx> : null}
              </Pressable>
            ))}
          </View>
          {g.bonus?.map((b) => <Tx key={b.tekst} s={13} w={b.tatt ? '700' : '400'} farge={b.tatt ? '#249A46' : t.svak}>{b.tekst}</Tx>)}
        </View>
      ) : null}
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

export type Plakat = { tittel: string; symbol: string; oppgaver: { id: string; tittel: string }[] };
/** Plakaten på fridager og i ferien: gjøremålene har fri, bare «Ring meg»-oppgavene synes. Gjelder Gjøreliste og Husarbeid. */
export function usePlakat(): Plakat | null { return (useKilde('plakat').data as Plakat | null | undefined) ?? null; }
export function Plakaten({ plakat, x, lav }: { plakat: Plakat; x: Kryss; lav: boolean }) {
  const oppgaver = x.igjen(plakat.oppgaver);
  return (
    <LinearGradient colors={['#1B8468', '#0F6E57']} style={{ flex: 1 }}>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ flexGrow: 1, alignItems: 'center', justifyContent: 'center', padding: lav ? 14 : 20, gap: lav ? 2 : 8 }}>
        <View style={{ flexDirection: lav ? 'row' : 'column', alignItems: 'center', gap: lav ? 10 : 6 }}><Sym navn={plakat.symbol} str={lav ? 28 : 46} farge="#fff" /><Tx s={lav ? 27 : 36} w="800" farge="#fff" style={{ textAlign: 'center' }}>{plakat.tittel}</Tx></View>
        <Tx s={16} farge="#fff">Gjøremålene har fri</Tx>
        {oppgaver.map((o) => (
          <Pressable key={o.id} onPress={() => { void x.kryss({ id: o.id, tekst: o.tittel, husarbeid: false }); }} accessibilityRole="checkbox" accessibilityLabel={o.tittel} style={({ pressed }) => [{ alignSelf: 'stretch', minHeight: 44, borderRadius: 14, paddingHorizontal: 12, flexDirection: 'row', alignItems: 'center', gap: 10, backgroundColor: 'rgba(255,255,255,.18)' }, pressed && { opacity: 0.6 }]}>
            <Sym navn={x.nylig.includes(o.id) ? 'checkmark.circle.fill' : 'circle'} str={23} farge="#fff" /><Tx s={18} w="600" farge="#fff" style={{ flex: 1 }}>{o.tittel}</Tx>
          </Pressable>
        ))}
        <Pressable onPress={() => { void x.gjor('gjoremal.plakatNed', {}, 'Plakaten er tatt ned'); }} accessibilityRole="button" accessibilityLabel="Ta ned plakaten" style={({ pressed }) => [{ minHeight: 44, borderRadius: 22, borderWidth: 1, borderColor: '#fff', paddingHorizontal: 18, justifyContent: 'center', marginTop: lav ? 4 : 8 }, pressed && { opacity: 0.6 }]}><Tx s={16} w="600" fast farge="#fff">Ta ned plakaten</Tx></Pressable>
      </ScrollView>
    </LinearGradient>
  );
}

function Brikke({ symbol, tekst, farge, pil }: { symbol: string; tekst: string; farge: string; pil?: string }) {
  const t = useTema();
  return <View style={{ flexDirection: 'row', alignItems: 'center', gap: 5, borderRadius: 14, paddingHorizontal: 10, paddingVertical: 5, backgroundColor: t.flate }}><Sym navn={symbol} str={14} farge={farge} /><Tx s={14} w="600" fast>{tekst}</Tx>{pil ? <Sym navn={pil} str={12} farge={t.svak} /> : null}</View>;
}
/** Linja med ajour, andre ting og siden sist */
export function Statusbrikker({ p }: { p: Poeng }) {
  const a = p.ajour, s = p.sidenSist;
  if (!a && !p.andre && !s) return null;
  return <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6 }}>{p.andre ? <Brikke symbol="checkmark.circle.fill" tekst={`+${p.andre} andre`} farge="#34C759" /> : null}{a ? <Brikke symbol="target" tekst={a.tekst} farge="#30B0C7" pil={a.trend === undefined ? undefined : a.trend < 0 ? 'arrow.down' : a.trend > 0 ? 'arrow.up' : 'arrow.right'} /> : null}{s && s.pluss > 0 ? <Brikke symbol="sparkles" tekst={s.ny ? s.tekst : `Siden sist +${s.pluss}`} farge="#34C759" /> : null}</View>;
}
/** «Dagens strekning»: toget kjører mot dagsmålet, med en stasjon for hver fjerdedel (TrackView i Gjøreliste) */
function Strekning({ andel }: { andel: number }) {
  const t = useTema(), [b, settB] = useState(0), f = useMykt(Math.min(1, Math.max(0, andel))), farge = t.mork ? GRONN_MORK : GRONN, w = Math.max(0, b - 16), bunn = t.mork ? '#1C1C1E' : '#fff', spor = t.mork ? '#48484A' : '#C7C7CC';
  return (
    <View style={{ height: 58 }} onLayout={(h) => settB(h.nativeEvent.layout.width)} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      {b ? <>
        <Svg width={b} height={42} style={{ position: 'absolute' }}>
          <Line x1={8} y1={32} x2={8 + w} y2={32} stroke={spor} strokeWidth={4} strokeLinecap="round" strokeDasharray={[8, 4]} />
          {f > 0.001 ? <Line x1={8} y1={32} x2={8 + w * f} y2={32} stroke={farge} strokeWidth={4} strokeLinecap="round" /> : null}
          {[0, 0.25, 0.5, 0.75, 1].map((s) => <Circle key={s} cx={8 + w * s} cy={32} r={6.5} fill={f >= s ? farge : bunn} stroke={f >= s ? farge : spor} strokeWidth={3} />)}
        </Svg>
        {[0.25, 0.5, 0.75, 1].map((s) => <View key={s} style={{ position: 'absolute', top: 42, width: 40, left: s === 1 ? b - 40 : 8 + w * s - 20, alignItems: s === 1 ? 'flex-end' : 'center' }}><Tx s={12} w="600" svak fast>{s === 1 ? 'Mål' : String(s * 100)}</Tx></View>)}
        <View style={{ position: 'absolute', top: 1, left: Math.min(b - 26, Math.max(0, 8 + w * f - 13)) }}><Sym navn="train.side.front.car" str={26} farge={farge} /></View>
      </> : null}
    </View>
  );
}
function Strekningstopp({ p, m, stort }: { p: Poeng; m: NonNullable<Poeng['maal']>; stort?: boolean }) {
  const t = useTema(), neste = (Math.floor(p.idag / 25) + 1) * 25, oppgaver = m.enhet === 'oppgaver';
  return (
    <View style={{ gap: 4 }}>
      <Tx s={15} svak>{`${p.gjort} gjort`}</Tx>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10 }}>
        <Tx s={stort ? 90 : 58} w="800" fast farge={t.mork ? GRONN_MORK : GRONN} style={{ lineHeight: stort ? 96 : 62, fontVariant: ['tabular-nums'] }}>{p.idag}</Tx>
        <View style={{ flex: 1 }}>{oppgaver ? <><Tx s={18} w="600" svak>poeng</Tx><Tx s={18} w="600" svak>{`${m.verdi} av ${m.maal} unna`}</Tx></> : <Tx s={18} w="600" svak>{`av ${m.maal}`}</Tx>}</View>
        <HjemmeRing p={p} str={64} />
      </View>
      {p.sidenSist?.ny && p.sidenSist.pluss > 0 ? <View style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}><Sym navn="sparkles" str={15} farge="#34C759" /><Tx s={15} w="600" farge="#34C759" style={{ flex: 1 }}>{p.sidenSist.tekst}</Tx></View> : null}
      <Strekning andel={m.verdi / Math.max(1, m.maal)} />
      <Tx s={15} svak>{oppgaver ? `${m.tekst}.` : neste >= m.maal ? `${m.maal - p.idag} poeng igjen til målet.` : `Neste stasjon om ${neste - p.idag} poeng.`}</Tx>
    </View>
  );
}

/** Toppen i Tradisjonell, som i appen: tallet, dagsmålet som stripe og brikkene. Trykk på tallet viser ukas beste. */
export function Hero({ p, stort }: { p: Poeng; stort?: boolean }) {
  const t = useTema(), [beste, sett] = useState(false), m = p.maal;
  if (p.nadd ?? (!!m && m.verdi >= m.maal)) return (
    <LinearGradient colors={[...FLISFARGE.gronn]} style={{ borderRadius: 22, padding: 14, flexDirection: 'row', alignItems: 'center', gap: 10 }}>
      <View style={{ flex: 1, gap: 2 }}><Tx s={16} w="700" farge="#fff">Dagsmålet er nådd!</Tx><Tx s={stort ? 80 : 54} w="800" fast farge="#fff">{p.idag}</Tx><Tx s={15} w="600" farge="#fff">{`${p.gjort} gjort${p.andre ? ` og ${p.andre} andre ting` : ''}`}</Tx>{p.ajour?.linje && stort ? <Tx s={14} farge="rgba(255,255,255,.85)">{p.ajour.linje}</Tx> : null}</View>
      <HjemmeRing p={p} farge="#fff" />
    </LinearGradient>
  );
  if (p.topp === 'strekning' && m) return <Strekningstopp p={p} m={m} stort={stort} />;
  return (
    <View style={{ gap: 8 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10 }}>
        <Pressable onPress={() => sett(!beste && !!p.ukasBeste)} accessibilityRole="button" accessibilityLabel={`${p.idag} poeng i dag`} accessibilityHint="Viser ukas beste"><Tx s={stort ? 90 : 58} w="800" fast farge={t.mork ? GRONN_MORK : GRONN} style={{ lineHeight: stort ? 96 : 62, fontVariant: ['tabular-nums'] }}>{p.idag}</Tx></Pressable>
        <View style={{ flex: 1 }}><Tx s={17} w="600">{beste ? `Ukas beste er ${p.ukasBeste}` : 'poeng i dag'}</Tx><Tx s={14} svak>{m ? (m.enhet === 'oppgaver' ? `${m.verdi} av ${m.maal} oppgaver` : m.tekst) : `${p.gjort} gjort`}</Tx></View>
        <HjemmeRing p={p} str={64} />
      </View>
      {m ? <Stolpe andel={m.verdi / Math.max(1, m.maal)} hoyde={10} farge={t.mork ? GRONN_MORK : GRONN} /> : null}
      <Statusbrikker p={p} />
    </View>
  );
}
