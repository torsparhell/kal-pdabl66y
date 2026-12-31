import { feir, GlidUt, Ton } from '../kryss';
import { useMemo, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { Brikker, bryter, Data, ett, FELLESVALG, FYLL, farger, kl, Knapp, liste, merInnhold, midnatt, type Props, type Rad, Rader, Ramme, Ring, Sym, Tx, useTema, v } from './deler-kjente1';
import { type Gjoremal, useKilde } from './data';
import { GRONN, GRONN_MORK, Statusbrikker, Hero, Hurtig, type Kryss, Plakaten, NyOppgave, Oppgave, type Poeng, Poengtopp, tallord, useGrupper, useKryss, usePlakat, usePoeng } from './oppgavedeler-kjente1';
import type { FlisType } from './typer';

const TIDER = [{ v: '0', navn: 'Alt' }, { v: '5', navn: '5 min' }, { v: '15', navn: '15 min' }, { v: '30', navn: '30 min' }];

function Gjoreliste(p: Props) {
  const na = useNa(60000), k = useKilde('gjoremal'), x = useKryss(), alle = k.data ?? [], poeng = usePoeng(alle, na), grupper = useGrupper(p, []);
  const omraade = v(p, 'bareHus', false) ? 'hus' : v(p, 'omraade', 'alt'), skjul = liste(p, 'skjulProsjekter'), rom = liste(p, 'rom'), tid = Number(v(p, 'tid', '0')), sliten = v(p, 'sliten', false);
  // Er Husarbeid-flisa på veggen, står husarbeidet bare der (Tor 28.12.2026)
  const utenHus = !!p.husarbeidPaaVeggen || omraade === 'annet' || omraade === 'jobb';
  const aapne = x.igjen(alle.filter((g) => !g.gjort && !(utenHus && g.husarbeid) && !(omraade === 'hus' && !g.husarbeid) && !(omraade === 'jobb' && !/jobb|forening/i.test(g.prosjekt ?? '')) && !(g.prosjekt && skjul.includes(g.prosjekt)) && !(rom.length && !rom.includes(g.rom ?? '')) && !(tid && (g.minutter ?? 999) > tid) && !(sliten && (g.minutter ?? 999) > 10)));
  const nadd = poeng.nadd ?? (!!poeng.maal && poeng.maal.verdi >= poeng.maal.maal), plakat = usePlakat();
  if (plakat) return <Ramme p={{ ...p, visTittel: false }} farger={null} bunn="system" standard="livlig" luft={0}><Plakaten plakat={plakat} x={x} lav={p.h === 1 && !p.stor} />{x.vis}</Ramme>;
  return (
    <Ramme p={p} tittel="Gjøreliste" ikon="checklist" farger={null} bunn="system" standard="livlig" aksent={GRONN} mellom={10} tone={nadd ? 'rgba(52,199,89,.26)' : undefined}>
      <Data k={k} navn="gjoremal" p={p} ikon="checklist" viser="Oppgavene dine" koble="Gjøreliste må kobles til flisa.">{() => <Innhold p={p} na={na} alle={alle} aapne={aapne} poeng={poeng} x={x} grupper={grupper} />}</Data>
      {x.vis}
    </Ramme>
  );
}

function Innhold({ p, na, alle, aapne, poeng, x, grupper }: { p: Props; na: number; alle: Gjoremal[]; aapne: Gjoremal[]; poeng: Poeng; x: Kryss; grupper: ReturnType<typeof useGrupper> }) {
  const t = useTema(), stil = v(p, 'stil', 'standard'), visPoeng = v(p, 'poeng', true), [bla, settBla] = useState(0), lav = p.h === 1 && !p.stor;
  const rad = (g: Gjoremal, str?: number): Rad => ({ id: g.id, rad: <Oppgave g={g} x={x} poeng={visPoeng} str={str} /> });
  const gjort = useMemo(() => alle.filter((g) => g.gjort && midnatt(g.gjort) === midnatt(na)).sort((a, b) => b.gjort! - a.gjort!), [alle, na]);
  const hjemme = aapne.filter((g) => g.husarbeid).slice(0, 3), resten = aapne.filter((g) => !hjemme.includes(g)), gronn = t.mork ? GRONN_MORK : GRONN;
  const fra = aapne.length ? bla % aapne.length : 0, rekke = [...aapne.slice(fra), ...aapne.slice(0, fra)];
  const tomt = <View style={{ flex: 1, justifyContent: 'center', alignItems: 'center', gap: 8 }}><Sym navn="checkmark.seal.fill" str={lav ? 34 : 54} farge="#34C759" /><Tx s={20} w="700">Alt er gjort</Tx></View>;
  const m0 = poeng.maal, under = !m0 ? `${poeng.gjort} gjort` : m0.enhet === 'oppgaver' ? `${m0.verdi} av ${m0.maal} oppgaver` : `${poeng.gjort} gjort · mål ${m0.maal} poeng`;

  if (p.stor) {
    const grupper2 = [...new Set(aapne.map((g) => (g.husarbeid ? 'Hjemme' : g.prosjekt ?? 'Annet')))];
    return (
      <View style={{ flex: 1, flexDirection: 'row', gap: 26 }}>
        <View style={{ width: '36%', gap: 16 }}>
          {!visPoeng ? null : t.livlig ? <><Poengtopp tall={poeng.idag} tekst="poeng i dag" under={under} p={poeng} kjempe /><Statusbrikker p={poeng} /></> : <Hero p={poeng} stort />}
          <Hurtig grupper={grupper} x={x} hoyde={66} />
          <NyOppgave x={x} />
          {gjort.length ? <><Tx s={18} w="700">Gjort i dag</Tx><Rader mellom={10} rader={gjort.filter((g) => !x.nylig.includes(g.id)).map((g) => ({ id: g.id, rad: <View style={{ flexDirection: 'row', gap: 10, alignItems: 'center' }}><Sym navn="checkmark.circle.fill" str={22} farge="#34C759" /><Tx s={17} style={{ flex: 1 }}>{g.tekst}</Tx><Tx s={15} svak>{`${g.av ? g.av + ' ' : ''}${kl(g.gjort!)}`}</Tx></View> }))} /></> : null}
        </View>
        <View style={{ flex: 1, gap: 12 }}>
          <Brikker mulige={TIDER} valgt={v(p, 'tid', '0')} velg={(tid) => p.settValg({ tid })} />
          {aapne.length ? <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ gap: 18, paddingBottom: 60 }}>{grupper2.map((n) => <View key={n} style={{ gap: 2 }}><Tx s={16} w="700" farge={gronn}>{n}</Tx>{aapne.filter((g) => (g.husarbeid ? 'Hjemme' : g.prosjekt ?? 'Annet') === n).map((g) => <Oppgave key={g.id} g={g} x={x} str={19} poeng={visPoeng} />)}</View>)}</ScrollView> : tomt}
        </View>
      </View>
    );
  }
  if (stil === 'en' && rekke.length) {
    const g = rekke[0], andre = rekke.slice(1, 3), i = (h: Gjoremal) => aapne.indexOf(h);
    return (
      <View style={{ flex: 1, gap: 12 }}>
        <GlidUt key={g.id} ut={x.nylig.includes(g.id)} stil={{ flex: 1 }}><Ton ny stil={{ flex: 1, justifyContent: 'center', gap: 4 }}>
          <Tx s={lav ? 23 : p.b > 1 ? 36 : 30} w="800">{g.tekst}</Tx>
          {lav && p.b === 1 ? null : <Tx s={17} svak>{[g.rom ?? g.prosjekt, g.minutter && `${g.minutter} min`].filter(Boolean).join(' · ')}</Tx>}
        </Ton></GlidUt>
        <View style={{ flexDirection: 'row', gap: 8 }}><Knapp gjort tekst={visPoeng && g.poeng ? `Gjort +${g.poeng}` : 'Gjort'} ikon="checkmark" sterk bred trykk={() => { void x.kryss(g); }} />{aapne.length > 1 ? <Knapp tekst={lav && p.b === 1 ? undefined : 'Vis en annen'} navn="Vis en annen" ikon="arrow.triangle.2.circlepath" trykk={() => settBla(fra + 1)} /> : null}</View>
        {!lav && andre.length ? <View style={{ gap: 6 }}><Tx s={14} w="600" svak>Eller en av disse</Tx>{andre.map((h) => <Knapp key={h.id} tekst={h.tekst} trykk={() => settBla(i(h))} />)}</View> : null}
      </View>
    );
  }
  if (stil === 'tre' && rekke.length) {
    const vis = rekke.slice(0, lav ? (p.b > 1 ? 3 : 2) : 3);
    return (
      <View style={{ flex: 1, gap: 8 }}>
        <View style={{ flex: 1, gap: 8, flexDirection: lav || p.b > 1 ? 'row' : 'column' }}>
          {vis.map((g) => (
            <GlidUt key={g.id} ut={x.nylig.includes(g.id)} stil={{ flex: 1 }}><Pressable onPress={(e) => { if (!x.nylig.includes(g.id)) feir(e); void x.kryss(g); }} accessibilityRole="checkbox" accessibilityLabel={g.tekst} style={({ pressed }) => [{ flex: 1, minHeight: 60, borderRadius: 18, padding: lav && p.b === 1 ? 10 : 14, justifyContent: 'space-between', backgroundColor: x.nylig.includes(g.id) ? 'rgba(52,199,89,.4)' : t.flate }, pressed && { opacity: 0.6 }]}>
              <Tx s={lav && p.b === 1 ? 15 : 19} w="700">{g.tekst}</Tx>
              {visPoeng && g.poeng ? <Tx s={16} w="700" farge={gronn}>{`+${g.poeng}`}</Tx> : null}
            </Pressable></GlidUt>
          ))}
        </View>
        {!lav && aapne.length > vis.length ? <Knapp tekst={`Vis ${tallord(vis.length)} andre`} ikon="dice.fill" sterk trykk={() => settBla(fra + vis.length)} /> : null}
      </View>
    );
  }
  if (stil === 'ring') {
    const m = poeng.maal, iPoeng = m?.enhet === 'poeng', maal = m?.maal ?? poeng.gjort + aapne.length, naa = m?.verdi ?? poeng.gjort, str = lav ? p.hoyde - 32 - (p.visTittel ? 30 : 0) : Math.min(p.bredde - 60, p.hoyde * 0.42, 230);
    const ring = <Ring str={str} andel={maal ? naa / maal : 0} tykk={str / 9} farge={gronn}><Tx s={str * 0.3} w="800" fast>{naa}</Tx><Tx s={Math.max(12, str * 0.09)} svak fast>{`av ${maal}`}</Tx></Ring>;
    if (lav) return <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 18 }}>{ring}<View style={{ flex: 1 }}><Tx s={22} w="800">{iPoeng ? 'poeng i dag' : 'oppgaver gjort'}</Tx>{aapne[0] ? <Tx s={17} svak>{`Neste: ${aapne[0].tekst}`}</Tx> : null}</View></View>;
    return <View style={{ flex: 1, gap: 14, flexDirection: p.b > 1 ? 'row' : 'column' }}><View style={{ alignItems: 'center', justifyContent: 'center', paddingHorizontal: p.b > 1 ? 10 : 0 }}>{ring}</View><Rader rader={aapne.map((g) => rad(g))} mellom={4} /></View>;
  }
  const mer = merInnhold(p);
  if (lav) {
    if (p.b === 1 || !mer) return <View style={{ flex: 1, justifyContent: 'center' }}>{visPoeng ? <><Tx s={44} w="800" fast style={{ fontVariant: ['tabular-nums'], lineHeight: 48 }}>{poeng.idag}</Tx><Tx s={19} w="700">poeng i dag</Tx></> : <Tx s={23} w="700">{aapne[0]?.tekst ?? 'Alt er gjort'}</Tx>}{poeng.hjemmeMaal ? <View style={{ flexDirection: 'row', gap: 6, alignItems: 'center' }}><Sym navn="house.fill" str={14} farge={t.svak} /><Tx s={16} svak>{`${poeng.hjemmeGjort ?? 0} av ${poeng.hjemmeMaal} hjemme`}</Tx></View> : null}</View>;
    return <View style={{ flex: 1, flexDirection: 'row', gap: 20 }}>{visPoeng ? <View style={{ justifyContent: 'center' }}><Tx s={52} w="800" fast>{poeng.idag}</Tx><Tx s={17} w="600">poeng i dag</Tx></View> : null}{aapne.length ? <Rader rader={aapne.map((g) => rad(g))} mellom={2} /> : tomt}</View>;
  }
  // «Som før»: like mange rader som i Swift-flisa. «Fyll hele flisa»: alt som får plass.
  const plass = p.h >= 4 ? Math.max(3, 9 - hjemme.length) : p.h === 3 ? Math.max(1, 4 - hjemme.length) : 0, vis = mer ? [...hjemme, ...resten] : [...hjemme.slice(0, p.h === 2 ? 2 : 3), ...resten.slice(0, p.b > 1 ? plass * 2 : p.h === 2 && !hjemme.length ? 2 : plass)];
  const spalter = mer && p.b > 1 ? 2 : 1;
  return (
    <>
      {!visPoeng ? null : t.livlig ? <Poengtopp tall={poeng.idag} tekst="poeng i dag" under={under} p={poeng} lav={p.h === 2 && stil !== 'poeng'} kjempe={stil === 'poeng'} />
        : <Hero p={poeng} stort={stil === 'poeng'} />}
      {aapne.length ? <Rader rader={vis.map((g) => rad(g))} spalter={spalter} mellom={2} luft={20} /> : tomt}
      {p.b > 1 || p.h >= (mer ? 3 : 4) ? <View style={{ flexDirection: p.b > 1 ? 'row' : 'column', gap: 8 }}><View style={{ flex: p.b > 1 ? 1 : undefined }}><Hurtig grupper={grupper} x={x} hoyde={50} /></View><NyOppgave x={x} /></View> : null}
    </>
  );
}

