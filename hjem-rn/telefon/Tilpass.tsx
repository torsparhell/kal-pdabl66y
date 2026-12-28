import { useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import type { FlisType, Valg } from '../fliser/typer';
import { Ark, Tk, tikk, useFarger } from '../meny/deler';
import { Flisvalg } from '../meny/Endre';
import { boble } from '../meny/butikk';
import { finnType } from '../meny/katalog';
import { useLager } from '../meny/lager';
import { navnPaa, settValg } from '../meny/vegg';
import { endre, somFlis, verdier } from './kladd';
import { favoritter, fjernFavoritt, lagreFavoritt, somLagret } from './favoritt';
import { Levende } from './levende';
import { PLASS, Skall, useMaal } from './skall';
import type { Kladd } from './tilvegg';

const STR = [{ navn: 'Liten', b: 1, h: 1 }, { navn: 'Høy', b: 1, h: 2 }, { navn: 'Bred', b: 2, h: 1 }, { navn: 'Stor', b: 2, h: 2 }];
const FLERE: Record<string, string> = { '1x3': 'Lang', '1x4': 'Hele høyden', '2x3': 'Ekstra stor', '2x4': 'Kjempestor', '3x1': 'Hele bredden', '3x2': 'Halve veggen', '3x4': 'Hele veggen' };
/** Flisene kan si hvilke de støtter (`storrelser: [[1, 2], [2, 2]]`). Uten: de fire vanlige, som alle er laget for. */
export function storrelser(t: FlisType, k: { b: number; h: number }) {
  const egne = (t as { storrelser?: [number, number][] }).storrelser, navn = (b: number, h: number) => STR.find((s) => s.b === b && s.h === h)?.navn ?? FLERE[`${b}x${h}`] ?? `${b} × ${h}`;
  const l = egne ? egne.map(([b, h]) => ({ navn: navn(b, h), b, h })) : [...STR];
  for (const x of [t, k]) if (!l.some((s) => s.b === x.b && s.h === x.h)) l.push({ navn: navn(x.b, x.h), b: x.b, h: x.h });
  return l;
}
const UTSEENDE = new Set(['utseende', 'stil', 'form', 'visning']);

export function Tilpass({ k, tilbake, videre }: { k: Kladd; tilbake: () => void; videre: () => void }) {
  useLager();
  const f = useFarger(), m = useMaal(), t = finnType(k.type)!, fl = somFlis(k), valg = verdier(k), [valgene, settValgene] = useState(false), [bygg, settBygg] = useState(false), [pb, settPb] = useState({ b: 0, h: 0 });
  const lager = k.type === 'egen' && (bygg || !valg.beskrivelse), B = m.bredde - 2 * PLASS;
  if (lager) return (
    // «Lag din egen» er den samme siden som i den store flisa på veggen
    <Skall tittel={valg.beskrivelse ? navnPaa(fl) : 'Lag din egen'} tilbake={bygg ? () => settBygg(false) : tilbake} hoved={valg.beskrivelse ? { ikon: 'checkmark', navn: 'Ferdig', trykk: () => settBygg(false) } : undefined}>
      <View style={{ flex: 1, paddingHorizontal: PLASS, paddingBottom: 14 }} onLayout={(e) => settPb({ b: e.nativeEvent.layout.width - 2 * PLASS, h: e.nativeEvent.layout.height - 14 })}>
        {pb.b ? <t.Flis id={k.id} bredde={pb.b} hoyde={pb.h} b={3} h={4} stor maksimer={() => {}} valg={valg} settValg={(e) => { settValg(fl, e); }} visTittel={false} /> : null}
      </View>
    </Skall>
  );
  const fav = favoritter().find((x) => x.id === k.fav), naa = { type: k.type, b: k.b, h: k.h, valg }, erFav = somLagret(fav, naa);
  const stjerne = () => { if (erFav) { fjernFavoritt(fav!); return; } const for_ = k.fav, r = lagreFavoritt(naa, fav?.id); endre(k.id, { fav: r.id }); boble(fav ? 'Favoritten er oppdatert' : 'Lagret som favoritt', () => { r.angre(); endre(k.id, { fav: for_ }); }); };
  const l = storrelser(t, k), utseender = t.valg.filter((v): v is Valg & { slag: 'ett' } => v.slag === 'ett' && UTSEENDE.has(v.id)), stort = Math.min(m.hoyde * 0.42, 330), fb = 346 * k.b + 10 * (k.b - 1), fh = 170 * k.h + 10 * (k.h - 1), sh = Math.max(150, Math.round(fh * Math.min(1, B / fb, stort / fh))), ub = Math.min(132, Math.floor((B - 24) / 2.7));
  return (
    <Skall tittel={navnPaa(fl)} under={k.fra ? 'Veggen endres først når du sender' : undefined} tilbake={tilbake} midt={[{ ikon: 'slider.horizontal.3', navn: 'Alle valgene', trykk: () => settValgene(true) }, { ikon: erFav ? 'star.fill' : 'star', navn: erFav ? 'Fjern fra favorittene' : 'Lagre som favoritt', trykk: stjerne, gul: erFav }]} hoved={{ ikon: 'arrow.right', navn: 'Videre', trykk: videre }}>
      <ScrollView contentContainerStyle={{ gap: 16, paddingBottom: 90 }}>
        <View style={{ height: sh, alignItems: 'center', justifyContent: 'center' }}><Levende t={t} b={k.b} h={k.h} valg={valg} bredde={B} hoyde={stort} /></View>
        <View style={{ paddingHorizontal: PLASS, gap: 8 }}>
          <Tk s={16} fet>Størrelse</Tk>
          <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 10 }}>{l.map((s) => { const p = s.b === k.b && s.h === k.h; return (
            <Pressable key={s.navn} onPress={() => { tikk(); endre(k.id, { b: s.b, h: s.h, bytt: undefined }); }} accessibilityRole="button" accessibilityLabel={s.navn} accessibilityState={{ selected: p }} style={({ pressed }) => [{ flexGrow: 1, minWidth: 68, borderRadius: 16, paddingVertical: 8, paddingHorizontal: 6, alignItems: 'center', gap: 5, backgroundColor: f.rad, borderWidth: 2.5, borderColor: p ? f.bla : 'transparent' }, pressed && { opacity: 0.6 }]}>
              <View style={{ height: 30, justifyContent: 'center' }}><View style={{ width: s.b * 19 + (s.b - 1) * 2, height: Math.min(30, s.h * 13 + (s.h - 1) * 2), borderRadius: 4, backgroundColor: p ? f.bla : f.svak }} /></View><Tk s={14} fet={p}>{s.navn}</Tk>
            </Pressable>); })}</View>
        </View>
        {utseender.map((v) => { const naa = (valg[v.id] as string) ?? v.standard; return (
          <View key={v.id} style={{ gap: 8 }}>
            <Tk s={16} fet style={{ paddingHorizontal: PLASS }}>{v.navn}</Tk>
            <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ paddingHorizontal: PLASS, gap: 10 }}>{v.mulige.map((x) => (
              <Pressable key={x.v} onPress={() => { tikk(); settValg(fl, { [v.id]: x.v }); }} accessibilityRole="button" accessibilityLabel={x.navn} accessibilityState={{ selected: naa === x.v }} style={({ pressed }) => [{ width: ub, borderRadius: 16, backgroundColor: f.rad, padding: 6, gap: 5, alignItems: 'center', borderWidth: 2.5, borderColor: naa === x.v ? f.bla : 'transparent' }, pressed && { opacity: 0.6 }]}>
                <View style={{ height: 84, justifyContent: 'center' }}><Levende t={t} b={k.b} h={k.h} valg={{ ...valg, [v.id]: x.v }} bredde={ub - 17} hoyde={84} stille merke={false} /></View><Tk s={14} fet={naa === x.v} style={{ textAlign: 'center' }}>{x.navn}</Tk>
              </Pressable>))}</ScrollView>
          </View>); })}
      </ScrollView>
      {valgene ? <Ark tittel={navnPaa(fl)} lukk={() => settValgene(false)}><Flisvalg f={fl} t={t} lukk={() => settValgene(false)} lagEgen={() => { settValgene(false); settBygg(true); }} {...{ kladd: true }} /></Ark> : null}
    </Skall>
  );
}
