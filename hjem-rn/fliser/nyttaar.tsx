import { useCallback, useEffect, useRef, useState } from 'react';
import { Animated, Pressable, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { feir, Hake, mykt, useMyktVed, UT_TID } from '../kryss';
import { be } from '../bro';
import { Konfetti } from '../konfetti';
import { Ikon, trykkLett, Tx } from './kjente2/verktoy';

// Nyttårslista (Tor 31.12.2026): står der Bilder står til alt er krysset av. Midlertidig: fjernes etter nyttår.
type Rad = { id: string; rekke: number; tekst: string; done: boolean; done_at: string | null };
const rest = (metode: string, valg: Record<string, string>, kropp?: unknown): Promise<any> =>
  be('rest', { metode, tabell: 'hjem_nyttaar', valg, ...(kropp === undefined ? {} : { kropp }) });

export function useNyttaar(paa: boolean) {
  const [rader, settRader] = useState<Rad[]>([]), [, settNaa] = useState(0), [fest, settFest] = useState(false), venter = useRef(0);
  // Nettopp krysset av: står der den sto til haken har spunnet, og glir så ned til de avkryssede
  const [holdt, settHoldt] = useState<string[]>([]), ur = useRef<Record<string, ReturnType<typeof setTimeout>>>({});
  useEffect(() => () => { Object.values(ur.current).forEach(clearTimeout); }, []);
  const hent = useCallback(() => {
    if (venter.current) return;
    rest('GET', { select: 'id,rekke,tekst,done,done_at', order: 'rekke' }).then((l) => { if (!venter.current && Array.isArray(l)) settRader(l as Rad[]); }).catch(() => {});
  }, []);
  useEffect(() => { if (!paa) return; hent(); const t = setInterval(() => { hent(); settNaa(Date.now()); }, 4000); return () => clearInterval(t); }, [paa, hent]);
  const kryss = (r: Rad) => {
    const done = !r.done, ny = rader.map((x) => (x.id === r.id ? { ...x, done, done_at: done ? new Date().toISOString() : null } : x));
    clearTimeout(ur.current[r.id]);
    mykt();
    if (done) ur.current[r.id] = setTimeout(() => { mykt(); settHoldt((a) => a.filter((x) => x !== r.id)); }, UT_TID);
    else trykkLett();
    settHoldt((a) => (done ? [...a.filter((x) => x !== r.id), r.id] : a.filter((x) => x !== r.id)));
    settRader(ny); venter.current++;
    if (ny.every((x) => x.done)) settFest(true);
    rest('PATCH', { id: 'eq.' + r.id }, { done, done_at: done ? new Date().toISOString() : null })
      .catch(() => settRader(rader)).finally(() => { venter.current--; });
  };
  /** Fra telefonen: ny oppgave i lista, som PC-en så legger inn i Tody */
  const leggTil = (tekst: string) => rest('POST', {}, { tekst, tody_navn: tekst, til_tody: true }).then(() => hent());
  // Bildene kommer tilbake kl. 16 nyttårsaften (Tor 31.12.2026)
  const forTidlig = Date.now() < new Date(2026, 11, 31, 16).getTime();
  return { rader, holdt, kryss, leggTil, fest, lukkFest: () => settFest(false), vis: paa && forTidlig && (fest || rader.some((r) => !r.done)) };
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

/** Åpne (med dem som nettopp er krysset av, på plassen sin) og de siste avkryssede, aldri mer enn tre i alt */
export function delt(n: ReturnType<typeof useNyttaar>) {
  const aapne = n.rader.filter((r) => !r.done || n.holdt.includes(r.id)), paaVei = aapne.filter((r) => r.done).length;
  const tatt = n.rader.filter((r) => r.done && !n.holdt.includes(r.id)).sort((a, b) => (b.done_at ?? '').localeCompare(a.done_at ?? '') || b.rekke - a.rekke).slice(0, Math.max(0, 3 - paaVei));
  return { aapne, tatt };
}

export function Nyttaar({ n, bredde }: { n: ReturnType<typeof useNyttaar>; bredde: number }) {
  const gjort = n.rader.filter((r) => r.done).length, igjen = n.rader.length - gjort;
  // Aldri mer enn tre avkryssede (Tor 31.12.2026): de siste blir stående, så et feiltrykk kan angres
  const { aapne, tatt } = delt(n);
  const vises = [...aapne, ...tatt];
  useMyktVed(vises.map((r) => r.id).join());
  const halv = Math.ceil(vises.length / 2);
  return (
    <View style={{ flex: 1, backgroundColor: '#042C53', padding: 16 }}>
      {STEDER.slice(0, Math.min(6, gjort)).map(([x, y], i) => <Rakett key={i} x={x * bredde - 34} y={y} farge={FARGER[i % FARGER.length]} />)}
      <Tx str={30} v="700" farge="#FFFFFF">Før midnatt</Tx>
      <Tx str={17} farge="#B5D4F4" tall>{igjen} igjen · {gjort} av {n.rader.length} tatt</Tx>
      <View style={{ flexShrink: 1, flexDirection: 'row', gap: 16, marginTop: 10 }}>
        {[vises.slice(0, halv), vises.slice(halv)].map((kol, k) => (
          <View key={k} style={{ flex: 1 }}>
            {kol.map((r) => (
              <Pressable key={r.id} onPress={(e) => { if (!r.done) feir(e); n.kryss(r); }} accessibilityRole="checkbox" accessibilityState={{ checked: r.done }} accessibilityLabel={r.tekst}
                style={{ height: 52, flexShrink: 1, flexDirection: 'row', alignItems: 'center', gap: 10, borderTopWidth: 0.5, borderColor: '#185FA5', opacity: r.done && !n.holdt.includes(r.id) ? 0.45 : 1 }}>
                <Hake paa={r.done}><Ikon navn={r.done ? 'checkmark.circle.fill' : 'circle'} str={24} farge={n.holdt.includes(r.id) ? '#34C759' : '#FFFFFF'} /></Hake>
                <Tx str={18} farge="#FFFFFF" stil={{ flex: 1, textDecorationLine: r.done ? 'line-through' : 'none' }}>{r.tekst}</Tx>
              </Pressable>
            ))}
          </View>
        ))}
      </View>
      <Ring gjort={gjort} antall={n.rader.length} />
      {n.fest ? <Konfetti tekst="Alt klart. Godt nytt år!" lukk={n.lukkFest} /> : null}
    </View>
  );
}
