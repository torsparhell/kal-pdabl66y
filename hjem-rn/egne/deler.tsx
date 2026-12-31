import { feir } from '../kryss';
import type { GestureResponderEvent } from 'react-native';
import { createContext, type ReactNode, useContext } from 'react';
import { Pressable, StyleSheet, type StyleProp, type TextProps, useColorScheme, View, type ViewStyle } from 'react-native';
import { Flate, Ikon, T } from '../felles';

/** Fargene i en flis: hvit tekst på farge (livlig), eller kort som i appene (tradisjonell) */
export type Toner = { tekst: string; svak: string; bunn: string; sterk: string; paaSterk: string; strek: string };
const LIVLIG: Toner = { tekst: '#fff', svak: 'rgba(255,255,255,.78)', bunn: 'rgba(255,255,255,.2)', sterk: '#fff', paaSterk: '#111', strek: 'rgba(255,255,255,.22)' };
const Tone = createContext<Toner>(LIVLIG);
export const useToner = () => useContext(Tone);

export function lys(hex: string) { const n = parseInt(hex.slice(1), 16); return '#' + [16, 8, 0].map((d) => Math.round(((n >> d) & 255) * 0.55 + 255 * 0.45).toString(16).padStart(2, '0')).join(''); }
export function toner(farge: string, livlig: boolean, mork: boolean): Toner {
  if (livlig) return LIVLIG;
  const f = mork ? lys(farge) : farge;
  return mork ? { tekst: '#fff', svak: '#A5A5AD', bunn: 'rgba(255,255,255,.12)', sterk: f, paaSterk: '#111', strek: '#3D3D41' } : { tekst: '#111', svak: '#5F5F65', bunn: 'rgba(0,0,0,.07)', sterk: f, paaSterk: '#fff', strek: '#DADADF' };
}

/** Ramma til flisene i denne gruppa. `hoyre` står øverst til høyre, `tittel` kan være slått av. */
export function Ramme({ farge, livlig, ikon, tittel, hoyre, children, stil }: { farge: string; livlig: boolean; ikon?: string; tittel?: string; hoyre?: ReactNode; children: ReactNode; stil?: ViewStyle }) {
  const mork = useColorScheme() === 'dark';
  const t = toner(farge, livlig, mork);
  return (
    <Tone.Provider value={t}>
      <Flate farge={livlig ? farge : mork ? '#1C1C1E' : '#FFFFFF'} stil={{ gap: 0, ...stil }}>
        {tittel || hoyre ? (
          <View style={[st.topp, hoyre ? { minHeight: 44, marginBottom: 6 } : null]}>
            {tittel && ikon ? <Ikon navn={ikon} str={16} farge={livlig ? t.svak : t.sterk} /> : null}
            <T style={[st.tittel, { color: livlig ? t.svak : t.sterk }]}>{(tittel ?? '').toUpperCase()}</T>
            {hoyre}
          </View>
        ) : null}
        {children}
      </Flate>
    </Tone.Provider>
  );
}
/** Høyden på linja øverst når tittelen er på én linje */
export const TITTEL = 26;

export function Tx(p: TextProps & { svak?: boolean }) { const t = useToner(); const { svak, ...r } = p; return <T {...r} style={[{ color: svak ? t.svak : t.tekst }, p.style]} />; }

export function Knp({ tekst, ikon, trykk, sterk, av, stil, liten, str = 17 }: { str?: number; tekst: string; ikon?: string; trykk: (e?: GestureResponderEvent) => void; sterk?: boolean; av?: boolean; stil?: StyleProp<ViewStyle>; liten?: boolean }) {
  const t = useToner(), farge = sterk ? t.paaSterk : t.tekst;
  return (
    <Pressable onPress={(e) => { if (ikon === 'checkmark') feir(e); trykk(e); }} disabled={av} accessibilityRole="button" accessibilityLabel={tekst} accessibilityState={{ disabled: !!av }}
      style={({ pressed }) => [st.knapp, liten && { paddingHorizontal: 12 }, { backgroundColor: sterk ? t.sterk : t.bunn, opacity: av ? 0.45 : pressed ? 0.6 : 1 }, stil]}>
      {ikon && !liten ? <Ikon navn={ikon} str={str * 0.95} farge={farge} /> : null}
      <T style={{ fontSize: str, fontWeight: '600', color: farge, textAlign: 'center', flexShrink: 1 }}>{tekst}</T>
    </Pressable>
  );
}
export function Rund({ ikon, navn, trykk }: { ikon: string; navn: string; trykk: () => void }) {
  const t = useToner();
  return <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={navn} style={({ pressed }) => [st.rund, { backgroundColor: t.bunn }, pressed && { opacity: 0.6 }]}><Ikon navn={ikon} str={17} farge={t.tekst} /></Pressable>;
}
/** Tar trykket, så den store flisa ikke minimeres når han bommer på et felt */
export function TarTrykk({ children, stil }: { children: ReactNode; stil?: StyleProp<ViewStyle> }) { return <Pressable accessible={false} onPress={() => {}} style={[{ cursor: 'auto' } as ViewStyle, stil]}>{children}</Pressable>; }

const st = StyleSheet.create({
  topp: { flexDirection: 'row', alignItems: 'center', gap: 8, marginBottom: 6 },
  tittel: { flex: 1, fontSize: 15, lineHeight: 20, fontWeight: '700' },
  knapp: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7, minHeight: 44, paddingHorizontal: 16, borderRadius: 22 },
  rund: { width: 44, height: 44, borderRadius: 22, alignItems: 'center', justifyContent: 'center' },
});
