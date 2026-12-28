import { useEffect, useMemo, useRef, useState } from 'react';
import { PanResponder, View } from 'react-native';
import Svg, { G, Path } from 'react-native-svg';
import type { FlisProps, FlisType } from './typer';
import { Farge } from './gjestebok';
import { bane, type Strek } from './kjente2/tegning';
import { FONT, Kn, Ramme, Skjold, st, tekstValg, Tx, useAngre } from './kjente2/verktoy';

type Tavle = { flate: string; kant: string; farger: string[]; kritt: boolean; tekst: string };
const TAVLER: Record<string, Tavle> = {
  gronn: { flate: '#23392F', kant: '#8A5A32', farger: ['#F6F4EA', '#FFE27A', '#FFA9C6', '#9BD8FF', '#B6F0A5'], kritt: true, tekst: '#F6F4EA' },
  svart: { flate: '#1B1C1F', kant: '#4A4A50', farger: ['#F6F4EA', '#FFE27A', '#FFA9C6', '#9BD8FF', '#B6F0A5'], kritt: true, tekst: '#F6F4EA' },
  hvit: { flate: '#FDFDFB', kant: '#C9CCD3', farger: ['#1C1C1E', '#2F7FE0', '#D4589B', '#2E9E6B', '#E8743B'], kritt: false, tekst: '#1C1C1E' },
  neon: { flate: '#0C0A16', kant: '#FF5FC1', farger: ['#FF5FC1', '#22D3EE', '#B8FF5C', '#FFD166', '#A78BFA'], kritt: false, tekst: '#FFFFFF' },
};
/** Tavla er 1000 enheter bred i vanlig størrelse. Alle flisene viser hele tegningen, uansett form. */
const BRED = 1000;

function Krittavle(p: FlisProps) {
  const look = tekstValg(p.valg.utseende, 'gronn'), t = TAVLER[look] ?? TAVLER.gronn, streker = (Array.isArray(p.valg.streker) ? p.valg.streker : []) as Strek[];
  const [nr, settNr] = useState(0), { vis, bobla } = useAngre();
  const kant = 9, plass = p.stor ? 150 : p.h > 1 ? 54 : 0, b = p.bredde - kant * 2, h = p.hoyde - kant * 2 - (p.stor ? 0 : plass);
  const farger = p.stor ? t.farger : t.farger.slice(0, p.b > 1 ? 5 : 4);
  const visk = () => { p.settValg({ streker: [] }); vis('Tavla er visket', () => p.settValg({ streker })); };
  const verktoy = (
    <>
      {farger.map((c, i) => <Farge key={c} c={c} valgt={i === nr} trykk={() => settNr(i)} str={p.stor ? 38 : 28} />)}
      <Kn ikon="arrow.uturn.backward" navn="Angre siste strek" av={!streker.length} trykk={() => p.settValg({ streker: streker.slice(0, -1) })} />
      {p.stor || p.b > 1 ? <Kn tekst="Visk" ikon="eraser.fill" av={!streker.length} trykk={visk} /> : <Kn ikon="eraser.fill" navn="Visk tavla" av={!streker.length} trykk={visk} />}
    </>
  );
  return (
    <Ramme p={{ ...p, visTittel: false }} stil={{ slag: 'naken', blekk: t.tekst }} luft={kant} gap={0} ytre={{ backgroundColor: t.kant }} under={bobla}>
      <Skjold stil={{ flex: 1, backgroundColor: t.flate, borderRadius: 20, borderCurve: 'continuous', overflow: 'hidden' }}>
        <Flate b={b} h={p.stor ? p.hoyde - kant * 2 : h} t={t} streker={streker} farge={t.farger[nr] ?? t.farger[0]} neon={look === 'neon'} ferdig={(s) => p.settValg({ streker: [...streker, s].slice(-500) })} />
        {!streker.length ? <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, top: 0, height: h, alignItems: 'center', justifyContent: 'center' }}><Tx str={p.stor ? 44 : 26} farge={t.tekst} font={t.kritt ? FONT.kritt : FONT.hand} stil={{ opacity: 0.6 }}>Tegn her</Tx></View> : null}
      </Skjold>
      {plass && !p.stor ? <View style={[st.rad, { height: plass, gap: p.b > 1 ? 6 : 0, paddingTop: 6, justifyContent: 'space-between' }]} pointerEvents="box-none">{verktoy}<Kn ikon="arrow.up.left.and.arrow.down.right" navn="Stor tavle" trykk={p.maksimer} str={16} /></View> : null}
      {p.stor ? <View style={[st.rad, { position: 'absolute', left: 22, bottom: 20, gap: 8, padding: 6, borderRadius: 30, backgroundColor: look === 'hvit' ? 'rgba(0,0,0,.07)' : 'rgba(0,0,0,.4)' }]}>{verktoy}</View> : null}
      {!plass ? <View style={{ position: 'absolute', right: kant + 2, bottom: kant + 2, flexDirection: 'row', gap: 4 }}>{streker.length ? <Kn ikon="arrow.uturn.backward" navn="Angre siste strek" trykk={() => p.settValg({ streker: streker.slice(0, -1) })} str={15} /> : null}<Kn ikon="arrow.up.left.and.arrow.down.right" navn="Stor tavle" trykk={p.maksimer} str={15} /></View> : null}
    </Ramme>
  );
}

