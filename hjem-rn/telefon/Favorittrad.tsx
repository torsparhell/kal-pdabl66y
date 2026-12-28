import { Pressable, ScrollView, View } from 'react-native';
import { Ikon } from '../felles';
import { Tk, useFarger } from '../meny/deler';
import { finnType } from '../meny/katalog';
import { useLager } from '../meny/lager';
import { type Favoritt, favoritter, favorittnavn, fjernFavoritt } from './favoritt';
import { Levende } from './levende';

/** Favorittene, tegnet med hans egne valg. Den samme raden øverst i «Velg» på telefonen og i «Legg til» på iPaden. `tilpass`: telefonen kan endre før sending. */
export function Favorittrad({ b, velg, tilpass, luft = 0 }: { /** Bredden på hver */ b: number; velg: (f: Favoritt) => void; tilpass?: (f: Favoritt) => void; luft?: number }) {
  useLager();
  const c = useFarger(), l = favoritter(), h = Math.round((b * 170) / 346);
  if (!l.length) return null;
  const knapp = (ikon: string, navn: string, farge: string, trykk: () => void) => <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={navn} style={({ pressed }) => [{ width: 40, height: 44, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Ikon navn={ikon} str={18} farge={farge} /></Pressable>;
  return (
    <View style={{ gap: 6 }}>
      <Tk s={16} fet style={{ paddingHorizontal: luft }}>Favoritter</Tk>
      <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ paddingHorizontal: luft, gap: 12 }} keyboardShouldPersistTaps="handled">
        {l.map((f) => { const navn = favorittnavn(f); return (
          <View key={f.id} style={{ width: b }}>
            <Pressable onPress={() => velg(f)} accessibilityRole="button" accessibilityLabel={`Legg favoritten ${navn} på veggen`} style={({ pressed }) => [{ height: h, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.6 }]}><Levende t={finnType(f.type)!} b={f.b} h={f.h} valg={f.valg} bredde={b} hoyde={h} stille /></Pressable>
            <View style={{ flexDirection: 'row', alignItems: 'center' }}><Tk s={15} style={{ flex: 1 }}>{navn}</Tk>{tilpass ? knapp('slider.horizontal.3', `Tilpass ${navn} først`, c.svak, () => tilpass(f)) : null}{knapp('star.fill', `Fjern ${navn} fra favorittene`, '#E0A100', () => fjernFavoritt(f))}</View>
          </View>); })}
      </ScrollView>
    </View>
  );
}
