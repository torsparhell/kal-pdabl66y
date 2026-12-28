import { LinearGradient } from 'expo-linear-gradient';
import { useState } from 'react';
import { Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { type Bilde, useKilde } from './data';
import { Kan } from './kan';
import type { FlisProps, FlisType } from './typer';
import { Utsnitt } from './kjente2/bilde';
import { dagnokkel, FONT, fraDag, Kn, MND, Ramme, tallValg, tekstValg, Tx, useAngre, useNa, Vent } from './kjente2/verktoy';

const siden = (n: number) => (n === 1 ? 'for ett år siden' : `for ${n} år siden`);

function DenneDagen(p: FlisProps) {
  const k = useKilde('dennedagen'), reserve = useKilde(k.status === 'mangler' ? 'bilder' : 'dennedagen'), kilde = k.status === 'mangler' ? reserve : k;
  const na = useNa(60000), idag = dagnokkel(na), d = fraDag(idag), { gjor, bobla } = useAngre(), [valgt, settValgt] = useState<string | null>(null);
  const alle = ((kilde.data ?? []) as Bilde[]).filter((b) => b.dato && b.dato.slice(0, 4) < idag.slice(0, 4));
  // Ingen fra akkurat i dag: tre dager til hver side, og flisa sier det
  const avstand = (b: Bilde) => { const x = fraDag(`${idag.slice(0, 4)}-${b.dato!.slice(5, 10)}`), n = Math.abs(Math.round((x.getTime() - d.getTime()) / 86400000)); return Math.min(n, 365 - n); };
  const akkurat = alle.filter((b) => avstand(b) === 0), rundt = alle.filter((b) => avstand(b) <= 3), vist = (akkurat.length ? akkurat : rundt).sort((a, b) => a.dato!.localeCompare(b.dato!));
  // Ett per år, det første. Bytter hvert minutt mellom årene.
  const aar = [...new Map(vist.map((b) => [b.dato!.slice(0, 4), b])).values()], look = tekstValg(p.valg.utseende, 'kant'), sek = Math.max(10, tallValg(p.valg.sekunder, 60));
  const merke = `${d.getDate()}. ${MND[d.getMonth()]}`;
  if (kilde.status !== 'klar' || !aar.length) return (
    <Ramme p={p} stil={{ slag: 'farge', farger: ['#5B3A1E', '#A8763E'] }} ikon="clock.fill" tittel="På denne dagen">
      {kilde.status !== 'klar' ? <Vent kilde={kilde} navn="bildene" koble="dennedagen" ikon="photo.on.rectangle.angled" tekst={`Bilder dere har tatt ${merke} tidligere år`} p={p} /> : <View style={{ flex: 1, justifyContent: 'center' }}><Tx str={p.h > 1 ? 44 : 34} v="800">{merke}</Tx><Tx str={18} svak>Ingen bilder fra denne dagen ennå. Ta et i dag, så dukker det opp neste år.</Tx></View>}
    </Ramme>
  );
  const b = aar.find((x) => x.id === valgt) ?? aar[Math.floor(na / (sek * 1000)) % aar.length], n = (x: Bilde) => Number(idag.slice(0, 4)) - Number(x.dato!.slice(0, 4)), over = akkurat.length ? 'På denne dagen' : 'Rundt denne dagen';
  const knapper = (x: Bilde) => <View style={{ flexDirection: 'row', gap: 8 }}><Kan navn="beskjed.medBilde"><Kn tekst="Som beskjed" ikon="paperplane.fill" trykk={() => gjor('beskjed.medBilde', { adresse: x.adresse }, 'Bildet henger som beskjed')} /></Kan><Kn ikon="heart.fill" navn="Legg i favoritter" trykk={() => gjor('bilder.hjerte', { id: x.id, paa: true }, 'Lagt i favoritter')} /><Kan navn="vegg.visBilde"><Kn tekst="Alle veggene" ikon="square.grid.2x2.fill" trykk={() => gjor('vegg.visBilde', { id: x.id }, 'Bildet vises på alle veggene')} /></Kan></View>;
  if (p.stor) {
    const kol = Math.min(aar.length, 4), H = p.hoyde, bred = valgt ? p.bredde : (p.bredde - (kol - 1) * 6) / kol;
    return (
      <Ramme p={{ ...p, visTittel: false }} stil={{ slag: 'naken' }} luft={0} under={bobla}>
        {valgt ? <><Utsnitt bilde={b} b={p.bredde} h={H} hele tid={300} /><View style={{ position: 'absolute', left: 18, top: 14 }}><Kn tekst="Alle årene" ikon="square.grid.2x2.fill" trykk={() => settValgt(null)} /></View><View style={{ position: 'absolute', left: 20, right: 18, bottom: 18, flexDirection: 'row', alignItems: 'flex-end' }} pointerEvents="box-none"><View style={{ flex: 1 }} pointerEvents="none"><Skygget aar={b.dato!.slice(0, 4)} under={[siden(n(b)), b.sted].filter(Boolean).join(', ')} str={60} /></View>{knapper(b)}</View></>
          : <ScrollView horizontal showsHorizontalScrollIndicator={false}><View style={{ flexDirection: 'row', gap: 6 }}>{aar.map((x) => <Pressable key={x.id} onPress={() => settValgt(x.id)} accessibilityRole="button" accessibilityLabel={`Vis ${x.dato!.slice(0, 4)}`}><Utsnitt bilde={x} b={bred} h={H} tid={300} /><LinearGradient colors={['rgba(0,0,0,0)', 'rgba(0,0,0,.75)']} style={[StyleSheet.absoluteFill, { top: H - 170 }]} /><View style={{ position: 'absolute', left: 16, right: 10, bottom: 18 }}><Skygget aar={x.dato!.slice(0, 4)} under={siden(n(x))} str={kol > 3 ? 46 : 58} />{x.sted ? <Tx str={18}>{x.sted}</Tx> : null}</View></Pressable>)}</View></ScrollView>}
      </Ramme>
    );
  }
  const B = p.bredde, H = p.hoyde, lav = p.h === 1;
  if (look === 'polaroid') {
    const h = H - (lav ? 26 : 44), foto = h - (lav ? 34 : 58), w = Math.min(B - 60, foto * (lav ? 1.45 : 1.05)), sideTekst = p.b > 1;
    return (
      <Ramme p={{ ...p, visTittel: false }} stil={{ slag: 'farge', farger: ['#5B3A1E', '#A8763E'] }} luft={0} under={bobla}>
        <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 24 }}>
          <View style={{ width: w + 20, height: h, backgroundColor: '#FCFBF7', padding: 10, paddingBottom: 0, borderRadius: 4, transform: [{ rotate: '-2deg' }], shadowColor: '#000', shadowOpacity: 0.35, shadowRadius: 9, shadowOffset: { width: 0, height: 5 } }}><Utsnitt bilde={b} b={w} h={foto} /><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Tx str={lav ? 16 : 22} farge="#3B332B" font={FONT.hand}>{`${merke} ${b.dato!.slice(0, 4)}`}</Tx></View></View>
          {sideTekst ? <View style={{ flexShrink: 1, maxWidth: B - w - 90 }}><Skygget aar={b.dato!.slice(0, 4)} under={siden(n(b))} str={lav ? 48 : 64} />{b.sted ? <Tx str={20}>{b.sted}</Tx> : null}</View> : null}
        </View>
      </Ramme>
    );
  }
  return (
    <Ramme p={{ ...p, visTittel: false }} stil={{ slag: 'naken' }} luft={0} under={bobla}>
      <Utsnitt bilde={b} b={B} h={H} />
      <LinearGradient pointerEvents="none" colors={['rgba(0,0,0,.35)', 'rgba(0,0,0,0)', 'rgba(0,0,0,.72)']} locations={[0, 0.4, 1]} style={StyleSheet.absoluteFill} />
      {p.visTittel ? <View pointerEvents="none" style={{ position: 'absolute', left: 16, top: 14 }}><Tx str={15} v="700">{over.toUpperCase()}</Tx></View> : null}
      <View pointerEvents="none" style={{ position: 'absolute', left: 16, right: 16, bottom: 12 }}><Skygget aar={b.dato!.slice(0, 4)} under={[siden(n(b)), b.sted].filter(Boolean).join(', ')} str={lav ? 44 : 64} /></View>
    </Ramme>
  );
}
function Skygget({ aar, under, str }: { aar: string; under: string; str: number }) { const s = { textShadowColor: 'rgba(0,0,0,.5)', textShadowRadius: 8 }; return <><Tx str={str} v="800" tall stil={{ ...s, lineHeight: str * 1.04 }}>{aar}</Tx><Tx str={Math.max(16, str * 0.32)} v="600" stil={s}>{under}</Tx></>; }

export const dennedagen: FlisType = {
  type: 'dennedagen', navn: 'På denne dagen', ikon: 'clock.fill', farge: '#8A5A2B', under: 'Bilder fra samme dato tidligere år', kategori: 'Musikk og bilder', b: 1, h: 2, populær: 76,
  kilder: ['dennedagen', 'bilder'], Flis: DenneDagen,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'kant', mulige: [{ v: 'kant', navn: 'Helt ut til kanten' }, { v: 'polaroid', navn: 'Polaroid' }] },
    { id: 'sekunder', navn: 'Hvert år vises', slag: 'ett', standard: '60', mulige: [{ v: '20', navn: '20 sekunder' }, { v: '60', navn: '1 minutt' }, { v: '3600', navn: '1 time' }] },
  ],
};
