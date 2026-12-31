import { useEffect, useState } from 'react';
import { View } from 'react-native';
import { useKilde, utfor } from './data';
import type { FlisProps, FlisType, Valg } from './typer';
import { FARGEVALG, Lysshow, type ShowStil, STILER, type Vilt } from './lysshow-del';
import { FELLES_VALG, FONT, Ikon, Kn, paa, passe, Ramme, Skjold, st, tekstValg, Toning, Tx } from './kjente2/verktoy';

type Laat = { navn: string; artist: string; omslag?: string; spiller: boolean; farger?: string[] };

export const LYSVALG: Valg[] = [
  { id: 'stil', navn: 'Stil', slag: 'ett', standard: 'nordlys', mulige: STILER.map(({ v, navn }) => ({ v, navn })) },
  { id: 'farger', navn: 'Farger', slag: 'ett', standard: 'omslag', mulige: FARGEVALG },
  { id: 'vilt', navn: 'Hvor vilt', slag: 'ett', standard: 'vanlig', mulige: [{ v: 'rolig', navn: 'Rolig' }, { v: 'vanlig', navn: 'Vanlig' }, { v: 'fest', navn: 'Fest' }] },
  { id: 'mikrofon', navn: 'Hør musikken i rommet', slag: 'bryter', standard: false },
  { id: 'lampene', navn: 'La lampene være med', slag: 'bryter', standard: false },
  { id: 'lampevalg', navn: 'Hvilke lamper', slag: 'fra', kilde: 'lys', flere: true },
];

/** Mikrofonen følger valget. Bare tallene kommer hit, aldri lyden. */
export function useMikrofon(p: FlisProps, synlig = true) {
  const valgt = paa(p.valg.mikrofon) && synlig, lyd = useKilde(valgt ? 'lyd' : 'lyd.av');
  useEffect(() => { if (!valgt) return; utfor('lyd.mikrofon', { paa: true }); return () => { utfor('lyd.mikrofon', { paa: false }); }; }, [valgt]);
  return { valgt, horer: valgt && lyd.status === 'klar', nei: valgt && (lyd.status === 'laast' || lyd.status === 'feil'), bytt: () => p.settValg({ mikrofon: !paa(p.valg.mikrofon) }) };
}
export function showValg(p: FlisProps, laat?: Laat) {
  return {
    stil: tekstValg(p.valg.stil, 'nordlys') as ShowStil, farger: tekstValg(p.valg.farger, 'omslag'), vilt: tekstValg(p.valg.vilt, 'vanlig') as Vilt, omslag: laat?.omslag, omslagFarger: laat?.farger,
    lamper: paa(p.valg.lampene) ? { valgte: Array.isArray(p.valg.lampevalg) ? (p.valg.lampevalg as string[]) : [], lagret: p.valg.lamperFor, husk: (v: unknown) => p.settValg({ lamperFor: v }) } : undefined,
  };
}

/** Lite, tydelig tegn på at mikrofonen er på */
export function HorerTegn({ liten }: { liten?: boolean }) {
  return <View accessibilityLabel="Mikrofonen er på" style={[st.rad, { gap: 6, height: 28, paddingHorizontal: 10, borderRadius: 14, backgroundColor: 'rgba(0,0,0,.6)' }]}><View style={{ width: 9, height: 9, borderRadius: 5, backgroundColor: '#FF9F0A' }} /><Ikon navn="mic.fill" str={14} />{liten ? null : <Tx str={14} v="700" farge="#fff" font={FONT.rund}>Hører</Tx>}</View>;
}

/** Stil, hvor vilt og mikrofonen, rett på flisa */
export function Panel({ p, mikrofon }: { p: FlisProps; mikrofon: ReturnType<typeof useMikrofon> }) {
  const stil = tekstValg(p.valg.stil, 'nordlys'), vilt = tekstValg(p.valg.vilt, 'vanlig'), farger = tekstValg(p.valg.farger, 'omslag'), lamper = paa(p.valg.lampene);
  return (
    <Skjold stil={{ gap: 10, padding: 14, borderRadius: 24, backgroundColor: 'rgba(8,8,20,.72)' }}>
      <View style={st.brikker}>{STILER.map((s) => <Kn key={s.v} tekst={s.navn} ikon={s.ikon} valgt={s.v === stil} trykk={() => p.settValg({ stil: s.v })} />)}</View>
      <View style={st.brikker}>{FARGEVALG.map((s) => <Kn key={s.v} tekst={s.navn} valgt={s.v === farger} trykk={() => p.settValg({ farger: s.v })} />)}</View>
      <View style={st.brikker}>
        {[['rolig', 'Rolig'], ['vanlig', 'Vanlig'], ['fest', 'Fest']].map(([v, n]) => <Kn key={v} tekst={n} valgt={v === vilt} trykk={() => p.settValg({ vilt: v })} />)}
        <View style={{ width: 14 }} />
        <Kn tekst={mikrofon.valgt ? 'Slutt å høre' : 'Hør musikken'} ikon="mic.fill" valgt={mikrofon.valgt} trykk={mikrofon.bytt} />
        <Kn tekst={lamper ? 'Lampene er med' : 'Ta med lampene'} ikon="lightbulb.fill" valgt={lamper} trykk={() => p.settValg({ lampene: !lamper })} />
      </View>
      <Tx str={16} svak farge="rgba(255,255,255,.85)">{mikrofon.nei ? 'Hjemme har ikke lov til å bruke mikrofonen på denne iPaden.' : mikrofon.valgt ? 'Bildet følger lyden i rommet. Bare tall brukes, og ingenting lagres.' : 'Nå går det av seg selv, uten å følge takten. Slå på «Hør musikken» så danser det.'}</Tx>
    </Skjold>
  );
}

