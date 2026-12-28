import { useEffect, useState } from 'react';
import { Pressable, useColorScheme, View } from 'react-native';
import { Bevegelse, type Runde, useRolig } from '../bevegelse';
import { les, si } from '../bro';
import { Flate, Ikon, T } from '../felles';
import { useKilde } from '../fliser/data';
import { Bakgrunn } from '../tema/bakgrunn';
import { FEIRINGER } from '../tema/feiring';
import { Motiv } from '../tema/motiv';
import { StilCtx } from '../tema/stil';
import { hoytidstema, SKRIFTER, tema, TEMAER, type TemaId, temaFarge, temaStil } from '../tema/temaer';
import { tidligere } from '../nylig';
import { angre, boble, gjortB, kanAngres } from './butikk';
import { Brikke, Brikker, Bryterrad, Gruppe, KlRad, Lenke, Rad, Segment, Skyver, st, Stepper, Tekstfelt, Tk, tikk, useFarger, useNav } from './deler';
import { Bildevalg, EttValg } from './Endre';
import { feir } from './feir';
import { hent, skriv, useLager } from './lager';
import { HENDELSER, LYDER, lydrad, LYDSTANDARD, type Lydvalg, prov as provLyd } from './lyd';
import { dagord, kl, stor } from './tid';
import { behold, type Bak, erTillatt, egenStil, endreLagret, endreStemning, fraMal, historikk, kjorStemning, lagrede, lagreVegg, MALER, nyModus, oppsettFliser, prov, PROFILER, profil, profilnavn, settStil, slettLagret, slettModus, stemninger, stemningNaa, type Stemning, tilbake, vis, velgProfil, visning, visStil, veggNavn } from './vegg';
import { Miniatyr } from './Veggdeler';
import { settVeggvalg, veggvalg } from './veggvalg';

// Sidene i Innstillinger som gjelder hele veggen. Ett trykk tar i bruk; finjusteringen ligger under.

