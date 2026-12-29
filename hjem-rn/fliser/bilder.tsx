import { LinearGradient } from 'expo-linear-gradient';
import { useMemo, useRef, useState } from 'react';
import { Animated, FlatList, PanResponder, Pressable, StyleSheet, View } from 'react-native';
import { type Bilde, useKilde } from './data';
import { Kan } from './kan';
import type { FlisProps, FlisType } from './typer';
import { Utsnitt } from './kjente2/bilde';
import { datoTekst, FONT, Ikon, Kn, klokke, paa, Ramme, st, tallValg, tekstValg, Tomt, Tx, useAngre, useLokke, useNa, Vent } from './kjente2/verktoy';

type Foto = Bilde & { hvem?: string[]; hjerte?: boolean };

/** Rekkefølgen er lik på alle skjermene og etter omstart: den regnes ut fra runden, ikke fra når flisa startet */
export function stokket(n: number, runde: number) {
  const r = Array.from({ length: n }, (_, i) => i);
  let f = (runde * 2654435761) >>> 0 || 1;
  for (let i = n - 1; i > 0; i--) { f = (Math.imul(f, 1664525) + 1013904223) >>> 0; const j = f % (i + 1); [r[i], r[j]] = [r[j], r[i]]; }
  return r;
}
const arstid = (m: number) => (m < 3 || m === 12 ? 0 : m < 6 ? 1 : m < 9 ? 2 : 3);

