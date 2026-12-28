import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { FELLES, form, Ikon, Kn, Mangler, navnet, OBS, ogListe, plass, Rad, Ramme, svarer, SVARER_IKKE, Tx, useGjor, useHus, valgt, velg } from './hus-felles';
import { Batteri, StovKnapper, underlinje } from './hus-hermann';
import { type Rom, Robot, romKall, rommene, stov } from './hus-robot';
import { Romkart, useRomkart } from './hus-romkart';
import type { FlisProps, FlisType } from './typer';

// Trykk på et rom, så støvsuges det. I den store flisa kan han velge flere, og flytte rommene så kartet ligner huset.

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), na = useNa(60000), v = velg(p, hus.alle.filter((e) => e.slag === 'stovsuger')), rom = rommene(v), { B, H } = plass(p, true);
  const { kart, sett } = useRomkart(p, rom, g), [flytt, settFlytt] = useState(false), [flere, settFlere] = useState<string[] | null>(null), [bestilt, settBestilt] = useState<string[]>([]);
  const t = v ? stov(hus.alle, v) : undefined, gaar = t?.slag === 'gaar', look = valgt<string>(p, 'utseende', 'kart'), kan = svarer(v);
  const kjor = (l: Rom[]) => {
    if (!v || !l.length) return;
    settBestilt(l.map((r) => r.id)); settFlere(null);
    g.kjor(`${navnet(v)} tar ${ogListe(l.map((r) => r.navn.toLowerCase()))}`, 'hus.stovsuger', romKall(v, l), { ser: [{ e: v, tilstand: 'cleaning' }], angre: () => { settBestilt([]); g.kjor(null, 'hus.stovsuger', { id: v.id, hva: 'hjem' }, { ser: [{ e: v, tilstand: 'returning' }] }); } });
  };
  const trykk = (r: Rom) => (flere ? settFlere(flere.includes(r.id) ? flere.filter((x) => x !== r.id) : [...flere, r.id]) : kan ? kjor([r]) : g.vis({ tekst: `${navnet(v!)} svarer ikke nå` }));
  const stil = (r: Rom) => {
    const her = gaar && t?.rom?.toLowerCase() === r.navn.toLowerCase(), venter = gaar && !her && bestilt.includes(r.id), valgtRom = flere?.includes(r.id);
    return her ? { farge: '#fff', blekk: '#1F4C8F', ikon: 'fan.fill', under: 'Her nå', kant: '#fff' } : valgtRom ? { farge: '#FFE3A6', blekk: '#3A2C00', ikon: 'checkmark', kant: '#fff' } : venter ? { farge: 'rgba(255,255,255,.34)', ikon: 'clock.fill', under: 'På lista' } : { farge: 'rgba(255,255,255,.15)' };
  };
  const ramme = (inni: React.ReactNode, hoyre?: React.ReactNode) => <Ramme p={p} farge="#1F4C8F" til="#3B77C9" ikon="map.fill" tittel="Støvsug et rom" antall={p.stor ? undefined : rom.length} g={g} hoyre={hoyre}>{inni}</Ramme>;
  if (!v || !rom.length) return ramme(<Mangler p={p} hus={hus} ikon="map.fill" hva={v && !kan ? SVARER_IKKE : 'Trykk på et rom, så blir det støvsuget'} finner={v ? 'Rommene kommer når støvsugeren har laget kart' : 'Fant ingen støvsuger i Home Assistant'} />);
  if (f === 'liten' || f === 'bred' || look === 'knapper') {
    // For lite plass til kart: rommene som knapper, bare hele
    const smal = p.b === 1 && !p.stor, kol = p.stor ? 3 : p.b > 1 ? (p.b > 2 ? 5 : 4) : rom.length > 4 && rom.every((r) => r.navn.length <= 10) ? 3 : 2, ark = Math.ceil(rom.length / kol), min = smal ? 48 : 52;
    const rk = Math.min(ark, Math.max(1, Math.floor((H + 8) / (min + 8)))), h = Math.min(p.stor ? 200 : 96, (H + 8) / rk - 8), vist = rom.slice(0, kol * rk);
    return ramme(<View style={{ gap: 8, flex: 1, justifyContent: 'center' }}>{Array.from({ length: rk }, (_, i) => (
      <View key={i} style={{ flexDirection: 'row', gap: 8, height: h }}>
        {vist.slice(i * kol, i * kol + kol).map((r) => { const s = stil(r); return <Pressable key={r.id} onPress={() => trykk(r)} accessibilityRole="button" accessibilityLabel={r.navn} style={({ pressed }) => ({ flex: 1, borderRadius: 18, borderCurve: 'continuous', backgroundColor: s.farge, alignItems: 'center', justifyContent: 'center', gap: 2, opacity: pressed ? 0.6 : 1 })}>{s.ikon && h > 62 ? <Ikon navn={s.ikon} str={p.stor ? 30 : 18} farge={s.blekk ?? '#fff'} /> : null}<Tx str={p.stor ? 26 : kol === 3 ? 15 : 17} vekt="700" midt style={{ color: s.blekk ?? '#fff' }}>{r.navn}</Tx></Pressable>; })}
      </View>
    ))}</View>);
  }
  const under = <Rad stil={{ gap: 10, minHeight: 46 }}><Robot str={44} stemning={t!.stemning} gaar={gaar} /><View style={{ flex: 1 }}><Tx str={p.b === 1 && !p.stor ? 16 : 18} vekt="800" style={t!.raad ? { color: OBS } : undefined}>{p.b === 1 && !p.stor ? t!.ord.split(' og ')[0] : t!.ord}</Tx><Tx str={15} svak>{underlinje(t!, na)}</Tx></View>{p.b > 1 || !gaar ? <Batteri t={t!} /> : null}{gaar || t!.slag === 'pause' ? <StovKnapper v={v} t={t!} g={g} smaa={p.b === 1 && !p.stor} /> : null}</Rad>;
  if (!p.stor) return ramme(<><Romkart rom={rom} kart={kart} sett={sett} B={B} H={H - 54} stil={stil} trykk={trykk} />{under}</>);
  return ramme(
    <>
      <Romkart rom={rom} kart={kart} sett={sett} B={B} H={H - 74} stil={stil} trykk={trykk} flytt={flytt} />
      {flytt ? <Tx str={18} vekt="600" svak style={{ minHeight: 46 }}>Dra rommene dit de ligger i huset. Dra i hjørnet for å endre størrelsen.</Tx>
        : flere ? <Rad stil={{ minHeight: 46 }}><Tx str={18} vekt="600" style={{ flex: 1 }}>{flere.length ? ogListe(rom.filter((r) => flere.includes(r.id)).map((r) => r.navn)) : 'Trykk på rommene han skal ta'}</Tx><Kn sterk ikon="play.fill" tekst={flere.length === 1 ? 'Støvsug 1 rom' : `Støvsug ${flere.length} rom`} av={!flere.length} trykk={() => kjor(flere.map((id) => rom.find((r) => r.id === id)!).filter(Boolean))} /></Rad> : under}
    </>,
    <Rad>{flytt ? null : <Kn ikon="checklist" tekst={flere ? 'Avbryt' : 'Velg flere'} trykk={() => settFlere(flere ? null : [])} />}{flere ? null : <Kn ikon={flytt ? 'checkmark' : 'hand.draw.fill'} paa={flytt} tekst={flytt ? 'Ferdig' : 'Flytt rommene'} trykk={() => settFlytt(!flytt)} />}</Rad>,
  );
}

export const romstov: FlisType = {
  type: 'romstov', navn: 'Støvsug et rom', ikon: 'map.fill', farge: '#1F4C8F', under: 'Trykk på rommet i kartet, så går Hermann dit', kategori: 'Hjemme', b: 1, h: 2, populær: 72, kilder: ['hus', 'lager.romkart'], Flis,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'kart', mulige: [{ v: 'kart', navn: 'Kart' }, { v: 'knapper', navn: 'Knapper' }] }, { id: 'enhet', navn: 'Støvsuger', slag: 'fra', kilde: 'hus.stovsuger' }, ...FELLES],
};
