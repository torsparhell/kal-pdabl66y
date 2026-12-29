import { useCallback, useEffect, useRef, useState } from 'react';
import { Animated, Easing, Keyboard, Platform, StyleSheet, useWindowDimensions, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { husk, les, si, start, useTilstand } from '../bro';
import { Vern } from '../meny/deler';
import { MAPPER } from '../meny/mapper';
import { finnType, katalog } from '../meny/katalog';
import { Tk } from '../meny/deler';
import { fraFavoritt, fraVegg, hentKladd, maal, ny, slettStille, urort } from './kladd';
import type { Favoritt } from './favoritt';
import { vegger } from './ord';
import { Plasser } from './Plasser';
import { send, useSending } from './sending';
import { legg } from './tilvegg';
import { oppdaterTilgang } from './tilgang';
import { Tilpass } from './Tilpass';
import { type Filter, Velg } from './Velg';

// Siden «fliser» på telefonen (Tor 28.12.2026 kl. 12.37): velg, tilpass, plasser og send. iPhone Duos ytre skjerm først, men uten noe
// som bare finnes på iOS, så Android kan bruke den samme koden.

type Side = { s: 'velg' } | { s: 'tilpass'; k: string } | { s: 'plasser'; k: string } | { s: 'vegg' };
type Husket = { sider: Side[]; vegg: string; filter: Filter };
const les_ = (): Partial<Husket> => { try { return JSON.parse(les().husk.telefon || '{}'); } catch { return {}; } };

/** `lukk`: tilbake fra første side. Uten den står systemets egen tilbakeknapp for det. */
export function Telefon({ lukk }: { lukk?: () => void }) {
  useEffect(() => start(), []);
  const klar = useTilstand().klar;
  return <Vern navn="telefon" ved={<View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', padding: 30 }}><Tk>Siden stoppet på en feil. Den er meldt fra om.</Tk></View>}>{klar && katalog().length ? <Sider lukk={lukk ?? (() => si({ type: 'lukkSide' }))} /> : null}</Vern>;
}

function Sider({ lukk }: { lukk: () => void }) {
  const t = useTilstand(), rolig = useRolig(), { width } = useWindowDimensions(), [h0] = useState(les_);
  // Han kommer tilbake dit han var. Kladder som er sendt eller slettet i mellomtiden, hoppes over.
  const [sider, settSider] = useState<Side[]>(() => { const l = (h0.sider ?? []).filter((x) => !('k' in x) || !!finnType(hentKladd(x.k)?.type ?? '')); return l.length && l[0].s === 'velg' ? l : [{ s: 'velg' }]; });
  const [valgtVegg, settVegg] = useState(h0.vegg ?? ''), vegg = vegger().some((v) => v.id === valgtVegg) ? valgtVegg : vegger().find((v) => v.vist)?.id ?? vegger()[0].id, [filter, settFilterRaa] = useState<Filter>(h0.filter && (!h0.filter.kat || MAPPER.some((m) => m.id === h0.filter!.kat)) ? h0.filter : { kat: '', sok: '', y: 0 });
  const x = useRef(new Animated.Value(0)).current, gli = (fra: number) => { if (rolig) return; x.setValue(fra); Animated.timing(x, { toValue: 0, duration: 240, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start(); };
  const settFilter = useCallback((e: Partial<Filter>) => settFilterRaa((f) => ({ ...f, ...e })), []);
  useSending();
  useEffect(() => { oppdaterTilgang(); }, [t.profil]);
  useEffect(() => { const u = setTimeout(() => husk('telefon', JSON.stringify({ sider, vegg, filter: { ...filter, sok: '' } } satisfies Husket)), 400); return () => clearTimeout(u); }, [sider, vegg, filter]);
  // Tilbakesveipet til systemet lukker hele siden, så det skal bare virke på den første
  useEffect(() => { si({ type: 'dybde', n: sider.length - 1 }); }, [sider.length]);
  const frem = (s: Side) => { if (Platform.OS === 'android') Keyboard.dismiss(); settSider((l) => [...l, s]); gli(width * 0.35); };
  const tilbake = () => {
    if (sider.length < 2) { lukk(); return; }
    const naa = sider[sider.length - 1], k = 'k' in naa ? hentKladd(naa.k) : null;
    settSider((l) => l.slice(0, -1)); gli(-width * 0.2);
    // Bare sett på: ikke noe å fortsette på
    if (k && urort(k) && !sider.slice(0, -1).some((x) => 'k' in x && x.k === k.id)) slettStille(k.id);
  };
  /** Ett trykk på en favoritt: er det plass, sendes den. Ellers velger han hva den skal bytte ut. */
  const leggFav = (f: Favoritt) => { const q = fraFavoritt(f); if (maal(vegg, q.type).every((o) => legg(o.fliser, q, vegg, o.opp))) send(q, [vegg]); else frem({ s: 'plasser', k: q.id }); };
  const naa = sider[sider.length - 1], k = 'k' in naa ? hentKladd(naa.k) : null;
  // Kladden er borte (sendt fra en annen telefon, eller angret): tilbake til lista, aldri en tom side
  useEffect(() => { if ('k' in naa && !k) settSider([{ s: 'velg' }]); }, [naa, !k]);
  const el = (s: Side) => {
    if (s.s === 'velg') return <Velg vegg={vegg} filter={filter} settFilter={settFilter} tilbake={lukk} velg={(type, valg) => frem({ s: 'tilpass', k: ny(type, valg).id })} lagEgen={() => frem({ s: 'tilpass', k: ny('egen').id })} fortsett={(q) => frem({ s: q.plass || q.bytt ? 'plasser' : 'tilpass', k: q.id })} tilVegg={() => frem({ s: 'vegg' })} leggFav={leggFav} tilpassFav={(f) => frem({ s: 'tilpass', k: fraFavoritt(f).id })} />;
    const q = 'k' in s ? hentKladd(s.k) : null;
    if ('k' in s && !q) return null;
    if (s.s === 'tilpass') return <Tilpass k={q!} tilbake={tilbake} videre={() => frem({ s: 'plasser', k: s.k })} />;
    return <Plasser k={q} vegg={vegg} settVegg={settVegg} tilbake={tilbake} hent={(f, v) => { const n = fraVegg(f, v); frem({ s: 'tilpass', k: n.id }); }} tilListe={() => { settFilter({ kat: '', sok: '', y: 0 }); settSider([{ s: 'velg' }]); gli(-width * 0.2); }} ferdig={() => { settSider([{ s: 'velg' }, { s: 'vegg' }]); }} />;
  };
  // Lista blir liggende under, så den står der han slapp den. De andre sidene tegnes bare når de er framme.
  return (
    <Animated.View style={{ flex: 1, transform: [{ translateX: x }] }}>
      <View style={[StyleSheet.absoluteFill, sider.length > 1 && { display: 'none' }]}>{el({ s: 'velg' })}</View>
      {sider.length > 1 ? <View key={naa.s + ('k' in naa ? naa.k : '')} style={StyleSheet.absoluteFill}>{el(naa)}</View> : null}
    </Animated.View>
  );
}