// ---------- Tema og bakgrunn ----------
const PROVE: [string, string, string][] = [['tram.fill', 'Jobb', '#8A4AAD'], ['cloud.sun.fill', 'Vær', '#2F7FC1'], ['cart.fill', 'Handle', '#339954']];
/** Temaet slik det blir: bakgrunnen med tre fliser foran */
function Temakort({ id, b, valgt, trykk }: { id: TemaId; b: number; valgt: boolean; trykk: () => void }) {
  const t = tema(id), mork = useColorScheme() === 'dark', c = useFarger(), h = b * 0.68, k = b / 480;
  return (
    <Pressable onPress={() => { tikk(); trykk(); }} accessibilityRole="button" accessibilityLabel={`${t.navn}. ${t.under}`} accessibilityState={{ selected: valgt }} style={({ pressed }) => [{ width: b, gap: 6 }, pressed && { opacity: 0.6 }]}>
      <View style={{ width: b, height: h, borderRadius: 20, borderCurve: 'continuous', overflow: 'hidden', borderWidth: 3, borderColor: valgt ? c.bla : 'transparent' }}>
        <Motiv t={t} mork={mork} b={b} h={h} />
        <StilCtx.Provider value={temaStil(t)}>
          {PROVE.map(([ikon, navn, f], i) => <View key={navn} style={{ position: 'absolute', left: b * 0.05 + (i % 2) * b * 0.46 - 100 * (1 - k), top: h * 0.08 + Math.floor(i / 2) * h * 0.4 - 55 * (1 - k), width: 200, height: 110, transform: [{ scale: k }] }}>
            <Flate farge={temaFarge(t, navn, (['Jobb og reise', 'Tid og vær', 'Mat og lister'] as const)[i]) ?? f} ikon={ikon} tittel={navn}><T maxFontSizeMultiplier={1} style={{ fontSize: 34, fontWeight: '800' }}>{['04.10', '7°', '3 ting'][i]}</T></Flate>
          </View>)}
        </StilCtx.Provider>
      </View>
      <Tk fet={valgt}>{t.navn}</Tk>
    </Pressable>
  );
}
export function Temaside() {
  useLager();
  const nav = useNav(), e = egenStil(), v = visStil(), n = nav.bredde > 560 ? 3 : 2, b = (nav.bredde - 32 - (n - 1) * 14) / n, h = hoytidstema(new Date());
  if (nav.bredde < 50) return null;
  const t = tema(v.tema);
  return (
    <>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 14 }}>{TEMAER.map((x) => <Temakort key={x.id} id={x.id} b={b} valgt={v.tema === x.id} trykk={() => settStil({ tema: x.id }, x.navn)} />)}</View>
      <Bakgrunnsvalg />
      <Gruppe navn="Finjuster" fot={e.hoytider && h ? `${tema(h).navn} er på nå. Etterpå kommer ditt eget tema tilbake.` : undefined}>
        <EttValg navn="Skrift" mulige={SKRIFTER} valgt={e.skrift ?? ''} sett={(x) => settStil({ skrift: x || undefined }, 'Skriften er endret')} />
        <EttValg navn="Skriftstørrelse" mulige={[{ v: '0.9', navn: 'Liten' }, { v: '1', navn: 'Vanlig' }, { v: '1.12', navn: 'Stor' }]} valgt={String(e.skala ?? 1)} sett={(x) => settStil({ skala: Number(x) }, 'Størrelsen er endret')} />
        <EttValg navn="Hjørner" mulige={[{ v: '-1', navn: 'Temaets' }, { v: '4', navn: 'Rette' }, { v: '18', navn: 'Litt runde' }, { v: '36', navn: 'Runde' }]} valgt={String(e.hjorne ?? -1)} sett={(x) => settStil({ hjorne: x === '-1' ? undefined : Number(x) }, 'Hjørnene er endret')} />
        <EttValg navn="Luft i flisene" mulige={[{ v: '-1', navn: 'Temaets' }, { v: '12', navn: 'Tett' }, { v: '16', navn: 'Vanlig' }, { v: '22', navn: 'Luftig' }]} valgt={String(e.luft ?? -1)} sett={(x) => settStil({ luft: x === '-1' ? undefined : Number(x) }, 'Luften er endret')} />
        <Bryterrad navn="Fliser av glass" under="Bakgrunnen skinner gjennom" paa={!!e.glass} sett={(x) => settStil({ glass: x }, x ? 'Fliser av glass' : 'Tette fliser')} />
        <Bryterrad navn="Følg høytidene" under="Jul, 17. mai og Halloween kommer og går selv" paa={!!e.hoytider} sett={(x) => settStil({ hoytider: x }, x ? 'Følger høytidene' : 'Følger ikke høytidene')} />
      </Gruppe>
      <Gruppe><Rad ikon="clock.arrow.circlepath" farge="#5E5040" navn={`Prøv ${t.navn} i ett døgn`} under="Så kommer det du hadde, tilbake" trykk={() => { const { tema: x, bak, glass } = visStil(); prov({ navn: tema(x).navn, ikon: 'paintpalette.fill', stil: { tema: x, bak, glass } }); }} /></Gruppe>
    </>
  );
}
const BAK: { v: Bak['slag']; navn: string }[] = [{ v: 'tema', navn: 'Temaets' }, { v: 'himmel', navn: 'Himmelen nå' }, { v: 'aarstid', navn: 'Årstiden' }, { v: 'flyt', navn: 'Fargeflyt' }, { v: 'bilde', navn: 'Eget bilde' }, { v: 'album', navn: 'Bilder på rad' }, { v: 'omslag', navn: 'Musikken' }];
function Bakgrunnsvalg() {
  const nav = useNav(), c = useFarger(), e = egenStil(), v = visStil(), n = nav.bredde > 560 ? 4 : 3, b = (nav.bredde - 32 - (n - 1) * 12) / n, naa = Date.now(), bak = v.bak?.slag ?? 'tema', bilder = useKilde(bak === 'bilde' ? 'bilder' : '§').data;
  return (
    <View style={{ gap: 10 }}>
      <Tk s={15} fet svak style={{ paddingHorizontal: 16 }}>Bakgrunn</Tk>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12 }}>{BAK.map((x) => (
        <Pressable key={x.v} onPress={() => { tikk(); settStil({ bak: { ...e.bak, slag: x.v, bilde: e.bak?.bilde ?? bilder?.[0]?.adresse } }, x.navn); }} accessibilityRole="button" accessibilityLabel={x.navn} accessibilityState={{ selected: bak === x.v }} style={({ pressed }) => [{ width: b, gap: 5 }, pressed && { opacity: 0.6 }]}>
          <View style={{ width: b, height: b * 0.62, borderRadius: 16, overflow: 'hidden', backgroundColor: c.fyll, borderWidth: 3, borderColor: bak === x.v ? c.bla : 'transparent' }}>
            {x.v === 'bilde' && !e.bak?.bilde ? <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="photo.fill" str={30} farge={c.svak} /></View> : <Bakgrunn temaId={v.tema} bak={{ ...e.bak, slag: x.v }} b={b} h={b * 0.62} naa={naa} rolig liten />}
          </View>
          <Tk s={16} fet={bak === x.v}>{x.navn}</Tk>
        </Pressable>))}</View>
      {bak === 'bilde' ? <Gruppe><Bildevalg navn="Velg bilde" verdi={e.bak?.bilde} sett={(x) => settStil({ bak: { slag: 'bilde', bilde: x ?? undefined } }, 'Nytt bilde')} /></Gruppe> : null}
    </View>
  );
}

