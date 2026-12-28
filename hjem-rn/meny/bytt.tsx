import { useEffect } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { type Flis, nyId, useTilstand } from '../bro';
import { Ikon } from '../felles';
import { lagreFavoritt } from '../telefon/favoritt';
import { storrelser } from '../telefon/Tilpass';
import { type Kladd, legg, storsteHer } from '../telefon/tilvegg';
import { boble } from './butikk';
import { tikk } from './deler';
import { finnType, startFor, tegnesHer } from './katalog';
import { lagButikk, useLager } from './lager';
import { type Full, fliser, fullB, navnPaa, settInn, valgFor } from './vegg';

// Veggen er full (Tor 28.12.2026 kl. 13.17): han peker på flisa som skal byttes ut, eller lagrer den nye som favoritt.
// Samme ord og samme regnestykke som på telefonen (telefon/Plasser.tsx og tilvegg.ts). Ingen andre fliser flyttes eller krympes.

/** Flisene han har pekt på når én ikke var stor nok */
const valgtB = lagButikk<string[]>([]);
const kladd = (n: Full, bytt: string[]): Kladd => ({ id: n.id ?? nyId(), type: n.type, b: n.b, h: n.h, tid: 0, av: '', bytt: { 'v.naer': bytt } });
const lukk = () => { valgtB.sett([]); fullB.sett(null); };
function prov(n: Full, bytt: string[]) {
  const for_ = fliser(), ut = for_.filter((f) => bytt.includes(f.id)), id = n.id ?? (tegnesHer(n.type) ? nyId() : n.type), r = legg(for_, { ...kladd(n, bytt), id }, 'v', 'naer', id);
  if (!r) { valgtB.sett(bytt); return; }
  lukk(); settInn(r.fliser, { id, type: n.type, valg: n.valg, gammel: !!n.id }, for_, ut);
}
function velg(n: Full, f: Flis) {
  tikk();
  if (valgFor(f).fast) { boble(`${navnPaa(f)} er låst på veggen. Velg en annen`); return; }
  const for_ = valgtB.les();
  prov(n, for_.includes(f.id) ? for_.filter((x) => x !== f.id) : [...for_, f.id]);
}

/** Over veggen: hver flis kan pekes på, også de Swift tegner */
export function Byttelag({ full, fliser: l, ramme }: { full: Full; fliser: Flis[]; ramme: (f: Flis) => { x: number; y: number; b: number; h: number } }) {
  const valgt = valgtB.bruk();
  return (
    <View style={[StyleSheet.absoluteFill, { zIndex: 30 }]}>
      {l.map((f) => { const r = ramme(f), paa = valgt.includes(f.id); return (
        <Pressable key={f.id} onPress={() => velg(full, f)} accessibilityRole="button" accessibilityLabel={`Bytt ut ${navnPaa(f)}`} accessibilityState={{ selected: paa }}
          style={({ pressed }) => [{ position: 'absolute', left: r.x, top: r.y, width: r.b, height: r.h, borderRadius: 28, borderCurve: 'continuous', borderWidth: 3, borderColor: paa ? '#4193FF' : 'rgba(65,147,255,.55)' }, paa && { borderStyle: 'dashed', backgroundColor: 'rgba(0,0,0,.6)' }, pressed && { backgroundColor: 'rgba(65,147,255,.35)' }]} />); })}
    </View>
  );
}

/** Linja under veggen, der «Spol fram» også ligger. Den dekker aldri en flis. */
export function Fullinje({ full }: { full: Full }) {
  useLager();
  const valgt = valgtB.bruk(), t = useTilstand(), alle = fliser(), ut = alle.filter((f) => valgt.includes(f.id)), T = finnType(full.type), sted = `${t.vegg}.${t.profil}.${t.naer}`;
  // Noe annet har gitt plass, eller veggen er byttet: da er spørsmålet borte
  useEffect(() => () => lukk(), [sted]);
  const mindre = storsteHer(alle, kladd(full, valgt), 'v', 'naer'), lov = (T as { storrelser?: [number, number][] } | undefined)?.storrelser, kan = mindre && (!lov || lov.some(([b, h]) => b === mindre.b && h === mindre.h)) ? mindre : null;
  const navn = ut.map(navnPaa).join(' og ');
  const senere = () => { const r = lagreFavoritt({ type: full.type, b: full.b, h: full.h, valg: { ...startFor(full.type), ...(full.id ? valgFor({ id: full.id, type: full.type } as Flis) : {}), ...full.valg } }); lukk(); boble('Lagret som favoritt. Den ligger øverst i Legg til', r.angre); };
  const knapp = (ikon: string, tekst: string, trykk: () => void, blaa?: boolean) => <Pressable key={tekst} onPress={() => { tikk(); trykk(); }} accessibilityRole="button" style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 48, paddingHorizontal: 18, borderRadius: 24, backgroundColor: blaa ? '#1F7AF0' : 'rgba(255,255,255,.16)' }, pressed && { opacity: 0.6 }]}><Ikon navn={ikon} str={18} farge="#fff" /><Text style={{ color: '#fff', fontSize: 17, fontWeight: '600' }}>{tekst}</Text></Pressable>;
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12, marginHorizontal: 10, marginBottom: 10, paddingVertical: 10, paddingLeft: 20, paddingRight: 10, borderRadius: 28, borderCurve: 'continuous', backgroundColor: '#1C1C22' }}>
      <Text accessibilityLiveRegion="polite" style={{ color: '#fff', fontSize: 19, fontWeight: '700', flex: 1 }}>{ut.length ? `${navn} er for liten. Trykk på en flis til${kan ? ', eller gjør den nye mindre' : ''}` : 'Veggen er full. Trykk på en flis du vil bytte ut'}</Text>
      {kan ? knapp('arrow.down.right.and.arrow.up.left', `Bruk ${(T && storrelser(T, kan).find((x) => x.b === kan.b && x.h === kan.h)?.navn || 'mindre').toLowerCase()} utgave`, () => prov({ ...full, ...kan }, valgt), true) : null}
      {tegnesHer(full.type) && (full.type !== 'egen' || full.valg.beskrivelse) ? knapp('star', 'Lagre til senere', senere) : null}
      {knapp('xmark', 'Avbryt', lukk)}
    </View>
  );
}
