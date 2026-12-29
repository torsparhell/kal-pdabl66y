import { type ComponentRef, type ReactElement, useMemo, useRef, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { innhold, les, type Innhold } from '../bro';
import { useKilde } from '../fliser/data';
import type { FlisType } from '../fliser/typer';
import { Ikon } from '../felles';
import { STANDARD } from '../nyeFliser';
import { leggFavoritt } from '../telefon/favoritt';
import { Favorittrad } from '../telefon/Favorittrad';
import { boble } from './butikk';
import { Ark, Brikke, Brikker, Gruppe, Lenke, Merke, Rad, Segment, Sokefelt, st, Tekstfelt, Tk, useFarger, useNav } from './deler';
import { Dralist, type Rull } from './Dralist';
import { bareProfil, bruk, katalog, listeValg, minRekkefolge, populaere, settListeValg } from './katalog';
import { alle, useLager } from './lager';
import { iMapper, mappeFor, mappenavn, mapper } from './mapper';
import { Forhaandsvisning } from './RNFlis';
import { MALER } from '../egne/maler';
import { FARGENAVN, SYMBOLER } from '../egne/skjema/skjema';
import { finnType } from './katalog';
import { erTillatt, fliser, forHvem, kanHentes, leggTil, navnPaa, profil, slettForGodt, tattBort, type Bort } from './vegg';
import { Miniatyr } from './Veggdeler';
import type { Flis } from '../bro';

// «Legg til» (Tor 28.12.2026): ett trykk, og flisa er på veggen i vanlig størrelse. Arket blir stående, så han kan legge til flere.
// Øyet viser flisa i alle størrelser for den som vil se først. Alt annet stilles inn etterpå.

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

export function LeggTil({ lukk, hit, aapne }: { lukk: () => void; /** Den tomme plassen han trykket på */ hit?: { x: number; y: number; b: number; h: number } | null; /** Åpner en flis stor: «Lag din egen» spør der */ aapne?: (id: string) => void }) {
  return <Ark tittel="Legg til" lukk={lukk} fast><Flisliste hit={hit} lagEgen={() => { const id = leggTil('egen', {}, { hit }); if (id) { lukk(); aapne?.(id); } }} /></Ark>;
}

/** Hele lista: søk, mapper etter appen flisene kommer fra, sortering og «Se først». Uten `velg` legges flisa på veggen som vises her.
 *  Telefonen gir `velg` og `paa` (flisene på veggen den sender til), og bestemmer selv hva et trykk gjør. */
export function Flisliste({ hit, lagEgen, velg, paa: paaVeggen, uten }: { hit?: { x: number; y: number; b: number; h: number } | null; lagEgen?: () => void; velg?: (type: string, valg: Record<string, unknown>, str?: { b: number; h: number }) => void; paa?: Flis[]; /** Uten miniatyren og «Tatt bort før» */ uten?: boolean }) {
  useLager();
  const f = useFarger(), nav = useNav(), v = listeValg(), [sok, settSok] = useState(''), [kat, settKat] = useState<string | null>(null), [fokus, settFokus] = useState(false), [laast, settLaast] = useState(false), mangler = useMangler();
  const plass = useRef(hit), ref = useRef<ComponentRef<typeof ScrollView>>(null), y = useRef(0), topp = useRef(0), hoyde = useRef(600), rull: Rull = { ref, y, topp, hoyde }, boks = useRef<ComponentRef<typeof View>>(null);
  const min = v.sorter === 'min', iApper = !v.sorter || v.sorter === 'app', b = bruk(), paa = paaVeggen ?? fliser(), p = profil(), skjult = new Set(v.skjult ?? []);
  const lov = [...katalog(), ...egneMaler(), ...appfliser()].filter((t) => t.type !== 'bunke' && kanHentes(t) && t.type !== 'egen' && erTillatt(t.type.split(':')[0]) && !skjult.has(t.type) && (t.Flis.length === 0 && t.under === 'Tegnes av appen' ? p === 'Tor' || !t.kunTor : p === 'Tor' ? !bareProfil(t) : forHvem(t.type, {}, p)));
  // Bare radene som er i nærheten av skjermen tegnes. Resten kommer når han ruller.
  const [antallRader, settAntallRader] = useState(24);
  const s = sok.trim().toLowerCase(), treff = lov.filter((t) => (!kat || mappeFor(t) === kat) && (!s || `${t.navn} ${t.under} ${mappenavn(mappeFor(t))}`.toLowerCase().includes(s)));
  const kats = iMapper(lov).map((x) => x.m);
  // Mens han søker, er det bare feltet og treffene: med tastaturet oppe er det lite høyde igjen (Tor 28.12.2026)
  const soker = fokus || !!s;
  const sortert = min ? minRekkefolge(treff, v.orden ?? [], b).map((x) => x.t) : populaere(treff, b);
  const trykk = (t: FlisType) => { if (velg) { velg(t.type.split(':')[0], valgTil(t.type)); return; } leggTil(t.type.split(':')[0], valgTil(t.type), { hit: plass.current }); plass.current = null; };
  const antall = (t: string) => paa.filter((x) => x.type === t).length;
  const oye = (t: FlisType) => (t.under === 'Tegnes av appen' ? null : <Pressable onPress={() => nav.aapne(t.navn, <SeFlisa t={t} velg={velg} />)} accessibilityRole="button" accessibilityLabel={`Se ${t.navn} først`} style={{ width: 48, height: 52, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="eye" str={20} farge={f.svak} /></Pressable>);
  const hake = (t: FlisType) => (antall(t.type) ? <View style={{ flexDirection: 'row', alignItems: 'center', gap: 4 }}><Ikon navn="checkmark.circle.fill" str={20} farge="#34A853" />{antall(t.type) > 1 ? <Tk s={15} svak>{antall(t.type)}</Tk> : null}</View> : <Ikon navn="plus.circle.fill" str={24} farge={f.bla} />);
  const rad = (t: FlisType) => { const m = mangler(t); return <Rad key={t.type} ikon={t.ikon} farge={t.farge} navn={t.navn} under={m.length ? `${t.under}. Koble til ${m.join(' og ')}` : t.under} trykk={() => trykk(t)} hoyre={<>{hake(t)}{oye(t)}</>} />; };
  const orden = min ? minRekkefolge(treff, v.orden ?? [], b) : [];
  const flytt = (l: { t: FlisType }[]) => {
    const for_ = v.orden, heleFor = minRekkefolge(lov, v.orden ?? [], b).map((x) => x.t.type), nye = l.map((x) => x.t.type), sett = new Set(nye);
    // Er lista filtrert, flyttes bare de han ser. De andre blir stående der de er.
    let i = 0; const hele = heleFor.map((x) => (sett.has(x) ? nye[i++] : x));
    settListeValg({ orden: hele }); boble('Rekkefølgen er endret', () => settListeValg({ orden: for_ }));
  };
  return (
    <View ref={boks} style={{ flex: 1 }} onLayout={(e) => { hoyde.current = e.nativeEvent.layout.height; boks.current?.measureInWindow?.((_x, wy) => { topp.current = wy; }); }}>
      <ScrollView ref={ref} scrollEnabled={!laast} onScroll={(e) => { const n = e.nativeEvent; y.current = n.contentOffset.y; if (n.contentOffset.y + n.layoutMeasurement.height * 2 > n.contentSize.height && antallRader < lov.length) settAntallRader(antallRader + 24); }} scrollEventThrottle={16} stickyHeaderIndices={[0]} contentContainerStyle={{ padding: 16, paddingTop: 0, paddingBottom: 90, gap: 12 }} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" automaticallyAdjustKeyboardInsets>
        {/* Står fast, så han ser flisa komme på plass */}
        {/* Raden ligger inni: lista bytter ut stilen på det som står fast */}
        <View style={{ backgroundColor: f.bak }}><View style={{ flexDirection: 'row', gap: 16, alignItems: 'center', paddingBottom: 8, paddingTop: 4 }}>
          {uten || soker || nav.bredde < 560 ? null : <Miniatyr f={paa} b={132} />}
          <View style={{ flex: 1, gap: 10 }}>
            <Sokefelt verdi={sok} sett={(x) => { settSok(x); if (x && !s) ref.current?.scrollTo({ y: 0, animated: false }); }} hint="Søk i flisene" vedFokus={settFokus} />
            {soker ? null : <Segment mulige={[{ v: 'app', navn: 'Apper' }, { v: 'pop', navn: 'Populære' }, { v: 'min', navn: 'Min rekkefølge' }]} valgt={min ? 'min' : iApper ? 'app' : 'pop'} sett={(x) => settListeValg({ sorter: x as 'app' | 'pop' | 'min' })} />}
          </View>
        </View></View>
        {!soker && !kat && !velg ? <Favorittrad b={200} velg={leggFavoritt} /> : null}
        {!soker && !kat && lagEgen && erTillatt('egen') ? (
          <Pressable onPress={lagEgen} accessibilityRole="button" style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 14, padding: 14, borderRadius: 24, backgroundColor: '#5E3AA8' }, pressed && { opacity: 0.7 }]}>
            <Merke ikon="wand.and.stars" farge="rgba(255,255,255,.2)" str={44} /><View style={{ flex: 1 }}><Tk s={19} fet style={{ color: '#fff' }}>Lag din egen</Tk><Tk s={15} style={{ color: 'rgba(255,255,255,.85)' }}>Si eller skriv hva den skal vise</Tk></View><Ikon navn="chevron.right" str={16} farge="rgba(255,255,255,.8)" />
          </Pressable>
        ) : null}
        {soker ? null : <Brikker>
          <Brikke navn="Alle" valgt={!kat} trykk={() => settKat(null)} />
          {kats.map((k) => <Brikke key={k.id} navn={mappenavn(k.id)} valgt={kat === k.id} trykk={() => settKat(kat === k.id ? null : k.id)} />)}
        </Brikker>}
        {!soker && !kat && !uten && !velg ? <Borte /> : null}
        {min && !s ? <Dralist data={orden} nokkel={(x) => x.t.type} navn={(x) => x.t.navn} hoyde={56} rull={rull} laas={settLaast} flyttet={flytt} rad={({ t, ny }) => (
          <View style={[st.rad, { paddingRight: 0 }]}>
            <Pressable onPress={() => trykk(t)} accessibilityRole="button" accessibilityLabel={`Legg til ${t.navn}`} style={({ pressed }) => [st.radInni, pressed && { opacity: 0.5 }]}><Merke ikon={t.ikon} farge={t.farge} /><Tk style={{ flex: 1 }}>{t.navn}{ny ? <Tk s={14} fet style={{ color: '#34A853' }}>{'  Ny'}</Tk> : null}</Tk>{hake(t)}</Pressable>
            <Pressable onPress={() => { const for_ = v.skjult; settListeValg({ skjult: [...(v.skjult ?? []), t.type] }); boble(`${t.navn} er skjult i lista`, () => settListeValg({ skjult: for_ })); }} accessibilityRole="button" accessibilityLabel={`Skjul ${t.navn} i lista`} style={{ width: 44, height: 52, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="eye.slash" str={18} farge={f.svak} /></Pressable>
          </View>
        )} /> : treff.length ? (iApper ? <Mappeliste l={sortert} antall={antallRader} rad={rad} /> : <Gruppe>{sortert.slice(0, antallRader).map(rad)}</Gruppe>)
          : <View style={{ alignItems: 'center', gap: 12, padding: 24 }}><Tk svak>Ingen fliser passer</Tk>{lagEgen && erTillatt('egen') ? <Brikke navn="Lag den selv" ikon="wand.and.stars" valgt trykk={lagEgen} /> : null}</View>}
        {!soker ? <Gruppe><Lenke tekst="Navn og rekkefølge på appene" ikon="slider.horizontal.3" trykk={() => nav.aapne('Apper', <Mappeoppsett />)} /></Gruppe> : null}
      </ScrollView>
    </View>
  );
}

/** Én gruppe for hver app, med navnet over. Bare så mange rader som han har rullet til. */
function Mappeliste({ l, antall, rad }: { l: FlisType[]; antall: number; rad: (t: FlisType) => ReactElement }) {
  let igjen = antall;
  return <View style={{ gap: 20 }}>{iMapper(l).map(({ m, l: fl }) => { const vis = fl.slice(0, igjen); igjen -= vis.length; return vis.length ? <Gruppe key={m.id} navn={mappenavn(m.id)}>{vis.map(rad)}</Gruppe> : null; })}</View>;
}

/** Det han har tatt bort før, med innholdet i behold */
function Borte() {
  useLager();
  const f = useFarger(), [allee, settAlle] = useState(false), paa = new Set(fliser().map((x) => x.id));
  // Egne lister, notater og nedtellinger fra før denne lista fantes
  const iBruk = new Set(alle<Flis[]>('vegg.').flatMap(([, v]) => (Array.isArray(v) ? v.map((x) => x.id) : []))), nye = tattBort();
  const gamle: Bort[] = alle<Innhold>('innhold.').filter(([id, i]) => i && STANDARD[i.type] && !iBruk.has(id) && !nye.some((n) => n.id === id) && !id.includes('@')).map(([id, i]) => ({ id, type: i.type, b: STANDARD[i.type].b, h: STANDARD[i.type].h, tid: 0 }));
  const l = [...nye, ...gamle].filter((x) => !paa.has(x.id) && erTillatt(x.type) && forHvem(x.type, {}));
  if (!l.length) return null;
  const hva = (x: Bort) => { const i = innhold(x.id), T = katalog().find((t) => t.type === x.type), S = STANDARD[x.type as Innhold['type']]; return { navn: navnPaa(x) !== 'Flisa' ? navnPaa(x) : i?.tekst?.slice(0, 40) || S?.navn || 'Flis', ikon: T?.ikon ?? S?.ikon ?? 'square.fill', farge: i?.farge ?? T?.farge ?? S?.farge }; };
  return (
    <Gruppe navn="Tatt bort før">
      {l.slice(0, allee ? 40 : 2).map((x) => { const h = hva(x); return <Rad key={x.id} ikon={h.ikon} farge={h.farge} navn={h.navn} trykk={() => { leggTil(x.type, {}, { b: undefined, h: x.h, id: x.id }); }} hoyre={<Pressable accessibilityRole="button" accessibilityLabel={`Slett ${h.navn} for godt`} onPress={() => slettForGodt(x)} style={{ width: 44, height: 52, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="trash" str={19} farge={f.svak} /></Pressable>} />; })}
      {l.length > 2 ? <Lenke tekst={allee ? 'Vis færre' : `Vis ${l.length - 2} til`} trykk={() => settAlle(!allee)} /> : null}
    </Gruppe>
  );
}

/** Se flisa først, i den størrelsen han vil. Helt frivillig. */
export function SeFlisa({ t, velg }: { t: FlisType; velg?: (type: string, valg: Record<string, unknown>, str: { b: number; h: number }) => void }) {
  useLager();
  const f = useFarger(), nav = useNav(), [str, sett] = useState({ b: t.b, h: t.h }), m = useMangler()(t), RUTE = 46, valg0 = useMemo(() => valgTil(t.type), [t.type]);
  return (
    <>
      <View style={{ alignItems: 'center', justifyContent: 'center', height: 380 }}><Forhaandsvisning t={t} b={str.b} h={str.h} valg={valg0} bredde={nav.bredde - 32} hoyde={380} /></View>
      <View style={{ flexDirection: 'row', gap: 24, alignItems: 'center', justifyContent: 'center', flexWrap: 'wrap' }}>
        <View accessibilityLabel="Størrelse" style={{ gap: 5 }}>{[1, 2, 3, 4].map((h) => <View key={h} style={{ flexDirection: 'row', gap: 5 }}>{[1, 2, 3].map((b) => <Pressable key={b} accessibilityRole="button" accessibilityLabel={`${b} bred og ${h} høy`} accessibilityState={{ selected: str.b === b && str.h === h }} onPress={() => sett({ b, h })} style={{ width: RUTE * 1.5, height: RUTE, borderRadius: 11, backgroundColor: b <= str.b && h <= str.h ? t.farge : f.fyll }} />)}</View>)}</View>
        <View style={{ gap: 12, maxWidth: 260 }}>
          <Tk s={20} fet>{t.navn}</Tk><Tk s={16} svak>{t.under}</Tk>{m.length ? <Tk s={16} svak>Koble til {m.join(' og ')} for å se innholdet</Tk> : null}
          <View style={{ alignSelf: 'flex-start' }}><Brikke navn="Legg til" ikon="plus" valgt trykk={() => { if (velg) velg(t.type.split(':')[0], valg0, str); else leggTil(t.type.split(':')[0], valg0, str); nav.tilbake(); }} /></View>
        </View>
      </View>
    </>
  );
}
function Mappeoppsett() {
  useLager();
  const v = listeValg(), nav = useNav(), l = useMemo(() => mapper().filter((m) => katalog().some((t) => mappeFor(t) === m.id && erTillatt(t.type) && kanHentes(t) && (profil() === 'Tor' ? !bareProfil(t) : forHvem(t.type, {})))), [v.mappeorden]), skjult = katalog().filter((t) => v.skjult?.includes(t.type));
  return (
    <>
      <Dralist data={l} nokkel={(k) => k.id} navn={(k) => mappenavn(k.id)} hoyde={54} laas={(x) => nav.rull(!x)} flyttet={(n) => { const for_ = v.mappeorden; settListeValg({ mappeorden: n.map((m) => m.id) }); boble('Rekkefølgen er endret', () => settListeValg({ mappeorden: for_ })); }}
        rad={(k) => <Tekstfelt navn={k.navn} uten verdi={mappenavn(k.id)} hint={k.navn} sett={(n) => settListeValg({ mappenavn: { ...listeValg().mappenavn, [k.id]: n.trim() } })} />} />
      {skjult.length ? <Gruppe navn="Skjult i lista">{skjult.map((t) => <Rad key={t.type} ikon={t.ikon} farge={t.farge} navn={t.navn} hoyre={<Brikke navn="Vis igjen" trykk={() => settListeValg({ skjult: listeValg().skjult?.filter((x) => x !== t.type) })} />} />)}</Gruppe> : null}
    </>
  );
}
