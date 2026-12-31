import { type ReactNode, useCallback, useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { feir, Hake, useStaa } from '../kryss';
import { be } from '../bro';
import { Konfetti } from '../konfetti';
import { Ikon, trykkLett, Tx } from './kjente2/verktoy';

// Nyttårslista (Tor 31.12.2026): står der Bilder står til alt er krysset av. Midlertidig: fjernes etter nyttår.
type Rad = { id: string; rekke: number; tekst: string; done: boolean; done_at: string | null };
const rest = (metode: string, valg: Record<string, string>, kropp?: unknown): Promise<any> =>
  be('rest', { metode, tabell: 'hjem_nyttaar', valg, ...(kropp === undefined ? {} : { kropp }) });

export function useNyttaar(paa: boolean) {
  const [rader, settRader] = useState<Rad[]>([]), [, settNaa] = useState(0), [fest, settFest] = useState(false), venter = useRef(0);
  const hent = useCallback(() => {
    if (venter.current) return;
    rest('GET', { select: 'id,rekke,tekst,done,done_at', order: 'rekke' }).then((l) => { if (!venter.current && Array.isArray(l)) settRader(l as Rad[]); }).catch(() => {});
  }, []);
  useEffect(() => { if (!paa) return; hent(); const t = setInterval(() => { hent(); settNaa(Date.now()); }, 4000); return () => clearInterval(t); }, [paa, hent]);
  const kryss = (r: Rad) => {
    const done = !r.done, ny = rader.map((x) => (x.id === r.id ? { ...x, done, done_at: done ? new Date().toISOString() : null } : x));
    if (!done) trykkLett();
    settRader(ny); venter.current++;
    if (ny.every((x) => x.done)) settFest(true);
    rest('PATCH', { id: 'eq.' + r.id }, { done, done_at: done ? new Date().toISOString() : null })
      .catch(() => settRader(rader)).finally(() => { venter.current--; });
  };
  /** Fra telefonen: ny oppgave i lista, som PC-en så legger inn i Tody */
  const leggTil = (tekst: string) => rest('POST', {}, { tekst, tody_navn: tekst, til_tody: true }).then(() => hent());
  // Bildene kommer tilbake kl. 16 nyttårsaften (Tor 31.12.2026)
  const forTidlig = Date.now() < new Date(2026, 11, 31, 16).getTime();
  return { rader, kryss, leggTil, fest, lukkFest: () => settFest(false), vis: paa && forTidlig && (fest || rader.some((r) => !r.done)) };
}

const FARGER = ['#FAC775', '#ED93B1', '#5DCAA5', '#85B7EB', '#F0997B'];
const STEDER = [[0.55, 14], [0.72, 6], [0.87, 20], [0.64, 34], [0.8, 38], [0.93, 4]];
/** Ett fyrverkeri for hvert kryss, inntil seks */
function Rakett({ x, y, farge }: { x: number; y: number; farge: string }) {
  const rolig = useRolig(), a = useRef(new Animated.Value(0)).current;
  useEffect(() => { if (rolig) { a.setValue(1); return; } a.setValue(0); const u = Animated.spring(a, { toValue: 1, friction: 4, tension: 60, useNativeDriver: true }); u.start(); return () => u.stop(); }, [rolig]);
  return (
    <Animated.View pointerEvents="none" style={{ position: 'absolute', left: x, top: y, width: 34, height: 34, transform: [{ scale: a }, { rotate: a.interpolate({ inputRange: [0, 1], outputRange: ['-90deg', '0deg'] }) }] }}>
      {[0, 45, 90, 135, 180, 225, 270, 315].map((v) => (
        <View key={v} style={{ position: 'absolute', left: 16, top: 0, width: 2.5, height: 34, transform: [{ rotate: `${v}deg` }] }}>
          <View style={{ height: 10, borderRadius: 2, backgroundColor: farge }} />
        </View>
      ))}
    </Animated.View>
  );
}

const HEIA = ['Første rakett venter på deg', 'God start, dette går bra', 'Godt i gang', 'Over halvveis!', 'Snart i mål', 'Bare litt til'];

/** Ringen mot midnatt: en prikk for hver oppgave, tent når den er gjort. Får plassen som lista ikke bruker. */
function Ring({ gjort, antall }: { gjort: number; antall: number }) {
  const [m, settM] = useState({ b: 0, h: 0 });
  const d = Math.min(m.h - 34, m.b * 0.6, 300), r = d / 2 - 8;
  const min = Math.max(0, Math.floor((new Date(2027, 0, 1).getTime() - Date.now()) / 60000));
  const del = antall ? gjort / antall : 0;
  const rolig = useRolig(), slag = useRef(new Animated.Value(1)).current, forrige = useRef(gjort);
  useEffect(() => {
    const opp = gjort > forrige.current;
    forrige.current = gjort;
    if (!opp || rolig) return;
    slag.setValue(0);
    const u = Animated.timing(slag, { toValue: 1, duration: 900, useNativeDriver: true });
    u.start();
    return () => { u.stop(); slag.setValue(1); };
  }, [gjort, rolig]);
  return (
    <View style={{ flexGrow: 1, flexBasis: 0, alignItems: 'center', justifyContent: 'center' }} onLayout={(e) => { const { width: b, height: h } = e.nativeEvent.layout; settM({ b, h }); }}>
      {d >= 110 ? (
        <Animated.View style={{ width: d, height: d, alignItems: 'center', justifyContent: 'center', transform: [{ scale: slag.interpolate({ inputRange: [0, 0.2, 0.45, 0.65, 1], outputRange: [1, 1.1, 0.97, 1.02, 1] }) }] }}>
          {/* Lysringen som slår ut fra midten */}
          <Animated.View pointerEvents="none" style={{ position: 'absolute', left: 8, top: 8, width: d - 16, height: d - 16, borderRadius: d / 2, borderWidth: 6, borderColor: '#FAC775', opacity: slag.interpolate({ inputRange: [0, 0.1, 0.8, 1], outputRange: [0, 0.9, 0, 0] }), transform: [{ scale: slag.interpolate({ inputRange: [0, 0.8, 1], outputRange: [0.6, 1.3, 1.3] }) }] }} />
          {Array.from({ length: antall }, (_, i) => {
            const v = (i / antall) * 2 * Math.PI, tent = i < gjort, str = tent ? 14 : 9;
            return <Hake key={i} paa={tent} stil={{ position: 'absolute', left: d / 2 + r * Math.sin(v) - str / 2, top: d / 2 - r * Math.cos(v) - str / 2 }}><View style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: tent ? FARGER[i % FARGER.length] : '#185FA5' }} /></Hake>;
          })}
          <Tx str={d >= 200 ? 48 : 28} v="700" farge="#FAC775" tall>{Math.floor(min / 60)}:{String(min % 60).padStart(2, '0')}</Tx>
          <Tx str={d >= 200 ? 17 : 12} farge="#B5D4F4">til 2027</Tx>
        </Animated.View>
      ) : null}
      {m.h >= 30 ? <Tx str={20} v="600" farge="#FFFFFF" midt>{HEIA[gjort ? Math.max(1, Math.min(5, Math.floor(del * 6))) : 0]}</Tx> : null}
    </View>
  );
}