function Flate({ b, h, t, streker, farge, neon, ferdig }: { b: number; h: number; t: Tavle; streker: Strek[]; farge: string; neon: boolean; ferdig: (s: Strek) => void }) {
  const [naa, settNaa] = useState<number[][] | null>(null);
  // Utsnittet av tavla. Det flytter seg aldri mens han tegner her, bare når noe fra en annen skjerm eller størrelse ellers havnet utenfor.
  const vindu = useRef<{ x: number; y: number; b: number; h: number; form: string } | null>(null), form = `${b}x${h}`;
  const v = useMemo(() => {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const s of streker) for (const [x, y] of s.p) { x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y); }
    const f = vindu.current, B = BRED * Math.min(1, b / 620), H = (B * h) / b;
    if (x0 === Infinity) return (vindu.current = { x: 0, y: 0, b: B, h: H, form });
    if (f?.form === form && x0 >= f.x && y0 >= f.y && x1 <= f.x + f.b && y1 <= f.y + f.h) return f;
    const k = Math.max(1, (x1 - x0 + 40) / B, (y1 - y0 + 40) / H), bb = B * k, hh = H * k;
    const inne = x0 >= 0 && y0 >= 0 && x1 <= bb && y1 <= hh && b > 620;
    return (vindu.current = { x: inne ? 0 : (x0 + x1 - bb) / 2, y: inne ? 0 : (y0 + y1 - hh) / 2, b: bb, h: hh, form });
  }, [streker, form]);
  const r = useRef({ v, b, farge, ferdig, p: [] as number[][], start: [0, 0] });
  Object.assign(r.current, { v, b, farge, ferdig });
  useEffect(() => { settNaa(null); }, [streker]);
  const tykk = (v.b / b) * Math.max(4, Math.min(9, b / 110));
  const tykkelse = useRef(tykk); tykkelse.current = tykk;
  const pan = useMemo(() => {
    const til = (x: number, y: number) => { const { v: u, b: B } = r.current, s = u.b / B; return [Math.round(u.x + x * s), Math.round(u.y + y * s)]; };
    const slutt = () => { const { p, farge: c } = r.current; r.current.p = []; if (p.length) r.current.ferdig({ c, w: Math.round(tykkelse.current * 10) / 10, p }); };
    return PanResponder.create({
      onStartShouldSetPanResponder: () => true, onMoveShouldSetPanResponder: () => true, onPanResponderTerminationRequest: () => false,
      onPanResponderGrant: (e) => { r.current.start = [e.nativeEvent.locationX, e.nativeEvent.locationY]; r.current.p = [til(e.nativeEvent.locationX, e.nativeEvent.locationY)]; settNaa(r.current.p); },
      onPanResponderMove: (_, g) => { const n = til(r.current.start[0] + g.dx, r.current.start[1] + g.dy), s = r.current.p[r.current.p.length - 1]; if (Math.hypot(n[0] - s[0], n[1] - s[1]) < 4) return; r.current.p = [...r.current.p, n]; settNaa(r.current.p); },
      onPanResponderRelease: slutt, onPanResponderTerminate: slutt,
    });
  }, []);
  const alle = naa ? [...streker, { c: farge, w: tykk, p: naa }] : streker;
  return (
    <View {...pan.panHandlers} accessibilityLabel="Tavla. Tegn med fingeren." style={{ width: b, height: h }}>
      <Svg width={b} height={h} viewBox={`${v.x} ${v.y} ${v.b} ${v.h}`} pointerEvents="none">
        {alle.map((s, i) => { const d = bane(s.p, 1, 1), felles = { d, fill: 'none', strokeLinecap: 'round' as const, strokeLinejoin: 'round' as const }; return (
          <G key={i}>
            {neon ? <Path {...felles} stroke={s.c} strokeWidth={s.w * 3.2} opacity={0.22} /> : null}
            <Path {...felles} stroke={neon ? '#fff' : s.c} strokeWidth={s.w} opacity={t.kritt ? 0.92 : 1} />
            {neon ? <Path {...felles} stroke={s.c} strokeWidth={s.w * 1.5} opacity={0.6} /> : null}
            {/* Korn i kritten */}
            {t.kritt ? <Path {...felles} stroke={t.flate} strokeWidth={s.w * 0.3} strokeDasharray={`${s.w * 0.12} ${s.w * 0.45}`} opacity={0.3} /> : null}
          </G>
        ); })}
      </Svg>
    </View>
  );
}

export const krittavle: FlisType = {
  type: 'krittavle', navn: 'Krittavle', ikon: 'scribble.variable', farge: '#2F5A48', under: 'Tegn rett på veggen med fingeren', kategori: 'Moro', b: 2, h: 2, populær: 72,
  kilder: [], Flis: Krittavle,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'gronn', mulige: [{ v: 'gronn', navn: 'Grønn tavle' }, { v: 'svart', navn: 'Svart tavle' }, { v: 'hvit', navn: 'Hvit tavle' }, { v: 'neon', navn: 'Neon' }] }],
};
