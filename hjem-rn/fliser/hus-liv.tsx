import { useState } from 'react';
import { Animated, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { FELLES, form, type HusEnhet, Ikon, Kn, Mangler, navnet, ogListe, plass, Rad, Ramme, svarer, SVARER_IKKE, Tx, useGjor, useHus, usePuls, utvalg, valgt } from './hus-felles';
import { type Rom, rommene, romnavn } from './hus-robot';
import { Romkart, useRomkart } from './hus-romkart';
import type { FlisProps, FlisType } from './typer';

// Hvilke rom det er liv i akkurat nå. Ingen historikk, ingen klokkeslett, og aldri hvem (Tor 28.12.2026).

const romTil = (e: HusEnhet) => romnavn(e.rom ?? navnet(e));
/** Myke ringer som brer seg der det er liv */
function Puls({ str, ikon }: { str: number; ikon?: string }) {
  const rolig = useRolig(), v = usePuls(!rolig, 1500);
  return (
    <View pointerEvents="none" style={{ position: 'absolute', left: '50%', top: '50%', width: str, height: str, marginLeft: -str / 2, marginTop: -str / 2, alignItems: 'center', justifyContent: 'center' }}>
      <Animated.View style={{ position: 'absolute', width: str, height: str, borderRadius: str / 2, backgroundColor: '#FFE08A', opacity: v.interpolate({ inputRange: [0, 1], outputRange: [0.3, 0.1] }), transform: [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [0.72, 1] }) }] }} />
      <View style={{ width: str * 0.58, height: str * 0.58, borderRadius: str, backgroundColor: ikon ? 'rgba(255,224,138,.5)' : 'rgba(255,224,138,.2)', alignItems: 'center', justifyContent: 'center' }}>{ikon ? <Ikon navn={ikon} str={str * 0.3} /> : null}</View>
    </View>
  );
}

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), { B, H } = plass(p, true), [flytt, settFlytt] = useState(false), look = valgt<string>(p, 'utseende', 'kart');
  const sensorer = utvalg(p, hus.alle.filter((e) => e.slag === 'bevegelse')), virker = sensorer.filter(svarer), liv = new Set(virker.filter((e) => e.tilstand === 'on').map((e) => romTil(e).toLowerCase())), maales = new Set(virker.map((e) => romTil(e).toLowerCase()));
  const alleRom: Rom[] = [...rommene(hus.alle.find((e) => e.slag === 'stovsuger')), ...sensorer.map((e) => ({ id: romTil(e), navn: romTil(e) }))].filter((r, i, l) => l.findIndex((x) => x.navn.toLowerCase() === r.navn.toLowerCase()) === i);
  const { kart, sett } = useRomkart(p, alleRom, g), i = alleRom.filter((r) => liv.has(r.navn.toLowerCase())).map((r) => r.navn);
  const tittel = !virker.length ? SVARER_IKKE : i.length ? (i.length === 1 ? i[0] : `Liv i ${i.length} rom`) : 'Stille i huset', under = !virker.length ? 'Bevegelsesmålerne er uten kontakt' : i.length === 1 ? 'Det er liv her nå' : i.length ? ogListe(i) : 'Ingen rom med bevegelse nå';
  const ramme = (inni: React.ReactNode, hoyre?: React.ReactNode) => <Ramme p={p} farge="#3A2F6B" til="#6A4C9C" ikon="dot.radiowaves.left.and.right" tittel="Liv i huset" g={g} hoyre={hoyre}>{inni}</Ramme>;
  if (!sensorer.length) return ramme(<Mangler p={p} hus={hus} ikon="dot.radiowaves.left.and.right" hva="Rommene det er liv i akkurat nå" finner="Fant ingen bevegelsesmålere i Home Assistant" />);
  const stil = (r: Rom) => { const n = r.navn.toLowerCase(), her = liv.has(n); return her ? { farge: 'rgba(255,224,138,.32)', kant: '#FFE08A', bak: <Puls str={Math.min(B, H) * 0.42} /> } : { farge: maales.has(n) ? 'rgba(255,255,255,.13)' : 'rgba(255,255,255,.05)' }; };
  const ord = <View style={{ gap: 2 }}><Tx str={p.stor ? 34 : 25} vekt="800">{tittel}</Tx>{f === 'liten' && i.length > 3 ? null : <Tx str={p.stor ? 19 : 16} svak>{under}</Tx>}</View>;
  if (f === 'liten' || (look === 'ord' && !p.stor)) return ramme(<View style={{ flex: 1, flexDirection: p.h > 1 ? 'column' : 'row', alignItems: 'center', justifyContent: 'center', gap: 16 }}><View style={{ width: Math.min(110, H), height: Math.min(110, H) }}>{i.length ? <Puls str={Math.min(110, H)} ikon="house.fill" /> : <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="moon.stars.fill" str={52} farge="rgba(255,255,255,.7)" /></View>}</View><View style={p.h > 1 ? { alignItems: 'center' } : { flex: 1 }}>{ord}</View></View>);
  if (f === 'bred') return ramme(<Rad stil={{ flex: 1, gap: 20 }}><View style={{ width: H, height: H, alignItems: 'center', justifyContent: 'center' }}>{i.length ? <Puls str={H} ikon="house.fill" /> : <Ikon navn="moon.stars.fill" str={56} farge="rgba(255,255,255,.7)" />}</View><View style={{ flex: 1 }}>{ord}</View>{alleRom.length < 7 ? <Romkart rom={alleRom} kart={kart} sett={sett} B={B * 0.5} H={H} stil={stil} /> : null}</Rad>);
  if (!p.stor) return ramme(<><Romkart rom={alleRom} kart={kart} sett={sett} B={B} H={H - 58} stil={stil} />{ord}</>);
  return ramme(<><Romkart rom={alleRom} kart={kart} sett={sett} B={B} H={H - 92} stil={stil} flytt={flytt} />{flytt ? <Tx str={18} vekt="600" svak>Dra rommene dit de ligger i huset. Dra i hjørnet for å endre størrelsen.</Tx> : <Rad stil={{ gap: 24 }}><View style={{ flex: 1 }}>{ord}</View><Tx str={16} svak style={{ maxWidth: 380 }}>Viser bare bevegelse nå. Ingenting lagres, og flisa vet ikke hvem det er.</Tx></Rad>}</>,
    <Kn ikon={flytt ? 'checkmark' : 'hand.draw.fill'} paa={flytt} tekst={flytt ? 'Ferdig' : 'Flytt rommene'} trykk={() => settFlytt(!flytt)} />);
}

export const liv: FlisType = {
  type: 'livihuset', navn: 'Liv i huset', ikon: 'dot.radiowaves.left.and.right', farge: '#3A2F6B', under: 'Rommene det er bevegelse i akkurat nå', kategori: 'Hjemme', b: 1, h: 2, populær: 45, kilder: ['hus', 'lager.romkart'], Flis,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'kart', mulige: [{ v: 'kart', navn: 'Kart' }, { v: 'ord', navn: 'Bare ord' }] }, { id: 'enheter', navn: 'Målere som er med', slag: 'fra', kilde: 'hus.bevegelse', flere: true }, ...FELLES],
};
