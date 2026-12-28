import { useEffect, useMemo, useRef, useState } from 'react';
import { FlatList, Pressable, ScrollView, Text, View } from 'react-native';
import { MALER } from '../egne/maler';
import { FARGENAVN, SYMBOLER } from '../egne/skjema/skjema';
import { Ikon } from '../felles';
import type { FlisType } from '../fliser/typer';
import { Brikke, Sokefelt, Tk, useFarger } from '../meny/deler';
import { bruk, finnType, katalog, listeValg, minRekkefolge, populaere } from '../meny/katalog';
import { useLager } from '../meny/lager';
import { iMapper, mappeFor, mappenavn } from '../meny/mapper';
import { forHvem, kanHentes, navnPaa, profil } from '../meny/vegg';
import { kladder, slett, somFlis, verdier } from './kladd';
import { type Favoritt, favoritter } from './favoritt';
import { Favorittrad } from './Favorittrad';
import { Levende } from './levende';
import { linje } from './sending';
import { PLASS, Skall, useMaal } from './skall';
import { stedord } from './ord';
import { hennes, tillattFor } from './tilgang';
import type { Kladd } from './tilvegg';

export type Filter = { kat: string; sok: string; y: number };
type Celle = { n: string; t: FlisType; valg?: Record<string, unknown> };
const INGEN = {};

/** Alt han kan velge, i samme rekkefølge som «Legg til» på veggen */
function useCeller(kat: string, sok: string): Celle[] {
  const v = listeValg(), p = profil(), skjult = new Set(v.skjult ?? []), b = bruk(), s = sok.trim().toLowerCase(), egen = finnType('egen');
  const l = katalog().filter((t) => t.type !== 'bunke' && kanHentes(t) && t.type !== 'egen' && !skjult.has(t.type) && tillattFor(t.type) && (p === 'Tor' ? !hennes(t) : forHvem(t.type, INGEN, p)));
  const maler: Celle[] = egen && tillattFor('egen') ? MALER.map((m) => ({ n: 'egen:' + m.navn, t: { ...egen, navn: m.navn, ikon: SYMBOLER[m.symbol], farge: FARGENAVN[m.farge], under: 'Ferdig, og kan endres med ord', populær: 30 }, valg: { beskrivelse: m } })) : [];
  const passer = (t: FlisType) => (!kat || mappeFor(t) === kat) && (!s || `${t.navn} ${t.under} ${mappenavn(mappeFor(t))}`.toLowerCase().includes(s));
  const alle = [...l, ...maler.map((m) => ({ ...m.t, type: m.n }))].filter(passer), rekke = v.sorter === 'min' ? minRekkefolge(alle, v.orden ?? [], b).map((x) => x.t) : v.sorter === 'pop' ? populaere(alle, b) : iMapper(populaere(alle, b)).flatMap((x) => x.l);
  return rekke.map((t) => maler.find((m) => m.n === t.type) ?? { n: t.type, t });
}

