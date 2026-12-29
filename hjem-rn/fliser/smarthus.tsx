import { type ReactNode, useState } from 'react';
import { View } from 'react-native';
import { type Enhet, useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { Bil, Boks, Musikk, NyScene, Scener, stovAktiv, Stovsuger, Tidsplan, Varme } from './kjente2/hjemmet/Annet';
import { borte, type EgenScene, type Egne, erPaa, romListe, settFlere, settLys, varmer } from './kjente2/hjemmet/hus';
import { Bryter, Liten, lysnavn, Navngi, RomKort, RomRad } from './kjente2/hjemmet/Lys';
import { Plantegning } from './kjente2/hjemmet/Plan';
import { erMer, FELLES_VALG, FYLL, HeleRader, iKolonner, Kn, KortRull, Ramme, st, tekstValg, Tomt, useAngre, Vent } from './kjente2/verktoy';

const DELER = ['lys', 'stovsuger', 'bil', 'musikk'];
type Knapp = { id: string; navn: string; symbol: string; paa: boolean; av?: boolean; trykk: () => void };

function Hjemmet(p: FlisProps) {
  const k = useKilde('hus');
  const { gjor, vis, bobla } = useAngre();
  const [plan, settPlan] = useState(false), [navngir, settNavngir] = useState(false);
  const look = tekstValg(p.valg.utseende, 'tradisjonell'), egne = (p.valg.egneNavn ?? {}) as Egne, scener = (Array.isArray(p.valg.scener) ? p.valg.scener : []) as EgenScene[];
  const rom = Array.isArray(p.valg.rom) ? (p.valg.rom as string[]) : [], enheter = Array.isArray(p.valg.enheter) ? (p.valg.enheter as string[]) : [];
  const hus = (k.data ?? []).filter((e) => (!rom.length || !e.rom || rom.includes(e.rom)) && (!enheter.length || e.slag === 'scene' || enheter.includes(e.id)));
  const lys = hus.filter((e) => e.slag === 'lys'), av = (s: Enhet['slag']) => hus.filter((e) => e.slag === s), B = p.bredde - 32;
  const mer = erMer(p, ['tradisjonell', 'livlig']);
  const lagre = (s: EgenScene) => { p.settValg({ scener: [...scener, s] }); vis(`${s.navn} er lagret`, () => p.settValg({ scener })); };
  const slett = (s: EgenScene) => { p.settValg({ scener: scener.filter((x) => x.id !== s.id) }); vis(`${s.navn} er slettet`, () => p.settValg({ scener })); };

  // De små knappene, i rekkefølgen han har valgt. «poster» er rekkefølgen fra den gamle flisa.
  const forst = tekstValg(p.valg.forst), poster = Array.isArray(p.valg.poster) ? (p.valg.poster as string[]) : DELER;
  const deler = forst ? [forst, ...poster.filter((x) => x !== forst)] : poster;
  const knapper: Knapp[] = deler.flatMap((del): Knapp[] => {
    switch (del) {
      case 'lys': return [...lys.map((e) => ({ id: e.id, av: borte(e), navn: lysnavn(e, egne), symbol: egne[e.id]?.ikon || (erPaa(e) ? 'lightbulb.fill' : 'lightbulb'), paa: erPaa(e), trykk: () => { settLys(gjor, e, { paa: !erPaa(e) }); } })),
        ...(lys.some(erPaa) ? [{ id: 'alle', navn: 'Alle av', symbol: 'lightbulb.slash', paa: false, trykk: () => { settFlere(gjor, lys.filter(erPaa), false, 'Alt lyset er av'); } }] : [])];
      case 'stovsuger': return av('stovsuger').slice(0, 1).map((e) => ({ id: e.id, navn: stovAktiv(e) ? 'Send hjem' : 'Støvsug', symbol: 'fan.fill', paa: stovAktiv(e), trykk: () => { gjor('hus.stovsuger', { id: e.id, hva: stovAktiv(e) ? 'hjem' : 'start' }); } }));
      case 'bil': return av('bil').filter((e) => !borte(e)).map((e) => ({ id: e.id, navn: varmer(e) ? 'Stopp varmen' : 'Forvarm bilen', symbol: 'car.fill', paa: varmer(e), trykk: () => { gjor('hus.bil', { id: e.id, paa: !varmer(e) }, varmer(e) ? 'Varmen er av' : 'Bilen varmes opp', () => { gjor('hus.bil', { id: e.id, paa: varmer(e) }); }); } }));
      case 'musikk': return av('musikk').slice(0, 1).map((e) => ({ id: e.id, navn: e.tilstand === 'playing' ? 'Pause' : 'Spill musikk', symbol: e.tilstand === 'playing' ? 'pause.fill' : 'play.fill', paa: e.tilstand === 'playing', trykk: () => { gjor('hus.musikk', { id: e.id, hva: 'spill' }); } }));
      default: return [];
    }
  });

  const venstre = Math.round((p.bredde - 48) * 0.59), storH = p.hoyde - 32 - 52, harPlan = !!((useKilde('hus.tidsplan').data as unknown[] | undefined)?.length);
  let inni: ReactNode;
  const H = p.hoyde - 32 - (p.visTittel ? 28 : 0);
  if (k.status !== 'klar') inni = <Vent kilde={k} navn="Home Assistant" koble="hus" ikon="house.fill" tekst="Lys, varme, støvsuger, bil og musikk samlet" p={p} />;
  else if (!hus.length) inni = <Tomt tekst="Ingen enheter er valgt." />;
  else if (p.stor) {
    inni = navngir ? <Navngi alle={lys} egne={egne} sett={(egneNavn) => p.settValg({ egneNavn })} /> : (
      <View style={{ flex: 1, flexDirection: 'row', gap: 16 }}>
        {plan || look === 'plan' ? <View style={{ width: venstre }}><Plantegning rom={romListe(hus)} b={venstre} h={storH} gjor={gjor} /></View>
          : <KortRull b={venstre} h={storH} kol={2} kort={romListe(hus).map((r) => ({ id: r.navn, navn: r.navn, del: <RomKort navn={r.navn} lys={r.lys} egne={egne} gjor={gjor} /> }))} />}
        <KortRull b={p.bredde - 48 - venstre} h={storH} kort={[
          { id: 'scener', navn: 'Stemninger', del: <Boks ikon="sparkles" tittel="Stemninger"><Scener hus={hus} egne={scener} gjor={gjor} h={70} kol={4} fjern={slett} /><NyScene hus={hus} lagre={lagre} /></Boks> },
          ...av('varme').map((e) => ({ id: e.id, navn: e.navn, del: <Varme e={e} gjor={gjor} /> })),
          ...(av('musikk').length ? [{ id: 'musikk', navn: 'Musikk', del: <Musikk alle={av('musikk')} gjor={gjor} /> }] : []),
          ...av('stovsuger').map((e) => ({ id: e.id, navn: 'Støvsuger', del: <Stovsuger e={e} gjor={gjor} /> })),
          ...av('bil').map((e) => ({ id: e.id, navn: e.navn, del: <Bil e={e} gjor={gjor} /> })),
          ...(harPlan ? [{ id: 'plan', navn: 'Av seg selv', del: <Tidsplan gjor={gjor} /> }] : []),
        ]} />
      </View>
    );
  } else if (look === 'plan') inni = <Plantegning rom={romListe(hus)} b={B} h={H} gjor={gjor} />;
  else if (look === 'rom') { const r = romListe(hus).map((x) => ({ ...x, id: x.navn })); const kol = p.b > 1 || p.h === 1 ? 2 : 1, rader = iKolonner(r, kol, (x) => <RomRad navn={x.navn} lys={x.lys} gjor={gjor} />); inni = <HeleRader gap={6} rader={rader} />; }
  else if (look === 'stemninger') { const kol = p.b > 1 ? 4 : 2, n = av('scene').length + scener.length, rk = Math.max(1, Math.min(Math.ceil(n / kol), Math.floor((H + 8) / 80))); inni = <Scener hus={hus} egne={scener} gjor={gjor} kol={kol} antall={rk * kol} h={(H - (rk - 1) * 8) / rk} />; }
  else if (look === 'brytere') {
    const kol = p.b > 1 ? 4 : 2, rk = Math.max(1, Math.min(Math.ceil(lys.length / kol), Math.floor((H + 8) / 100))), vist = lys.slice(0, rk * kol), h = (H - (rk - 1) * 8) / rk;
    inni = <View style={{ gap: 8 }}>{Array.from({ length: rk }, (_, i) => <View key={i} style={{ flexDirection: 'row', gap: 8 }}>{vist.slice(i * kol, i * kol + kol).map((e) => <Bryter key={e.id} e={e} egne={egne} gjor={gjor} h={h} />)}{Array.from({ length: kol - vist.slice(i * kol, i * kol + kol).length }, (_, j) => <View key={j} style={{ flex: 1 }} />)}</View>)}</View>;
  } else {
    const kol = p.b > 1 ? 4 : 2, alleRk = Math.ceil(knapper.length / kol);
    // Som før: 64 høye knapper. Ellers deler de høyden mellom seg.
    const rk = Math.min(alleRk, Math.max(1, Math.floor((H + 8) / 72))), h = mer ? Math.min(110, (H - (rk - 1) * 8) / rk) : 64;
    inni = <View style={{ gap: 8 }}>{Array.from({ length: rk }, (_, i) => { const r = knapper.slice(i * kol, i * kol + kol); return <View key={i} style={{ flexDirection: 'row', gap: 8 }}>{r.map(({ id, ...x }) => <Liten key={id} {...x} h={h} />)}{Array.from({ length: kol - r.length }, (_, j) => <View key={j} style={{ flex: 1 }} />)}</View>; })}</View>;
  }
  return (
    <Ramme p={p} stil={look === 'livlig' || look === 'stemninger' ? { slag: 'farge', farger: ['#8C4D0A', '#CC8014'] } : { slag: 'system' }} ikon="house.fill" tittel="Hjemmet" aksent="#8E8E93" under={bobla}
      hoyre={p.stor && k.status === 'klar' ? <View style={st.rad}>{navngir ? null : <><Kn tekst="Alt lys av" ikon="lightbulb.slash" av={!lys.some(erPaa)} trykk={() => settFlere(gjor, lys.filter(erPaa), false, 'Alt lyset er av')} />{look === 'plan' ? null : <Kn tekst={plan ? 'Rom' : 'Plantegning'} ikon="map.fill" trykk={() => settPlan(!plan)} />}</>}<Kn tekst={navngir ? 'Ferdig' : 'Navn'} ikon={navngir ? 'checkmark' : 'pencil'} valgt={navngir} trykk={() => settNavngir(!navngir)} /></View> : undefined}>
      {inni}
    </Ramme>
  );
}

export const smarthus: FlisType = {
  type: 'smarthus', navn: 'Hjemmet', ikon: 'house.fill', farge: '#CC8014', under: 'Lys, stemninger, varme, støvsuger, bil og musikk', kategori: 'Hjemme', b: 1, h: 2, populær: 97,
  kilder: ['hus', 'hus.tidsplan', 'stovsugerkart'], Flis: Hjemmet,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tradisjonell', mulige: [{ v: 'tradisjonell', navn: 'Rolig' }, { v: 'livlig', navn: 'Farget' }, { v: 'brytere', navn: 'Store brytere' }, { v: 'rom', navn: 'Rom for rom' }, { v: 'plan', navn: 'Plantegning' }, { v: 'stemninger', navn: 'Stemninger' }] },
    { id: 'rom', navn: 'Rom', slag: 'fra', kilde: 'rom', flere: true },
    { id: 'enheter', navn: 'Enheter', slag: 'fra', kilde: 'hus', flere: true },
    { id: 'forst', navn: 'Vis først', slag: 'ett', standard: '', mulige: [{ v: '', navn: 'Som før' }, { v: 'lys', navn: 'Lys' }, { v: 'stovsuger', navn: 'Støvsuger' }, { v: 'bil', navn: 'Bilen' }, { v: 'musikk', navn: 'Musikk' }] },
    FYLL, ...FELLES_VALG,
  ],
};
