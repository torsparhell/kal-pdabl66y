import { useState } from 'react';
import { View } from 'react-native';
import { AltIOrden, FELLES, form, GOD, type HusEnhet, Ikon, Kn, Kolonne, Kolonner, Kort, Mangler, maalt, navnet, OBS, plass, Rad, radhoyde, Rader, Ramme, Ring, Stolpe, svarer, SVARER_IKKE, tallvalg, tilhorer, TOM, Tx, useGjor, useHus, valgt, velg } from './hus-felles';
import type { FlisProps, FlisType } from './typer';

// Det Hermann trenger av stell: vann, støvpose, børster, filter og mopp. Rolig «Alt i orden» til noe må gjøres.

export type Stell = { id: string; navn: string; ikon: string; trenger: boolean; gjor: string; andel?: number; /** Slitedelen som kan settes til ny */ del?: string; ferdig?: string };
const DELER: [del: string, sensor: string, navn: string, ikon: string, gjor: string, bytt: boolean][] = [
  ['main_brush', 'main_brush_left', 'Hovedbørsten', 'fan.fill', 'Bytt børsten under ham', true], ['side_brush', 'side_brush_left', 'Sidebørsten', 'sparkles', 'Bytt den lille børsten på siden', true],
  ['filter', 'filter_left', 'Filteret', 'wind', 'Bytt filteret i støvbeholderen', true], ['mop_pad', 'mop_pad_left', 'Moppen', 'drop.fill', 'Bytt mopp', true], ['sensor', 'sensor_dirty_left', 'Sensorene', 'eye.fill', 'Tørk av dem med en tørr klut', false],
  ['detergent', 'detergent_left', 'Såpen', 'drop.fill', 'Sett inn ny såpe', true], ['silver_ion', 'silver_ion_left', 'Sølvpatronen', 'sparkles', 'Bytt patronen i vanntanken', true], ['tank_filter', 'tank_filter_left', 'Vannfilteret', 'drop.fill', 'Bytt filteret i vanntanken', true],
  ['wheel', 'wheel_dirty_left', 'Hjulene', 'circle', 'Ta bort hår og vask dem', false], ['dirty_water_channel', 'dirty_water_channel_dirty_left', 'Vannrøret', 'drop.fill', 'Rens røret i stasjonen', false], ['onboard_dirty_water_tank', 'onboard_dirty_water_tank_left', 'Den lille skittentanken', 'drop.fill', 'Skyll tanken i ham', false],
  ['washboard_cleaning', 'washboard_cleaning_left', 'Vaskebrettet', 'square.grid.3x3.fill', 'Vask brettet i stasjonen', false], ['deodorizer', 'deodorizer_left', 'Luktfjerneren', 'leaf.fill', 'Bytt luktfjerneren', true], ['scale_inhibitor', 'scale_inhibitor_left', 'Kalkfjerneren', 'drop.fill', 'Bytt kalkfjerneren', true],
];
const VANN: Record<string, string> = { low_water: 'Fyll rentvannstanken snart', no_water_left: 'Fyll rentvannstanken', no_water_left_after_clean: 'Fyll rentvannstanken', no_water_for_clean: 'Fyll rentvannstanken før han kan moppe', tank_not_installed: 'Sett rentvannstanken på plass' };
const POSE: Record<string, string> = { check: 'Bytt støvposen', not_installed: 'Sett inn en støvpose' };
const SKITTEN: Record<string, string> = { not_installed_or_full: 'Tøm skittentanken og sett den på plass' };

