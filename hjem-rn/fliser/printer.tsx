import { Image } from 'expo-image';
import { View } from 'react-native';
import Svg, { Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { Felt, form, Ikon, isoDag, klokka, Kn, KobleTil, Kolonne, Kolonner, Kort, lengde, naar, nyId, Rad, Ramme, Ring, statusTekst, Tx, useGjor, useLager, uten, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// 3D-printeren: ring med prosent og når den er ferdig. Pause kan angres; stopp er med vilje ikke her.
export type Utskrift = { navn: string; tilstand: 'skriver' | 'pause' | 'ferdig' | 'ledig'; prosent?: number; ferdig?: number; lag?: number; lagAv?: number; dyse?: number; plate?: number; filament?: { navn: string; farge: string; igjen?: number }[]; bilde?: string; kan?: string[] };

/** Lagene bygges opp etter hvor langt den er kommet */
function Lag({ andel, str }: { andel: number; str: number }) {
  const n = 12, ferdig = Math.round(andel * n);
  return (
    <Svg width={str} height={str} viewBox="0 0 100 100">
      {Array.from({ length: n }, (_, i) => { const b = 56 - Math.abs(i - 4) * 3; return <Rect key={i} x={50 - b / 2} y={84 - i * 5.6} width={b} height={4.6} rx={2.3} fill={i < ferdig ? '#FFC36B' : 'rgba(255,255,255,.16)'} />; })}
      <Rect x={12} y={90} width={76} height={5} rx={2.5} fill="#fff" opacity={0.85} />
      <Path d={`M46 ${76 - ferdig * 5.6} h8 l-4 7z`} fill="#fff" />
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('printer'), u = k.data as Utskrift | undefined, l = useLager<{ ko: { id: string; tekst: string }[]; hentet?: string }>('printer', { ko: [] }, g);
  const andel = (u?.prosent ?? 0) / 100, igang = u?.tilstand === 'skriver' || u?.tilstand === 'pause', hentet = u?.tilstand === 'ferdig' && l.v.hentet === `${u.navn}${u.ferdig ?? ''}`;
  const hode = !u ? '' : u.tilstand === 'ferdig' && !hentet ? 'Klar til henting' : igang ? (u.tilstand === 'pause' ? 'Satt på pause' : u.ferdig ? `Ferdig ${isoDag(u.ferdig) === isoDag(na) ? '' : `${naar(isoDag(u.ferdig), na)} `}${klokka(u.ferdig)}` : 'Skriver ut') : 'Ledig';
  const neste = l.v.ko[0];
  const pause = igang && u?.kan?.includes('pause') ? <Kn ikon={u.tilstand === 'pause' ? 'play.fill' : 'pause.fill'} tekst={u.tilstand === 'pause' ? 'Fortsett' : 'Pause'} trykk={() => g.kjor(u.tilstand === 'pause' ? 'Skriver videre' : 'Satt på pause', u.tilstand === 'pause' ? 'printer.fortsett' : 'printer.pause', {})} /> : null;
  const tomt = u?.tilstand === 'ferdig' && !hentet ? <Kn sterk ikon="checkmark" tekst="Tømt plata" trykk={() => l.gjor('Plata er tom', (x) => ({ ...x, hentet: `${u.navn}${u.ferdig ?? ''}` }))} /> : null;
  const ring = (str: number) => <Ring andel={igang ? andel : u?.tilstand === 'ferdig' ? 1 : 0} str={str} tykk={Math.max(9, str * 0.07)} farge="#FFC36B"><Tx str={str * 0.26} vekt="800">{igang ? `${Math.round(u?.prosent ?? 0)} %` : ''}</Tx>{igang ? null : <Ikon navn={u?.tilstand === 'ferdig' ? 'checkmark' : 'cube.fill'} str={str * 0.36} />}</Ring>;
  const koliste = l.v.ko.map((x, i) => <Rad key={x.id} stil={{ minHeight: 44 }}><Tx str={19} vekt={i ? '500' : '700'} style={{ flex: 1 }}>{x.tekst}</Tx><Kn ikon="checkmark" navn={`${x.tekst} er ferdig`} trykk={() => l.gjor(`${x.tekst} er tatt av køen`, (v) => ({ ...v, ko: uten(v.ko, x.id) }))} /></Rad>);
  const kofelt = <Felt hint="Neste utskrift" ferdig={(t) => l.gjor(`${t} står i kø`, (x) => ({ ...x, ko: [...x.ko, { id: nyId(), tekst: t }] }))} />;
  return (
    <Ramme p={p} farge="#33415C" til="#4E6087" ikon="cube.fill" tittel="3D-printeren" g={g}>
      {!u && f !== 'stor' ? <><KobleTil p={p} ikon="cube.fill" hva={neste ? `Neste: ${neste.tekst}` : 'Prosent og når den er ferdig'} hvordan={statusTekst(k, p.h > 1 ? 'Koble printeren til Home Assistant. Køen kan du føre her nå.' : 'Koble printeren til Home Assistant.')} />{p.h > 1 ? kofelt : null}</>
        : f === 'liten' ? <Rad stil={{ flex: 1, gap: 14 }}>{ring(p.visTittel ? 98 : 116)}<View style={{ flex: 1, gap: 4 }}><Tx str={20} vekt="800">{hode}</Tx><Tx str={15}>{igang ? u!.navn : neste ? `Neste: ${neste.tekst}` : ''}</Tx>{tomt}</View></Rad>
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 18 }}>{ring(110)}<View style={{ flex: 1 }}><Tx str={25} vekt="800">{hode}</Tx><Tx str={17}>{igang ? u!.navn : ''}</Tx>{neste ? <Tx str={16} svak>{`Neste: ${neste.tekst}`}</Tx> : null}</View>{pause}{tomt}</Rad>
        : f === 'stor' ? (
          <Kolonner>
            <Kolonne del={1.4} fast>
              {u ? <>
                <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{u.bilde ? <Image source={u.bilde} style={{ width: '100%', height: '100%', borderRadius: 24 }} contentFit="cover" accessibilityLabel="Bilde fra printeren" /> : <Lag andel={igang ? andel : u.tilstand === 'ferdig' ? 1 : 0} str={380} />}</View>
                <Tx str={36} vekt="800">{hode}</Tx><Tx str={20}>{[u.navn, u.ferdig && igang && u.ferdig > na ? `${lengde(u.ferdig - na)} igjen` : '', u.lag && u.lagAv ? `lag ${u.lag} av ${u.lagAv}` : ''].filter(Boolean).join(' · ')}</Tx>
                <Rad>{pause}{tomt}</Rad>
              </> : <KobleTil p={p} ikon="cube.fill" hva="Prosent, bilde og når den er ferdig" hvordan={statusTekst(k, 'Koble printeren til Home Assistant. Køen til høyre kan du føre nå.')} />}
            </Kolonne>
            <Kolonne tittel="I kø">{koliste}{kofelt}
              {u?.dyse != null || u?.plate != null ? <Kort><Tx str={18}>{[u.dyse != null ? `Dyse ${Math.round(u.dyse)}°` : '', u.plate != null ? `plate ${Math.round(u.plate)}°` : ''].filter(Boolean).join(', ')}</Tx></Kort> : null}
              {u?.filament?.map((x) => <Rad key={x.navn} stil={{ minHeight: 40 }}><View style={{ width: 26, height: 26, borderRadius: 13, backgroundColor: x.farge, borderWidth: 2, borderColor: '#fff' }} /><Tx str={18} style={{ flex: 1 }}>{x.navn}</Tx>{x.igjen != null ? <Tx str={18} vekt="700">{`${Math.round(x.igjen)} %`}</Tx> : null}</Rad>)}
            </Kolonne>
          </Kolonner>
        ) : (
          <><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{valgt(p, 'utseende', 'ring') === 'lag' ? <Lag andel={igang ? andel : u?.tilstand === 'ferdig' ? 1 : 0} str={Math.min(p.bredde - 60, p.hoyde - 190)} /> : ring(Math.min(p.bredde - 90, p.hoyde - 190))}</View><Tx str={24} vekt="800">{hode}</Tx><Tx str={17}>{igang ? u!.navn : ''}</Tx>{neste ? <Tx str={16} svak>{`Neste: ${neste.tekst}`}</Tx> : null}{pause || tomt ? <Rad>{pause}{tomt}</Rad> : null}</>
        )}
    </Ramme>
  );
}

export const printer: FlisType = {
  type: 'printer', navn: '3D-printeren', ikon: 'cube.fill', farge: '#33415C', under: 'Prosent, ferdig-tid og kø', kategori: 'Prosjekter', b: 1, h: 1, populær: 58, kilder: ['printer', 'lager.printer'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'ring', mulige: [{ v: 'ring', navn: 'Ring' }, { v: 'lag', navn: 'Lag for lag' }] }], Flis,
};