// ---------- Overganger ----------
export function Overgangsside() {
  useLager();
  const e = egenStil().overgang ?? {}, nav = useNav(), rolig = useRolig(), [r, settR] = useState<Runde>({ nr: 0, tid: 0 }), slag = e.slag ?? (les().apning || 'Vend');
  const b = Math.min(480, nav.bredde - 32), cb = (b - 20) / 3, ch = 58, farger = ['#5E3AA8', '#2F7FC1', '#339954', '#C2410C', '#8E2F63', '#0F6E6E', '#8A6A00', '#1C4E80', '#A8432A'];
  const spill = () => settR((x) => ({ nr: x.nr + 1, tid: Date.now() }));
  const sett = (x: object) => { settStil({ overgang: { ...e, ...x } }, 'Overgangen er endret'); setTimeout(spill, 60); };
  useEffect(() => { const u = setTimeout(spill, 400); return () => clearTimeout(u); }, []);
  return (
    <>
      <Pressable onPress={spill} accessibilityRole="button" accessibilityLabel="Spill av" style={{ alignSelf: 'center', width: b, height: ch * 3 + 20 }}>
        {farger.map((f, i) => { const x = i % 3, y = Math.floor(i / 3); return <View key={i} style={{ position: 'absolute', left: x * (cb + 10), top: y * (ch + 10), width: cb, height: ch }}><Bevegelse key={r.nr} stil={slag} runde={r} plass={i} midt={{ x: (1 - x) * (cb + 10), y: (1 - y) * (ch + 10) }} vugg={0} rolig={rolig} valg={e}><View style={{ flex: 1, borderRadius: 14, backgroundColor: f }} /></Bevegelse></View>; })}
      </Pressable>
      {rolig ? <Tk svak style={{ textAlign: 'center' }}>«Reduser bevegelse» er på, så flisene står stille.</Tk> : null}
      <Gruppe>
        <EttValg navn="Når veggen bytter" mulige={['Vend', 'Gli opp', 'Bølge', 'Gardin', 'Kortstokk', 'Fokus'].map((v) => ({ v, navn: v }))} valgt={slag} sett={(x) => sett({ slag: x })} />
        <EttValg navn="Fart" mulige={[{ v: '0.6', navn: 'Rolig' }, { v: '1', navn: 'Vanlig' }, { v: '1.7', navn: 'Rask' }]} valgt={String(e.fart ?? 1)} sett={(x) => sett({ fart: Number(x) })} />
        <EttValg navn="Sprett" mulige={[{ v: '0', navn: 'Ingen' }, { v: '0.5', navn: 'Litt' }, { v: '1', navn: 'Mye' }]} valgt={String(e.sprett ?? 0)} sett={(x) => sett({ sprett: Number(x) })} />
        <EttValg navn="Rekkefølge" mulige={[{ v: '', navn: 'Som vanlig' }, { v: 'samtidig', navn: 'Alle samtidig' }, { v: 'midten', navn: 'Fra midten' }, { v: 'bunn', navn: 'Nedenfra' }, { v: 'tilfeldig', navn: 'Hulter til bulter' }]} valgt={e.rekke ?? ''} sett={(x) => sett({ rekke: x || undefined })} />
      </Gruppe>
    </>
  );
}

