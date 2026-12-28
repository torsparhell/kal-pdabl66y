import { type ReactNode, useEffect, useMemo } from 'react';
import { BackHandler, PanResponder, Platform, Pressable, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import { useTilstand } from '../bro';
import { Ikon } from '../felles';
import { Bobla, Tk, tikk, useFarger } from '../meny/deler';

// Rammen rundt sidene på telefonen. På iPhone Duos ytre skjerm står knappene i søylen til høyre. Ellers: tilbake og tittel øverst,
// hovedknappen med tekst nederst. Innholdet er det samme.

export type Knapp = { ikon: string; navn: string; trykk: () => void; av?: boolean; paa?: boolean; gul?: boolean };
/** Trygge kanter fra appen. `soyle`: bredden på søylen og hvor langt ned klokka og kameraet går. */
type Kant = { topp?: number; bunn?: number; venstre?: number; hoyre?: number; soyle?: { b: number; topp: number } };
export function useMaal() {
  const { width, height } = useWindowDimensions(), k = ((useTilstand() as { kant?: Kant }).kant ?? {}) as Kant;
  const soyle = Platform.OS === 'android' ? null : k.soyle ?? (width >= 440 && height < 760 ? { b: 66, topp: 12 } : null), v = k.venstre ?? 0, h = soyle ? 0 : k.hoyre ?? 0;
  return { soyle, topp: k.topp ?? 0, bunn: k.bunn ?? 0, venstre: v, bredde: width - v - (soyle?.b ?? h), hoyde: height, hoyre: h };
}
const LUFT = 14;
export const PLASS = LUFT;

export function Skall({ tittel, under, tilbake, midt = [], hoved, valgt, children }: { tittel: string; under?: ReactNode; tilbake?: () => void; midt?: Knapp[]; /** Blå, nederst */ hoved?: Knapp; /** Nederst uten å være blå */ valgt?: Knapp; children: ReactNode }) {
  const f = useFarger(), m = useMaal();
  useEffect(() => { if (!tilbake) return; const l = BackHandler.addEventListener('hardwareBackPress', () => { tilbake(); return true; }); return () => l.remove(); }, [tilbake]);
  const kant = useMemo(() => PanResponder.create({ onMoveShouldSetPanResponder: (_, g) => g.dx > 12 && Math.abs(g.dy) < g.dx, onPanResponderRelease: (_, g) => { if (g.dx > 70) tilbake?.(); } }), [tilbake]);
  const rund = (k: Knapp, stor?: boolean) => (
    <Pressable key={k.navn} onPress={() => { tikk(); k.trykk(); }} disabled={k.av} accessibilityRole="button" accessibilityLabel={k.navn} accessibilityState={{ disabled: !!k.av, selected: !!k.paa }} hitSlop={4}
      style={({ pressed }) => [{ width: stor ? 54 : 46, height: stor ? 54 : 46, borderRadius: 27, alignItems: 'center', justifyContent: 'center', backgroundColor: stor || k.paa ? f.bla : f.mork ? f.fyll : '#fff' }, (pressed || k.av) && { opacity: k.av ? 0.35 : 0.6 }]}>
      <Ikon navn={k.ikon} str={stor ? 23 : 20} farge={stor || k.paa ? '#fff' : k.gul ? '#E0A100' : f.tekst} />
    </Pressable>
  );
  const hode = <View style={{ flex: 1 }}><Text accessibilityRole="header" style={{ fontSize: 28, fontWeight: '700', color: f.tekst, letterSpacing: -0.4 }}>{tittel}</Text>{typeof under === 'string' ? <Tk s={15} svak>{under}</Tk> : under}</View>;
  return (
    <View style={{ flex: 1, backgroundColor: f.mork ? '#000' : f.bak, flexDirection: 'row', paddingLeft: m.venstre, paddingRight: m.hoyre }}>
      <View style={{ flex: 1 }}>
        {m.soyle ? <View style={{ flexDirection: 'row', paddingHorizontal: LUFT, paddingTop: Math.max(12, m.topp), paddingBottom: 8 }}>{hode}</View>
          : <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: LUFT, paddingTop: m.topp + 8, paddingBottom: 8 }}>{tilbake ? rund({ ikon: Platform.OS === 'android' ? 'arrow.left' : 'chevron.left', navn: 'Tilbake', trykk: tilbake }) : null}{hode}{midt.map((k) => rund(k))}</View>}
        <View style={{ flex: 1 }}>{children}</View>
        {!m.soyle && (hoved || valgt) ? (
          <View style={{ paddingHorizontal: LUFT, paddingTop: 8, paddingBottom: Math.max(12, m.bunn), borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: f.strek }}>
            {[hoved, valgt].filter((k): k is Knapp => !!k).map((k) => (
              <Pressable key={k.navn} onPress={() => { tikk(); k.trykk(); }} disabled={k.av} accessibilityRole="button" accessibilityLabel={k.navn} accessibilityState={{ disabled: !!k.av }} style={({ pressed }) => [{ minHeight: 50, borderRadius: 25, flexDirection: 'row', gap: 8, alignItems: 'center', justifyContent: 'center', backgroundColor: k === hoved ? f.bla : f.fyll }, (pressed || k.av) && { opacity: k.av ? 0.4 : 0.6 }]}>
                <Ikon navn={k.ikon} str={18} farge={k === hoved ? '#fff' : f.tekst} /><Text style={{ fontSize: 18, fontWeight: '600', color: k === hoved ? '#fff' : f.tekst }}>{k.navn}</Text>
              </Pressable>))}
          </View>
        ) : null}
        <Bobla bunn={m.soyle ? 16 : hoved || valgt ? 84 + m.bunn : 20 + m.bunn} />
      </View>
      {m.soyle ? (
        <View style={{ width: m.soyle.b, paddingTop: m.soyle.topp, paddingBottom: Math.max(16, m.bunn), alignItems: 'center', justifyContent: 'space-between' }}>
          <View style={{ gap: 12, alignItems: 'center' }}>{tilbake ? rund({ ikon: 'chevron.left', navn: 'Tilbake', trykk: tilbake }) : null}{midt.map((k) => rund(k))}</View>
          <View style={{ gap: 12, alignItems: 'center' }}>{valgt ? rund(valgt) : null}{hoved ? rund(hoved, true) : null}</View>
        </View>
      ) : null}
      {tilbake ? <View {...kant.panHandlers} style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: 16 }} /> : null}
    </View>
  );
}
