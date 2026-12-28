import { type ReactNode } from 'react';
import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { FELLES, form, GOD, type Gjor, type Hus, type HusEnhet, Kn, Knapper, Kolonne, Kolonner, Kort, Mangler, Merke, nar, navnet, OBS, plass, Rad, radhoyde, Rader, Ramme, Ring, siden, tall, Tx, useGjor, useHus, valgt, velg } from './hus-felles';
import { Robot, romKall, rommene, Spor, type Stov, stov, turer } from './hus-robot';
import { stell } from './hus-hermannstell';
import type { FlisProps, FlisType } from './typer';

// Hermann: hva han gjør nå, hvor han er, hvor langt han er kommet, og når han gikk sist. Start, pause og hjem med ett trykk.

export function StovKnapper({ v, t, g, bareIkon, smaa, fler, midt }: { v: HusEnhet; t: Stov; g: Gjor; /** Bare «Hjem» som symbol */ bareIkon?: boolean; /** Alle som symboler */ smaa?: boolean; fler?: ReactNode; midt?: boolean }) {
  const send = (hva: string, tilstand: string, tekst: string, tilbake?: string, somer?: string) => { g.kjor(tekst, 'hus.stovsuger', { id: v.id, hva }, { ser: [{ e: v, tilstand }], angre: tilbake ? () => { g.kjor(null, 'hus.stovsuger', { id: v.id, hva: tilbake }, { ser: [{ e: v, tilstand: somer }] }); } : undefined }); };
  const start = () => send('start', 'cleaning', `${navnet(v)} er i gang`, 'hjem', 'returning'), hjem = () => send('hjem', 'returning', `${navnet(v)} er på vei hjem`, 'start', 'cleaning');
  const Hjem = <Kn ikon="house.fill" tekst={bareIkon || smaa ? undefined : 'Hjem'} navn="Send hjem" trykk={hjem} />;
  if (t.slag === 'borte') return null;
  return (
    <Knapper stil={midt && { justifyContent: 'center' }}>
      {t.slag === 'gaar' ? <><Kn sterk ikon="pause.fill" tekst={smaa ? undefined : 'Pause'} navn="Pause" trykk={() => send('pause', 'paused', 'Han står stille', 'start', 'cleaning')} />{Hjem}</>
        : t.slag === 'hjem' ? <Kn sterk ikon="play.fill" tekst={smaa ? undefined : 'Fortsett'} navn="Fortsett" trykk={start} />
        : t.slag === 'pause' || t.slag === 'feil' ? <><Kn sterk ikon="play.fill" tekst={smaa ? undefined : 'Fortsett'} navn="Fortsett" trykk={start} />{Hjem}</>
        : <Kn sterk ikon="play.fill" tekst="Start" trykk={start} />}
      {fler}
    </Knapper>
  );
}
export const Batteri = ({ t }: { t: Stov }) => (t.batteri === undefined ? null : <Merke ikon={t.lader ? 'bolt.fill' : 'battery.75percent'} tekst={`${Math.round(t.batteri)} %`} farge={t.batteri < 20 && !t.lader ? OBS : undefined} />);
export const underlinje = (t: Stov, na: number) => {
  if (t.raad) return t.raad;
  if (t.slag === 'gaar' || t.slag === 'pause') return [t.rom, t.andel === undefined ? undefined : `${Math.round(t.andel * 100)} %`].filter(Boolean).join(' · ') || (t.slag === 'gaar' ? 'I gang nå' : 'Venter på deg');
  return t.sist ? `Sist gang ${siden(t.sist, na)}` : t.slag === 'borte' ? 'Sjekk at han har strøm og nett' : 'Ingen turer ennå';
};

function Turliste({ p, liste, na, maks, hoy = 34 }: { p: FlisProps; liste: ReturnType<typeof turer>; na: number; maks: number; hoy?: number }) {
  return <Rader p={p} rader={liste.slice(0, maks).map((x) => ({ id: String(x.tid), rad: <Rad stil={{ minHeight: hoy }}><Tx str={hoy > 46 ? 20 : 17} vekt="600" style={{ flex: 1 }}>{nar(x.tid, na).replace(/^./, (b) => b.toUpperCase())}</Tx>{x.m2 === undefined ? null : <Tx str={17} vekt="700">{`${tall(x.m2)} m²`}</Tx>}{x.min === undefined ? null : <Tx str={16} svak style={{ minWidth: 62, textAlign: 'right' }}>{`${tall(x.min)} min`}</Tx>}</Rad> }))} />;
}