// ---------- Moduser ----------
export function Modusside() {
  useLager();
  const nav = useNav(), c = useFarger(), kalender = useKilde('kalender').data, naa = stemningNaa(), n = nav.bredde > 560 ? 3 : 2, b = (nav.bredde - 32 - (n - 1) * 12) / n;
  return (
    <>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12 }}>{stemninger().map((s) => { const f = oppsettFliser(s.oppsett); return (
        <View key={s.id} style={{ width: b, borderRadius: 24, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: s.farge, borderWidth: 3, borderColor: naa === s.id ? c.tekst : 'transparent' }}>
          <Pressable onPress={() => { tikk(); kjorStemning(s.id, { kalender }); }} accessibilityRole="button" accessibilityLabel={`${s.navn}. ${s.under}`} accessibilityState={{ selected: naa === s.id }} style={({ pressed }) => [{ padding: 14, minHeight: 116, gap: 5, flexGrow: 1 }, pressed && { opacity: 0.6 }]}>
            <View style={{ flexDirection: 'row', alignItems: 'center' }}><Ikon navn={s.ikon} str={28} /><View style={{ flex: 1 }} />{f ? <View style={{ opacity: 0.9 }}><Miniatyr f={f} b={62} /></View> : null}</View>
            <Tk s={19} fet style={{ color: '#fff' }}>{s.navn}</Tk><Tk s={15} style={{ color: 'rgba(255,255,255,.85)' }}>{s.under}</Tk>
          </Pressable>
          {s.id === 'hverdag' ? null : <Pressable onPress={() => nav.aapne(s.navn, <Modusvalg id={s.id} />)} accessibilityRole="button" accessibilityLabel={`Still inn ${s.navn}`} style={({ pressed }) => [{ minHeight: 44, flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: 14, backgroundColor: 'rgba(0,0,0,.2)' }, pressed && { opacity: 0.6 }]}><Ikon navn="slider.horizontal.3" str={16} /><Tk s={15} style={{ color: '#fff', flex: 1 }}>Still inn</Tk></Pressable>}
        </View>); })}</View>
      <Gruppe navn="Lag en ny">
        <Rad ikon="square.grid.2x2.fill" farge="#1C4E80" navn="Av veggen slik den er nå" trykk={() => { const id = nyModus('Ny modus'); nav.aapne('Ny modus', <Modusvalg id={id} />); }} pil />
        <Rad ikon="party.popper.fill" farge="#A8432A" navn="En fest" under="Lysshow over hele veggen, til avtalen i kalenderen er over" trykk={() => { const id = nyModus('Festen', { oppsett: 'fest', ikon: 'party.popper.fill', farge: '#8E2F63', besok: true, slutt: 'hendelse', musikk: { gjor: 'spill' }, stil: { bak: { slag: 'omslag' }, glass: true } }); nav.aapne('Festen', <Modusvalg id={id} />); }} pil />
      </Gruppe>
    </>
  );
}
function Modusvalg({ id }: { id: string }) {
  useLager();
  const nav = useNav(), kalender = useKilde('kalender').data, lister = useKilde('spillelister').data ?? [], s = stemninger().find((x) => x.id === id);
  if (!s) return null;
  const sett = (e: Partial<Stemning>, hva: string) => { const for_ = { ...s }; endreStemning(id, e); boble(`${hva} er endret`, () => endreStemning(id, Object.fromEntries(Object.keys(e).map((k) => [k, for_[k as keyof Stemning] ?? null])))); };
  const oppsett = [...MALER.map((m) => ({ v: m.id, navn: m.navn, f: fraMal(m.id) })), ...lagrede().map(([k, l]) => ({ v: 'lagret:' + k, navn: l.navn, f: l.fliser.filter((x) => erTillatt(x.type)) }))].filter((x) => x.f.length);
  return (
    <>
      <View style={{ alignItems: 'center', gap: 14 }}>{oppsettFliser(s.oppsett) ? <Miniatyr f={oppsettFliser(s.oppsett)!} b={300} temaId={s.stil?.tema} /> : null}<Brikke navn={stemningNaa() === id ? 'Avslutt' : 'Start nå'} ikon={stemningNaa() === id ? 'arrow.uturn.backward' : 'play.fill'} valgt farge={s.farge} trykk={() => (stemningNaa() === id ? tilbake() : kjorStemning(id, { kalender }))} /></View>
      <Gruppe>
        <Tekstfelt navn="Navn" verdi={s.navn} sett={(x) => endreStemning(id, { navn: x.trim() || s.navn })} />
        <EttValg navn="Slutter" mulige={[{ v: '', navn: 'Når jeg slår den av' }, { v: 'hendelse', navn: 'Når avtalen i kalenderen er over' }, { v: 'timer', navn: 'Etter noen timer' }, { v: 'kl', navn: 'Klokka' }]} valgt={s.slutt ?? ''} sett={(x) => sett({ slutt: (x || null) as Stemning['slutt'] }, 'Slutten')} />
        {s.slutt === 'timer' ? <View style={st.rad}><Tk style={{ flex: 1 }}>Etter</Tk><Stepper verdi={s.timer ?? 4} min={1} maks={24} vis={(x) => `${x} t`} sett={(x) => endreStemning(id, { timer: x })} /></View> : null}
        {s.slutt === 'kl' ? <KlRad navn="Klokka" verdi={s.kl ?? 2} sett={(x) => endreStemning(id, { kl: x })} /> : null}
        <Bryterrad navn="Skjul det gjester ikke skal se" paa={!!s.besok} sett={(x) => sett({ besok: x }, 'Besøk')} />
      </Gruppe>
      <View style={{ gap: 10 }}><Tk s={15} fet svak style={{ paddingHorizontal: 16 }}>Fliser</Tk><View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12 }}>
        <Oppsettkort navn="Som veggen" valgt={!s.oppsett} trykk={() => sett({ oppsett: '' }, 'Oppsettet')} />{oppsett.map((o) => <Oppsettkort key={o.v} navn={o.navn} f={o.f} valgt={s.oppsett === o.v} trykk={() => sett({ oppsett: o.v }, 'Oppsettet')} />)}
      </View></View>
      <Gruppe navn="Lys, musikk og skjerm">
        <Bryterrad navn="Endre lyset" paa={s.lys != null} sett={(x) => sett({ lys: x ? 40 : null }, 'Lyset')} />
        {s.lys != null ? <View style={[st.rad, { gap: 16 }]}><Skyver navn="Lysstyrke" verdi={s.lys} steg={5} sett={(x) => endreStemning(id, { lys: x })} /><Tk svak style={{ width: 56, textAlign: 'right' }}>{s.lys ? `${s.lys} %` : 'Av'}</Tk></View> : null}
        {s.lys ? <Bryterrad navn="Varmt lys" paa={!!s.varmt} sett={(x) => sett({ varmt: x }, 'Lyset')} /> : null}
        <EttValg navn="Musikken" mulige={[{ v: '', navn: 'La den være' }, { v: 'spill', navn: 'Start' }, { v: 'pause', navn: 'Stopp' }]} valgt={s.musikk?.gjor ?? ''} sett={(x) => sett({ musikk: x ? { ...s.musikk, gjor: x as 'spill' } : null }, 'Musikken')} />
        {s.musikk?.gjor === 'spill' && lister.length ? <EttValg navn="Spilleliste" mulige={[{ v: '', navn: 'Det som sist ble spilt' }, ...lister.slice(0, 8).map((l) => ({ v: l.id, navn: l.navn }))]} valgt={s.musikk.liste ?? ''} sett={(x) => sett({ musikk: { ...s.musikk!, liste: x || undefined } }, 'Spillelista')} /> : null}
        <Bryterrad navn="Endre lysstyrken på skjermen" paa={s.skjerm != null} sett={(x) => sett({ skjerm: x ? 40 : null }, 'Skjermen')} />
        {s.skjerm != null ? <View style={[st.rad, { gap: 16 }]}><Skyver navn="Skjermens lysstyrke" min={5} verdi={s.skjerm} sett={(x) => endreStemning(id, { skjerm: x })} /><Tk svak style={{ width: 56, textAlign: 'right' }}>{s.skjerm} %</Tk></View> : null}
      </Gruppe>
      <Gruppe navn="Tema"><View style={{ padding: 14 }}><Brikker><Brikke navn="Som veggen" valgt={!s.stil?.tema} trykk={() => sett({ stil: { ...s.stil, tema: undefined } }, 'Temaet')} />{TEMAER.map((t) => <Brikke key={t.id} navn={t.navn} ikon={t.ikon} valgt={s.stil?.tema === t.id} trykk={() => sett({ stil: { ...s.stil, tema: t.id } }, 'Temaet')} />)}</Brikker></View></Gruppe>
      {s.egen ? <Gruppe><Lenke tekst={`Slett ${s.navn}`} ikon="trash" trykk={() => { slettModus(id); nav.tilbake(); }} /></Gruppe> : null}
    </>
  );
}
function Oppsettkort({ navn, f, valgt, trykk }: { navn: string; f?: ReturnType<typeof fraMal>; valgt: boolean; trykk: () => void }) {
  const c = useFarger();
  return <Pressable onPress={() => { tikk(); trykk(); }} accessibilityRole="button" accessibilityLabel={navn} accessibilityState={{ selected: valgt }} style={{ width: 148, gap: 5 }}>{f ? <Miniatyr f={f} b={148} valgt={valgt} /> : <View style={{ width: 148, height: 103.6, borderRadius: 10, backgroundColor: c.fyll, alignItems: 'center', justifyContent: 'center', borderWidth: valgt ? 3 : 0, borderColor: c.bla }}><Ikon navn="equal.circle.fill" str={30} farge={c.svak} /></View>}<Tk s={16} fet={valgt}>{navn}</Tk></Pressable>;
}

