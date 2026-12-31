import { useState } from 'react';
import { Keyboard, Pressable, ScrollView, TextInput, View } from 'react-native';
import { useDelt, useNyttaar } from '../fliser/nyttaar';
import { Ikon } from '../felles';
import { feir, Hake, Ton, useMyktVed, useNye } from '../kryss';
import { Tk, useFarger } from '../meny/deler';
import { PLASS, Skall, useMaal } from './skall';

// Nyttårslista på telefonen (Tor 31.12.2026): legge til og krysse av. Midlertidig, fjernes etter nyttår.
export function NyttaarTelefon({ lukk }: { lukk: () => void }) {
  const n = useNyttaar(true), f = useFarger(), m = useMaal(), [tekst, settTekst] = useState(''), [feil, settFeil] = useState(false);
  const { vises, holdt, skjult } = useDelt(n);
  const ny = useNye()(n.rader.map((r) => r.id));
  useMyktVed(vises.map((r) => r.id).join());
  const legg = () => {
    const t = tekst.trim();
    if (!t) { Keyboard.dismiss(); return; }
    settTekst(''); settFeil(false);
    n.leggTil(t).catch(() => { settTekst(t); settFeil(true); });
  };
  return (
    <Skall tittel="Før midnatt" tilbake={lukk} under={<Tk s={15} svak>{`${n.rader.filter((r) => !r.done).length} igjen. Nye havner også i Tody`}</Tk>}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: PLASS, paddingBottom: 8 }}>
        <TextInput value={tekst} onChangeText={settTekst} onSubmitEditing={legg} placeholder="Ny oppgave" placeholderTextColor="#8E8E93" returnKeyType="done" blurOnSubmit={false}
          style={{ flex: 1, height: 46, borderRadius: 12, paddingHorizontal: 14, fontSize: 18, color: f.tekst, borderWidth: 1, borderColor: f.strek }} />
        <Pressable onPress={legg} accessibilityRole="button" accessibilityLabel="Legg til" style={({ pressed }) => [{ width: 46, height: 46, borderRadius: 23, backgroundColor: f.bla, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.6 }]}>
          <Ikon navn="plus" str={22} farge="#fff" />
        </Pressable>
      </View>
      {feil ? <Tk s={15} style={{ paddingHorizontal: PLASS, paddingBottom: 6 }}>Ikke lagret. Prøv igjen.</Tk> : null}
      <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{ paddingHorizontal: PLASS, paddingBottom: Math.max(24, m.bunn) }}>
        {vises.map((r) => (
          <Ton key={r.id} ny={ny(r.id)} stil={skjult.has(r.id) && { opacity: 0 }}><Pressable disabled={skjult.has(r.id)} onPress={(e) => { if (!r.done) feir(e); n.kryss(r); }} accessibilityRole="checkbox" accessibilityState={{ checked: r.done }} accessibilityLabel={r.tekst}
            style={{ minHeight: 48, flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 8, opacity: r.done && !holdt(r.id) ? 0.45 : 1 }}>
            <Hake paa={r.done}><Ikon navn={r.done ? 'checkmark.circle.fill' : 'circle'} str={24} farge={holdt(r.id) ? '#34C759' : r.done ? f.bla : f.tekst} /></Hake>
            <Tk s={17} style={{ flex: 1, textDecorationLine: r.done ? 'line-through' : 'none' }}>{r.tekst}</Tk>
          </Pressable></Ton>))}
      </ScrollView>
    </Skall>
  );
}