const flis: FlisType = {
  type: 'gjoremal', navn: 'Gjøreliste', ikon: 'checklist', farge: GRONN, under: 'Poengene og oppgavene dine', kategori: 'Hjemme', b: 1, h: 2, populær: 48, kunTor: true, kilder: ['gjoremal'],
  valg: [
    ett('stil', 'Utseende', 'standard', [['standard', 'Vanlig'], ['en', 'Én ting nå'], ['tre', 'Tre valg'], ['ring', 'Ring'], ['poeng', 'Stort poengtall']]), farger('livlig'), FYLL,
    ett('omraade', 'Vis', 'alt', [['alt', 'Alt'], ['hus', 'Bare hjemme'], ['jobb', 'Bare jobb'], ['annet', 'Alt uten husarbeid']]), bryter('poeng', 'Poeng', true), ett('tid', 'Tid du har', '0', TIDER.map((x) => [x.v, x.navn])),
    bryter('sliten', 'Bare det som er kort og lett'), { id: 'skjulProsjekter', navn: 'Skjul prosjekter', slag: 'fra', kilde: 'prosjekter', flere: true }, { id: 'rom', navn: 'Bare i disse rommene', slag: 'fra', kilde: 'rom', flere: true }, ...FELLESVALG,
  ],
  Flis: Gjoreliste,
};
export default flis;