// ---------- Lagrede vegger og tidligere oppsett ----------
export function Lagretside() {
  useLager();
  const f = useFarger(), l = lagrede().filter(([, x]) => x.fliser.every((y) => erTillatt(y.type))), h = historikk(), v = visning(), [navn, settNavn] = useState('');
  const visLagret = (id: string, n: string, x: (typeof l)[number][1]) => vis({ navn: n, ikon: x.ikon, fliser: x.fliser, stil: x.stil, fra: 'lagret:' + id }, n);
  return (
    <>
      <Gruppe fot="Fliser, tema og bakgrunn blir med. Lagrede vegger finnes på alle skjermene.">
        <View style={[st.rad, { paddingRight: 8 }]}><View style={{ flex: 1, marginLeft: -16 }}><Tekstfelt key={navn === '' ? l.length : 'x'} navn="Navn" uten verdi="" hint="Navn på veggen slik den er nå" sett={settNavn} /></View><Brikke navn="Lagre" valgt trykk={() => { lagreVegg(navn.trim() || `Veggen ${dagord(Date.now()) === 'i dag' ? new Date().toLocaleDateString('nb-NO', { day: 'numeric', month: 'long' }) : ''}`); settNavn(''); }} /></View>
      </Gruppe>
      {v && !v.fra.startsWith('stemning:') && !v.grunn ? <Gruppe><Rad ikon="checkmark.circle.fill" farge="#1F7A4D" navn={`Behold ${v.navn}`} under="Den blir veggen din. Den gamle ligger under «Slik veggen var»." trykk={behold} /><Rad ikon="arrow.uturn.backward" farge="#636366" navn="Gå tilbake" trykk={tilbake} /></Gruppe> : null}
      {l.map(([id, x]) => (
        <Gruppe key={id} luft>
          <View style={{ flexDirection: 'row', gap: 14, alignItems: 'center' }}>
            <Miniatyr f={x.fliser} b={150} temaId={x.stil?.tema} valgt={v?.fra === 'lagret:' + id} />
            <View style={{ flex: 1, gap: 6 }}>
              <View style={{ flexDirection: 'row', alignItems: 'center' }}><View style={{ flex: 1, marginLeft: -16 }}><Tekstfelt navn="Navn" uten verdi={x.navn} sett={(n) => { if (n.trim()) endreLagret(id, { navn: n.trim() }); }} /></View><Pressable onPress={() => slettLagret(id)} accessibilityRole="button" accessibilityLabel={`Slett ${x.navn}`} style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="trash" str={19} farge={f.svak} /></Pressable></View>
              <Brikker><Brikke navn="Vis" valgt trykk={() => visLagret(id, x.navn, x)} /><Brikke navn="I ett døgn" trykk={() => prov(x)} /></Brikker>
            </View>
          </View>
        </Gruppe>
      ))}
      <View style={{ gap: 10 }}><Tk s={15} fet svak style={{ paddingHorizontal: 16 }}>Ferdige vegger</Tk><View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12 }}>{MALER.map((m) => ({ m, f: fraMal(m.id) })).filter((x) => x.f.length).map(({ m, f: ff }) => <Oppsettkort key={m.id} navn={m.navn} f={ff} valgt={v?.fra === 'mal:' + m.id} trykk={() => vis({ navn: m.navn, ikon: m.ikon, fliser: ff, fra: 'mal:' + m.id }, m.navn)} />)}</View></View>
      {h.length ? <Gruppe navn="Slik veggen var" fot="De siste to ukene.">{h.map((x) => <Rad key={x.tid} navn={stor(dagord(x.tid) === 'i dag' ? 'i dag' : new Date(x.tid).toLocaleDateString('nb-NO', { weekday: 'long', day: 'numeric', month: 'long' }))} under={kl(x.tid)} hoyre={<View style={{ paddingVertical: 6 }}><Miniatyr f={x.fliser} b={84} /></View>} trykk={() => vis({ navn: 'Slik veggen var', ikon: 'clock.arrow.circlepath', fliser: x.fliser, fra: 'historikk' }, 'Slik veggen var')} />)}</Gruppe> : null}
    </>
  );
}

