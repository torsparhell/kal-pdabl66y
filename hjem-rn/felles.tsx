import { LinearGradient } from 'expo-linear-gradient';
import { SymbolView } from 'expo-symbols';
import type { ReactNode } from 'react';
import { Pressable, StyleSheet, Text, type TextProps, View, type ViewStyle } from 'react-native';

export const FARGER = ['#5E3AA8', '#1F7A4D', '#8A6A00', '#A8432A', '#1C4E80', '#8E2F63', '#0F6E6E', '#3A3A3C'];

/** Veggen har faste mål, så teksten følger bare litt med på skriftstørrelsen i systemet */
export function T(p: TextProps) { return <Text maxFontSizeMultiplier={1.2} {...p} style={[s.tekst, p.style]} />; }

export function Ikon({ navn, str = 18, farge = '#fff' }: { navn: string; str?: number; farge?: string }) {
  return <SymbolView name={navn as any} size={str} tintColor={farge} />;
}

function lysere(hex: string) {
  const n = parseInt(hex.slice(1), 16);
  return '#' + [16, 8, 0].map((d) => Math.min(255, Math.round(((n >> d) & 255) * 1.12 + 14)).toString(16).padStart(2, '0')).join('');
}

/** Ramma til en flis: samme hjørner, luft og tittel som de andre flisene på veggen */
export function Flate({ farge, ikon, tittel, children, stil }: { farge: string; ikon?: string; tittel?: string; children: ReactNode; stil?: ViewStyle }) {
  return (
    <LinearGradient colors={[farge, lysere(farge)]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={[s.flate, stil]}>
      {tittel ? <View style={s.rad}>{ikon ? <Ikon navn={ikon} str={16} farge="rgba(255,255,255,.75)" /> : null}<T style={s.tittel}>{tittel.toUpperCase()}</T></View> : null}
      {children}
    </LinearGradient>
  );
}

export function Knapp({ tekst, ikon, trykk, sterk }: { tekst: string; ikon?: string; trykk: () => void; sterk?: boolean }) {
  return (
    <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={tekst} hitSlop={6}
      style={({ pressed }) => [s.knapp, sterk && { backgroundColor: '#fff' }, pressed && { opacity: 0.6 }]}>
      {ikon ? <Ikon navn={ikon} str={15} farge={sterk ? '#000' : '#fff'} /> : null}
      <T style={[s.knappTekst, sterk && { color: '#000' }]}>{tekst}</T>
    </Pressable>
  );
}

export const s = StyleSheet.create({
  tekst: { color: '#fff', fontSize: 20, fontFamily: 'ui-rounded' },
  tittel: { fontSize: 15, fontWeight: '700', color: 'rgba(255,255,255,.75)', flexShrink: 1, marginRight: 34 },
  flate: { flex: 1, borderRadius: 28, borderCurve: 'continuous', padding: 16, gap: 8, overflow: 'hidden' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  knapp: { flexDirection: 'row', alignItems: 'center', gap: 6, paddingHorizontal: 14, minHeight: 40, borderRadius: 20, backgroundColor: 'rgba(255,255,255,.2)' },
  knappTekst: { fontSize: 17, fontWeight: '600' },
});