/** Åpne øverst og de siste avkryssede nederst, aldri mer enn tre. Den som nettopp er krysset av står stille i pausen; blir
 *  det da fire avkryssede, tones den eldste bort der den står (`skjult`) uten at noe flytter seg. */
export function useDelt(n: ReturnType<typeof useNyttaar>) {
  const nyest = (a: Rad, b: Rad) => (b.done_at ?? '').localeCompare(a.done_at ?? '') || b.rekke - a.rekke;
  const s = useStaa(n.rader, (r) => r.done, (a) => [...a.filter((r) => !r.done), ...a.filter((r) => r.done).sort(nyest).slice(0, 3)]);
  const gamle = s.vis.filter((r) => r.done && !s.holdt(r.id)).sort(nyest), paaVei = s.vis.filter((r) => s.holdt(r.id)).length;
  const skjult = new Set(gamle.slice(Math.max(0, 3 - paaVei)).map((r) => r.id));
  return { vises: s.vis, holdt: s.holdt, skjult };
}

/** Raden glir synlig til den nye plassen sin, også over til den andre spalta */
function Glidrad({ x, y, b, skjult, children }: { x: number; y: number; b: number; skjult: boolean; children: ReactNode }) {
  const rolig = useRolig(), v = useRef(new Animated.ValueXY({ x, y })).current;
  useEffect(() => {
    if (rolig) { v.setValue({ x, y }); return; }
    const u = Animated.timing(v, { toValue: { x, y }, duration: 600, easing: Easing.inOut(Easing.cubic), useNativeDriver: true });
    u.start();
    return () => u.stop();
  }, [x, y, rolig]);
  return <Animated.View pointerEvents={skjult ? 'none' : 'auto'} accessibilityElementsHidden={skjult} style={{ position: 'absolute', left: 0, top: 0, width: b, opacity: skjult ? 0 : 1, transform: v.getTranslateTransform() }}>{children}</Animated.View>;
}