// ---------- Profiler ----------
export function Profilside() {
  useLager();
  const p = profil(), v = veggvalg(), [hvem, settHvem] = useState<string>(p), e = egenStil(hvem);
  return (
    <>
      <Gruppe navn="På veggen nå">{PROFILER.map((x) => <Rad key={x.id} ikon={x.ikon} farge={x.farge} navn={profilnavn(x.id)} under={x.under} trykk={() => { const for_ = profil(); velgProfil(x.id); settHvem(x.id); boble(profilnavn(x.id), () => velgProfil(for_)); }} hoyre={p === x.id ? <Ikon navn="checkmark" str={19} farge="#34A853" /> : undefined} />)}</Gruppe>
      <Gruppe>
        <Tekstfelt navn="Gjestens navn" verdi={hent('gjestenavn', '')} hint="Står på velkomsten" sett={(x) => skriv('gjestenavn', x.trim())} />
        <EttValg navn="Går tilbake til" mulige={[{ v: '', navn: 'Ingen fast' }, ...PROFILER.slice(0, 3).map((x) => ({ v: x.id, navn: x.id }))]} valgt={v.fastProfil} sett={(x) => settVeggvalg({ fastProfil: x, tilbakeProfil: x ? v.tilbakeProfil || 10 : 0 })} />
        {v.fastProfil ? <EttValg navn="Etter" mulige={[{ v: '5', navn: '5 min' }, { v: '10', navn: '10 min' }, { v: '30', navn: '30 min' }]} valgt={String(v.tilbakeProfil)} sett={(x) => settVeggvalg({ tilbakeProfil: Number(x) })} /> : null}
      </Gruppe>
      <View style={{ gap: 12 }}>
        <Segment mulige={PROFILER.map((x) => ({ v: x.id, navn: x.id }))} valgt={hvem} sett={settHvem} />
        <Gruppe fot="Hver profil har sitt eget utseende.">
          <EttValg navn="Tema" mulige={TEMAER.map((t) => ({ v: t.id, navn: t.navn }))} valgt={e.tema ?? 'vanlig'} sett={(x) => settStil({ tema: x as TemaId }, tema(x).navn, hvem)} />
          <EttValg navn="Skriftstørrelse" mulige={[{ v: '0.9', navn: 'Liten' }, { v: '1', navn: 'Vanlig' }, { v: '1.12', navn: 'Stor' }]} valgt={String(e.skala ?? 1)} sett={(x) => settStil({ skala: Number(x) }, 'Størrelsen er endret', hvem)} />
          <EttValg navn="Skrift" mulige={SKRIFTER} valgt={e.skrift ?? ''} sett={(x) => settStil({ skrift: x || undefined }, 'Skriften er endret', hvem)} />
          <Tekstfelt key={hvem} navn="Hilsen" hint={`Hei, ${hvem}`} verdi={e.hilsen ?? ''} sett={(x) => settStil({ hilsen: x.trim() || undefined }, undefined, hvem)} />
          <EttValg navn="Feiring" mulige={FEIRINGER} valgt={e.feiring ?? ''} sett={(x) => settStil({ feiring: x || undefined }, 'Feiringen er endret', hvem)} />
        </Gruppe>
      </View>
    </>
  );
}

