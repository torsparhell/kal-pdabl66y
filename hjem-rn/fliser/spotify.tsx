import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import { type ReactNode, useEffect, useState } from 'react';
import { ActivityIndicator, Animated, Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { type Laat, useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { Lysshow } from './lysshow-del';
import { HorerTegn, LYSVALG, Panel, showValg, useMikrofon } from './lysshow';
import { erMer, FELLES_VALG, FYLL, Ikon, Kn, paa, passe, Ramme, Skyver, st, Symbolknapp, tekstValg, Toning, trykkLett, Tx, useAngre, useBlekk, useLokke, useNa, Vent } from './kjente2/verktoy';

type L = Laat & { /** Det appen har å si, for eksempel at Spotify ikke svarer. Står i stedet for artisten. */ melding?: string; venter?: boolean; hentet?: number; farger?: string[]; hjerte?: boolean };
type Liste = { id: string; navn: string; bilde?: string; antall?: number };
type Send = (hva: string, data?: Record<string, unknown>, tekst?: string) => void;

function Spotify(p: FlisProps) {
  const k = useKilde('musikk'), laat = k.data as L | undefined, lk = useKilde('spillelister'), lister = (lk.data ?? []) as Liste[];
  const { gjor, bobla } = useAngre(), [panel, settPanel] = useState(false);
  const send: Send = (hva, data = {}, tekst) => { gjor(`musikk.${hva}`, data, tekst); };
  const look = tekstValg(p.valg.utseende, 'livlig'), show = look === 'lysshow', mik = useMikrofon(p, show), spiller = !!laat?.spiller, lav = p.h === 1 && !p.stor;
  const fav = Array.isArray(p.valg.favoritter) ? (p.valg.favoritter as string[]) : [], brikkelister = fav.length ? lister.filter((l) => fav.includes(l.id)) : lister;
  const mer = erMer(p, ['livlig', 'tradisjonell']), br = mer && paa(p.valg.brikker, true) && brikkelister.length > 0;
  useEffect(() => { if (!p.stor) settPanel(false); }, [p.stor]);
  // Omslaget bak, uskarpt, gir flisa farge uten at noen må regne den ut
  const fyller = look === 'omslag' && laat?.omslag;
  const bak = show ? <Lysshow b={p.bredde} h={p.hoyde} {...showValg(p, laat)} mikrofon={mik.horer} spiller={spiller}>{p.stor ? <View style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(0,0,0,.42)' }]} pointerEvents="none" /> : <Toning h={lav ? p.hoyde : 230} sterk={0.88} />}</Lysshow> : fyller ? <><Image source={{ uri: laat.omslag }} style={StyleSheet.absoluteFill} contentFit="cover" blurRadius={p.stor ? 40 : 0} transition={700} /><View style={[StyleSheet.absoluteFill, { backgroundColor: p.stor ? 'rgba(0,0,0,.45)' : 'rgba(0,0,0,.12)' }]} />{p.stor ? null : <><LinearGradient colors={['rgba(0,0,0,.7)', 'rgba(0,0,0,0)']} style={{ position: 'absolute', left: 0, right: 0, top: 0, height: 60 }} />{lav || p.b > 1 ? <LinearGradient colors={['rgba(0,0,0,.92)', 'rgba(0,0,0,.8)', 'rgba(0,0,0,.35)']} start={{ x: 0, y: 0 }} end={{ x: 1, y: 0 }} style={StyleSheet.absoluteFill} /> : <Toning h={210} sterk={0.95} />}</>}</> : undefined;
  const stil = look === 'tradisjonell' ? { slag: 'system' as const } : show || fyller ? { slag: 'naken' as const } : { slag: 'farge' as const, farger: ['#521A3D', '#AE3D57'] as [string, string] };
  const uten = !!fyller || (show && lav);
  const cover = (s: number) => look === 'plate' ? <Plate omslag={laat?.omslag} str={s} gaar={spiller} /> : <Omslag omslag={laat?.omslag} str={s} />;
  const B = p.bredde - 32, H = p.hoyde - 32 - 28;

  let inni: ReactNode;
  if (k.status !== 'klar') inni = <Vent kilde={k} navn="Spotify" koble="musikk" ikon="music.note" tekst="Låta som spiller, med spill, pause og spillelistene dine" p={p} />;
  else if (p.stor) inni = <Stor {...{ p, laat, send, lister: brikkelister, lk, cover, panel: panel ? <Panel p={p} mikrofon={mik} /> : null }} />;
  else if (lav || (look === 'stripe' && p.b > 1)) {
    const s = Math.min(H, 110);
    inni = (
      <View style={{ flex: 1, flexDirection: 'row', gap: 12, alignItems: 'center' }}>
        {uten ? null : cover(s)}
        <View style={{ flex: 1, gap: 4, justifyContent: 'center' }}><Tekst laat={laat} b={B * (p.b > 1 ? 0.55 : 1) - (uten ? 0 : s + 12)} maks={p.b > 1 ? 30 : 21} hoy={p.b > 1 ? 44 : 50} skygge={uten} />{p.b > 1 && mer ? <Framdrift laat={laat} /> : null}<Knapper laat={laat} send={send} lav /></View>
        {p.b > 1 && br ? <View style={{ width: B * 0.3 }}><Brikker lister={brikkelister} n={p.h > 1 ? 5 : 2} send={send} /></View> : null}
      </View>
    );
  } else if (p.b > 1 && mer) {
    const s = Math.min(H, B * 0.42);
    inni = (
      <View style={{ flex: 1, flexDirection: 'row', gap: 20, alignItems: 'center' }}>
        {uten ? <View style={{ width: 0 }} /> : cover(s)}
        <View style={{ flex: 1, gap: 12 }}><Tekst laat={laat} b={B - (uten ? 0 : s + 20)} maks={38} hoy={96} skygge={uten || show} /><Framdrift laat={laat} /><Knapper laat={laat} send={send} />{br ? <Brikker lister={brikkelister} n={3} send={send} /> : null}</View>
      </View>
    );
  } else if (look === 'stripe') {
    inni = <><View style={[st.rad, { gap: 12 }]}>{cover(84)}<View style={{ flex: 1 }}><Tekst laat={laat} b={B - 96} maks={22} hoy={84} /></View></View><Framdrift laat={laat} /><Knapper laat={laat} send={send} lav /><View style={{ flex: 1, justifyContent: 'flex-end' }}>{paa(p.valg.brikker, true) ? <Brikker lister={brikkelister} n={p.h > 2 ? 6 : 2} send={send} /> : null}</View></>;
  } else {
    const s = Math.min(B, H - 58 - 54 - 5 - 28 - (p.h > 2 && br ? 104 : 0));
    inni = <><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{uten || s < 50 ? null : cover(s)}</View><Tekst laat={laat} b={B} maks={24} hoy={54} skygge={uten || show} /><Framdrift laat={laat} /><Knapper laat={laat} send={send} />{p.h > 2 && br ? <Brikker lister={brikkelister} n={2} send={send} /> : null}</>;
  }
  return (
    <Ramme p={p} stil={stil} bak={bak} ikon="music.note" tittel="Spotify" under={bobla}
      hoyre={k.status !== 'klar' ? undefined : <View style={[st.rad, { gap: 20, marginRight: p.stor ? 124 : 0 }]}>{mik.horer ? <HorerTegn liten={!p.stor} /> : null}{p.stor && show ? <Kn tekst="Lysshow" ikon="slider.horizontal.3" valgt={panel} trykk={() => settPanel(!panel)} /> : null}{!p.stor && !(lav && p.b === 1) ? <Symbolknapp ikon="music.note.list" navn="Spillelister" trykk={p.maksimer} /> : null}</View>}>
      {inni}
    </Ramme>
  );
}

function Omslag({ omslag, str }: { omslag?: string; str: number }) {
  const b = useBlekk();
  return <View style={{ width: str, height: str, borderRadius: Math.max(10, str * 0.05), borderCurve: 'continuous', overflow: 'hidden', backgroundColor: b.felt, alignItems: 'center', justifyContent: 'center' }}>{omslag ? <Image source={{ uri: omslag }} style={StyleSheet.absoluteFill} contentFit="cover" transition={500} accessibilityLabel="Omslaget" /> : <Ikon navn="music.note" str={str * 0.3} farge={b.svak} />}</View>;
}

/** Platen snurrer så lenge musikken spiller */
function Plate({ omslag, str, gaar }: { omslag?: string; str: number; gaar: boolean }) {
  const v = useLokke(5400, gaar), b = useBlekk();
  return (
    <Animated.View style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: '#111114', alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderColor: b.strek, transform: [{ rotate: v.interpolate({ inputRange: [0, 1], outputRange: ['0deg', '360deg'] }) }] }}>
      {[0.93, 0.84, 0.75, 0.66].map((r) => <View key={r} style={{ position: 'absolute', width: str * r, height: str * r, borderRadius: str, borderWidth: 1, borderColor: 'rgba(255,255,255,.12)' }} />)}
      <View style={{ width: str * 0.52, height: str * 0.52, borderRadius: str, overflow: 'hidden', backgroundColor: '#AE3D57' }}>{omslag ? <Image source={{ uri: omslag }} style={{ flex: 1 }} contentFit="cover" /> : null}</View>
      <View style={{ position: 'absolute', width: str * 0.05, height: str * 0.05, borderRadius: str, backgroundColor: '#fff' }} />
    </Animated.View>
  );
}

/** Lange titler får mindre skrift i stedet for å kuttes */
function Tekst({ laat, b, maks, hoy, skygge }: { laat?: L; b: number; maks: number; hoy: number; skygge?: boolean }) {
  const navn = laat?.navn || 'Trykk på Spill', artist = laat?.melding ?? laat?.artist ?? '', sk = skygge ? { textShadowColor: 'rgba(0,0,0,.7)', textShadowRadius: 8 } : undefined;
  let str = maks;
  while (str > 13 && Math.ceil((navn.length * str * 0.56) / b) * str * 1.22 + (artist ? Math.max(14, str * 0.7) * 1.22 : 0) > hoy) str -= 1;
  return <View style={{ minHeight: Math.min(hoy, 40), justifyContent: 'center' }}><Tx str={str} v="800" stil={sk}>{navn}</Tx>{artist ? <Tx str={Math.max(14, str * 0.7)} v="500" svak={!laat?.melding} farge={laat?.melding ? '#FFB340' : undefined} stil={sk}>{artist}</Tx> : null}</View>;
}

function Framdrift({ laat, tider }: { laat?: L; tider?: boolean }) {
  const b = useBlekk(), na = useNa(1000, !!laat?.spiller), [naa, settNaa] = useState({ pos: 0, tid: Date.now() });
  // Kilden sier hvor låta var. Herfra telles det, til neste melding.
  useEffect(() => { settNaa({ pos: laat?.posisjon ?? 0, tid: Date.now() }); }, [laat?.posisjon, laat?.navn, laat?.spiller]);
  const lengde = laat?.lengde ?? 0, pos = Math.min(lengde, naa.pos + (laat?.spiller ? Math.max(0, na - naa.tid) / 1000 : 0)), mmss = (s: number) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
  return <View style={{ gap: 4 }}><View style={{ height: 5, borderRadius: 3, backgroundColor: b.strek, overflow: 'hidden' }}><View style={{ height: 5, borderRadius: 3, width: `${lengde ? (pos / lengde) * 100 : 0}%`, backgroundColor: b.blekk }} /></View>{tider && lengde ? <View style={[st.rad, { justifyContent: 'space-between' }]}><Tx str={15} tall svak>{mmss(pos)}</Tx><Tx str={15} tall svak>{mmss(lengde)}</Tx></View> : null}</View>;
}

function Knapper({ laat, send, lav, stor }: { laat?: L; send: Send; lav?: boolean; stor?: boolean }) {
  const b = useBlekk(), d = stor ? 76 : lav ? 46 : 58, spiller = !!laat?.spiller;
  const kn = (ikon: string, navn: string, hva: string) => <Pressable onPress={() => { trykkLett(); send(hva); }} accessibilityRole="button" accessibilityLabel={navn} style={({ pressed }) => [{ width: 46, height: 46, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Ikon navn={ikon} str={stor ? 34 : 24} farge={b.blekk} /></Pressable>;
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: lav ? 'flex-start' : 'center', gap: stor ? 28 : lav ? 6 : 18 }}>
      {kn('backward.fill', 'Forrige', 'forrige')}
      <Pressable disabled={laat?.venter} onPress={() => { trykkLett(); send(spiller ? 'pause' : 'spill'); }} accessibilityRole="button" accessibilityLabel={spiller ? 'Pause' : 'Spill'} style={({ pressed }) => [{ width: d, height: d, borderRadius: d / 2, backgroundColor: b.blekk, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.6 }]}>{laat?.venter ? <ActivityIndicator color={b.motsatt} /> : <Ikon navn={spiller ? 'pause.fill' : 'play.fill'} str={d * 0.44} farge={b.motsatt} />}</Pressable>
      {kn('forward.fill', 'Neste', 'neste')}
    </View>
  );
}

function Brikker({ lister, n, send }: { lister: Liste[]; n: number; send: Send }) {
  return <View style={[st.brikker, { gap: 6 }]}>{lister.slice(0, n).map((l) => <Kn key={l.id} tekst={l.navn} ikon="play.fill" str={16} trykk={() => send('spilleliste', { id: l.id }, `Spiller ${l.navn}`)} />)}</View>;
}

/** Maksimert: låta til venstre, spillelister, kø og høyttalere til høyre */
function Stor({ p, laat, send, lister, lk, cover, panel }: { p: FlisProps; laat?: L; send: Send; lister: Liste[]; lk: { status: string }; cover: (s: number) => ReactNode; panel: ReactNode }) {
  const b = useBlekk(), ko = (useKilde('musikk.ko').data ?? []) as (Laat & { id: string })[], ht = (useKilde('musikk.hoyttalere').data ?? []) as { id: string; navn: string; valgt: boolean; volum?: number }[];
  const V = (p.bredde - 32 - 30) * 0.44, H = p.bredde - 32 - 30 - V, rute = (H - 20) / 3, naa = ht.find((x) => x.valgt);
  const tittel = (t: string) => <Tx str={20} v="700">{t}</Tx>;
  return (
    <View style={{ flex: 1, flexDirection: 'row', gap: 30 }}>
      <View style={{ width: V, gap: 16, justifyContent: 'center' }}><View style={{ alignItems: 'center' }}>{cover(Math.min(V, p.hoyde - 330))}</View><Tekst laat={laat} b={V} maks={36} hoy={100} /><Framdrift laat={laat} tider /><Knapper laat={laat} send={send} stor /></View>
      <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}>
        <View style={{ gap: 18, paddingTop: 6 }}>
          {panel}
          <View style={{ gap: 10 }}>
            {tittel('Spillelister')}
            {lk.status !== 'klar' ? <View style={{ flexDirection: 'row' }}><Kn tekst="Logg inn hos Spotify" ikon="person.crop.circle" sterk trykk={() => send('loggInn')} /></View> : null}
            <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 10 }}>{lister.map((l) => <Pressable key={l.id} onPress={() => { trykkLett(); send('spilleliste', { id: l.id }, `Spiller ${l.navn}`); }} accessibilityRole="button" accessibilityLabel={`Spill ${l.navn}`} style={({ pressed }) => [{ width: rute, gap: 6 }, pressed && { opacity: 0.6 }]}><Omslag omslag={l.bilde} str={Math.min(rute, 116)} /><Tx str={16} v="600">{l.navn}</Tx>{l.antall ? <Tx str={14} svak>{l.antall === 1 ? '1 låt' : `${l.antall} låter`}</Tx> : null}</Pressable>)}</View>
          </View>
          {ht.length ? <View style={{ gap: 10 }}>{tittel('Spill på')}<View style={st.brikker}>{ht.map((x) => <Kn key={x.id} tekst={x.navn} ikon="hifispeaker.fill" valgt={x.valgt} trykk={() => send('hoyttaler', { id: x.id })} />)}</View>{naa?.volum !== undefined ? <Skyver navn="Volum" ikon="speaker.wave.2.fill" verdi={naa.volum} tekst={(v) => `${Math.round(v * 100)}`} slipp={(volum) => send('volum', { id: naa.id, volum })} /> : null}</View> : null}
          {ko.length ? <View style={{ gap: 8 }}>{tittel('Etterpå')}{ko.slice(0, 6).map((x) => <Pressable key={x.id} onPress={() => { trykkLett(); send('hoppTil', { id: x.id }); }} accessibilityRole="button" accessibilityLabel={`Spill ${x.navn}`} style={({ pressed }) => [st.rad, { minHeight: 52, gap: 12 }, pressed && { opacity: 0.6 }]}><Omslag omslag={x.omslag} str={46} /><View style={{ flex: 1 }}><Tx str={18} v="600">{x.navn}</Tx><Tx str={15} svak>{x.artist}</Tx></View><Ikon navn="play.fill" str={16} farge={b.svak} /></Pressable>)}</View> : null}
          {lk.status === 'klar' ? <View style={{ flexDirection: 'row' }}><Kn tekst="Logg ut av Spotify" ikon="rectangle.portrait.and.arrow.right" trykk={() => send('loggUt')} /></View> : null}
        </View>
      </ScrollView>
    </View>
  );
}

export const spotify: FlisType = {
  type: 'spotify', navn: 'Spotify', ikon: 'music.note', farge: '#AE3D57', under: 'Spill, pause, spillelister og lysshow', kategori: 'Musikk og bilder', b: 1, h: 2, populær: 94,
  kilder: ['musikk', 'spillelister', 'musikk.ko', 'musikk.hoyttalere'], Flis: Spotify,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'livlig', mulige: [{ v: 'livlig', navn: 'Farget' }, { v: 'tradisjonell', navn: 'Rolig' }, { v: 'omslag', navn: 'Omslaget fyller flisa' }, { v: 'plate', navn: 'Snurrende plate' }, { v: 'stripe', navn: 'Tett' }, { v: 'lysshow', navn: 'Lysshow' }] },
    { id: 'brikker', navn: 'Spillelister som knapper', slag: 'bryter', standard: true },
    { id: 'favoritter', navn: 'Hvilke spillelister', slag: 'fra', kilde: 'spillelister', flere: true },
    FYLL, ...LYSVALG, ...FELLES_VALG,
  ],
};
