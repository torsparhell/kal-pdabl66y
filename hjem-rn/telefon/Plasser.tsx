import { useEffect, useMemo, useRef, useState } from 'react';
import { PanResponder, Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { type Flis, useTilstand } from '../bro';
import { Ikon } from '../felles';
import { boble } from '../meny/butikk';
import { Brikke, Brikker, Segment, Tk, tikk, useFarger } from '../meny/deler';
import { finnType } from '../meny/katalog';
import { useLager } from '../meny/lager';
import { KOL, over, RAD } from '../meny/plass';
import { flisStil, navnPaa, visStil } from '../meny/vegg';
import { lagreFavoritt } from './favoritt';
import { endre, gjenopprett, maal, oppsettene, slettStille, somFlis, verdier, verdierPaa } from './kladd';
import { Levende } from './levende';
import { stedord, vegger, veggnavn } from './ord';
import { linje, send, statusB } from './sending';
import { PLASS, Skall, useMaal } from './skall';
import { storrelser } from './Tilpass';
import { type Kladd, legg, type Opp, storsteHer } from './tilvegg';

// Veggen i liten og levende utgave. Med en kladd: dra flisa på plass og send. Uten: trykk på en flis for å endre den.

export function Plasser({ k, vegg, settVegg, tilbake, hent, ferdig, tilListe }: { /** Etter «Lagre til senere» */ tilListe: () => void; k: Kladd | null; vegg: string; settVegg: (v: string) => void; tilbake: () => void; /** Flisa han trykket på */ hent: (f: Flis, vegg: string) => void; ferdig: () => void }) {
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
  const navnet = (x: Flis) => { const v = verdierPaa(x, vegg); return (typeof v.navn === 'string' && v.navn) || (v.beskrivelse as { navn?: string } | undefined)?.navn || navnPaa(x); };
  const bytt = (k?.bytt?.[n] ?? []).filter((id) => naa.fliser.some((x) => x.id === id)), byttes = naa.fliser.filter((x) => bytt.includes(x.id)), navnene = (l: Flis[]) => l.map(navnet).join(' og ');
  const settBytt = (l: string[], plass?: { x: number; y: number }) => {
    if (!k) return;
    const laast = naa.fliser.find((x) => l.includes(x.id) && verdierPaa(x, vegg).fast);
    if (laast) { boble(`${navnet(laast)} er låst på veggen. Velg en annen`); return; }
    const for_ = { bytt: k.bytt, plass: k.plass }, lagtNa = l.length && legg(naa.fliser, { ...k, bytt: { ...k.bytt, [n]: l } }, vegg, naa.opp);
    if (lagtNa) boble(`${navnene(naa.fliser.filter((x) => l.includes(x.id)))} byttes ut når du sender`, () => endre(k.id, for_));
    tikk(); settOpptatt(null); endre(k.id, { bytt: { ...k.bytt, [n]: l }, plass: { ...k.plass, [n]: plass } as Record<string, { x: number; y: number }> });
  };
  // Veggen er full, eller han har alt valgt en flis: trykk velger hva som byttes ut. Ellers henter det flisa for å endre den.
  const velger = !!k && (!lagt || !!bytt.length), trykket = (x: Flis) => { if (!velger) { hent(x, vegg); return; } settBytt(lagt ? [x.id] : bytt.includes(x.id) ? bytt.filter((i) => i !== x.id) : [...bytt, x.id]); };
  const mindre = k && !lagt && bytt.length ? storsteHer(naa.fliser, k, vegg, naa.opp) : null, iveien = opptatt && min ? vis.filter((x) => x.id !== min.id && over({ ...opptatt, b: min.b, h: min.h }, x)) : [];
  const senere = () => {
    if (!k) return;
    const v = verdier(k), for_ = k, r = lagreFavoritt({ type: k.type, b: k.b, h: k.h, valg: v }, k.fav);
    tilListe(); slettStille(k.id); boble('Lagret som favoritt', () => { r.angre(); gjenopprett(for_, v); });
  };
  const knapp = (ikon: string, navn: string, trykk: () => void, blaa?: boolean) => <Pressable key={navn} onPress={trykk} accessibilityRole="button" style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 44, paddingHorizontal: 16, borderRadius: 22, backgroundColor: blaa ? f.bla : f.fyll }, pressed && { opacity: 0.6 }]}><Ikon navn={ikon} str={17} farge={blaa ? '#fff' : f.tekst} /><Tk s={16} fet style={blaa ? { color: '#fff' } : null}>{navn}</Tk></Pressable>;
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
      under={full ? undefined : k && byttes.length ? `Erstatter ${navnene(byttes)}` : k ? 'Dra flisa dit du vil ha den' : melding ?? 'Trykk på en flis for å endre den'}>
      <ScrollView scrollEnabled={!dra} contentContainerStyle={{ paddingHorizontal: PLASS, gap: 14, paddingBottom: 90 }}>
        {full ? (
          <View style={{ gap: 10 }}>
            <Tk s={17} fet>{byttes.length ? `${navnene(byttes)} er for liten. Trykk på en flis til${mindre ? ', eller gjør den nye mindre' : ''}` : 'Veggen er full. Trykk på en flis du vil bytte ut'}</Tk>
            <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>
              {mindre ? knapp('arrow.down.right.and.arrow.up.left', `Bruk ${(storrelser(T!, mindre).find((x) => x.b === mindre.b && x.h === mindre.h)?.navn ?? 'mindre').toLowerCase()} utgave`, () => { const for_ = { b: k!.b, h: k!.h }; tikk(); endre(k!.id, mindre); boble('Flisa er gjort mindre', () => endre(k!.id, for_)); }, true) : null}
              {knapp('star', 'Lagre til senere', senere)}
            </View>
          </View>
        ) : iveien.length ? <View style={{ flexDirection: 'row' }}>{knapp('arrow.triangle.2.circlepath', `Bytt ut ${navnene(iveien)}`, () => settBytt(iveien.map((x) => x.id), opptatt!), true)}</View> : null}
        <View style={{ width: vb * S, height: vh * S, borderRadius: 16, backgroundColor: f.mork ? '#141416' : '#DCDCE3', alignSelf: 'center' }}>
          {maalet && min ? <View style={{ position: 'absolute', ...px({ ...maalet, b: min.b, h: min.h }), borderRadius: 9, borderWidth: 2, borderStyle: 'dashed', borderColor: iVeien(maalet) ? f.svak : f.bla }} /> : null}
          {vis.map((x) => { const nyMin = x.id === min?.id, X = finnType(x.type), st = flisStil(x.type, {}, stil), p = px(x), valgtUt = !lagt && bytt.includes(x.id); const el = X ? <Levende t={X} b={x.b} h={x.h} valg={nyMin ? verdier(k!) : verdierPaa(x, vegg)} bredde={p.width} hoyde={p.height} rute={rute} stille merke={false} />
              : <View style={{ flex: 1, borderRadius: 9, backgroundColor: st.farge ?? '#55606C', alignItems: 'center', justifyContent: 'center' }}><Tk s={13} style={{ color: '#fff', textAlign: 'center' }}>{navnPaa(x)}</Tk></View>;
            return nyMin ? <View key={x.id} {...pan.panHandlers} accessibilityLabel={`${navnPaa(somFlis(k!))}, dra for å flytte`} style={[{ position: 'absolute', ...p, zIndex: 5 }, dra && { transform: [{ translateX: dra.dx }, { translateY: dra.dy }, { scale: 1.04 }], opacity: 0.92 }]}>{el}<View pointerEvents="none" style={[StyleSheet.absoluteFill, { margin: -3, borderRadius: 12, borderWidth: 3, borderColor: f.bla }]} /></View>
              : <Pressable key={x.id} disabled={!X && !velger} onPress={() => trykket(x)} accessibilityRole="button" accessibilityLabel={`${velger ? 'Bytt ut' : 'Endre'} ${navnet(x)}`} accessibilityState={{ selected: valgtUt }} style={({ pressed }) => [{ position: 'absolute', ...p }, pressed && { opacity: 0.6 }]}><View style={{ flex: 1, opacity: valgtUt ? 0.35 : 1 }}>{el}</View>{valgtUt ? <View pointerEvents="none" style={[StyleSheet.absoluteFill, { borderRadius: 10, borderWidth: 3, borderStyle: 'dashed', borderColor: f.bla }]} /> : null}</Pressable>; })}
        </View>
        {oppsett.length > 1 ? <View style={{ gap: 6 }}><Segment mulige={[{ v: 'borte', navn: 'Når ingen er nær' }, { v: 'naer', navn: 'Når du er nær' }]} valgt={naa.opp} sett={(x) => settOpp(x as Opp)} />
          {k && fulle.length === 1 && lagt ? <Pressable onPress={() => settOpp(fulle[0].opp)} accessibilityRole="button" style={{ minHeight: 36, justifyContent: 'center' }}><Tk s={15} style={{ color: f.bla }}>{fulle[0].opp === 'naer' ? 'Fullt når du er nær. Trykk for å velge hva som byttes ut' : 'Fullt når ingen er nær. Trykk for å velge hva som byttes ut'}</Tk></Pressable> : null}</View> : null}
        <View style={{ gap: 8 }}>
          <Tk s={16} fet>{k ? 'Send til' : 'iPad'}</Tk>
          <Brikker>{alle.map((v) => <Brikke key={v.id} navn={v.navn} ikon="ipad.landscape" valgt={!tilAlle && v.id === vegg} trykk={() => { settTilAlle(false); settVegg(v.id); }} />)}{k && alle.length > 1 ? <Brikke navn="Alle" valgt={tilAlle} trykk={() => settTilAlle(true)} /> : null}</Brikker>
          {tilAlle && k ? <Tk s={14} svak>{(() => { const fu = alle.filter((v) => maal(v.id, k.type).every((o) => !legg(o.fliser, k, v.id, o.opp))); return fu.length ? `${fu.map((v) => v.navn).join(' og ')} er full. Velg den for å bytte ut en flis` : `På ${alle.length > 2 ? 'de andre' : 'den andre'} legges den på første ledige plass`; })()}</Tk> : null}
          {viserIkke ? <Tk s={14} svak>{`Flisa synes når ${stedord(vegg)} viser den nye veggen`}</Tk> : null}
        </View>
      </ScrollView>
    </Skall>
  );
}