// ---------- Lyd ----------
export function Lydside() {
  useLager();
  const l = { ...LYDSTANDARD, ...hent<Lydvalg>(lydrad(), {}) }, flere = (useKilde('lyder').data as { v: string; navn: string }[] | undefined) ?? [], stemmer = (useKilde('stemmer').data as { v: string; navn: string }[] | undefined) ?? [], lyder = [...LYDER, ...flere.filter((x) => !LYDER.some((y) => y.v === x.v))];
  const sett = (e: Partial<Lydvalg>) => skriv(lydrad(), { ...hent<Lydvalg>(lydrad(), {}), ...e });
  return (
    <>
      <Gruppe navn="Stille tider" fot="Veggen leser ikke opp og lager ikke lyd da.">
        <Bryterrad navn="Stille om natta" paa={l.stille} sett={(x) => sett({ stille: x })} />
        {l.stille ? <KlRad navn="Fra" verdi={l.fra} sett={(x) => sett({ fra: x })} /> : null}
        {l.stille ? <KlRad navn="Til" verdi={l.til} sett={(x) => sett({ til: x })} /> : null}
        <Bryterrad navn="Stille når noen sover" under="Følger flisa «Stille i huset»" paa={l.naarSover} sett={(x) => sett({ naarSover: x })} />
        <Bryterrad navn="Timeren får ringe likevel" under="Men aldri når noen sover" paa={l.timerLikevel} sett={(x) => sett({ timerLikevel: x })} />
      </Gruppe>
      <Gruppe navn={`Lyder på ${veggNavn()}`} fot="Trykk på en lyd for å høre den.">{HENDELSER.map((h) => <EttValg key={h.id} navn={h.navn} mulige={lyder} valgt={l.valg?.[h.id] ?? h.standard} sett={(x) => { provLyd(x); sett({ valg: { ...l.valg, [h.id]: x } }); }} />)}</Gruppe>
      <Gruppe navn="Stemmen">
        {stemmer.length ? <EttValg navn="Stemme" mulige={stemmer} valgt={l.stemme ?? stemmer[0].v} sett={(x) => { sett({ stemme: x }); si({ type: 'les_opp', tekst: 'Hei, det er veggen som snakker.', stemme: x }); }} /> : null}
        <Lenke tekst="Hør stemmen" ikon="speaker.wave.2.fill" trykk={() => si({ type: 'les_opp', tekst: 'Hei, det er veggen som snakker.', stemme: l.stemme })} />
      </Gruppe>
    </>
  );
}

