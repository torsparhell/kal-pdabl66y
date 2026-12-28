import { StyleSheet, Text, View } from 'react-native';

// Prøveveggen i React Native (Tor 28.12.2026): nye funksjoner skal kunne komme over nett.
// Dette er bare første prøve på at den lar seg bygge som bibliotek for Hjemme.
export default function App() {
  return (
    <View style={s.flate}>
      <Text style={s.tekst}>Prøveveggen i React Native</Text>
    </View>
  );
}

const s = StyleSheet.create({
  flate: { flex: 1, backgroundColor: '#000', alignItems: 'center', justifyContent: 'center' },
  tekst: { color: '#fff', fontSize: 28 },
});
