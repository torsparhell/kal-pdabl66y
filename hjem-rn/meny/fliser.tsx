import { useMemo, useRef } from 'react';
import { PanResponder, Pressable, View } from 'react-native';
import type { Flis } from '../bro';
import { Flate, Ikon, Knapp, T } from '../felles';
import { useKilde } from '../fliser/data';
import type { FlisProps, FlisType } from '../fliser/typer';
import { useStil } from '../tema/stil';
import { tikk } from './deler';
import { finnType } from './katalog';
import { useLager } from './lager';
import { RNFlis } from './RNFlis';
import { oversiktB } from './Veggdeler';
import { kjorStemning, stemninger, stemningNaa } from './vegg';
import { veggvalg } from './veggvalg';

// Flisene som hører til menyene: moduser med ett trykk, og bunken.

function Moduser(p: FlisProps) {
  useLager();
  const kalender = useKilde('kalender').data, naa = stemningNaa(), alle = stemninger(), valgte = Array.isArray(p.valg.vis) && p.valg.vis.length ? alle.filter((m) => (p.valg.vis as string[]).includes(m.id)) : alle;
  const topp = p.visTittel ? 30 : 0, { luft, pynt } = useStil(), B = p.bredde - 2 * luft, H = p.hoyde - 2 * luft - topp, kol = Math.max(2, Math.min(p.stor ? 4 : p.b === 1 ? 2 : 4, Math.floor((B + 8) / 124))), rader = Math.max(1, Math.floor((H + 8) / 64));
  const n = Math.min(valgte.length, kol * rader), rad = Math.ceil(n / kol), hh = Math.min(p.stor ? 150 : 116, (H - (rad - 1) * 8) / rad), bb = Math.floor((B - (kol - 1) * 8) / kol), hoy = hh > 84;
  // Den som er på, er alltid med
  const vis = [...valgte].sort((a, b) => Number(b.id === naa) - Number(a.id === naa)).slice(0, n).sort((a, b) => valgte.indexOf(a) - valgte.indexOf(b));
  return (
    <Flate farge="#33305C" ikon="sparkles" tittel={p.visTittel ? 'Moduser' : undefined}>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>{vis.map((m) => (
        <Pressable key={m.id} onPress={() => { tikk(); kjorStemning(m.id, { kalender }); }} accessibilityRole="button" accessibilityLabel={m.navn} accessibilityState={{ selected: naa === m.id }}
          style={({ pressed }) => [{ width: bb, height: hh, borderRadius: 18, borderCurve: 'continuous', backgroundColor: pynt !== 'ingen' ? 'rgba(255,255,255,.17)' : m.farge, borderWidth: 2.5, borderColor: naa === m.id ? '#fff' : 'transparent', alignItems: 'center', justifyContent: 'center', flexDirection: hoy ? 'column' : 'row', gap: hoy ? 6 : 7, paddingHorizontal: 6 }, pressed && { opacity: 0.6 }]}>
          <Ikon navn={m.ikon} str={hoy ? 30 : 20} /><T maxFontSizeMultiplier={1} style={{ fontSize: hoy ? 17 : 16, fontWeight: '700', textAlign: 'center', flexShrink: 1 }}>{m.navn}</T>
          {p.stor && hh > 120 ? <T style={{ fontSize: 14, textAlign: 'center', color: 'rgba(255,255,255,.85)' }}>{m.under}</T> : null}
        </Pressable>))}</View>
      {p.stor ? <View style={{ flexDirection: 'row' }}><Knapp tekst="Alle veggene" ikon="square.grid.3x3.fill" trykk={() => oversiktB.sett(true)} /></View> : null}
    </Flate>
  );
}
export const moduser: FlisType = {
  type: 'moduser', navn: 'Moduser', ikon: 'sparkles', farge: '#33305C', under: 'Fest, Film, Gjester og dine egne, med ett trykk', kategori: 'Hjemme', b: 1, h: 2, populær: 74, kilder: [],
  valg: [{ id: 'vis', navn: 'Vis bare disse', slag: 'fra', kilde: 'moduser', flere: true }], Flis: Moduser,
};

/** Flere fliser på samme plass. Prikkene og pilene er den synlige veien; sveip er en snarvei. */
function Bunke(p: FlisProps) {
  useLager();
  const l = ((p.valg.fliser as Flis[]) ?? []).filter((f) => finnType(f.type)), n = l.length, i = n ? (((p.valg.vist as number) ?? 0) % n + n) % n : 0;
  const a = useRef({ i, n, sett: p.settValg }); a.current = { i, n, sett: p.settValg };
  const gaa = (d: number) => { tikk(); a.current.sett({ vist: (a.current.i + d + a.current.n) % a.current.n }); };
  const pan = useMemo(() => PanResponder.create({ onMoveShouldSetPanResponderCapture: (e, g) => veggvalg().bunkeSveip && e.nativeEvent.touches.length === 1 && Math.abs(g.dx) > 24 && Math.abs(g.dx) > Math.abs(g.dy) * 2, onPanResponderRelease: (_, g) => { if (Math.abs(g.dx) > 50) gaa(g.dx < 0 ? 1 : -1); } }), []);
  if (!n) return <Flate farge="#3A3A3C" ikon="square.stack.3d.up.fill" tittel="Bunke"><T>Bunken er tom</T></Flate>;
  const f = { ...l[i], b: p.b, h: p.h };
  return (
    <View style={{ flex: 1 }} {...pan.panHandlers}>
      <RNFlis key={f.id} f={f} b={p.bredde} h={p.hoyde} stor={p.stor} maksimer={p.maksimer} />
      {n > 1 ? <View pointerEvents="box-none" style={{ position: 'absolute', left: 0, right: 0, bottom: 4, alignItems: 'center' }}>
        <Pressable onPress={() => gaa(1)} accessibilityRole="button" accessibilityLabel={`Neste i bunken: ${finnType(l[(i + 1) % n].type)?.navn}`} hitSlop={{ top: 12, bottom: 6, left: 14, right: 14 }} style={{ flexDirection: 'row', gap: 7, paddingHorizontal: 12, height: 24, borderRadius: 12, alignItems: 'center', backgroundColor: 'rgba(0,0,0,.35)' }}>{l.map((x, k) => <View key={x.id} style={{ width: k === i ? 18 : 8, height: 8, borderRadius: 4, backgroundColor: k === i ? '#fff' : 'rgba(255,255,255,.5)' }} />)}</Pressable>
      </View> : null}
    </View>
  );
}
export const bunke: FlisType = { type: 'bunke', navn: 'Bunke', ikon: 'square.stack.3d.up.fill', farge: '#3A3A3C', under: 'Flere fliser på samme plass', kategori: 'Hjemme', b: 1, h: 2, populær: 0, kilder: [], valg: [], Flis: Bunke };
