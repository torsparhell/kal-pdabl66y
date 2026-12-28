import { Pressable, View } from 'react-native';
import { useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { ProfilTegning } from './kjente2/profiltegning';
import { Ikon, Kn, paa, passe, Ramme, tekstValg, Tx, useAngre, useNa } from './kjente2/verktoy';

type Profil = { id: string; navn: string; ikon: string; bunn: string; tekst: string };
/** Til profilene er hentet. Navnene og fargene er de appen starter med. */
const STANDARD: Profil[] = [{ id: 'Tor', navn: 'Tor', ikon: 'tram.fill', bunn: '#0A7AFF', tekst: '#FFFFFF' }, { id: 'Elisabeth', navn: 'Elisabeth', ikon: 'moon.stars.fill', bunn: '#1C1224', tekst: '#FFA8D9' }];
const hilsen = (t: number) => (t < 5 ? 'God natt' : t < 10 ? 'God morgen' : t < 18 ? 'Hei' : t < 23 ? 'God kveld' : 'God natt');

function Profiler(p: FlisProps) {
  const alle = (useKilde('profiler').data as Profil[] | undefined) ?? STANDARD, skjerm = useKilde('skjerm').data, na = useNa(60000);
  const { gjor, bobla } = useAngre();
  const aktiv = skjerm?.profil, look = tekstValg(p.valg.utseende, 'tegning'), stablet = !p.stor && p.b === 1 && p.h > 1;
  const luft = 8, B = (p.bredde - (stablet ? 0 : (alle.length - 1) * luft)) / (stablet ? 1 : alle.length), H = (p.hoyde - (stablet ? (alle.length - 1) * luft : 0)) / (stablet ? alle.length : 1);
  const bytt = (x: Profil) => { if (x.id !== aktiv) gjor('skjerm.profil', { id: x.id }, `Veggen viser ${x.navn}`, aktiv ? () => { gjor('skjerm.profil', { id: aktiv }); } : undefined); };
  return (
    <Ramme p={{ ...p, visTittel: false }} stil={{ slag: 'naken' }} luft={0} ytre={{ backgroundColor: 'transparent' }} under={bobla}>
      <View style={{ flex: 1, flexDirection: stablet ? 'column' : 'row', gap: luft }}>
        {alle.map((x) => {
          const er = x.id === aktiv, str = passe(x.navn, B - 40 - (B > 220 ? 44 : 0), H > 200 ? 54 : 30, 15);
          return (
            <Pressable key={x.id} onPress={() => bytt(x)} accessibilityRole="button" accessibilityLabel={x.navn} accessibilityState={{ selected: er }}
              style={({ pressed }) => [{ width: B, height: H, borderRadius: 28, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: x.bunn, opacity: er || !aktiv ? 1 : 0.8 }, pressed && { transform: [{ scale: 0.98 }] }]}>
              {look === 'tegning' ? <View style={{ position: 'absolute' }} pointerEvents="none"><ProfilTegning profil={x.id} bunn={x.bunn} tekst={x.tekst} b={B} h={H} /></View> : null}
              <View style={{ padding: 16, gap: 4 }}>
                <View style={{ flexDirection: 'row', gap: 10, alignItems: 'center' }}>{B > 150 ? <Ikon navn={x.ikon} str={Math.min(40, str * 0.9)} farge={x.tekst} /> : null}<Tx str={str} v="800" farge={x.tekst} stil={{ textShadowColor: x.bunn, textShadowRadius: 5 }}>{x.navn}</Tx></View>
                {er && (H > 120 || p.stor) && paa(p.valg.hilsen, true) && B > 200 ? <Tx str={p.stor ? 26 : 17} v="600" farge={x.tekst}>{`${hilsen(new Date(na).getHours())}!`}</Tx> : null}
                {p.stor ? <View style={{ flexDirection: 'row', paddingTop: 10 }}><Kn tekst="Tilpass" ikon="pencil" trykk={() => gjor('skjerm.aapneProfil', { id: x.id })} /></View> : null}
              </View>
              {er ? <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, borderRadius: 28, borderCurve: 'continuous', borderWidth: 4, borderColor: '#fff' }} /> : null}
            </Pressable>
          );
        })}
      </View>
    </Ramme>
  );
}

export const profil: FlisType = {
  type: 'profil', navn: 'Hvem ser på', ikon: 'person.2.fill', farge: '#0A7AFF', under: 'Bytt mellom Tor og Elisabeth', kategori: 'Oss', b: 1, h: 1, populær: 40,
  kilder: ['profiler', 'skjerm'], Flis: Profiler,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tegning', mulige: [{ v: 'tegning', navn: 'Med tegning' }, { v: 'enkel', navn: 'Bare farge og navn' }] },
    { id: 'hilsen', navn: 'Vis en hilsen', slag: 'bryter', standard: true },
  ],
};