export function Velg({ vegg, filter, settFilter, velg, fortsett, tilVegg, tilbake, lagEgen, leggFav, tilpassFav }: { leggFav: (f: Favoritt) => void; tilpassFav: (f: Favoritt) => void; vegg: string; filter: Filter; settFilter: (f: Partial<Filter>) => void; velg: (type: string, valg?: Record<string, unknown>) => void; fortsett: (k: Kladd) => void; tilVegg: () => void; tilbake?: () => void; lagEgen: () => void }) {
  useLager();
  const f = useFarger(), m = useMaal(), [soker, settSoker] = useState(!!filter.sok), v = listeValg(), celler = useCeller(filter.kat, filter.sok), kl = kladder().filter((k) => !k.sender), liste = useRef<FlatList<Celle>>(null), forst = useRef(filter.y);
  const n = Math.max(2, Math.floor(m.bredde / 190)), b = Math.floor((m.bredde - 2 * PLASS - (n - 1) * 12) / n), h = Math.round((b * 170) / 346), venter = linje(vegg);
  const kats = useMemo(() => iMapper(katalog().filter((t) => tillattFor(t.type) && kanHentes(t) && (profil() === 'Tor' ? !hennes(t) : forHvem(t.type, INGEN)))).map((x) => x.m), [v.mappeorden, v.mappenavn]);
  // Etter «Lagre til senere» ligger favoritten øverst, og da skal han se den
  useEffect(() => { if (!filter.y && !filter.sok && !filter.kat) liste.current?.scrollToOffset({ offset: 0, animated: false }); }, [favoritter().length]);
  const til = (e: Partial<Filter>) => { settFilter({ ...e, y: 0 }); liste.current?.scrollToOffset({ offset: 0, animated: false }); };
  const vis: (Celle | 'egen')[] = !filter.sok && !filter.kat && tillattFor('egen') && finnType('egen') ? ['egen', ...celler] : celler;
  const lagKort = (
    <Pressable onPress={lagEgen} accessibilityRole="button" accessibilityLabel="Lag din egen" style={({ pressed }) => [{ width: b, gap: 5 }, pressed && { opacity: 0.6 }]}>
      <View style={{ height: h, borderRadius: 15, borderCurve: 'continuous', backgroundColor: '#5E3AA8', alignItems: 'center', justifyContent: 'center', flexDirection: 'row', gap: 10, paddingHorizontal: 10 }}><Ikon navn="wand.and.stars" str={26} /><Text style={{ color: '#fff', fontSize: 15, fontWeight: '600', flexShrink: 1 }}>Si hva den skal vise</Text></View>
      <Tk s={15} fet style={{ textAlign: 'center' }}>Lag din egen</Tk>
    </Pressable>
  );
  return (
    <Skall tittel="Fliser" tilbake={tilbake} midt={[{ ikon: 'magnifyingglass', navn: 'Søk', paa: soker, trykk: () => { if (soker) til({ sok: '' }); settSoker(!soker); } }]} valgt={{ ikon: 'ipad.landscape', navn: 'Se veggen og velg iPad', trykk: tilVegg }}
      under={<Tk s={15} svak>{`Til ${stedord(vegg)}`}{venter ? `. ${venter}` : ''}</Tk>}>
      {soker ? <View style={{ paddingHorizontal: PLASS, paddingBottom: 8 }}><Sokefelt verdi={filter.sok} sett={(sok) => til({ sok })} hint="Søk i flisene" fokus /></View> : null}
      <View><ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ paddingHorizontal: PLASS, gap: 8, paddingBottom: 10 }} keyboardShouldPersistTaps="handled">
        <Brikke navn={v.sorter === 'pop' ? 'Populære' : 'Alle'} valgt={!filter.kat} trykk={() => til({ kat: '' })} />
        {kats.map((k) => <Brikke key={k.id} navn={mappenavn(k.id)} valgt={filter.kat === k.id} trykk={() => til({ kat: filter.kat === k.id ? '' : k.id })} />)}
      </ScrollView></View>
      <FlatList ref={liste as never} key={n} data={vis} numColumns={n} keyExtractor={(x) => (x === 'egen' ? '§egen' : x.n)} columnWrapperStyle={{ gap: 12, paddingHorizontal: PLASS }} contentContainerStyle={{ gap: 14, paddingBottom: 90 }}
        initialNumToRender={5} maxToRenderPerBatch={3} windowSize={3} removeClippedSubviews keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
        contentOffset={{ x: 0, y: forst.current }} onScroll={(e) => settFilter({ y: Math.round(e.nativeEvent.contentOffset.y) })} scrollEventThrottle={250}
        ListHeaderComponent={(kl.length || favoritter().length) && !filter.sok && !filter.kat ? <View style={{ gap: 8 }}><Favorittrad b={b} luft={PLASS} velg={leggFav} tilpass={tilpassFav} />{kl.length ? <Fortsett l={kl} b={b} fortsett={fortsett} /> : null}<View style={{ height: 1, backgroundColor: f.strek, marginHorizontal: PLASS, marginBottom: 10 }} /></View> : undefined}
        ListEmptyComponent={<View style={{ alignItems: 'center', padding: 30 }}><Tk svak>Ingen fliser passer</Tk></View>}
        renderItem={({ item: x }) => (x === 'egen' ? lagKort : (
          <Pressable onPress={() => velg(x.t.type, x.valg)} accessibilityRole="button" accessibilityLabel={`${x.t.navn}. ${x.t.under}`} style={({ pressed }) => [{ width: b, gap: 5 }, pressed && { opacity: 0.6 }]}>
            <View style={{ height: h }}><Levende t={x.t} b={1} h={1} valg={x.valg ?? INGEN} bredde={b} hoyde={h} stille /></View>
            <Tk s={15} style={{ textAlign: 'center' }}>{x.t.navn}</Tk>
          </Pressable>))} />
    </Skall>
  );
}

function Fortsett({ l, b, fortsett }: { l: Kladd[]; b: number; fortsett: (k: Kladd) => void }) {
  const f = useFarger(), h = Math.round((b * 170) / 346);
  return (
    <View style={{ gap: 6, paddingBottom: 4 }}>
      <Tk s={16} fet style={{ paddingHorizontal: PLASS }}>Fortsett</Tk>
      <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ paddingHorizontal: PLASS, gap: 12 }}>
        {l.map((k) => { const t = finnType(k.type)!, navn = navnPaa(somFlis(k)); return (
          <View key={k.id} style={{ width: b, gap: 2 }}>
            <Pressable onPress={() => fortsett(k)} accessibilityRole="button" accessibilityLabel={`Fortsett med ${navn}`} style={({ pressed }) => [{ height: h, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.6 }]}><Levende t={t} b={k.b} h={k.h} valg={verdier(k)} bredde={b} hoyde={h} stille /></Pressable>
            <View style={{ flexDirection: 'row', alignItems: 'center' }}><Tk s={15} style={{ flex: 1 }}>{navn}</Tk><Pressable onPress={() => slett(k, navn)} accessibilityRole="button" accessibilityLabel={`Slett kladden ${navn}`} style={{ width: 44, height: 40, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="trash" str={17} farge={f.svak} /></Pressable></View>
          </View>); })}
      </ScrollView>
    </View>
  );
}
