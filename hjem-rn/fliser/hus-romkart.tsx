import { type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { PanResponder, Pressable, View } from 'react-native';
import { type Kilde, useKilde, utfor } from './data';
import { type Gjor, Ikon, Tx } from './hus-felles';
import type { Rom } from './hus-robot';
import type { FlisProps } from './typer';

// Et enkelt romkart: en firkant per rom på et rutenett. Legger seg selv ut, og han kan flytte og endre størrelse på rommene.
// Kartet er felles for «Støvsug dette rommet» og «Liv i huset» (lager.romkart), og ligger også i valgene til flisa.

const KOL = 12, RAD = 12;
type Plass = [x: number, y: number, b: number, h: number];
export type Kart = Record<string, Plass>;
const nokkel = (r: Rom) => r.navn.toLowerCase();
const gyldig = (p: unknown): p is Plass => Array.isArray(p) && p.length === 4 && p.every((n) => typeof n === 'number' && Number.isFinite(n)) && p[2] > 0 && p[3] > 0;

/** Rommene i rader med litt ulik bredde, så det ligner et hus */
function utlegg(rom: Rom[]): Kart {
  const n = rom.length, rk = n <= 2 ? 1 : n <= 6 ? 2 : n <= 12 ? 3 : 4, ut: Kart = {};
  let i = 0, y = 0;
  for (let r = 0; r < rk; r++) {
    const k = Math.floor(n / rk) + (r >= rk - (n % rk) ? 1 : 0), h = Math.round(((r + 1) * RAD) / rk) - y;
    let x = 0;
    for (let j = 0; j < k; j++) { const skjev = k > 1 && k < 5 ? (j === r % k ? 1 : j === (r + 1) % k ? -1 : 0) : 0, b = j === k - 1 ? KOL - x : Math.round(KOL / k) + skjev; ut[nokkel(rom[i++])] = [x, y, b, h]; x += b; }
    y += h;
  }
  return ut;
}

export function useRomkart(p: FlisProps, rom: Rom[], g: Gjor) {
  const k = useKilde('lager.romkart') as Kilde<{ rom?: Kart }>, [egen, settEgen] = useState<Kart | null>(null);
  const lagret = egen ?? k.data?.rom ?? (p.valg.kart as Kart | undefined);
  // Flyttet fra en annen skjerm imens: da gjelder det
  useEffect(() => settEgen(null), [k.data]);
  const kart = useMemo(() => {
    const std = utlegg(rom), har = lagret && typeof lagret === 'object' ? lagret : {};
    // Et rom som er nytt siden han flyttet på dem, får plassen fra utlegget
    return Object.fromEntries(rom.map((r) => [nokkel(r), gyldig(har[nokkel(r)]) ? har[nokkel(r)] : std[nokkel(r)]])) as Kart;
  }, [rom.map(nokkel).join(), lagret]);
  const skriv = (ny: Kart) => { settEgen(ny); p.settValg({ kart: ny }); if (k.status !== 'henter' && k.status !== 'feil') utfor('lager.sett', { navn: 'romkart', verdi: { rom: { ...k.data?.rom, ...ny } }, grunn: k.data ?? null }); };
  const sett = (ny: Kart, tekst: string) => { const for_ = kart; skriv(ny); g.vis({ tekst, angre: () => skriv(for_) }); };
  return { kart, sett };
}

export type Romstil = { farge: string; blekk?: string; under?: string; ikon?: string; bak?: ReactNode; kant?: string };
export function Romkart({ rom, kart, sett, B, H, stil, trykk, flytt }: { rom: Rom[]; kart: Kart; sett: (k: Kart, tekst: string) => void; B: number; H: number; stil: (r: Rom) => Romstil; trykk?: (r: Rom) => void; flytt?: boolean }) {
  const rx = B / KOL, ry = H / RAD;
  return (
    <View style={{ width: B, height: H }}>
      {flytt ? Array.from({ length: (KOL - 1) * (RAD - 1) }, (_, i) => <View key={i} pointerEvents="none" style={{ position: 'absolute', left: ((i % (KOL - 1)) + 1) * rx - 1.5, top: (Math.floor(i / (KOL - 1)) + 1) * ry - 1.5, width: 3, height: 3, borderRadius: 2, backgroundColor: 'rgba(255,255,255,.35)' }} />) : null}
      {rom.map((r) => <Ett key={r.id} r={r} rom={rom} kart={kart} sett={sett} rx={rx} ry={ry} stil={stil(r)} trykk={trykk} flytt={flytt} />)}
    </View>
  );
}

function Ett({ r, rom, kart, sett, rx, ry, stil, trykk, flytt }: { r: Rom; rom: Rom[]; kart: Kart; sett: (k: Kart, tekst: string) => void; rx: number; ry: number; stil: Romstil; trykk?: (r: Rom) => void; flytt?: boolean }) {
  const [dra, settDra] = useState<{ dx: number; dy: number; hjorne: boolean } | null>(null), naa = useRef({ r, rom, kart, sett, rx, ry });
  naa.current = { r, rom, kart, sett, rx, ry };
  const slipp = (dx: number, dy: number, hjorne: boolean) => {
    settDra(null);
    const n = naa.current, id = nokkel(n.r), [x, y, b, h] = n.kart[id], klem = (v: number, a: number, c: number) => Math.min(c, Math.max(a, Math.round(v)));
    if (hjorne) { const ny: Plass = [x, y, klem(b + dx / n.rx, 2, KOL - x), klem(h + dy / n.ry, 2, RAD - y)]; if (ny[2] !== b || ny[3] !== h) n.sett({ ...n.kart, [id]: ny }, `${n.r.navn} har fått ny størrelse`); return; }
    const nx = klem(x + dx / n.rx, 0, KOL - b), ny = klem(y + dy / n.ry, 0, RAD - h);
    if (nx === x && ny === y) return;
    // Slippes rommet midt på et annet, bytter de plass
    const mx = x + dx / n.rx + b / 2, my = y + dy / n.ry + h / 2, annet = n.rom.find((a) => { const [ax, ay, ab, ah] = n.kart[nokkel(a)]; return nokkel(a) !== id && mx > ax && mx < ax + ab && my > ay && my < ay + ah; });
    if (annet) { const a = nokkel(annet); n.sett({ ...n.kart, [id]: n.kart[a], [a]: n.kart[id] }, `${n.r.navn} og ${annet.navn.toLowerCase()} har byttet plass`); } else n.sett({ ...n.kart, [id]: [nx, ny, b, h] }, `${n.r.navn} er flyttet`);
  };
  const lag = (hjorne: boolean) => PanResponder.create({
    onStartShouldSetPanResponder: () => true, onPanResponderTerminationRequest: () => false,
    onPanResponderMove: (_, d) => settDra({ dx: d.dx, dy: d.dy, hjorne }), onPanResponderRelease: (_, d) => slipp(d.dx, d.dy, hjorne), onPanResponderTerminate: () => settDra(null),
  });
  const flyttPan = useMemo(() => lag(false), []), strPan = useMemo(() => lag(true), []);
  const [x, y, b, h] = kart[nokkel(r)], bredde = b * rx - 6 + (dra?.hjorne ? dra.dx : 0), hoyde = h * ry - 6 + (dra?.hjorne ? dra.dy : 0), blekk = stil.blekk ?? '#fff';
  const lengste = Math.max(...r.navn.split(' ').map((o) => o.length)), str = Math.max(12, Math.min(22, (bredde - 14) / (lengste * 0.6), hoyde * 0.36)), plassTil = hoyde > str * 1.2 + 26;
  const boks = { position: 'absolute' as const, left: x * rx + 3 + (dra && !dra.hjorne ? dra.dx : 0), top: y * ry + 3 + (dra && !dra.hjorne ? dra.dy : 0), width: Math.max(40, bredde), height: Math.max(30, hoyde), zIndex: dra ? 2 : 0 };
  const inni = (
    <View pointerEvents="none" style={{ flex: 1, borderRadius: 16, borderCurve: 'continuous', backgroundColor: stil.farge, borderWidth: 2, borderColor: stil.kant ?? 'rgba(255,255,255,.28)', alignItems: 'center', justifyContent: 'center', overflow: 'hidden', padding: 3, gap: 2 }}>
      {stil.bak}
      {stil.ikon && plassTil ? <Ikon navn={stil.ikon} str={Math.min(26, hoyde * 0.26)} farge={blekk} /> : null}
      <Tx str={str} vekt="700" midt style={{ color: blekk }}>{r.navn}</Tx>
      {stil.under && plassTil && hoyde > str * 1.2 + (stil.ikon ? 54 : 26) ? <Tx str={14} vekt="600" midt style={{ color: blekk, opacity: 0.85 }}>{stil.under}</Tx> : null}
    </View>
  );
  if (flytt) return (
    <View style={[boks, { opacity: dra ? 0.85 : 1 }]}>
      <View {...flyttPan.panHandlers} style={{ flex: 1 }} accessibilityLabel={`Dra ${r.navn}`}>{inni}</View>
      <View {...strPan.panHandlers} accessibilityLabel={`Endre størrelsen på ${r.navn}`} style={{ position: 'absolute', right: -4, bottom: -4, width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}><View style={{ width: 26, height: 26, borderRadius: 13, backgroundColor: '#fff', alignItems: 'center', justifyContent: 'center' }}><Ikon navn="arrow.up.left.and.arrow.down.right" str={13} farge="#1C1C1E" /></View></View>
    </View>
  );
  if (!trykk) return <View style={boks}>{inni}</View>;
  return <Pressable onPress={() => trykk(r)} accessibilityRole="button" accessibilityLabel={r.navn} style={({ pressed }) => [boks, pressed && { opacity: 0.6, transform: [{ scale: 0.97 }] }]}>{inni}</Pressable>;
}
