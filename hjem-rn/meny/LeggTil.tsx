import { type ReactElement, useMemo, useRef, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { type Flis, innhold, les, type Innhold } from '../bro';
import { MALER } from '../egne/maler';
import { FARGENAVN, SYMBOLER } from '../egne/skjema/skjema';
import { Ikon } from '../felles';
import { useKilde } from '../fliser/data';
import type { FlisType } from '../fliser/typer';
import { STANDARD } from '../nyeFliser';
import { VARIANT, VARIANTER } from '../smart/variant';
import { leggFavoritt } from '../telefon/favoritt';
import { Favorittrad } from '../telefon/Favorittrad';
import { Levende } from '../telefon/levende';
import { boble } from './butikk';
import { Ark, Brikke, Bryterrad, Gruppe, Lenke, Rad, Sokefelt, Tekstfelt, Tk, useFarger, useNav } from './deler';
import { Dralist } from './Dralist';
import { bareProfil, bruk, finnType, katalog, listeValg, populaere, settListeValg } from './katalog';
import { alle, useLager } from './lager';
import { iMapper, mappeFor, mappenavn, mapper } from './mapper';
import type { Rute } from './RNFlis';
import { type Bort, erTillatt, fliser, forHvem, kanHentes, leggSmart, leggTil, navnPaa, profil, slettForGodt, smartflisa, tattBort } from './vegg';

// «Legg til» (Tor 28.12.2026): ett trykk, og flisa er på veggen i vanlig størrelse. Arket blir stående, så han kan legge til flere.
// Alt annet stilles inn etterpå. Forsiden er ikoner, ikke lister (Tor 29.12.2026: «ufattelig rotete»).

/** Navnene på kildene, til «Mangler: …» */
export const KILDENAVN: Record<string, string> = {
  vakter: 'Jobb', kalender: 'Almanakk', gjoremal: 'Gjøreliste', handleliste: 'Handle', huskeliste: 'Huskeliste', vaer: 'været', beskjeder: 'beskjedene', hus: 'Home Assistant', musikk: 'Spotify', spillelister: 'Spotify', bilder: 'bilder', post: 'Brev', penger: 'Budsjett', moter: 'Møter', skjerm: 'skjermen', helse: 'Apple Helse', loft: 'Løft',
};
const kildenavn = (k: string) => KILDENAVN[k] ?? k.charAt(0).toUpperCase() + k.slice(1).replace(/([A-ZÆØÅ])/g, ' $1').toLowerCase();
/** Broen forteller hvilke kilder som finnes, uten at noe hentes: { bil: 'mangler', … }. Uten den kilden sier lista ingenting. */
function useMangler() { const k = useKilde('kilder').data as Record<string, string> | undefined; return (t: FlisType) => [...new Set(t.kilder.filter((x) => k?.[x] === 'mangler').map(kildenavn))]; }

/** Fliser appen tegner selv, og som ikke finnes her ennå */
const appfliser = (): FlisType[] => les().typer.filter((x) => !katalog().some((k) => k.type === x.type)).map((x) => ({ type: x.type, navn: x.navn, ikon: 'app.fill', farge: '#55606C', under: 'Tegnes av appen', kategori: 'Hjemme', b: 1, h: 2, populær: 40, kunTor: x.kunTor, kunNaer: x.kunNaer, kilder: [], valg: [], Flis: () => null }));

/** De ferdige egne flisene, som vanlige rader. Typen er «egen:<navn>» her i lista. */
const egneMaler = (): FlisType[] => { const e = finnType('egen'); return e ? MALER.map((m) => ({ ...e, type: 'egen:' + m.navn, navn: m.navn, ikon: SYMBOLER[m.symbol], farge: FARGENAVN[m.farge], under: 'Ferdig, og kan endres med ord', populær: 30 })) : []; };
const valgTil = (type: string) => { const m = type.startsWith('egen:') && MALER.find((x) => 'egen:' + x.navn === type); return m ? { beskrivelse: m } : {}; };

export function LeggTil({ lukk, hit, aapne }: { lukk: () => void; /** Den tomme plassen han trykket på */ hit?: Hit; /** Åpner en flis stor: «Lag din egen» spør der */ aapne?: (id: string) => void }) {
  const f = useFarger(), [soker, settSoker] = useState(false);
  return (
    <Ark tittel="Legg til" lukk={lukk} fast venstre={<Pressable onPress={() => settSoker(!soker)} accessibilityRole="button" accessibilityLabel={soker ? 'Lukk søket' : 'Søk i flisene'} style={({ pressed }) => [{ width: 48, height: 44, justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Ikon navn={soker ? 'xmark' : 'magnifyingglass'} str={21} farge={f.bla} /></Pressable>}>
      <Flisliste hit={hit} soker={soker} lagEgen={() => { const id = leggTil('egen', {}, { hit }); if (id) { lukk(); aapne?.(id); } }} />
    </Ark>
  );
}

type Hit = { x: number; y: number; b: number; h: number } | null;
/** Alle flisene han kan legge til nå */
function lovlige(medSkjulte = false): FlisType[] {
  const p = profil(), skjult = new Set(medSkjulte ? [] : listeValg().skjult ?? []);
  return [...katalog(), ...egneMaler(), ...appfliser()].filter((t) => t.type !== 'bunke' && kanHentes(t) && t.type !== 'egen' && erTillatt(t.type.split(':')[0]) && !skjult.has(t.type) && (erAppens(t) ? p === 'Tor' || !t.kunTor : p === 'Tor' ? !bareProfil(t) : forHvem(t.type, {}, p)));
}
const erAppens = (t: FlisType) => t.under === 'Tegnes av appen';
const antallPaa = (type: string) => fliser().filter((x) => x.type === type).length;
/** Haken når flisa står på veggen, ellers pluss */
function Hake({ n, str = 24 }: { n: number; str?: number }) {
  const f = useFarger();
  return n ? <View style={{ flexDirection: 'row', alignItems: 'center', gap: 4 }}><Ikon navn="checkmark.circle.fill" str={str} farge="#34A853" />{n > 1 ? <Tk s={15} svak>{n}</Tk> : null}</View> : <Ikon navn="plus.circle.fill" str={str} farge={f.bla} />;
}

/** Forsiden (Tor 29.12.2026, skisse A): øverst det han bruker mest, og under alle appene som ikoner. Søket viser bare feltet og treffene. */
function Flisliste({ hit, lagEgen, soker }: { hit?: Hit; lagEgen: () => void; soker: boolean }) {
  useLager();
  const f = useFarger(), nav = useNav(), [sok, settSok] = useState(''), [rader, settRader] = useState(24), mangler = useMangler(), plass = useRef(hit);
  const lov = lovlige(), b = bruk(), s = sok.trim().toLowerCase(), tor = profil() === 'Tor', kanEgen = erTillatt('egen'), smart = lov.some((t) => t.type === 'smart');
  const legg = (t: FlisType) => { leggTil(t.type.split(':')[0], valgTil(t.type), { hit: plass.current }); plass.current = null; };
  if (soker) {
    const treff = populaere(lov.filter((t) => !s || `${t.navn} ${t.under} ${mappenavn(mappeFor(t))}`.toLowerCase().includes(s)), b);
    return (
      <View style={{ flex: 1 }}>
        <View style={{ paddingHorizontal: 16, paddingBottom: 10 }}><Sokefelt verdi={sok} sett={settSok} hint="Søk i flisene" fokus /></View>
        <ScrollView onScroll={(e) => { const n = e.nativeEvent; if (n.contentOffset.y + n.layoutMeasurement.height * 2 > n.contentSize.height && rader < treff.length) settRader(rader + 24); }} scrollEventThrottle={16} contentContainerStyle={{ padding: 16, paddingTop: 0, paddingBottom: 90 }} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" automaticallyAdjustKeyboardInsets>
          {treff.length ? <Mappeliste l={treff} antall={rader} rad={(t) => { const m = mangler(t); return <Rad key={t.type} ikon={t.ikon} farge={t.farge} navn={t.navn} under={m.length ? `${t.under}. Koble til ${m.join(' og ')}` : t.under} trykk={() => legg(t)} hoyre={<Hake n={antallPaa(t.type)} />} />; }} />
            : <View style={{ alignItems: 'center', gap: 12, padding: 24 }}><Tk svak>Ingen fliser passer</Tk>{kanEgen ? <Brikke navn="Lag den selv" ikon="wand.and.stars" valgt trykk={lagEgen} /> : null}</View>}
        </ScrollView>
      </View>
    );
  }
  if (nav.bredde < 50) return null;
  const W = nav.bredde - 32, n = W >= 560 ? 4 : 2, G = 12, kb = (W - G * (n - 1)) / n, kh = Math.round(kb * 0.64);
  const faste = (smart ? (tor ? 2 : 1) : 0) + (kanEgen ? 1 : 0), mest = populaere(lov.filter((t) => t.type !== 'smart' && !erAppens(t) && !t.type.includes(':')), b).slice(0, Math.max(0, 4 - faste));
  const kol = W >= 560 ? 7 : W >= 400 ? 5 : 4, borte = borteFliser().length;
  const app = (id: string, navn: string, ikon: string, farge: string, trykk: () => void) => (
    <Pressable key={id} onPress={trykk} accessibilityRole="button" accessibilityLabel={navn} style={({ pressed }) => [{ width: W / kol, alignItems: 'center', gap: 6, minHeight: 96 }, pressed && { opacity: 0.5 }]}>
      <View style={{ width: 58, height: 58, borderRadius: 15, borderCurve: 'continuous', backgroundColor: farge, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={ikon} str={28} /></View>
      <Tk s={14} style={{ textAlign: 'center', paddingHorizontal: 2 }}>{navn}</Tk>
    </Pressable>
  );
  return (
    <ScrollView contentContainerStyle={{ padding: 16, paddingTop: 6, paddingBottom: 90, gap: 22 }}>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: G }}>
        {!smart ? null : tor ? VARIANTER.map((v) => <Kort key={v} b={kb} h={kh} navn={VARIANT[v].navn} ikon={VARIANT[v].ikon} farge={VARIANT[v].farge} paa={!!smartflisa(v)} trykk={() => { leggSmart(v, plass.current); plass.current = null; }} />)
          : <Kort b={kb} h={kh} navn="Smartflis" ikon="sparkles" farge="#33305C" paa={antallPaa('smart') > 0} trykk={() => legg(finnType('smart')!)} />}
        {mest.map((t) => (
          <Pressable key={t.type} onPress={() => legg(t)} accessibilityRole="button" accessibilityLabel={`Legg til ${t.navn}`} style={({ pressed }) => [{ width: kb, height: kh, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.6 }]}>
            <Levende t={t} b={1} h={1} valg={INGEN} bredde={kb} hoyde={kh} rute={LITEN} stille merke={false} />
            {antallPaa(t.type) ? <Paa /> : null}
          </Pressable>
        ))}
        {kanEgen ? <Kort b={kb} h={kh} navn="Lag din egen" ikon="wand.and.stars" farge="#5E3AA8" trykk={lagEgen} /> : null}
      </View>
      <Favorittrad b={200} velg={leggFavoritt} />
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', rowGap: 14 }}>
        {iMapper(lov.filter((t) => t.type !== 'smart')).map(({ m }) => app(m.id, mappenavn(m.id), m.ikon, m.farge, () => nav.aapne(mappenavn(m.id), <Appside id={m.id} legg={legg} />, true)))}
        {borte ? app('§borte', 'Tatt bort', 'clock.arrow.circlepath', '#4A5068', () => nav.aapne('Tatt bort', <Borte />)) : null}
      </View>
      <Gruppe><Lenke tekst="Navn og rekkefølge på appene" ikon="slider.horizontal.3" trykk={() => nav.aapne('Apper', <Mappeoppsett />)} /></Gruppe>
    </ScrollView>
  );
}
const INGEN = {}, LITEN: Rute = { b: 266, h: 170, luft: 10 };
const Paa = () => <View pointerEvents="none" style={{ position: 'absolute', right: 8, top: 8, width: 26, height: 26, borderRadius: 13, backgroundColor: '#fff', alignItems: 'center', justifyContent: 'center' }}><Ikon navn="checkmark.circle.fill" str={26} farge="#34A853" /></View>;
function Kort({ b, h, navn, ikon, farge, paa, trykk }: { b: number; h: number; navn: string; ikon: string; farge: string; paa?: boolean; trykk: () => void }) {
  return (
    <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={navn} style={({ pressed }) => [{ width: b, height: h, borderRadius: 20, borderCurve: 'continuous', padding: 12, justifyContent: 'space-between', backgroundColor: farge }, pressed && { opacity: 0.6 }]}>
      <Ikon navn={ikon} str={25} /><Tk fet style={{ color: '#fff' }}>{navn}</Tk>{paa ? <Paa /> : null}
    </Pressable>
  );
}

/** Flisene fra én app, tegnet slik de blir. Ett trykk legger til, og siden blir stående. */
function Appside({ id, legg }: { id: string; legg: (t: FlisType) => void }) {
  useLager();
  const nav = useNav(), mangler = useMangler(), l = populaere(lovlige().filter((t) => t.type !== 'smart' && mappeFor(t) === id), bruk()), [vis, settVis] = useState(8), G = 16, kol = nav.bredde >= 560 ? 2 : 1, b = (nav.bredde - 32 - G * (kol - 1)) / kol, H = 176;
  if (nav.bredde < 50) return null;
  return (
    <ScrollView onScroll={(e) => { const n = e.nativeEvent; if (n.contentOffset.y + n.layoutMeasurement.height * 2 > n.contentSize.height && vis < l.length) settVis(vis + 6); }} scrollEventThrottle={16} contentContainerStyle={{ padding: 16, paddingTop: 6, paddingBottom: 90, flexDirection: 'row', flexWrap: 'wrap', gap: G }}>
      {l.slice(0, vis).map((t) => { const m = mangler(t), n = antallPaa(t.type); return (
        <Pressable key={t.type} onPress={() => legg(t)} accessibilityRole="button" accessibilityLabel={`Legg til ${t.navn}`} style={({ pressed }) => [{ width: b, gap: 6 }, pressed && { opacity: 0.6 }]}>
          <View style={{ height: H, alignItems: 'center', justifyContent: 'center' }}>
            {erAppens(t) ? <View style={{ width: Math.min(b, 230), height: H, borderRadius: 24, borderCurve: 'continuous', backgroundColor: t.farge, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={t.ikon} str={52} /></View> : <Levende t={t} b={t.b} h={Math.min(2, t.h)} valg={valgTil(t.type)} bredde={b} hoyde={H} stille />}
          </View>
          <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8, minHeight: 30 }}><Hake n={n} str={22} /><Tk fet style={{ flexShrink: 1 }}>{t.navn}</Tk></View>
          {m.length ? <Tk s={15} svak style={{ textAlign: 'center' }}>Koble til {m.join(' og ')}</Tk> : null}
        </Pressable>); })}
    </ScrollView>
  );
}

/** Én gruppe for hver app, med navnet over. Bare så mange rader som han har rullet til. */
function Mappeliste({ l, antall, rad }: { l: FlisType[]; antall: number; rad: (t: FlisType) => ReactElement }) {
  let igjen = antall;
  return <View style={{ gap: 20 }}>{iMapper(l).map(({ m, l: fl }) => { const vis = fl.slice(0, igjen); igjen -= vis.length; return vis.length ? <Gruppe key={m.id} navn={mappenavn(m.id)}>{vis.map(rad)}</Gruppe> : null; })}</View>;
}

/** Det han har tatt bort før, med innholdet i behold */
function borteFliser(): Bort[] {
  const paa = new Set(fliser().map((x) => x.id));
  // Egne lister, notater og nedtellinger fra før denne lista fantes
  const iBruk = new Set(alle<Flis[]>('vegg.').flatMap(([, v]) => (Array.isArray(v) ? v.map((x) => x.id) : []))), nye = tattBort();
  const gamle: Bort[] = alle<Innhold>('innhold.').filter(([id, i]) => i && STANDARD[i.type] && !iBruk.has(id) && !nye.some((n) => n.id === id) && !id.includes('@')).map(([id, i]) => ({ id, type: i.type, b: STANDARD[i.type].b, h: STANDARD[i.type].h, tid: 0 }));
  return [...nye, ...gamle].filter((x) => !paa.has(x.id) && erTillatt(x.type) && forHvem(x.type, {})).slice(0, 40);
}
function Borte() {
  useLager();
  const f = useFarger(), l = borteFliser();
  if (!l.length) return <View style={{ alignItems: 'center', padding: 24 }}><Tk svak>Ingen fliser er tatt bort</Tk></View>;
  const hva = (x: Bort) => { const i = innhold(x.id), T = katalog().find((t) => t.type === x.type), S = STANDARD[x.type as Innhold['type']]; return { navn: navnPaa(x) !== 'Flisa' ? navnPaa(x) : i?.tekst?.slice(0, 40) || S?.navn || 'Flis', ikon: T?.ikon ?? S?.ikon ?? 'square.fill', farge: i?.farge ?? T?.farge ?? S?.farge }; };
  return <Gruppe>{l.map((x) => { const h = hva(x); return <Rad key={x.id} ikon={h.ikon} farge={h.farge} navn={h.navn} trykk={() => { leggTil(x.type, {}, { b: undefined, h: x.h, id: x.id }); }} hoyre={<Pressable accessibilityRole="button" accessibilityLabel={`Slett ${h.navn} for godt`} onPress={() => slettForGodt(x)} style={{ width: 44, height: 52, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="trash" str={19} farge={f.svak} /></Pressable>} />; })}</Gruppe>;
}

/** Fliser han aldri vil se i «Legg til», kan slås av her */
function Synlige() {
  useLager();
  const skjult = new Set(listeValg().skjult ?? []);
  const bytt = (t: FlisType) => { const for_ = listeValg().skjult, av = skjult.has(t.type); settListeValg({ skjult: av ? for_?.filter((x) => x !== t.type) : [...(for_ ?? []), t.type] }); boble(av ? `${t.navn} vises igjen` : `${t.navn} er skjult i Legg til`, () => settListeValg({ skjult: for_ })); };
  return <>{iMapper(lovlige(true).filter((t) => t.type !== 'smart')).map(({ m, l }) => <Gruppe key={m.id} navn={mappenavn(m.id)}>{l.map((t) => <Bryterrad key={t.type} ikon={t.ikon} farge={t.farge} navn={t.navn} paa={!skjult.has(t.type)} sett={() => bytt(t)} />)}</Gruppe>)}</>;
}
function Mappeoppsett() {
  useLager();
  const v = listeValg(), nav = useNav(), l = useMemo(() => mapper().filter((m) => katalog().some((t) => mappeFor(t) === m.id && erTillatt(t.type) && kanHentes(t) && (profil() === 'Tor' ? !bareProfil(t) : forHvem(t.type, {})))), [v.mappeorden]), skjult = v.skjult?.length ?? 0;
  return (
    <>
      <Dralist data={l} nokkel={(k) => k.id} navn={(k) => mappenavn(k.id)} hoyde={54} laas={(x) => nav.rull(!x)} flyttet={(n) => { const for_ = v.mappeorden; settListeValg({ mappeorden: n.map((m) => m.id) }); boble('Rekkefølgen er endret', () => settListeValg({ mappeorden: for_ })); }}
        rad={(k) => <Tekstfelt navn={k.navn} uten verdi={mappenavn(k.id)} hint={k.navn} sett={(n) => settListeValg({ mappenavn: { ...listeValg().mappenavn, [k.id]: n.trim() } })} />} />
      <Gruppe><Rad navn="Fliser som vises" verdi={skjult ? `${skjult} skjult` : undefined} pil trykk={() => nav.aapne('Fliser som vises', <Synlige />)} /></Gruppe>
    </>
  );
}