export function Nyttaar({ n, bredde }: { n: ReturnType<typeof useNyttaar>; bredde: number }) {
  const gjort = n.rader.filter((r) => r.done).length, igjen = n.rader.length - gjort;
  // Aldri mer enn tre avkryssede (Tor 31.12.2026): de siste blir stående, så et feiltrykk kan angres
  const { vises, holdt, skjult } = useDelt(n);
  const halv = Math.ceil(vises.length / 2), spalte = (bredde - 32 - 16) / 2;
  return (
    <View style={{ flex: 1, backgroundColor: '#042C53', padding: 16 }}>
      {STEDER.slice(0, Math.min(6, gjort)).map(([x, y], i) => <Rakett key={i} x={x * bredde - 34} y={y} farge={FARGER[i % FARGER.length]} />)}
      <Tx str={30} v="700" farge="#FFFFFF">Før midnatt</Tx>
      <Tx str={17} farge="#B5D4F4" tall>{igjen} igjen · {gjort} av {n.rader.length} tatt</Tx>
      <View style={{ height: halv * 52, flexShrink: 1, marginTop: 10 }}>
        {vises.map((r, i) => (
          <Glidrad key={r.id} x={i < halv ? 0 : spalte + 16} y={(i % halv) * 52} b={spalte} skjult={skjult.has(r.id)}>
            <Pressable onPress={(e) => { if (!r.done) feir(e); n.kryss(r); }} accessibilityRole="checkbox" accessibilityState={{ checked: r.done }} accessibilityLabel={r.tekst}
              style={{ height: 52, flexDirection: 'row', alignItems: 'center', gap: 10, borderTopWidth: 0.5, borderColor: '#185FA5', opacity: r.done && !holdt(r.id) ? 0.45 : 1 }}>
              <Hake paa={r.done}><Ikon navn={r.done ? 'checkmark.circle.fill' : 'circle'} str={24} farge={holdt(r.id) ? '#34C759' : '#FFFFFF'} /></Hake>
              <Tx str={18} farge="#FFFFFF" stil={{ flex: 1, textDecorationLine: r.done ? 'line-through' : 'none' }}>{r.tekst}</Tx>
            </Pressable>
          </Glidrad>
        ))}
      </View>
      <Ring gjort={gjort} antall={n.rader.length} />
      {n.fest ? <Konfetti tekst="Alt klart. Godt nytt år!" lukk={n.lukkFest} /> : null}
    </View>
  );
}