function Bilder(p: FlisProps) {
  const kilde = tekstValg(p.valg.kilde, 'ipad'), album = tekstValg(p.valg.album);
  // Eget album gir egen kilde, så to bildefliser kan vise hver sitt
  const k = useKilde(kilde === 'ipad' && !album ? 'bilder' : `bilder.${kilde}.${album}`) as { status: any; data?: Foto[]; feil?: string };
  const sek = Math.max(5, tallValg(p.valg.sekunder, 20));
  const na = useNa(Math.min(sek * 1000, 60000));
  const { gjor, vis, bobla } = useAngre();
  const [hopp, settHopp] = useState(0);
  const [rute, settRute] = useState(false);
  const [laast, settLaast] = useState<string | null>(null);
  const look = tekstValg(p.valg.utseende, 'kant'), utvalg = tekstValg(p.valg.utvalg, 'alle');
  const maned = new Date(na).getMonth() + 1;
  const bilder = useMemo(() => (k.data ?? []).filter((b) => {
    if (utvalg === 'monster' && !b.hvem?.includes('Monster')) return false;
    if (utvalg === 'oss' && !(b.hvem?.includes('Tor') && b.hvem.includes('Elisabeth'))) return false;
    if (utvalg === 'folk' && !b.hvem?.some((x) => x !== 'Monster')) return false;
    return !paa(p.valg.arstid) || !b.dato || arstid(+b.dato.slice(5, 7)) === arstid(maned);
  }), [k.data, utvalg, p.valg.arstid, maned]);
  const n = bilder.length;
  const steg = Math.floor(na / (sek * 1000)) + hopp;
  const hent = (i: number): Foto => { const s = steg + i, runde = Math.floor(s / n), j = ((s % n) + n) % n; return bilder[paa(p.valg.tilfeldig, true) ? stokket(n, runde)[j] : j]; };
  const zoom = useLokke(22000, paa(p.valg.zoom) && !p.stor, true);

  if (k.status !== 'klar' || !n) {
    const navn = { google: 'Google Foto', telefon: 'bildene på telefonen' }[kilde] ?? 'bildene';
    return <Ramme p={p} stil={{ slag: 'system' }} ikon="photo.on.rectangle.angled" tittel="Bilder" aksent="#A03BB0">{k.status !== 'klar' ? <Vent kilde={k} navn={navn} koble="bilder" ikon="photo.on.rectangle.angled" tekst="Velg album bak blyanten, så går bildene av seg selv" p={p} /> : <Tomt tekst={utvalg === 'monster' ? 'Fant ingen bilder av Monster ennå.' : 'Ingen bilder i albumet ennå.'} />}{kilde === 'google' ? <View style={{ flexDirection: 'row' }}><Kn tekst="Velg bilder" ikon="plus" trykk={() => gjor('bilder.velg', { kilde })} /></View> : null}</Ramme>;
  }
  const merke = (b: Foto) => [paa(p.valg.sted) ? b.sted : '', paa(p.valg.dato) && b.dato ? datoTekst(b.dato, true) : ''].filter(Boolean);

  if (p.stor) {
    const b = (laast && bilder.find((x) => x.id === laast)) || hent(0);
    const bla = (d: number) => { if (laast) { const i = bilder.findIndex((x) => x.id === laast); settLaast(bilder[(i + d + n) % n].id); } else settHopp((h) => h + d); };
    return (
      <Ramme p={p} stil={{ slag: 'naken' }} luft={0} under={bobla}>
        {rute ? (
          <FlatList data={bilder} key="rute" numColumns={5} keyExtractor={(x) => x.id} showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingTop: 72, gap: 4 }} columnWrapperStyle={{ gap: 4 }}
            renderItem={({ item }) => { const s = (p.bredde - 16) / 5; return <Pressable onPress={() => { settLaast(item.id); settRute(false); }} accessibilityRole="button" accessibilityLabel="Vis bildet"><Utsnitt bilde={item} b={s} h={s} tid={0} /></Pressable>; }} />
        ) : <Sveip bla={bla}><Utsnitt bilde={b} b={p.bredde} h={p.hoyde} tid={350} hele /></Sveip>}
        <LinearGradient pointerEvents="none" colors={['rgba(0,0,0,.6)', 'rgba(0,0,0,0)']} style={{ position: 'absolute', left: 0, right: 0, top: 0, height: 90 }} />
        <View style={[st.rad, { position: 'absolute', left: 16, top: 14, right: 150 }]} pointerEvents="box-none">
          <Kn tekst={rute ? 'Ett bilde' : 'Album'} ikon={rute ? 'photo' : 'square.grid.3x3.fill'} trykk={() => settRute(!rute)} />
          <Kan navn="bilder.selfie"><Kn tekst="Selfie" ikon="camera.fill" trykk={async () => { const s = await gjor('bilder.selfie', { kilde, album }); if (s.ok && !s.avbrutt) vis('Bildet er lagret'); }} /></Kan>
          {kilde === 'google' ? <Kn tekst="Velg bilder" ikon="plus" trykk={() => gjor('bilder.velg', { kilde })} /> : null}
          {laast && !rute ? <Kn tekst="Spill av" ikon="play.fill" trykk={() => settLaast(null)} /> : null}
        </View>
        {!rute ? (
          <>
            <LinearGradient pointerEvents="none" colors={['rgba(0,0,0,0)', 'rgba(0,0,0,.65)']} style={{ position: 'absolute', left: 0, right: 0, bottom: 0, height: 110 }} />
            <View style={[st.rad, { position: 'absolute', left: 20, right: 16, bottom: 16 }]} pointerEvents="box-none">
              <View style={{ flex: 1 }} pointerEvents="none">{b.sted ? <Tx str={26} v="700">{b.sted}</Tx> : null}{b.dato ? <Tx str={18} svak>{datoTekst(b.dato, true)}</Tx> : null}</View>
              <Kn ikon={b.hjerte ? 'heart.fill' : 'heart'} navn="Hjerte på bildet" trykk={() => gjor('bilder.hjerte', { id: b.id, paa: !b.hjerte }, b.hjerte ? 'Hjertet er tatt bort' : 'Lagt i favoritter')} />
              <Kan navn="beskjed.medBilde"><Kn tekst="Som beskjed" ikon="paperplane.fill" trykk={() => gjor('beskjed.medBilde', { adresse: b.adresse }, 'Bildet henger som beskjed')} /></Kan>
              <Kn ikon="chevron.left" navn="Forrige bilde" trykk={() => bla(-1)} /><Kn ikon="chevron.right" navn="Neste bilde" trykk={() => bla(1)} />
            </View>
          </>
        ) : null}
      </Ramme>
    );
  }

  const B = p.bredde, H = p.hoyde, vedBehov = tekstValg(p.valg.plass, 'fyll') === 'hele';
  if (look === 'polaroid' || look === 'bunke') {
    const lav = H < 220, bred = p.b > 1, tekstH = lav ? 30 : 56;
    const antall = look === 'polaroid' && !(bred && lav) ? 1 : Math.min(3, n);
    const side = H - (lav ? 24 : 40), bildeH = Math.min(side - tekstH - 10, bred && antall > 1 ? (B - 120) / 3 : 9999), hele = bildeH + tekstH + 10;
    const bredde = Math.min(B - 50, bildeH * (lav ? 1.4 : bred && antall === 1 ? 1.6 : 1.06));
    const steg = !bred || antall === 1 ? 0 : look === 'polaroid' ? bredde + 34 : bredde * 0.8;
    return (
      <Ramme p={p} stil={{ slag: 'farge', farger: ['#5B4636', '#8A6B4F'] }} luft={0}>
        {Array.from({ length: antall }, (_, i) => antall - 1 - i).map((i) => {
          const b = hent(i), forskyv = steg ? (i - 1) * -steg : i * 10;
          return (
            <View key={i} pointerEvents="none" style={{ position: 'absolute', left: (B - bredde - 20) / 2 + forskyv, top: (H - hele) / 2 + (steg ? (i % 2) * 6 - 3 : i * -4), width: bredde + 20, height: hele, backgroundColor: '#FCFBF7', padding: 10, paddingBottom: 0, borderRadius: 4, transform: [{ rotate: `${[-2, 4, -5][i]}deg` }], shadowColor: '#000', shadowOpacity: 0.35, shadowRadius: 9, shadowOffset: { width: 0, height: 5 } }}>
              <Utsnitt bilde={b} b={bredde} h={bildeH} heleVedBehov={vedBehov} />
              <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Tx str={lav ? 15 : 20} farge="#3B332B" font={FONT.hand} midt>{[b.sted, b.dato?.slice(0, 4)].filter(Boolean).join(' ')}</Tx></View>
            </View>
          );
        })}
        <Klokke paa={paa(p.valg.klokke)} />
      </Ramme>
    );
  }
  if (look === 'collage' && n > 2) {
    const bred = B > H, stor = bred ? { b: B * 0.62 - 3, h: H } : { b: B, h: H * 0.6 - 3 }, liten = bred ? { b: B * 0.38 - 3, h: H / 2 - 3 } : { b: B / 2 - 3, h: H * 0.4 - 3 };
    return (
      <Ramme p={p} stil={{ slag: 'naken' }} luft={0}>
        <View style={{ flexDirection: bred ? 'row' : 'column', gap: 6 }} pointerEvents="none"><Utsnitt bilde={hent(0)} {...stor} heleVedBehov={vedBehov} /><View style={{ flexDirection: bred ? 'column' : 'row', gap: 6 }}><Utsnitt bilde={hent(1)} {...liten} heleVedBehov={vedBehov} /><Utsnitt bilde={hent(2)} {...liten} heleVedBehov={vedBehov} /></View></View>
        <Klokke paa={paa(p.valg.klokke)} />
      </Ramme>
    );
  }
  const b = hent(0), m = merke(b), under = paa(p.valg.teksten);
  return (
    <Ramme p={p} stil={{ slag: 'naken' }} luft={0} gap={0} ytre={under ? { backgroundColor: '#1C1C1E' } : undefined}>
      <Animated.View pointerEvents="none" style={{ flex: 1, overflow: 'hidden', transform: [{ scale: zoom.interpolate({ inputRange: [0, 1], outputRange: [1, 1.14] }) }] }}><Utsnitt bilde={b} b={B} h={under && m.length ? H - 44 : H} heleVedBehov={vedBehov} hele={p.b === 3 && p.h === 4} /></Animated.View>
      {m.length && under ? <View style={{ height: 44, justifyContent: 'center', paddingHorizontal: 18, backgroundColor: '#1C1C1E' }} pointerEvents="none"><Tx str={17} v="600">{m.join(' · ')}</Tx></View> : null}
      {m.length && !under ? (
        <>
          <LinearGradient pointerEvents="none" colors={['rgba(0,0,0,0)', 'rgba(0,0,0,.6)']} style={[StyleSheet.absoluteFill, { top: H - 80 }]} />
          <View pointerEvents="none" style={{ position: 'absolute', left: 18, right: 18, bottom: 12 }}><Tx str={18} v="700">{m[0]}</Tx>{m[1] ? <Tx str={15} v="500">{m[1]}</Tx> : null}</View>
        </>
      ) : null}
      <Klokke paa={paa(p.valg.klokke)} />
    </Ramme>
  );
}