function Innhold({ p, hus, v, g }: { p: FlisProps; hus: Hus; v: HusEnhet; g: Gjor }) {
  const na = useNa(30000), f = form(p), t = stov(hus.alle, v), { B, H } = plass(p), look = valgt<string>(p, 'utseende', 'robot'), liste = turer(hus.alle, v), under = underlinje(t, na);
  const figur = (str: number) => {
    const robot = <Robot str={str * (t.andel === undefined ? 0.96 : 0.76)} stemning={t.stemning} gaar={t.slag === 'gaar' || t.slag === 'hjem'} />;
    if (look === 'tall') {
      const dager = t.sist ? Math.floor((na - t.sist) / 86400000) : undefined, stort = t.andel !== undefined ? `${Math.round(t.andel * 100)}` : dager === undefined ? '–' : `${dager}`;
      return <Ring str={str} tykk={str * 0.09} andel={t.andel ?? (dager === undefined ? 0 : 1 - dager / 7)} farge={t.slag === 'feil' ? OBS : '#fff'}><Tx str={str * 0.36} vekt="800">{stort}</Tx><Tx str={Math.max(14, str * 0.12)} vekt="600" svak>{t.andel !== undefined ? 'prosent' : dager === undefined ? 'ingen turer' : dager === 1 ? 'dag siden' : 'dager siden'}</Tx></Ring>;
    }
    return t.andel === undefined ? <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>{robot}</View> : <Ring str={str} tykk={str * 0.075} andel={t.andel}>{robot}</Ring>;
  };
  const farge = t.slag === 'feil' || t.raad ? { color: OBS } : undefined;
  if (f === 'liten') return (
    <Rad stil={{ flex: 1, gap: 14 }}>
      {figur(Math.min(112, H))}
      <View style={{ flex: 1, gap: 5, justifyContent: 'center' }}>
        <Tx str={t.ord.length > 14 ? 20 : 25} vekt="800" style={farge}>{t.ord}</Tx><Tx str={15} vekt="600" svak>{under}</Tx>
        {t.raad && H < 125 && t.slag !== 'feil' ? null : <Rad><StovKnapper v={v} t={t} g={g} bareIkon />{t.slag === 'klar' ? <Batteri t={t} /> : null}</Rad>}
      </View>
    </Rad>
  );
  const fakta = <>{t.sist && (t.raad || ['gaar', 'hjem', 'pause'].includes(t.slag)) ? <Merke ikon="clock" tekst={`Sist ${siden(t.sist, na)}`} /> : null}{liste[0]?.m2 !== undefined && f === 'bred' && t.slag === 'klar' ? <Merke ikon="square.grid.2x2.fill" tekst={`${tall(liste[0].m2)} m² sist`} /> : null}<Batteri t={t} /></>;
  if (f === 'bred') return (
    <Rad stil={{ flex: 1, gap: 20 }}>
      {figur(Math.min(124, H))}
      <View style={{ flex: 1, gap: 6, justifyContent: 'center' }}><Tx str={30} vekt="800" style={farge}>{t.ord}</Tx><Tx str={18} vekt="600" svak>{under}</Tx></View>
      <View style={{ gap: 12, alignItems: 'flex-end' }}><StovKnapper v={v} t={t} g={g} /><Rad stil={{ gap: 14 }}>{fakta}</Rad></View>
    </Rad>
  );
  if (f === 'hoy') return (
    <View style={{ flex: 1, alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
      {figur(Math.min(B * 0.6, p.h > 2 ? 190 : H - 176))}
      <View style={{ alignItems: 'center', gap: 2 }}><Tx str={28} vekt="800" midt style={farge}>{t.ord}</Tx><Tx str={17} vekt="600" svak midt>{under}</Tx></View>
      <StovKnapper v={v} t={t} g={g} />
      {p.h > 2 && liste.length ? <View style={{ alignSelf: 'stretch', flex: 1 }}><Turliste p={p} liste={liste} na={na} maks={6} /></View> : null}
      <Rad stil={{ gap: 16 }}>{fakta}</Rad>
    </View>
  );
  if (f === 'midt') return (
    <Rad stil={{ flex: 1, gap: 24 }}>
      <View style={{ alignItems: 'center', gap: 8 }}>{figur(Math.min(210, H - 40))}<Rad stil={{ gap: 16 }}><Batteri t={t} /></Rad></View>
      <View style={{ flex: 1, gap: 10, alignSelf: 'stretch', justifyContent: 'center' }}>
        <View><Tx str={34} vekt="800" style={farge}>{t.ord}</Tx><Tx str={19} vekt="600" svak>{under}</Tx></View>
        <StovKnapper v={v} t={t} g={g} />
        {liste.length ? <View style={{ flex: 1, maxHeight: 160 }}><Turliste p={p} liste={liste} na={na} maks={4} /></View> : null}
      </View>
    </Rad>
  );
  const rom = rommene(v), alt = stell(hus.alle, v, 10), trenger = alt.filter((x) => x.trenger), borte = t.slag === 'borte', hRom = radhoyde(H - 90 - Math.max(1, trenger.length) * 78, Math.ceil(rom.length / 2), 44, 96);
  return (
    <Kolonner>
      <View style={{ flex: 1.05, alignItems: 'center', justifyContent: 'center', gap: 14 }}>
        {figur(310)}
        <View style={{ alignItems: 'center', gap: 2 }}><Tx str={t.ord.length > 13 ? 30 : 40} vekt="800" midt style={farge}>{t.ord}</Tx><Tx str={20} vekt="600" svak midt>{under}</Tx></View>
        <StovKnapper v={v} t={t} g={g} midt fler={<Kn ikon="bell.fill" tekst="Finn ham" trykk={() => { g.kjor('Han sier fra hvor han er', 'hus.stovsuger', { id: v.id, hva: 'finn' }); }} />} />
        <Rad stil={{ gap: 18 }}>{fakta}</Rad>
      </View>
      <Kolonne tittel="Støvsug et rom" fast={!rom.length}>
        {rom.length ? <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 10 }}>{rom.map((r) => { const her = t.slag === 'gaar' && t.rom === r.navn; return <View key={r.id} style={{ width: '47%', flexGrow: 1, height: hRom }}><Kn fyll av={borte} ikon={her ? 'fan.fill' : 'play.fill'} paa={her} tekst={r.navn} trykk={() => { g.kjor(`${navnet(v)} tar ${r.navn.toLowerCase()}`, 'hus.stovsuger', romKall(v, [r]), { ser: [{ e: v, tilstand: 'cleaning' }], angre: () => { g.kjor(null, 'hus.stovsuger', { id: v.id, hva: 'hjem' }, { ser: [{ e: v, tilstand: 'returning' }] }); } }); }} /></View>; })}</View> : <Tx str={17} svak>Rommene kommer når støvsugeren har laget kart.</Tx>}
        <Tx str={18} vekt="700" svak style={{ marginTop: 14 }}>Stell</Tx>
        {trenger.length ? trenger.map((x) => <Kort key={x.id} stil={{ padding: 12 }}><Rad><Ikonet /><View style={{ flex: 1 }}><Tx str={18} vekt="700">{x.navn}</Tx><Tx str={16} svak>{x.gjor}</Tx></View></Rad></Kort>) : <Kort>{alt.length ? <Merke ikon="checkmark.circle.fill" tekst="Alt i orden" farge={GOD} /> : <Tx str={16} svak>Svarer ikke nå</Tx>}</Kort>}
      </Kolonne>
      <Kolonne tittel="Siste turer" fast>{liste.length ? <Turliste p={p} liste={liste} na={na} maks={20} hoy={radhoyde(H - 34, Math.min(20, liste.length), 34, 58, 4)} /> : <Tx str={17} svak>Turene vises her når han har vært ute.</Tx>}</Kolonne>
    </Kolonner>
  );
}
const Ikonet = () => <Merke ikon="exclamationmark.triangle.fill" tekst="" farge={OBS} />;

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), v = velg(p, hus.alle.filter((e) => e.slag === 'stovsuger'));
  return (
    <Ramme p={p} farge="#0E6B78" til="#1C97A0" ikon="fan.fill" tittel={v ? navnet(v) : 'Hermann'} g={g} bak={<Spor />}>
      {v ? <Innhold p={p} hus={hus} v={v} g={g} /> : <Mangler p={p} hus={hus} ikon="fan.fill" hva="Start, pause og hvor han er" finner="Fant ingen støvsuger i Home Assistant" />}
    </Ramme>
  );
}

export const hermann: FlisType = {
  type: 'hermann', navn: 'Hermann', ikon: 'fan.fill', farge: '#0E6B78', under: 'Støvsugeren: start, pause, rom og når han gikk sist', kategori: 'Hjemme', b: 1, h: 2, populær: 88, kilder: ['hus'], Flis,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'robot', mulige: [{ v: 'robot', navn: 'Hermann selv' }, { v: 'tall', navn: 'Stort tall' }] },
    { id: 'enhet', navn: 'Støvsuger', slag: 'fra', kilde: 'hus.stovsuger' }, ...FELLES,
  ],
};