/** De tre han byttet mellom i skissen (Tor 31.12.2026): knappen på flisa går til neste */
const BYTT: ShowStil[] = ['soyler', 'bolger', 'ringer'];

function LysshowFlis(p: FlisProps) {
  const laat = useKilde('musikk').data as Laat | undefined, spiller = !!laat?.spiller;
  // Starter av seg selv når musikken spiller. Han kan også starte det uten musikk, for eksempel til en film med eget anlegg.
  const auto = paa(p.valg.auto, true), [startet, settStartet] = useState(false), [panel, settPanel] = useState(false);
  const mik = useMikrofon(p), igang = startet || mik.valgt || (auto && spiller), v = showValg(p, laat);
  const visLaat = paa(p.valg.visLaat, true) && laat && spiller, lav = p.hoyde < 220;
  useEffect(() => { if (!p.stor) settPanel(false); }, [p.stor]);
  const neste = BYTT[(BYTT.indexOf(v.stil) + 1) % BYTT.length];
  return (
    <Ramme p={{ ...p, visTittel: false }} stil={{ slag: 'naken' }} luft={0}>
      <Lysshow b={p.bredde} h={p.hoyde} {...v} mikrofon={mik.horer} spiller={igang} sluk={paa(p.valg.sluk, true)}>
        {visLaat ? <Toning h={p.stor ? 190 : lav ? 110 : 140} sterk={0.9} /> : null}
        <View style={{ flex: 1, padding: 16, justifyContent: 'space-between' }} pointerEvents="box-none">
          <View style={[st.rad, { justifyContent: 'space-between' }]} pointerEvents="box-none">
            {!igang && p.visTittel ? <View style={st.rad}><Ikon navn="sparkles" str={16} farge="rgba(255,255,255,.8)" /><Tx str={15} v="700" svak>{tekstValg(p.valg.navn, 'Lysshow').toUpperCase()}</Tx></View> : <View />}
            {mik.horer ? <View style={{ marginRight: p.stor ? 130 : 0 }}><HorerTegn liten={lav && p.b === 1} /></View> : null}
          </View>
          {panel ? <Panel p={p} mikrofon={mik} /> : null}
          <View style={[st.rad, { gap: 14, alignItems: 'flex-end' }]} pointerEvents="box-none">
            <View style={{ flex: 1 }} pointerEvents="box-none">
              {visLaat ? <View style={{ gap: 0 }} pointerEvents="none"><Tx str={passe(laat.navn, p.bredde - (p.stor ? 240 : 40), p.stor ? 44 : lav ? 24 : 30, 17)} v="800" stil={SKYGGE}>{laat.navn}</Tx><Tx str={p.stor ? 24 : 17} v="600" stil={SKYGGE}>{laat.artist}</Tx></View>
                : !igang ? <View style={{ gap: 10, alignItems: 'flex-start' }} pointerEvents="box-none"><Tx str={lav ? 17 : 20} v="600">{auto ? 'Starter når musikken spiller' : 'Klar til fest'}</Tx><Kn tekst="Start nå" ikon="play.fill" sterk trykk={() => settStartet(true)} /></View> : null}
            </View>
            <Kn ikon={STILER.find((s) => s.v === neste)!.ikon} navn={`Bytt til ${STILER.find((s) => s.v === neste)!.navn}`} trykk={() => p.settValg({ stil: neste })} />
            <Kn ikon={mik.valgt ? 'mic.fill' : 'mic.slash.fill'} navn={mik.valgt ? 'Slutt å høre' : 'Hør på lyden'} valgt={mik.valgt} trykk={mik.bytt} />
            {startet && !spiller ? <Kn ikon="stop.fill" navn="Stopp lysshowet" trykk={() => settStartet(false)} /> : null}
            {p.stor ? <Kn ikon={panel ? 'xmark' : 'slider.horizontal.3'} navn={panel ? 'Skjul valgene' : 'Stil og farger'} trykk={() => settPanel(!panel)} /> : null}
          </View>
        </View>
      </Lysshow>
    </Ramme>
  );
}
const SKYGGE = { textShadowColor: 'rgba(0,0,0,.75)', textShadowRadius: 10, textShadowOffset: { width: 0, height: 1 } };

export const lysshow: FlisType = {
  type: 'lysshow', navn: 'Lysshow', ikon: 'sparkles', farge: '#5B3FD6', under: 'Dansende lys til musikken i rommet', kategori: 'Musikk og bilder', b: 2, h: 2, populær: 86,
  kilder: ['musikk', 'lyd'], Flis: LysshowFlis,
  valg: [...LYSVALG.slice(0, 5),
    { id: 'auto', navn: 'Start når musikken spiller', slag: 'bryter', standard: true }, { id: 'visLaat', navn: 'Vis låt og artist', slag: 'bryter', standard: true }, { id: 'sluk', navn: 'Mørkere når det er stille', slag: 'bryter', standard: true },
    LYSVALG[5], ...FELLES_VALG.filter((x) => x.id === 'navn')],
};