/** Alt som kan trenge stell, det viktigste først. Målere som ikke svarer, er ikke med. */
export function stell(hus: HusEnhet[], v: HusEnhet, grense: number): Stell[] {
  const tank = (del: string, navn: string, ikon: string, ord: Record<string, string>): Stell[] => { const e = tilhorer(hus, v, del); if (!svarer(e)) return []; const gjor = ord[e.tilstand.toLowerCase().replace(/\s+/g, '_')]; return [{ id: del, navn, ikon, trenger: !!gjor, gjor: gjor ?? 'I orden' }]; };
  const deler = DELER.flatMap(([del, sensor, navn, ikon, gjor, bytt]): Stell[] => { const n = maalt(tilhorer(hus, v, sensor)); return n === undefined ? [] : [{ id: del, navn, ikon, andel: n / 100, trenger: n <= grense, gjor, del, ferdig: bytt ? 'Byttet' : 'Rengjort' }]; });
  return [...tank('low_water_warning', 'Rent vann', 'drop.fill', VANN), ...tank('dirty_water_tank_status', 'Skittent vann', 'drop.fill', SKITTEN), ...tank('dust_bag_status', 'Støvposen', 'archivebox.fill', POSE), ...deler.sort((a, b) => a.andel! - b.andel!)].sort((a, b) => Number(b.trenger) - Number(a.trenger));
}
const pst = (x: Stell) => `${Math.round((x.andel ?? 0) * 100)} %`;

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), { B, H } = plass(p), [gjort, settGjort] = useState<Record<string, number>>({});
  const v = velg(p, hus.alle.filter((e) => e.slag === 'stovsuger')), grense = tallvalg(p, 'grense', 10), look = valgt<string>(p, 'utseende', 'stolper');
  // Det han har merket som gjort, regnes som nytt til måleren er oppdatert
  const alle = v ? stell(hus.alle, v, grense).map((x) => (x.andel !== undefined && gjort[x.id] === x.andel ? { ...x, andel: 1, trenger: false } : x)) : [], maa = alle.filter((x) => x.trenger), slites = alle.filter((x) => x.andel !== undefined).sort((a, b) => a.andel! - b.andel!);
  const ferdig = (x: Stell) => { settGjort((m) => ({ ...m, [x.id]: x.andel! })); g.senere(`${x.navn} er ${x.ferdig === 'Byttet' ? 'ny' : 'ren'}`, 'hus.stovsuger', { id: v!.id, hva: 'nullstill', del: x.del }, { angret: () => settGjort((m) => { const n = { ...m }; delete n[x.id]; return n; }) }); };
  const alt = v && alle.length > 0 && !maa.length;
  if (alt && !p.stor && valgt<string>(p, 'tom', 'staa') === 'skjul') return null;
  const Knappen = ({ x }: { x: Stell }) => (x.del && p.stor ? <Kn gjort ikon="checkmark" tekst={x.ferdig} navn={`${x.navn}: ${x.ferdig}`} trykk={() => ferdig(x)} /> : null);
  const iOrden = alle.filter((x) => x.andel === undefined && !x.trenger), hMaa = radhoyde(H - 34 - iOrden.length * 54, maa.length, 62, 170, 26);
  const maaRad = (x: Stell) => ({ id: x.id, rad: <Kort stil={{ paddingVertical: 8, paddingHorizontal: p.stor ? 16 : 12 }}><Rad stil={{ gap: p.stor ? 16 : 12, minHeight: p.stor ? hMaa : 46 }}><Ikon navn={x.ikon} str={p.stor ? 38 : 26} farge={OBS} /><View style={{ flex: 1 }}><Tx str={p.stor ? 21 : 18} vekt="800">{x.andel === undefined ? x.gjor : `${x.navn} ${pst(x)}`}</Tx>{x.andel === undefined ? null : <Tx str={15} svak>{x.gjor}</Tx>}</View><Knappen x={x} /></Rad></Kort> });
  const slitRad = (x: Stell) => ({ id: x.id, rad: <View style={{ gap: 5, paddingVertical: 3 }}><Rad><Tx str={17} vekt="600" style={{ flex: 1 }}>{x.navn}</Tx><Tx str={17} vekt="800">{pst(x)}</Tx></Rad><Stolpe andel={x.andel!} farge={x.trenger ? OBS : GOD} /></View> });
  const ringer = (l: Stell[], str: number) => <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 14, justifyContent: 'center' }}>{l.map((x) => <View key={x.id} style={{ alignItems: 'center', gap: 4, width: str + 34 }}><Ring str={str} tykk={str * 0.1} andel={x.andel!} farge={x.trenger ? OBS : GOD}><Ikon navn={x.ikon} str={str * 0.26} /><Tx str={str * 0.2} vekt="800">{pst(x)}</Tx></Ring><Tx str={15} vekt="600" midt>{x.navn}</Tx></View>)}</View>;
  const slitasje = (antall: number) => (look === 'ringer' ? ringer(slites.slice(0, antall), p.stor ? 104 : 74) : <Rader p={p} luft={6} rader={slites.map(slitRad)} />);
  const nest = slites[0] ? `Neste er ${slites[0].navn.toLowerCase()}, ${pst(slites[0])} igjen` : 'Vann og støvpose er sjekket';
  const inni = !v || !alle.length ? <Mangler p={p} hus={hus} ikon="wrench.and.screwdriver.fill" hva={v && !svarer(v) ? SVARER_IKKE : 'Vann, støvpose, børster og filter'} finner={v ? 'Støvsugeren sender ikke disse målene nå' : 'Fant ingen støvsuger i Home Assistant'} />
    : f === 'stor' ? (
      <Kolonner>
        <Kolonne tittel={maa.length ? 'Trenger deg' : 'Nå'}>{maa.length ? maa.map((x) => <View key={x.id}>{maaRad(x).rad}</View>) : <View style={{ height: H - 60 - iOrden.length * 54 }}><AltIOrden p={p} under={nest} /></View>}{iOrden.map((x) => <Rad key={x.id} stil={{ minHeight: 44 }}><Ikon navn="checkmark.circle.fill" str={22} farge={GOD} /><Tx str={18} vekt="600" style={{ flex: 1 }}>{x.navn}</Tx><Tx str={16} svak>I orden</Tx></Rad>)}</Kolonne>
        <Kolonne del={1.2} tittel="Så mye er igjen av delene">{look === 'ringer' ? ringer(slites, slites.length > 6 ? 104 : 140) : slites.map((x) => <Rad key={x.id} stil={{ gap: 18, minHeight: Math.max(56, Math.min(100, (p.hoyde - 130) / slites.length - 10)) }}><View style={{ flex: 1 }}>{slitRad(x).rad}</View><View style={{ width: 122 }}><Knappen x={x} /></View></Rad>)}</Kolonne>
      </Kolonner>
    ) : maa.length ? (f === 'liten' ? (
      <View style={{ flex: 1, justifyContent: 'center', gap: 8 }}>
        <Rad stil={{ gap: 12 }}><Ikon navn={maa[0].ikon} str={38} farge={OBS} /><View style={{ flex: 1 }}><Tx str={maa[0].andel === undefined && maa[0].gjor.length > 24 ? 19 : 22} vekt="800">{maa[0].andel === undefined ? maa[0].gjor : `${maa[0].navn} ${pst(maa[0])}`}</Tx>{maa[0].andel === undefined ? null : <Tx str={15} svak>{maa[0].gjor}</Tx>}</View></Rad>
              </View>
    ) : f === 'bred' ? <Rad stil={{ flex: 1, gap: 10 }}>{maa.slice(0, p.b).map((x) => <Kort key={x.id} stil={{ flex: 1, justifyContent: 'center', gap: 6 }}><Rad stil={{ gap: 12 }}><Ikon navn={x.ikon} str={30} farge={OBS} /><Tx str={18} vekt="800" style={{ flex: 1 }}>{x.andel === undefined ? x.gjor : `${x.navn} ${pst(x)}`}</Tx></Rad>{x.andel === undefined ? null : <Tx str={15} svak>{x.gjor}</Tx>}</Kort>)}</Rad>
    : <><View style={maa.length * 72 > p.hoyde * 0.5 ? { flex: 1 } : { height: maa.length * 68 }}><Rader p={p} luft={6} rader={maa.map(maaRad)} /></View>{maa.length * 72 <= p.hoyde * 0.5 ? <View style={{ flex: 1, marginTop: 6 }}>{slitasje(p.b > 1 ? 5 : 2)}</View> : null}</>)
    : f === 'liten' && look === 'ringer' && slites.length ? ringer(slites.slice(0, Math.min(3, Math.floor(B / 128))), Math.min(80, H - 28))
    : f === 'liten' ? <AltIOrden p={p} under={nest} />
    : f === 'bred' ? <Rad stil={{ flex: 1, gap: 20 }}><View style={{ flex: 1, alignSelf: 'stretch' }}><AltIOrden p={p} under={nest} /></View><View style={{ flex: 1, alignSelf: 'stretch', justifyContent: 'center' }}>{look === 'ringer' ? ringer(slites.slice(0, 3), 64) : <Rader p={p} rader={slites.map(slitRad)} />}</View></Rad>
    : <><View style={{ height: 92 }}><AltIOrden p={{ ...p, h: 1 }} under={nest} /></View><View style={{ flex: 1 }}>{slitasje(p.b > 1 ? 5 : p.h > 2 ? 4 : 2)}</View></>;
  return <Ramme p={p} farge={maa.length ? '#7A5A12' : '#256B5A'} til={maa.length ? '#A87B1C' : '#2F8C70'} ikon="wrench.and.screwdriver.fill" tittel={!v || maa.length ? `${v ? navnet(v) : 'Hermann'} trenger stell` : `Stell av ${navnet(v)}`} antall={!p.stor && maa.length > 1 ? maa.length : undefined} g={g}>{inni}</Ramme>;
}

export const hermannstell: FlisType = {
  type: 'hermannstell', navn: 'Hermann trenger stell', ikon: 'wrench.and.screwdriver.fill', farge: '#256B5A', under: 'Vann, støvpose, børster og filter når noe må gjøres', kategori: 'Hjemme', b: 1, h: 1, populær: 60, kilder: ['hus'], Flis,
  valg: [
    TOM, { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'stolper', mulige: [{ v: 'stolper', navn: 'Stolper' }, { v: 'ringer', navn: 'Ringer' }] },
    { id: 'grense', navn: 'Si fra når det er igjen', slag: 'tall', min: 0, maks: 40, steg: 5, enhet: '%', standard: 10 }, { id: 'enhet', navn: 'Støvsuger', slag: 'fra', kilde: 'hus.stovsuger' }, ...FELLES,
  ],
};
