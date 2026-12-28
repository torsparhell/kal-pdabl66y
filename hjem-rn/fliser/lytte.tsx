import { Image } from 'expo-image';
import { type ReactNode, useEffect, useRef, useState } from 'react';
import { Pressable, ScrollView, type ScrollViewInstance, StyleSheet, View } from 'react-native';
import { useHar, useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { FELLES_VALG, Ikon, klokke, Kn, passe, Ramme, Skjold, st, tekstValg, trykkLett, Tx, useAngre, useBlekk, useNa, varighet, Vent } from './kjente2/verktoy';

type Kapittel = { navn: string; start: number; lengde: number };
type Bok = { id: string; tittel: string; forfatter?: string; omslag?: string; spiller: boolean; posisjon: number; lengde: number; kapittel?: number; kapitler?: Kapittel[]; hoyttalere?: string[]; hoyttaler?: string; sovetil?: number };

function Lytte(p: FlisProps) {
  const k = useKilde('lydbok'), bok = k.data as Bok | undefined, { gjor, bobla } = useAngre(), na = useNa(bok?.spiller ? 1000 : 60000), look = tekstValg(p.valg.utseende, 'omslag');
  const har = { spill: useHar('lydbok.spill'), spol: useHar('lydbok.spol'), sove: useHar('lydbok.sovetimer') };
  const [naa, settNaa] = useState({ pos: 0, tid: 0 });
  useEffect(() => { settNaa({ pos: bok?.posisjon ?? 0, tid: Date.now() }); }, [bok?.posisjon, bok?.id, bok?.spiller]);
  const stil = look === 'tradisjonell' ? { slag: 'system' as const } : { slag: 'farge' as const, farger: ['#1E2A4A', '#5B3558'] as [string, string] };
  if (k.status !== 'klar' || !bok) return <Ramme p={p} stil={stil} ikon="headphones" tittel="Fortsett å lytte" aksent="#5B3558"><Vent kilde={k.status === 'klar' ? { status: 'mangler' } : k} navn="lydboka" koble="lydbok" ikon="headphones" tekst="Lydboka du hører på, rett tilbake der du slapp" p={p} /></Ramme>;
  const pos = Math.min(bok.lengde, naa.pos + (bok.spiller && naa.tid ? Math.max(0, na - naa.tid) / 1000 : 0)), igjen = bok.lengde - pos, kap = bok.kapitler?.findIndex((x) => pos >= x.start && pos < x.start + x.lengde) ?? -1, naaKap = bok.kapitler?.[kap];
  const send = (hva: string, felt: Record<string, unknown> = {}, tekst?: string) => gjor(`lydbok.${hva}`, { id: bok.id, ...felt }, tekst), hopp = (s: number) => { const til = Math.min(bok.lengde, Math.max(0, pos + s)); settNaa({ pos: til, tid: Date.now() }); send('spol', { til }); };
  const spillKnapp = !har.spill ? null : <Kn tekst={bok.spiller ? 'Pause' : 'Fortsett'} ikon={bok.spiller ? 'pause.fill' : 'play.fill'} sterk trykk={() => send(bok.spiller ? 'pause' : 'spill')} />;
  const bak = look === 'omslag' && bok.omslag ? <><Image source={{ uri: bok.omslag }} style={StyleSheet.absoluteFill} contentFit="cover" blurRadius={45} /><View style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(10,8,24,.6)' }]} /></> : undefined;
  const omslag = (s: number) => bok.omslag ? <Image source={{ uri: bok.omslag }} style={{ width: s, height: s, borderRadius: Math.max(10, s * 0.05) }} contentFit="cover" accessibilityLabel={`Omslaget til ${bok.tittel}`} /> : <View style={{ width: s, height: s, borderRadius: 14, backgroundColor: 'rgba(255,255,255,.15)', alignItems: 'center', justifyContent: 'center' }}><Ikon navn="book.fill" str={s * 0.4} farge="#fff" /></View>;
  const B = p.bredde - 32, H = p.hoyde - 60, lav = p.h === 1 && !p.stor, steder = bok.hoyttalere ?? [];
  let inni: ReactNode;
  if (p.stor) inni = (
    <View style={{ flex: 1, flexDirection: 'row', gap: 32 }}>
      <View style={{ flex: 0.9, gap: 14, justifyContent: 'center' }}>
        <View style={{ alignItems: 'center' }}>{omslag(Math.min(300, H - 320))}</View><Tx str={passe(bok.tittel, B * 0.44, 36, 22, 2)} v="800">{bok.tittel}</Tx><Tx str={19} svak>{[bok.forfatter, naaKap?.navn].filter(Boolean).join(', ')}</Tx>
        <Strek andel={pos / bok.lengde} /><Tx str={17} v="600" svak>{`${varighet(igjen)} igjen${bok.spiller ? `, ferdig ${klokke(na + igjen * 1000)} uten pause` : ''}`}</Tx>
        <View style={[st.rad, { gap: 12 }]}>{har.spol ? <Kn ikon="gobackward.30" navn="30 sekunder tilbake" str={24} trykk={() => hopp(-30)} /> : null}{spillKnapp}{har.spol ? <Kn ikon="goforward.30" navn="30 sekunder fram" str={24} trykk={() => hopp(30)} /> : null}</View>
      </View>
      <View style={{ flex: 1.1, gap: 14 }}>
        {!har.sove ? null : <Skjold stil={{ gap: 8 }}><Tx str={18} v="700">Sovetimer</Tx><View style={st.brikker}>{[15, 30, 45].map((m) => <Kn key={m} tekst={`${m} min`} ikon="moon.fill" trykk={() => send('sovetimer', { minutter: m }, `Stopper om ${m} minutter`)} />)}<Kn tekst="Ut kapitlet" ikon="moon.zzz.fill" trykk={() => send('sovetimer', { kapittel: true }, 'Stopper når kapitlet er ferdig')} />{bok.sovetil && bok.sovetil > na ? <Kn tekst={`Av (stopper ${klokke(bok.sovetil)})`} valgt trykk={() => send('sovetimer', { minutter: 0 })} /> : null}</View></Skjold>}
        {steder.length && har.spill ? <Skjold stil={{ gap: 8 }}><Tx str={18} v="700">Hør i</Tx><View style={st.brikker}>{steder.map((x) => <Kn key={x} tekst={x} ikon="hifispeaker.fill" valgt={x === bok.hoyttaler} trykk={() => send('spill', { hoyttaler: x }, `Spiller i ${x.toLowerCase()}`)} />)}</View></Skjold> : null}
        {bok.kapitler?.length ? <Kapitler alle={bok.kapitler} naa={kap} pos={pos} velg={!har.spol ? undefined : (c) => { settNaa({ pos: c.start, tid: Date.now() }); gjor('lydbok.spol', { id: bok.id, til: c.start }, c.navn, () => { gjor('lydbok.spol', { id: bok.id, til: pos }); }); }} /> : null}
      </View>
    </View>
  );
  else if (lav || p.b > 1) { const s = Math.min(H, lav ? 110 : B * 0.4), plass = B - s - 14; inni = (
    <View style={{ flex: 1, flexDirection: 'row', gap: lav ? 14 : 22, alignItems: 'center' }}>{omslag(s)}<View style={{ flex: 1, gap: lav ? 4 : 12 }}><Tx str={passe(bok.tittel, plass, lav ? 27 : 36, 16, lav ? 1 : 2)} v="800">{bok.tittel}</Tx>{lav && p.b === 1 ? null : <Tx str={18} svak>{[bok.forfatter, naaKap?.navn].filter(Boolean).join(', ')}</Tx>}{lav && p.b === 1 ? <Tx str={15} v="600" svak>{`${varighet(igjen)} igjen`}</Tx> : <><Strek andel={pos / bok.lengde} />{lav ? null : <Tx str={17} v="600" svak>{`${varighet(igjen)} igjen`}</Tx>}</>}<View style={[st.rad, { flexWrap: 'wrap' }]}>{spillKnapp}{p.b > 1 ? steder.slice(0, 2).map((x) => <Kn key={x} tekst={x} ikon="hifispeaker.fill" trykk={() => send('spill', { hoyttaler: x }, `Spiller i ${x.toLowerCase()}`)} />) : null}{!lav && har.spol ? <Kn ikon="gobackward.30" navn="30 sekunder tilbake" trykk={() => hopp(-30)} /> : null}</View></View></View>
  ); }
  else inni = <><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{omslag(Math.min(B, H - 142))}</View><Tx str={passe(bok.tittel, B, 26, 18, 1)} v="800">{bok.tittel}</Tx><Strek andel={pos / bok.lengde} /><Tx str={16} v="600" svak>{`${varighet(igjen)} igjen`}</Tx><View style={st.rad}>{spillKnapp}{har.spol ? <Kn ikon="gobackward.30" navn="30 sekunder tilbake" trykk={() => hopp(-30)} /> : null}{har.sove ? <Kn ikon="moon.fill" navn="Stopp om 30 minutter" trykk={() => send('sovetimer', { minutter: 30 }, 'Stopper om 30 minutter')} /> : null}</View></>;
  return <Ramme p={p} stil={stil} bak={bak} ikon="headphones" tittel="Fortsett å lytte" aksent="#8A4A84" under={bobla}>{inni}</Ramme>;
}

function Strek({ andel }: { andel: number }) { const b = useBlekk(); return <View style={{ height: 7, borderRadius: 4, backgroundColor: b.strek, overflow: 'hidden' }}><View style={{ height: 7, borderRadius: 4, width: `${Math.min(1, andel) * 100}%`, backgroundColor: b.blekk }} /></View>; }

function Kapitler({ alle, naa, pos, velg }: { alle: Kapittel[]; naa: number; pos: number; velg?: (k: Kapittel) => void }) {
  const b = useBlekk(), r = useRef<ScrollViewInstance>(null);
  // Begynner på kapitlet han er i, ikke på det første
  return (
    <ScrollView ref={r} style={{ flex: 1 }} showsVerticalScrollIndicator={false} onLayout={() => r.current?.scrollTo({ y: Math.max(0, naa - 1) * 54, animated: false })}>
      {alle.map((k, i) => <Pressable key={i} disabled={!velg} onPress={() => { trykkLett(); velg?.(k); }} accessibilityRole="button" accessibilityLabel={`Spill ${k.navn}`} style={({ pressed }) => [st.rad, { height: 50, marginBottom: 4, gap: 12, paddingHorizontal: 12, borderRadius: 14, backgroundColor: i === naa ? b.strek : 'transparent' }, pressed && { opacity: 0.6 }]}><Ikon navn={i < naa ? 'checkmark.circle.fill' : i === naa ? 'play.fill' : 'circle'} str={20} farge={i < naa ? b.svak : b.blekk} /><Tx str={18} v={i === naa ? '700' : '500'} svak={i < naa} stil={{ flex: 1 }}>{k.navn}</Tx><Tx str={15} svak tall>{i === naa ? `${varighet(k.start + k.lengde - pos)} igjen` : varighet(k.lengde)}</Tx></Pressable>)}
    </ScrollView>
  );
}

export const lytte: FlisType = {
  type: 'lytte', navn: 'Fortsett å lytte', ikon: 'headphones', farge: '#5B3558', under: 'Lydboka, der du slapp', kategori: 'Musikk og bilder', b: 1, h: 1, populær: 62,
  kilder: ['lydbok'], Flis: Lytte,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'omslag', mulige: [{ v: 'omslag', navn: 'Farge fra omslaget' }, { v: 'farge', navn: 'Farget' }, { v: 'tradisjonell', navn: 'Rolig' }] }, ...FELLES_VALG],
};