// ---------- Feiringer ----------
export const FEIRER: { id: string; navn: string; ikon: string; farge: string; tekst: string }[] = [
  { id: 'gjoremal', navn: 'Alle gjøremålene er gjort', ikon: 'checkmark.circle.fill', farge: '#1F7A4D', tekst: 'Alt er gjort!' },
  { id: 'handle', navn: 'Handlelista er tom', ikon: 'cart.fill', farge: '#339954', tekst: 'Alt er handlet!' },
  { id: 'sparemal', navn: 'Et sparemål er nådd', ikon: 'target', farge: '#A8432A', tekst: 'Målet er nådd!' },
  { id: 'bursdag', navn: 'Bursdager i kalenderen', ikon: 'gift.fill', farge: '#8E2F63', tekst: 'Hurra!' },
  { id: 'fridag', navn: 'Første fridag', ikon: 'sun.max.fill', farge: '#8A6A00', tekst: 'Fri!' },
];
export function Feiringside() {
  useLager();
  const e = egenStil();
  return (
    <>
      <Gruppe navn="Slik feirer vi"><View style={{ padding: 14 }}><Brikker>{FEIRINGER.map((f) => <Brikke key={f.v} navn={f.navn} valgt={(e.feiring ?? '') === f.v} trykk={() => { settStil({ feiring: f.v || undefined }, 'Feiringen er endret'); }} />)}</Brikker></View><FeirNaa /></Gruppe>
      <Gruppe navn="Det vi feirer" fot="Aldri mer enn én gang om dagen for hver.">{FEIRER.map((f) => <Bryterrad key={f.id} ikon={f.ikon} farge={f.farge} navn={f.navn} paa={!!e.feirer?.[f.id]} sett={(x) => settStil({ feirer: { ...e.feirer, [f.id]: x } })} />)}</Gruppe>
    </>
  );
}
function FeirNaa() { const nav = useNav(); return <Lenke tekst="Se den på veggen" ikon="play.fill" trykk={() => { nav.lukk(); setTimeout(() => feir('Hurra!'), 500); }} />; }

// ---------- Nylig gjort ----------
export function Gjortside() {
  useLager();
  const l = gjortB.bruk(), for_ = tidligere();
  if (!l.length && !for_.length) return <Tk svak style={{ textAlign: 'center', padding: 30 }}>Ingenting er gjort på denne skjermen ennå.</Tk>;
  return <Gruppe fot="De siste 50 tingene på denne skjermen. Uten «Angre» kan det ikke gjøres om, eller noe nyere er lagt oppå.">{l.map((g) => <Rad key={g.nr} navn={g.tekst} under={kl(g.tid)} hoyre={kanAngres(g) ? <Brikke navn="Angre" ikon="arrow.uturn.backward" trykk={() => angre(g.nr)} /> : undefined} />)}{for_.slice(0, Math.max(0, 50 - l.length)).map((g) => <Rad key={`t${g.tid}`} navn={g.hva} under={kl(g.tid)} />)}</Gruppe>;
}
