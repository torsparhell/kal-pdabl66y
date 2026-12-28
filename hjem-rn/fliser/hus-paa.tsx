import { View } from 'react-native';
import Svg, { Path, Rect } from 'react-native-svg';
import { alltidPaa, antall, attr, BryterRad, erPlantelys, erTv, FELLES, form, GOD, type Gjor, type HusEnhet, Ikon, Kn, Kolonne, Kolonner, Mangler, navnet, ogListe, paaNa, plass, Rad, radhoyde, Rader, Ramme, svarer, SVARER_IKKE, Tx, useGjor, useHus, valgt, valgtIder } from './hus-felles';
import type { FlisProps, FlisType } from './typer';

// Hva står på: lys, uttak og skjermer. «Slå av alt» tar bare lys, og de uttakene han selv har sagt at den kan ta (Tor 28.12.2026).
// Et uttak han ikke har valgt, vises, men kan ikke slås av herfra: det kan være ruteren, fryseren eller laderen.

const lysNa = (e: HusEnhet) => ({ id: e.id, paa: paaNa(e), ...(paaNa(e) && attr(e, 'brightness') !== undefined ? { styrke: Math.max(1, Math.round(attr(e, 'brightness')! / 2.55)) } : {}), ...(attr(e, 'color_temp_kelvin') !== undefined ? { kelvin: attr(e, 'color_temp_kelvin') } : Array.isArray(e.attr.rgb_color) ? { farge: e.attr.rgb_color } : {}) });
/** Slår av eller på lys og uttak samlet. Angre setter lysene tilbake slik de sto, også styrken. */
export async function settPaa(g: Gjor, l: HusEnhet[], paa: boolean, tekst: string | null) {
  const lys = l.filter((e) => e.slag === 'lys'), uttak = l.filter((e) => e.slag === 'uttak'), sto = lys.map(lysNa), til = paa ? 'on' : 'off', fra = paa ? 'off' : 'on';
  const angre = () => { if (lys.length) g.kjor(null, 'hus.flereLys', { lys: sto }, { ser: lys.map((e) => ({ e, tilstand: fra })) }); if (uttak.length) g.kjor(null, 'hus.uttak', { uttak: uttak.map((e) => ({ id: e.id, paa: !paa })) }, { ser: uttak.map((e) => ({ e, tilstand: fra })) }); };
  const a = lys.length ? await g.kjor(uttak.length ? null : tekst, 'hus.flereLys', { lys: lys.map((e) => ({ id: e.id, paa })) }, { ser: lys.map((e) => ({ e, tilstand: til })), angre }) : { ok: true };
  if (a.ok && uttak.length) await g.kjor(tekst, 'hus.uttak', { uttak: uttak.map((e) => ({ id: e.id, paa })) }, { ser: uttak.map((e) => ({ e, tilstand: til })), angre });
}