function Klokke({ paa: vis }: { paa: boolean }) {
  const na = useNa(60000, vis);
  return vis ? <View pointerEvents="none" style={{ position: 'absolute', right: 18, top: 10 }}><Tx str={44} v="800" tall farge="#fff" font={FONT.rund} stil={{ textShadowColor: 'rgba(0,0,0,.65)', textShadowRadius: 10, textShadowOffset: { width: 0, height: 1 } }}>{klokke(na)}</Tx></View> : null;
}

/** Sveip for å bla. Et vanlig trykk går videre til flisa. */
function Sveip({ bla, children }: { bla: (d: number) => void; children: React.ReactNode }) {
  const r = useRef(bla); r.current = bla;
  const pan = useMemo(() => PanResponder.create({
    onMoveShouldSetPanResponder: (_, g) => Math.abs(g.dx) > 18 && Math.abs(g.dx) > Math.abs(g.dy) * 1.5,
    onPanResponderRelease: (_, g) => { if (Math.abs(g.dx) > 50) r.current(g.dx < 0 ? 1 : -1); },
  }), []);
  return <View {...pan.panHandlers} style={{ flex: 1 }}>{children}</View>;
}

export const bilder: FlisType = {
  type: 'bilder', navn: 'Bilder', ikon: 'photo.on.rectangle.angled', farge: '#A03BB0', under: 'Bildene deres, som ramme eller bunke', kategori: 'Musikk og bilder', b: 2, h: 2, populær: 95,
  kilder: ['bilder'], Flis: Bilder,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'kant', mulige: [{ v: 'kant', navn: 'Helt ut til kanten' }, { v: 'polaroid', navn: 'Polaroid' }, { v: 'bunke', navn: 'Bunke' }, { v: 'collage', navn: 'Tre sammen' }] },
    { id: 'kilde', navn: 'Kilde', slag: 'ett', standard: 'ipad', mulige: [{ v: 'ipad', navn: 'Bilder på iPaden' }, { v: 'google', navn: 'Google Foto' }, { v: 'telefon', navn: 'Telefonen' }] },
    { id: 'album', navn: 'Album', slag: 'fra', kilde: 'album' },
    { id: 'plass', navn: 'Når ikke alle får plass', slag: 'ett', standard: 'fyll', mulige: [{ v: 'fyll', navn: 'Fyll flisa' }, { v: 'hele', navn: 'Hele bildet' }] },
    { id: 'sekunder', navn: 'Hvert bilde vises', slag: 'ett', standard: '20', mulige: [{ v: '10', navn: '10 sekunder' }, { v: '20', navn: '20 sekunder' }, { v: '60', navn: '1 minutt' }, { v: '300', navn: '5 minutter' }, { v: '3600', navn: '1 time' }] },
    { id: 'tilfeldig', navn: 'Tilfeldig rekkefølge', slag: 'bryter', standard: true },
    { id: 'utvalg', navn: 'Vis bare', slag: 'ett', standard: 'alle', mulige: [{ v: 'alle', navn: 'Alle bildene' }, { v: 'monster', navn: 'Monster' }, { v: 'oss', navn: 'Oss to' }, { v: 'folk', navn: 'Folk' }] },
    { id: 'arstid', navn: 'Bare bilder fra årstiden vi er i', slag: 'bryter', standard: false },
    { id: 'zoom', navn: 'Rolig zoom', slag: 'bryter', standard: false },
    { id: 'dato', navn: 'Vis dato', slag: 'bryter', standard: false },
    { id: 'sted', navn: 'Vis sted', slag: 'bryter', standard: false },
    { id: 'teksten', navn: 'Teksten under bildet', slag: 'bryter', standard: false },
    { id: 'klokke', navn: 'Klokka oppå bildet', slag: 'bryter', standard: false },
  ],
};
