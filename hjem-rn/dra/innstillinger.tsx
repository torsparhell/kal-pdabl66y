import { StyleSheet, Switch, Text, useColorScheme, View } from 'react-native';
import { type DraValg, settDraValg, useDraValg } from './innstilling';

/** Bryterne til Innstillinger. Alle er av til Tor slår dem på. */
export function DraInnstillinger() {
  const v = useDraValg(), m = useColorScheme() === 'dark';
  const f = m ? { rad: '#2C2C2E', tekst: '#fff', svak: '#98989F', strek: '#3D3D41' } : { rad: '#fff', tekst: '#000', svak: '#6C6C70', strek: '#D8D8DC' };
  const rad = (id: keyof DraValg, navn: string, av = false) => (
    <View style={[st.rad, id !== 'paa' && { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: f.strek, paddingLeft: 32 }]}>
      <Text style={{ flex: 1, fontSize: 17, color: av ? f.svak : f.tekst }}>{navn}</Text>
      <Switch value={v[id]} disabled={av} onValueChange={(x) => settDraValg({ [id]: x })} accessibilityLabel={navn} />
    </View>
  );
  return (
    <View style={{ gap: 7 }}>
      <View style={{ backgroundColor: f.rad, borderRadius: 24, borderCurve: 'continuous', overflow: 'hidden' }}>
        {rad('paa', 'Dra mellom fliser')}
        {rad('epostTilGjoreliste', 'E-post til Gjøreliste', !v.paa)}
        {rad('epostTilFlis', 'Lag flis av e-post', !v.paa)}
      </View>
      <Text style={{ fontSize: 15, color: f.svak, paddingHorizontal: 16 }}>{v.paa ? 'Hold på en rad til den løsner, og dra den til en flis som lyser. Hold ellers på flisa for å redigere.' : 'Knappene i den store visningen gjør det samme.'}</Text>
    </View>
  );
}
const st = StyleSheet.create({ rad: { flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 52, paddingHorizontal: 16 } });