/** Huset om kvelden. Ett vindu lyser for hvert lys som er på. */
function Hus({ str, lys }: { str: number; lys: number }) {
  const v = [[32, 60], [54, 60], [76, 60], [32, 84], [76, 84], [54, 38]];
  return (
    <Svg width={str} height={str} viewBox="0 0 110 110">
      <Path d="M8 54L55 12l47 42" stroke="#fff" strokeOpacity={0.9} strokeWidth={7} strokeLinecap="round" strokeLinejoin="round" fill="none" />
      <Path d="M20 52v48h70V52L55 21z" fill="rgba(255,255,255,.2)" /><Rect x={50} y={80} width={14} height={20} rx={3} fill="rgba(255,255,255,.45)" />
      {v.map(([x, y], i) => <Rect key={i} x={x} y={y} width={13} height={13} rx={3} fill={i < lys ? '#FFD75E' : 'rgba(0,0,0,.28)'} />)}
    </Svg>
  );
}
const ikonet = (e: HusEnhet) => (e.slag === 'lys' ? 'lightbulb.fill' : erTv(e) ? 'tv.fill' : e.slag === 'musikk' ? 'hifispeaker.fill' : 'powerplug.fill');

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), { H } = plass(p), look = valgt<string>(p, 'utseende', 'huset');
  const alle = hus.alle.filter((e) => ['lys', 'uttak', 'tv', 'musikk'].includes(e.slag)), virker = alle.filter(svarer), paa = virker.filter(paaNa), kanAv = valgtIder(p, 'uttakAv').filter((id) => { const e = hus.alle.find((x) => x.id === id); return !e || !alltidPaa(e); });
  const lys = paa.filter((e) => e.slag === 'lys'), slukkes = lys.filter((e) => !erPlantelys(e) || kanAv.includes(e.id)), uttak = paa.filter((e) => e.slag === 'uttak'), av = [...slukkes, ...uttak.filter((e) => kanAv.includes(e.id))], annet = paa.filter((e) => e.slag !== 'lys' && e.slag !== 'uttak');
  const skjermer = annet.filter(erTv).length, lyd = annet.length - skjermer;
  const deler = [lys.length ? antall(lys.length, 'lys', 'lys') : '', uttak.length ? antall(uttak.length, 'uttak', 'uttak') : '', skjermer ? antall(skjermer, 'skjerm', 'skjermer') : '', lyd ? antall(lyd, 'høyttaler', 'høyttalere') : ''].filter(Boolean), nU = av.length - slukkes.length;
  const knapp = av.length ? <Kn sterk ikon={nU ? 'power' : 'lightbulb.slash'} tekst={!nU ? 'Slå av lysene' : `Slå av ${slukkes.length ? 'lys og ' : ''}${nU} uttak`} trykk={() => settPaa(g, av, false, nU ? `${av.length} er slått av${paa.length > av.length ? `, ${paa.length - av.length} står på` : ''}` : `${antall(av.length, 'lys', 'lys')} er slått av`)} /> : null;
  const rad = (e: HusEnhet, hoy = 44) => {
    const kan = e.slag === 'lys' || (e.slag === 'uttak' && kanAv.includes(e.id));
    return { id: e.id, rad: kan ? <BryterRad hoy={hoy} ikon={ikonet(e)} navn={navnet(e)} paa={paaNa(e)} trykk={() => settPaa(g, [e], !paaNa(e), `${navnet(e)} er ${paaNa(e) ? 'av' : 'på'}`)} /> : <Rad stil={{ minHeight: hoy, gap: 10 }}><Ikon navn={ikonet(e)} str={22} /><Tx str={hoy > 60 ? 22 : 18} vekt="600" style={{ flex: 1 }}>{navnet(e)}</Tx><Tx str={16} svak>{alltidPaa(e) ? 'Står alltid på' : 'På'}</Tx></Rad> };
  };
  const tittel = paa.length ? `${paa.length} på` : 'Alt er av', under = paa.length ? ogListe(deler) : 'Lys og uttak er slått av';
  const ord = (str: number, midt?: boolean) => <View style={midt ? { alignItems: 'center' } : undefined}><Tx str={str} vekt="800" style={paa.length ? undefined : { color: GOD }}>{tittel}</Tx><Tx str={p.stor ? 19 : 16} vekt="600" svak midt={midt}>{under}</Tx></View>;
  const nLys = alle.filter((e) => e.slag === 'lys').length, hL = radhoyde(H - 34, nLys, 44, 92), hU = radhoyde(H - 64, alle.filter((e) => e.slag === 'uttak').length + annet.length, 48, 92);
  const inni = !alle.length ? <Mangler p={p} hus={hus} ikon="powerplug.fill" hva="Lys og uttak som står på" finner="Fant ingen lys eller uttak i Home Assistant" /> : !virker.length ? <Mangler p={p} hus={hus} ikon="powerplug.fill" hva={SVARER_IKKE} finner="Lys og uttak er uten kontakt" />
    : p.stor ? (
      <Kolonner>
        <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 16 }}><Hus str={330} lys={lys.length} />{ord(56, true)}{knapp}</View>
        <Kolonne tittel="Lys">{alle.filter((e) => e.slag === 'lys').sort((a, b) => Number(paaNa(b)) - Number(paaNa(a))).map((e) => <View key={e.id}>{svarer(e) ? rad(e, hL).rad : <BryterRad hoy={hL} borte ikon="lightbulb" navn={navnet(e)} under={SVARER_IKKE} paa={false} trykk={() => {}} />}</View>)}</Kolonne>
        <Kolonne tittel="Uttak og skjermer">
          <Tx str={15} svak>Velg uttakene som skal slås av sammen med lysene.</Tx>
          {alle.filter((e) => e.slag === 'uttak').map((e) => { const med = kanAv.includes(e.id), fast = alltidPaa(e); return <Rad key={e.id} stil={{ minHeight: hU, gap: 10 }}><Ikon navn="powerplug.fill" str={22} farge={paaNa(e) ? '#fff' : 'rgba(255,255,255,.5)'} /><View style={{ flex: 1 }}><Tx str={hU > 60 ? 21 : 18} vekt="600">{navnet(e)}</Tx><Tx str={15} svak>{!svarer(e) ? SVARER_IKKE : fast && paaNa(e) ? 'Står alltid på' : paaNa(e) ? 'På' : 'Av'}</Tx></View>{med && svarer(e) ? <Kn ikon="power" navn={`Slå ${navnet(e)} ${paaNa(e) ? 'av' : 'på'}`} trykk={() => settPaa(g, [e], !paaNa(e), `${navnet(e)} er ${paaNa(e) ? 'av' : 'på'}`)} /> : null}{fast ? null : <Kn paa={med} ikon={med ? 'checkmark' : 'plus'} tekst={med ? 'Er med' : 'Ta med'} navn={`${navnet(e)} sammen med lysene`} trykk={() => p.settValg({ uttakAv: med ? kanAv.filter((x) => x !== e.id) : [...kanAv, e.id] })} />}</Rad>; })}
          {annet.map((e) => <View key={e.id}>{rad(e, hU).rad}</View>)}
        </Kolonne>
      </Kolonner>
    )
    : f === 'liten' && look === 'liste' && paa.length ? <Rader p={p} luft={0} rader={paa.map((e) => rad(e))} />
    : f === 'liten' ? <Rad stil={{ flex: 1, gap: 14 }}><Hus str={Math.min(108, H)} lys={lys.length} /><View style={{ flex: 1, gap: 6 }}>{ord(30)}<Rad>{knapp}</Rad></View></Rad>
    : f === 'bred' ? <Rad stil={{ flex: 1, gap: 18 }}><Hus str={Math.min(120, H)} lys={lys.length} /><View style={{ flex: 1, gap: 6 }}>{ord(34)}<Rad>{knapp}</Rad></View>{paa.length ? <View style={{ flex: 1.1, alignSelf: 'stretch' }}><Rader p={p} luft={0} rader={paa.map((e) => rad(e))} /></View> : null}</Rad>
    : f === 'hoy' ? (look === 'liste' && paa.length ? <><Rad><View style={{ flex: 1 }}>{ord(30)}</View></Rad><Rader p={p} luft={0} rader={paa.map((e) => rad(e))} />{knapp}</> : <View style={{ flex: 1, alignItems: 'center', justifyContent: 'space-between' }}><Hus str={Math.min(200, H - 130)} lys={lys.length} /><View style={{ alignItems: 'center' }}><Tx str={36} vekt="800" style={paa.length ? undefined : { color: GOD }}>{tittel}</Tx><Tx str={16} vekt="600" svak midt>{under}</Tx></View>{knapp}{p.h > 2 && paa.length ? <View style={{ height: 130, alignSelf: 'stretch' }}><Rader p={p} luft={0} rader={paa.map((e) => rad(e))} /></View> : null}</View>)
    : <Rad stil={{ flex: 1, gap: 24 }}><View style={{ flex: 1, alignItems: 'center', gap: 10 }}><Hus str={Math.min(170, H - 110)} lys={lys.length} />{ord(32, true)}{knapp}</View>{paa.length ? <View style={{ flex: 1.1, alignSelf: 'stretch' }}><Rader p={p} luft={0} rader={paa.map((e) => rad(e))} /></View> : null}</Rad>;
  return <Ramme p={p} farge="#1E2F55" til="#4A4A8C" ikon="powerplug.fill" tittel="Hva står på" antall={f === 'liten' && look === 'liste' ? paa.length : undefined} g={g}>{inni}</Ramme>;
}

export const paa: FlisType = {
  type: 'husetpaa', navn: 'Hva står på', ikon: 'powerplug.fill', farge: '#1E2F55', under: 'Lys og uttak som er på, og slå av lysene', kategori: 'Hjemme', b: 1, h: 1, populær: 78, kilder: ['hus'], Flis,
  valg: [{ id: 'uttakAv', navn: 'Uttak som slås av sammen med lysene', slag: 'fra', kilde: 'hus.uttak', flere: true }, { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'huset', mulige: [{ v: 'huset', navn: 'Huset' }, { v: 'liste', navn: 'Liste' }] }, ...FELLES],
};
