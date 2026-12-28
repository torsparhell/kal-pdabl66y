import { useEffect, useMemo, useRef, useState } from 'react';
import { PanResponder, Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { type Flis, nyId, useTilstand } from '../bro';
import { boble } from '../meny/butikk';
import { Brikke, Brikker, Merke, Segment, Tk, tikk, useFarger } from '../meny/deler';
import { finnType } from '../meny/katalog';
import { useLager } from '../meny/lager';
import { KOL, over, RAD } from '../meny/plass';
import { flisStil, navnPaa, visStil } from '../meny/vegg';
import { endre, maal, oppsettene, somFlis, verdier, verdierPaa } from './kladd';
import { Levende } from './levende';
import { stedord, vegger, veggnavn } from './ord';
import { linje, send, statusB } from './sending';
import { PLASS, Skall, useMaal } from './skall';
import { storrelser } from './Tilpass';
import { forslag, type Forslag, type Kladd, legg, type Opp } from './tilvegg';

// Veggen i liten og levende utgave. Med en kladd: dra flisa på plass og send. Uten: trykk på en flis for å endre den.

export function Plasser({ k, vegg, settVegg, tilbake, hent, ferdig }: { k: Kladd | null; vegg: string; settVegg: (v: string) => void; tilbake: () => void; /** Flisa han trykket på */ hent: (f: Flis, vegg: string) => void; ferdig: () => void }) {
  useLager(); statusB.bruk();
  const f = useFarger(), m = useMaal(), alle = vegger(), t = useTilstand(), [tilAlle, settTilAlle] = useState(false), [opp, settOpp] = useState<Opp>(t.profil === 'Tor' && !t.naer ? 'borte' : t.profil === 'Tor' ? 'naer' : 'borte'), [dra, settDra] = useState<{ dx: number; dy: number } | null>(null), [opptatt, settOpptatt] = useState<{ x: number; y: number } | null>(null), [sender, settSender] = useState(false);
  const T = k && finnType(k.type), oppsett = k ? maal(vegg, k.type) : oppsettene(vegg), naa = oppsett.find((o) => o.opp === opp) ?? oppsett[0], lagt = k ? legg(naa.fliser, k, vegg, naa.opp) : { fliser: naa.fliser, min: '' };
  const vis = lagt?.fliser ?? naa.fliser.filter((x) => !(k?.fra?.vegg === vegg && k.fra.id === x.id)), n = `${vegg}.${naa.opp}`;
  const fulle = k ? oppsett.filter((o) => !legg(o.fliser, k, vegg, o.opp)) : [], sted = (tilAlle ? alle.map((v) => v.id) : [vegg]);
  const veggenInfo = alle.find((v) => v.id === vegg) as { b?: number; h?: number; viser?: string } | undefined;
  // Veggen i sine egne mål, krympet til telefonen
  const vb = veggenInfo?.b ?? 1080, vh = (veggenInfo?.h ?? 760) - 52, L = 10, rute = useMemo(() => ({ b: (vb - 4 * L) / KOL, h: (vh - RAD * L) / RAD, luft: L }), [vb, vh]), S = Math.min((m.bredde - 2 * PLASS) / vb, (m.hoyde * 0.5) / vh);
  const px = (x: { x: number; y: number; b: number; h: number }) => ({ left: (L + x.x * (rute.b + L)) * S, top: (L / 2 + x.y * (rute.h + L)) * S, width: (x.b * rute.b + (x.b - 1) * L) * S, height: (x.h * rute.h + (x.h - 1) * L) * S });
  const min = k ? vis.find((x) => x.id === lagt?.min) : undefined, cb = (rute.b + L) * S, ch = (rute.h + L) * S;
  const maalet = min && dra ? { x: Math.max(0, Math.min(KOL - min.b, Math.round(min.x + dra.dx / cb))), y: Math.max(0, Math.min(RAD - min.h, Math.round(min.y + dra.dy / ch))) } : null, iVeien = (p: { x: number; y: number }) => vis.find((x) => x.id !== min?.id && over({ ...p, b: min!.b, h: min!.h }, x));
  const r = useRef<{ slipp: (dx: number, dy: number) => void }>({ slipp: () => {} });
  r.current.slipp = (dx, dy) => {
    settDra(null);
    if (!k || !min) return;
    const p = { x: Math.max(0, Math.min(KOL - min.b, Math.round(min.x + dx / cb))), y: Math.max(0, Math.min(RAD - min.h, Math.round(min.y + dy / ch))) }, v = iVeien(p);
    if (p.x === min.x && p.y === min.y) return;
    // Aldri flytt noe for ham: ligger det en flis der, kommer valgene under veggen
    if (v) { settOpptatt(p); return; }
    tikk(); settOpptatt(null); endre(k.id, { plass: { ...k.plass, [n]: p } });
  };
  const pan = useMemo(() => PanResponder.create({ onStartShouldSetPanResponder: () => true, onMoveShouldSetPanResponder: () => true, onPanResponderTerminationRequest: () => false, onPanResponderGrant: () => { tikk(); settDra({ dx: 0, dy: 0 }); }, onPanResponderMove: (_, g) => settDra({ dx: g.dx, dy: g.dy }), onPanResponderRelease: (_, g) => r.current.slipp(g.dx, g.dy), onPanResponderTerminate: () => settDra(null) }), []);
  useEffect(() => { settOpptatt(null); }, [vegg, naa.opp, k?.b, k?.h]);
  const fast = (x: Flis) => !!verdierPaa(x, vegg).fast, l: Forslag[] = k && (!lagt || opptatt) ? forslag(naa.fliser, k, vegg, fast, opptatt ?? undefined).filter((x) => lagt ? x.slag !== 'liten' : true) : [];
  const navnet = (x: Flis) => { const v = verdierPaa(x, vegg); return (typeof v.navn === 'string' && v.navn) || (v.beskrivelse as { navn?: string } | undefined)?.navn || navnPaa(x); };
  const ta = (x: Forslag) => {
    if (!k) return;
    const for_ = { b: k.b, h: k.h, grep: k.grep, plass: k.plass }, angre = () => endre(k.id, for_);
    settOpptatt(null);
    if (x.slag === 'liten') { endre(k.id, { b: x.b, h: x.h }); boble('Flisa er gjort mindre', angre); return; }
    // Vil han ha den akkurat der han slapp den, legges den der så snart det er ryddet
    const plass = opptatt ? { ...k.plass, [n]: opptatt } : k.plass;
    if (x.slag === 'mindre') { endre(k.id, { plass, grep: { ...k.grep, [n]: { slag: 'mindre', id: x.f.id, b: x.b, h: x.h, fra: { b: x.f.b, h: x.f.h } } } }); boble(`${navnet(x.f)} blir mindre`, angre); return; }
    endre(k.id, { grep: { ...k.grep, [n]: { slag: 'bunke', id: x.f.id, bunke: nyId() } } }); boble(`Ligger sammen med ${navnet(x.f)}`, angre);
  };
  const tekst = (x: Forslag) => (x.slag === 'liten' ? { ikon: 'arrow.down.right.and.arrow.up.left', navn: `Gjør den ${(storrelser(T!, x).find((s) => s.b === x.b && s.h === x.h)?.navn ?? 'mindre').toLowerCase()}`, under: 'Da får den plass uten at noe annet endres' }
    : x.slag === 'mindre' ? { ikon: 'arrow.down.right.and.arrow.up.left', navn: `Gjør ${navnet(x.f)} mindre`, under: 'Den nye får plassen som blir ledig' } : { ikon: 'square.stack.3d.up.fill', navn: `Legg den bak ${navnet(x.f)}`, under: 'Samme plass. Bla mellom dem med ett trykk' });
  const kanSende = !!k && !sender && (tilAlle || fulle.length < oppsett.length);
  const sendNaa = async () => {
    if (!k) return;
    settSender(true);
    const gikk = await send(k, sted);
    settSender(false);
    if (gikk.length < sted.length) ferdig();
  };
  const melding = k ? null : linje(vegg), full = k && !lagt, stil = visStil(), viserIkke = veggenInfo?.viser && veggenInfo.viser !== 'rn';
  return (
    <Skall tittel={veggnavn(vegg)} tilbake={tilbake} hoved={k ? { ikon: 'paperplane.fill', navn: tilAlle ? 'Send til alle' : 'Send', trykk: sendNaa, av: !kanSende } : undefined}
      under={full ? 'Det er ikke plass. Velg hva du vil gjøre' : opptatt ? 'Det ligger en flis der. Velg hva du vil gjøre' : k ? 'Dra flisa dit du vil ha den' : melding ?? 'Trykk på en flis for å endre den'}>
      <ScrollView scrollEnabled={!dra} contentContainerStyle={{ paddingHorizontal: PLASS, gap: 14, paddingBottom: 90 }}>
        <View style={{ width: vb * S, height: vh * S, borderRadius: 16, backgroundColor: f.mork ? '#141416' : '#DCDCE3', alignSelf: 'center' }}>
          {maalet && min ? <View style={{ position: 'absolute', ...px({ ...maalet, b: min.b, h: min.h }), borderRadius: 9, borderWidth: 2, borderStyle: 'dashed', borderColor: iVeien(maalet) ? f.svak : f.bla }} /> : null}
          {vis.map((x) => { const nyMin = x.id === min?.id, X = finnType(x.type), stable = nyMin && x.type === 'bunke', st = flisStil(x.type, {}, stil), p = px(x), innh = stable || nyMin ? somFlis(k!) : x; const el = stable || X ? <Levende t={finnType(innh.type) ?? X!} b={x.b} h={x.h} valg={nyMin ? verdier(k!) : verdierPaa(x, vegg)} bredde={p.width} hoyde={p.height} rute={rute} stille merke={false} />
              : <View style={{ flex: 1, borderRadius: 9, backgroundColor: st.farge ?? '#55606C', alignItems: 'center', justifyContent: 'center' }}><Tk s={13} style={{ color: '#fff', textAlign: 'center' }}>{navnPaa(x)}</Tk></View>;
            return nyMin ? <View key={x.id} {...pan.panHandlers} accessibilityLabel={`${navnPaa(somFlis(k!))}, dra for å flytte`} style={[{ position: 'absolute', ...p, zIndex: 5 }, dra && { transform: [{ translateX: dra.dx }, { translateY: dra.dy }, { scale: 1.04 }], opacity: 0.92 }]}>{el}{stable ? <View style={{ position: 'absolute', alignSelf: 'center', bottom: 4, flexDirection: 'row', gap: 3 }}><View style={ps.prikk} /><View style={[ps.prikk, { width: 11, backgroundColor: '#fff' }]} /></View> : null}<View pointerEvents="none" style={[StyleSheet.absoluteFill, { margin: -3, borderRadius: 12, borderWidth: 3, borderColor: f.bla }]} /></View>
              : <Pressable key={x.id} disabled={!X} onPress={() => hent(x, vegg)} accessibilityRole="button" accessibilityLabel={`Endre ${navnet(x)}`} style={({ pressed }) => [{ position: 'absolute', ...p }, pressed && { opacity: 0.6 }]}>{el}</Pressable>; })}
        </View>
        {l.length ? <View style={{ gap: 8 }}>{l.map((x) => { const v = tekst(x); return (
          <Pressable key={x.slag} onPress={() => { tikk(); ta(x); }} accessibilityRole="button" style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 12, backgroundColor: f.rad, borderRadius: 18, paddingHorizontal: 12, minHeight: 56 }, pressed && { opacity: 0.6 }]}>
            <Merke ikon={v.ikon} farge={f.bla} /><View style={{ flex: 1, paddingVertical: 7 }}><Tk s={16} fet>{v.navn}</Tk><Tk s={14} svak>{v.under}</Tk></View></Pressable>); })}</View> : null}
        {oppsett.length > 1 ? <View style={{ gap: 6 }}><Segment mulige={[{ v: 'borte', navn: 'Når ingen er nær' }, { v: 'naer', navn: 'Når du er nær' }]} valgt={naa.opp} sett={(x) => settOpp(x as Opp)} />
          {k && fulle.length === 1 && lagt ? <Pressable onPress={() => settOpp(fulle[0].opp)} accessibilityRole="button" style={{ minHeight: 36, justifyContent: 'center' }}><Tk s={15} style={{ color: f.bla }}>{fulle[0].opp === 'naer' ? 'Fullt når du er nær. Trykk for å gjøre plass' : 'Fullt når ingen er nær. Trykk for å gjøre plass'}</Tk></Pressable> : null}</View> : null}
        <View style={{ gap: 8 }}>
          <Tk s={16} fet>{k ? 'Send til' : 'iPad'}</Tk>
          <Brikker>{alle.map((v) => <Brikke key={v.id} navn={v.navn} ikon="ipad.landscape" valgt={!tilAlle && v.id === vegg} trykk={() => { settTilAlle(false); settVegg(v.id); }} />)}{k && alle.length > 1 ? <Brikke navn="Alle" valgt={tilAlle} trykk={() => settTilAlle(true)} /> : null}</Brikker>
          {tilAlle && k ? <Tk s={14} svak>{(() => { const fu = alle.filter((v) => maal(v.id, k.type).every((o) => !legg(o.fliser, k, v.id, o.opp))); return fu.length ? `${fu.map((v) => v.navn).join(' og ')} er full. Velg den for å gjøre plass` : `På ${alle.length > 2 ? 'de andre' : 'den andre'} legges den på første ledige plass`; })()}</Tk> : null}
          {viserIkke ? <Tk s={14} svak>{`Flisa synes når ${stedord(vegg)} viser den nye veggen`}</Tk> : null}
        </View>
      </ScrollView>
    </Skall>
  );
}
const ps = StyleSheet.create({ prikk: { width: 5, height: 5, borderRadius: 3, backgroundColor: 'rgba(255,255,255,.6)' } });
