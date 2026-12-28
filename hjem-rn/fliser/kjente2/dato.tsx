import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { fraDag, Kn, MND, storBokstav, Tx, useBlekk } from './verktoy';

/** En måned å velge dag i, rett på flisa */
export function Manedsrute({ valgt, start, idag, velg, fraIdag }: { valgt?: string; start: string; idag: string; velg: (d: string) => void; fraIdag?: boolean }) {
  const b = useBlekk(), s = fraDag(start);
  const [m, settM] = useState({ a: s.getFullYear(), m: s.getMonth() });
  const bla = (n: number) => settM((x) => { const d = new Date(x.a, x.m + n, 1); return { a: d.getFullYear(), m: d.getMonth() }; });
  const tomme = (new Date(m.a, m.m, 1).getDay() + 6) % 7, antall = new Date(m.a, m.m + 1, 0).getDate(), bredde = '14.28%' as const;
  return (
    <View style={{ backgroundColor: b.felt, borderRadius: 20, borderCurve: 'continuous', padding: 12 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center' }}><Kn ikon="chevron.left" navn="Forrige måned" trykk={() => bla(-1)} /><Tx str={20} v="700" midt stil={{ flex: 1 }}>{`${storBokstav(MND[m.m])} ${m.a}`}</Tx><Kn ikon="chevron.right" navn="Neste måned" trykk={() => bla(1)} /></View>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', paddingTop: 6 }}>
        {['ma', 'ti', 'on', 'to', 'fr', 'lø', 'sø'].map((x) => <View key={x} style={{ width: bredde }}><Tx str={14} v="600" svak midt>{x}</Tx></View>)}
        {Array.from({ length: tomme }, (_, i) => <View key={'t' + i} style={{ width: bredde, height: 44 }} />)}
        {Array.from({ length: antall }, (_, i) => {
          const d = `${m.a}-${String(m.m + 1).padStart(2, '0')}-${String(i + 1).padStart(2, '0')}`, er = d === valgt, av = fraIdag && d < idag;
          return <Pressable key={d} disabled={av} onPress={() => velg(d)} accessibilityRole="button" accessibilityLabel={`${i + 1}. ${MND[m.m]}`} accessibilityState={{ selected: er }} style={{ width: bredde, height: 44, alignItems: 'center', justifyContent: 'center', opacity: av ? 0.35 : 1 }}><View style={{ width: 38, height: 38, borderRadius: 19, alignItems: 'center', justifyContent: 'center', backgroundColor: er ? b.blekk : d === idag ? b.strek : 'transparent' }}><Tx str={18} v="600" farge={er ? b.motsatt : undefined}>{i + 1}</Tx></View></Pressable>;
        })}
      </View>
    </View>
  );
}
