import { View } from 'react-native';
import { type Tilstand, useTilstand } from '../bro';
import { useKilde } from '../fliser/data';
import type { FlisType } from '../fliser/typer';
import { Flate, Ikon, T } from '../felles';

// Hva en flis viser når veggen er låst (Tor 28.12.2026 kl. 11.50): valget «Når veggen er låst» bak blyanten på hver flis.

export type NaarLaast = 'skjul' | 'litt' | 'alltid';
export type Synlighet = 'alt' | 'litt' | 'skjult';
export const NAARLAAST: { v: NaarLaast; navn: string }[] = [{ v: 'skjul', navn: 'Skjul innholdet' }, { v: 'litt', navn: 'Vis litt' }, { v: 'alltid', navn: 'Vis alltid' }];

/** Er veggen åpen (fingeren eller en knyttet enhet)? Besøk holder den låst. */
export function useAapen() { const t = useTilstand() as Tilstand & { aapen?: boolean; besok?: boolean }; return (t.profil === 'Tor' || t.profil === 'Elisabeth') && (t.aapen ?? t.naer) && !t.besok; }
export const naarLaast = (valg: Record<string, unknown>, kunNaer?: boolean): NaarLaast => {
  const v = valg.naarLaast;
  return v === 'skjul' || v === 'litt' || v === 'alltid' ? v : kunNaer ? 'skjul' : 'alltid';
};
export function useSynlighet(valg: Record<string, unknown>, kunNaer?: boolean): Synlighet {
  // Eget valg for Besøk, hvis han vil ha det ulikt
  const aapen = useAapen(), besok = !!(useTilstand() as { besok?: boolean }).besok, v = naarLaast(besok && valg.naarBesok ? { naarLaast: valg.naarBesok } : valg, kunNaer);
  return aapen || v === 'alltid' ? 'alt' : v === 'litt' ? 'litt' : 'skjult';
}

/** Fliser som tegner «litt» selv sier fra her: egetLitt('brev'). De andre får <Litt>, så ingenting vises ved en glipp. */
const egne = new Set<string>();
export const egetLitt = (type: string) => { egne.add(type); };
export const harEgetLitt = (type: string) => egne.has(type);

/** Bare navnet og symbolet, som en rolig flis. Ingen lås og ingen forklaring: gjestene skal ikke lure på noe. */
export function Skjult({ navn, ikon, farge, hoyde }: { navn: string; ikon: string; farge: string; hoyde: number }) {
  return (
    <Flate farge={farge} stil={{ alignItems: 'center', justifyContent: 'center' }}>
      <Ikon navn={ikon} str={Math.min(72, hoyde * 0.34)} farge="rgba(255,255,255,.5)" />
      <T style={{ fontSize: 22, fontWeight: '700', color: 'rgba(255,255,255,.85)', textAlign: 'center' }}>{navn}</T>
    </Flate>
  );
}
/** Navnet og hvor mange det er, aldri hva */
export function Litt({ t, navn, ikon, farge, hoyde }: { t: FlisType; navn: string; ikon: string; farge: string; hoyde: number }) {
  const k = useKilde(t.kilder[0] ?? '');
  if (k.status !== 'klar' || !Array.isArray(k.data)) return <Skjult navn={navn} ikon={ikon} farge={farge} hoyde={hoyde} />;
  return (
    <Flate farge={farge} ikon={ikon} tittel={navn}>
      <View style={{ flex: 1, justifyContent: 'center' }}><T maxFontSizeMultiplier={1} style={{ fontSize: Math.min(96, hoyde * 0.46), fontWeight: '800' }}>{k.data.length}</T></View>
    </Flate>
  );
}
