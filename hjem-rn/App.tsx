import { sendMessage } from 'expo-brownfield';
import { useEffect, useState } from 'react';
import { StyleSheet, Text, useColorScheme, View } from 'react-native';

// Prøveveggen i React Native (Tor 28.12.2026): nye funksjoner skal kunne komme over nett.
export default function App() {
  const mork = useColorScheme() === 'dark';
  const [na, settNa] = useState(new Date());

  useEffect(() => {
    // Appen vet nå at koden kom i gang. Uten denne går den tilbake til koden som fulgte med.
    sendMessage({ type: 'klar' });
    const t = setInterval(() => settNa(new Date()), 1000);
    return () => clearInterval(t);
  }, []);

  const farge = { color: mork ? '#fff' : '#000' };
  return (
    <View style={s.flate}>
      <Text style={[s.klokke, farge]}>{na.toTimeString().slice(0, 8)}</Text>
      <Text style={[s.tekst, farge]}>React Native kjører</Text>
    </View>
  );
}

const s = StyleSheet.create({
  flate: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  klokke: { fontSize: 96, fontWeight: '700', fontVariant: ['tabular-nums'] },
  tekst: { fontSize: 28 },
});
