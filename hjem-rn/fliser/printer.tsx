import { GlidUt, useSenere } from '../kryss';
import { Image } from 'expo-image';
import { View } from 'react-native';
import Svg, { Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { Delt, Felt, form, Ikon, isoDag, klokka, Kn, KobleTil, Kolonne, Kolonner, Kort, lengde, naar, nyId, Rad, Ramme, Ring, statusTekst, Tx, useGjor, useLager, uten, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// 3D-printeren (Bambu Lab, fra Home Assistant). Bare følge med: ingen start, stopp eller pause, det krever en modus som ødelegger Bambu-appen.
export type Utskrift = { navn: string; tilstand: 'skriver' | 'pause' | 'ferdig' | 'ledig'; prosent?: number; ferdig?: number; lag?: number; lagAv?: number; dyse?: number; plate?: number; filament?: { spor: number; navn: string; farge: string; igjen?: number; iBruk?: boolean }[]; bilde?: string };

/** Lyse og mørke filamenter må synes på flisa: lag har alltid en tynn kant */
function Lag({ andel, str, farge }: { andel: number; str: number; farge: string }) {
  const n = 12, ferdig = Math.max(andel > 0 ? 1 : 0, Math.round(andel * n));
  return (
    <Svg width={str} height={str} viewBox="0 0 100 100">
      {Array.from({ length: n }, (_, i) => { const b = 58 - Math.abs(i - 4) * 3; return <Rect key={i} x={50 - b / 2} y={83 - i * 5.8} width={b} height={5} rx={2.5} fill={i < ferdig ? farge : 'rgba(255,255,255,.1)'} stroke="rgba(255,255,255,.45)" strokeWidth={0.6} />; })}
      <Rect x={12} y={90} width={76} height={5} rx={2.5} fill="#fff" opacity={0.85} />
      {andel > 0 && andel < 1 ? <Path d={`M45 ${75 - ferdig * 5.8} h10 v4 l-5 7 l-5 -7z`} fill="#fff" /> : null}
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('printer'), u = k.data as Utskrift | undefined, l = useLager<{ ko: { id: string; tekst: string }[]; hentet?: string }>('printer', { ko: [] }, g), senere = useSenere();
  const nokkel = u ? `${u.navn}${u.ferdig ? isoDag(u.ferdig) : ''}` : '', igang = u?.tilstand === 'skriver' || u?.tilstand === 'pause', venter = u?.tilstand === 'ferdig' && l.v.hentet !== nokkel, andel = igang ? (u.prosent ?? 0) / 100 : venter ? 1 : 0;
  const farge = u?.filament?.find((x) => x.iBruk)?.farge.slice(0, 7) ?? '#FFC36B', neste = l.v.ko[0];
  const hode = venter ? 'Ferdig, hentes' : igang ? (u.tilstand === 'pause' ? 'Satt på pause' : u.ferdig ? `Ferdig ${isoDag(u.ferdig) === isoDag(na) ? '' : `${naar(isoDag(u.ferdig), na)} `}${klokka(u.ferdig)}` : 'Skriver ut') : 'Ledig';
  const under = igang || venter ? u!.navn : neste ? `Neste: ${neste.tekst}` : 'Klar for noe nytt', hentet = venter ? <Kn gjort sterk ikon="checkmark" tekst="Hentet" trykk={() => l.gjor('Plata er tom', (x) => ({ ...x, hentet: nokkel }))} /> : null;
  const figur = (str: number, slag = valgt(p, 'utseende', 'lag')) => (slag === 'lag' ? <Lag andel={andel} str={str} farge={farge} /> : <Ring andel={andel} str={str} tykk={Math.max(9, str * 0.08)} farge={farge}>{igang ? <Tx str={str * 0.25} vekt="800">{`${Math.round(u?.prosent ?? 0)} %`}</Tx> : <Ikon navn={venter ? 'checkmark' : 'cube.fill'} str={str * 0.36} />}</Ring>);
  const prosent = igang && u.prosent != null && (p.stor || valgt(p, 'utseende', 'lag') === 'lag') ? `${Math.round(u.prosent)} %` : '';
  const spoler = (str: number) => <Rad stil={{ gap: str * 0.3 }}>{u?.filament?.map((x) => <View key={x.spor} accessibilityLabel={`Spor ${x.spor}: ${x.navn}`} style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: x.farge.slice(0, 7), borderWidth: x.iBruk ? 4 : 2, borderColor: x.iBruk ? '#fff' : 'rgba(255,255,255,.5)' }} />)}</Rad>;
  const kofelt = <Felt hint="Neste utskrift" ferdig={(t) => l.gjor(`${t} står i kø`, (x) => ({ ...x, ko: [...x.ko, { id: nyId(), tekst: t }] }))} />;
  return (
    <Ramme p={p} farge="#33415C" til="#4A5B80" ikon="cube.fill" tittel="3D-printeren" g={g}>
      {!u && f !== 'stor' ? <><KobleTil p={p} ikon="cube.fill" hva={neste ? `Neste: ${neste.tekst}` : 'Lag for lag, og når den er ferdig'} hvordan={statusTekst(k, 'Printeren kommer fra Home Assistant.')} />{p.h > 1 ? kofelt : null}</>
        : f === 'liten' ? <Rad stil={{ flex: 1, gap: 12 }}>{figur(p.visTittel ? 100 : 124)}<View style={{ flex: 1, gap: 3 }}>{prosent ? <Tx str={30} vekt="800">{prosent}</Tx> : null}<Tx str={prosent ? 17 : 21} vekt="700">{hode}</Tx>{hentet ?? <Tx str={15} svak>{under}</Tx>}</View></Rad>
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 18 }}>{figur(118)}{prosent ? <Tx str={50} vekt="800">{prosent}</Tx> : null}<View style={{ flex: 1, gap: 4 }}><Tx str={23} vekt="800">{hode}</Tx><Tx str={17}>{under}</Tx>{spoler(24)}</View>{hentet}</Rad>
        : f === 'stor' ? (
          <Kolonner>
            <Kolonne del={1.4} fast>
              {u ? <>
                <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{u.bilde ? <Image source={u.bilde} style={{ width: '100%', height: '100%', borderRadius: 24 }} contentFit="cover" accessibilityLabel="Bilde fra printeren" /> : figur(370, 'lag')}</View>
                <Rad stil={{ gap: 20 }}>{prosent ? <Tx str={70} vekt="800">{prosent}</Tx> : null}<View style={{ flex: 1 }}><Tx str={30} vekt="800">{hode}</Tx><Tx str={20}>{[under, igang && u.ferdig && u.ferdig > na ? `${lengde(u.ferdig - na)} igjen` : '', igang && u.lag && u.lagAv ? `lag ${u.lag} av ${u.lagAv}` : ''].filter(Boolean).join(' · ')}</Tx></View>{hentet}</Rad>
              </> : <KobleTil p={p} ikon="cube.fill" hva="Lag for lag, og når den er ferdig" hvordan={statusTekst(k, 'Printeren kommer fra Home Assistant. Køen til høyre kan du føre nå.')} />}
            </Kolonne>
            <Kolonne>
              {u?.filament?.length ? <><Tx str={18} vekt="700" svak>Filament</Tx>{u.filament.map((x) => <Rad key={x.spor} stil={{ minHeight: 48, gap: 12 }}><View style={{ width: 36, height: 36, borderRadius: 18, backgroundColor: x.farge.slice(0, 7), borderWidth: x.iBruk ? 4 : 2, borderColor: '#fff' }} /><View style={{ flex: 1 }}><Tx str={19} vekt={x.iBruk ? '800' : '500'}>{x.navn}</Tx>{x.iBruk ? <Tx str={15} svak>I bruk</Tx> : null}</View>{x.igjen != null ? <Tx str={18} vekt="700">{`${Math.round(x.igjen)} %`}</Tx> : null}</Rad>)}</> : null}
              {u?.dyse != null || u?.plate != null ? <Kort><Tx str={18}>{[u.dyse != null ? `Dysa er ${Math.round(u.dyse)}°` : '', u.plate != null ? `plata ${Math.round(u.plate)}°` : ''].filter(Boolean).join(', ')}</Tx></Kort> : null}
              <Tx str={18} vekt="700" svak>I kø</Tx>
              {l.v.ko.map((x, i) => <GlidUt key={x.id} ut={senere.venter(x.id)}><Rad stil={{ minHeight: 44 }}><Tx str={19} vekt={i ? '500' : '700'} style={{ flex: 1 }}>{x.tekst}</Tx><Kn gjort ikon="checkmark" navn={`${x.tekst} er skrevet ut`} trykk={() => senere.ta(x.id, () => l.gjor(`${x.tekst} er tatt av køen`, (v) => ({ ...v, ko: uten(v.ko, x.id) })))} /></Rad></GlidUt>)}{kofelt}
            </Kolonne>
          </Kolonner>
        ) : f === 'midt' ? (
          <Delt venstre={<View style={{ alignItems: 'center' }}>{figur(270)}</View>} hoyre={<><View style={{ flex: 1, justifyContent: 'center', gap: 4 }}>{prosent ? <Tx str={64} vekt="800">{prosent}</Tx> : null}<Tx str={24} vekt="800">{hode}</Tx><Tx str={18}>{under}</Tx></View>{spoler(34)}{hentet ? <Rad>{hentet}</Rad> : null}</>} />
        ) : (
          <><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{figur(Math.min(p.bredde - 90, p.hoyde - 190))}</View><Rad stil={{ gap: 12 }}>{prosent ? <Tx str={36} vekt="800">{prosent}</Tx> : null}<View style={{ flex: 1 }}><Tx str={20} vekt="800">{hode}</Tx><Tx str={16}>{under}</Tx></View></Rad><Rad>{spoler(26)}<View style={{ flex: 1 }} />{hentet}</Rad></>
        )}
    </Ramme>
  );
}

export const printer: FlisType = {
  type: 'printer', navn: '3D-printeren', ikon: 'cube.fill', farge: '#33415C', under: 'Lag for lag, ferdig-tid og filament', kategori: 'Prosjekter', b: 1, h: 1, populær: 58, kilder: ['printer', 'lager.printer'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'lag', mulige: [{ v: 'lag', navn: 'Lag for lag' }, { v: 'ring', navn: 'Ring' }] }], Flis,
};
