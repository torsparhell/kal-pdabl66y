import { Pressable, View } from 'react-native';
import type { Enhet } from '../../data';
import { Ikon, trykkLett, Tx, useBlekk } from '../verktoy';
import { borte, erPaa, type Gjor, lysfarge, romIkon, settFlere, styrke } from './hus';

type Rom = { navn: string; lys: Enhet[]; andre: Enhet[] };
/** Fordeler rommene i rekker, de med flest lamper får mest plass. Når de ekte målene er kjent, byttes bare denne. */
function oppsett(rom: Rom[], rekker: number) {
  const vekt = (r: Rom) => 1 + Math.min(3, r.lys.length) * 0.45;
  const ut: Rom[][] = Array.from({ length: rekker }, () => []), sum = Array(rekker).fill(0);
  for (const r of [...rom].sort((a, b) => vekt(b) - vekt(a))) { const i = sum.indexOf(Math.min(...sum)); ut[i].push(r); sum[i] += vekt(r); }
  return { rekker: ut.filter((x) => x.length), vekt };
}

/** Huset sett ovenfra. Rommene lyser i fargen lampene har nå. Trykk slår rommet av eller på. */
export function Plantegning({ rom, b, h, gjor }: { rom: Rom[]; b: number; h: number; gjor: Gjor }) {
  const f = useBlekk(), { rekker, vekt } = oppsett(rom, h < 160 ? (b < 500 && rom.length > 3 ? 2 : 1) : h < 420 ? (b > h * 1.6 ? 2 : 3) : 3), vegg = 4, rad = h / rekker.length;
  return (
    <View style={{ height: h, borderRadius: 14, borderCurve: 'continuous', borderWidth: vegg, borderColor: f.blekk, overflow: 'hidden' }}>
      {rekker.map((r, i) => (
        <View key={i} style={{ flex: 1, flexDirection: 'row', borderTopWidth: i ? vegg : 0, borderColor: f.blekk }}>
          {r.map((x, j) => {
            const paa = x.lys.filter(erPaa), s = paa.length ? Math.max(...paa.map(styrke)) / 100 : 0, robot = x.andre.some((e) => e.slag === 'stovsuger' && e.tilstand === 'cleaning'), bredde = ((b - 8) * vekt(x)) / r.reduce((a, y) => a + vekt(y), 0), liten = bredde < 96 || rad < 84;
            return (
              <Pressable key={x.navn} onPress={() => { trykkLett(); settFlere(gjor, x.lys.filter((e) => !borte(e)), !paa.length, `${x.navn}: lyset er ${paa.length ? 'av' : 'på'}`); }} accessibilityRole="switch" accessibilityState={{ checked: !!paa.length }} accessibilityLabel={x.navn}
                style={({ pressed }) => [{ flex: vekt(x), borderLeftWidth: j ? vegg : 0, borderColor: f.blekk, alignItems: 'center', justifyContent: 'center', padding: 3, gap: 2 }, pressed && { opacity: 0.7 }]}>
                {paa.length ? <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, backgroundColor: lysfarge(paa[0]), opacity: 0.45 + s * 0.55 }} /> : null}
                <Ikon navn={robot ? 'fan.fill' : romIkon(x.navn)} str={liten ? 20 : 28} farge={paa.length ? '#1C1C1E' : f.svak} />
                <Tx str={Math.max(12, Math.min(liten ? 14 : 20, bredde / (x.navn.length * 0.64)))} v="700" midt farge={paa.length ? '#1C1C1E' : undefined}>{x.navn}</Tx>
                {!liten ? <Tx str={15} v="600" midt farge={paa.length ? 'rgba(0,0,0,.65)' : undefined} svak>{paa.length ? `${Math.round(s * 100)} %` : 'Av'}</Tx> : null}
              </Pressable>
            );
          })}
        </View>
      ))}
    </View>
  );
}
