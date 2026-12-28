import { View } from 'react-native';
import Svg, { Path, Rect } from 'react-native-svg';
import { attr, erTv, FELLES, form, type HusEnhet, Kn, Mangler, navnet, paaNa, plass, Rad, Ramme, Skyver, svarer, SVARER_IKKE, tekstAttr, Tx, useGjor, useHus, valgt, velg } from './hus-felles';
import type { FlisProps, FlisType } from './typer';

// TV-en (av, på og lysstyrke) og lydboka (fortsett der den slapp).

const Skjerm = ({ str, paa }: { str: number; paa: boolean }) => <Svg width={str} height={str * 0.72} viewBox="0 0 100 72"><Rect x={3} y={3} width={94} height={56} rx={7} fill={paa ? '#9AD4FF' : 'rgba(0,0,0,.4)'} stroke="#fff" strokeWidth={5} />{paa ? <Path d="M6 48c18-22 30 2 46-14s26-10 42 2v16a4 4 0 0 1-4 4H10a4 4 0 0 1-4-4z" fill="#3E8E6A" /> : null}<Path d="M34 69h32" stroke="#fff" strokeWidth={5} strokeLinecap="round" /></Svg>;
const Bok = ({ str }: { str: number }) => <Svg width={str} height={str * 0.9} viewBox="0 0 100 90"><Path d="M50 26C38 16 22 14 10 17v52c12-3 28-1 40 9 12-10 28-12 40-9V17c-12-3-28-1-40 9z" fill="#FFF3DC" stroke="#fff" strokeWidth={4} strokeLinejoin="round" /><Path d="M50 28v48" stroke="#C9A36A" strokeWidth={3} /><Path d="M20 32c8-1 14 0 20 4M20 44c8-1 14 0 20 4M80 32c-8-1-14 0-20 4M80 44c-8-1-14 0-20 4" stroke="#D8B988" strokeWidth={3} strokeLinecap="round" fill="none" /></Svg>;
const minutter = (s: number) => { const m = Math.round(s / 60); return m < 60 ? `${m} min igjen` : `${Math.floor(m / 60)} t ${m % 60} min igjen`; };

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), { H } = plass(p), vis = valgt<string>(p, 'vis', 'begge');
  const tv = vis === 'lydbok' ? undefined : velg(p, hus.alle.filter(erTv), 'tv'), bok = vis === 'tv' ? undefined : velg(p, hus.alle.filter((e) => e.slag === 'lydbok'), 'lydbok');
  const tvPaa = !!tv && paaNa(tv), lys = attr(tv, 'lysstyrke'), spiller = bok?.tilstand === 'playing' || bok?.tilstand === 'on', tittel = tekstAttr(bok, 'media_title'), kap = tekstAttr(bok, 'kapittel') ?? tekstAttr(bok, 'media_artist'), igjen = attr(bok, 'igjen');
  const slaa = (e: HusEnhet) => { const til = !paaNa(e), sett = (paa: boolean, tekst: string | null) => g.kjor(tekst, 'hus.tv', { id: e.id, paa }, { ser: [{ e, tilstand: paa ? 'on' : 'off' }], angre: () => { sett(!paa, null); } }); sett(til, `${navnet(e)} er ${til ? 'på' : 'av'}`); };
  const dimm = (e: HusEnhet, n: number) => { const for_ = lys!; g.kjor(`Lysstyrke ${n} %`, 'hus.tv', { id: e.id, lysstyrke: n }, { ser: [{ e, attr: { lysstyrke: n } }], angre: () => { g.kjor(null, 'hus.tv', { id: e.id, lysstyrke: for_ }, { ser: [{ e, attr: { lysstyrke: for_ } }] }); } }); };
  const bokGjor = (hva: string, tilstand?: string) => { g.kjor(null, 'hus.lydbok', { id: bok!.id, hva }, tilstand ? { ser: [{ e: bok!, tilstand }] } : {}); };
  const tvStatus = !tv ? '' : !svarer(tv) ? SVARER_IKKE : tvPaa ? tekstAttr(tv, 'media_title') ?? tekstAttr(tv, 'source') ?? 'På' : 'Av';
  const tvKn = (kortTekst?: boolean) => (tv && svarer(tv) ? <Kn sterk={!tvPaa} ikon="power" tekst={kortTekst ? undefined : tvPaa ? 'Slå av' : 'Slå på'} navn={tvPaa ? 'Slå av TV-en' : 'Slå på TV-en'} trykk={() => slaa(tv)} /> : null);
  const lysSkyver = tv && tvPaa && lys !== undefined ? <Skyver navn="Lysstyrke" ikon="sun.max.fill" verdi={Math.round(lys)} min={0} maks={100} steg={5} tekst={(v) => `${v} %`} slipp={(v) => dimm(tv, v)} /> : null;
  const spill = <Kn sterk ikon={spiller ? 'pause.fill' : 'play.fill'} tekst={spiller ? 'Pause' : 'Fortsett'} trykk={() => bokGjor(spiller ? 'pause' : 'fortsett', spiller ? 'paused' : 'playing')} />;
  const hopp = <><Kn ikon="gobackward.30" navn="30 sekunder tilbake" trykk={() => bokGjor('tilbake')} /><Kn ikon="forward.end.fill" navn="Neste kapittel" trykk={() => bokGjor('neste')} /></>;
  const bokUnder = !bok ? '' : !svarer(bok) ? SVARER_IKKE : [kap, igjen === undefined ? undefined : minutter(igjen)].filter(Boolean).join(' · ') || (spiller ? 'Spiller nå' : 'Der du slapp');
  const tvDel = (str: number, liggende?: boolean) => tv ? <View style={{ flex: 1, gap: 10, justifyContent: 'center', alignItems: liggende ? 'stretch' : 'center' }}><View style={{ flexDirection: liggende ? 'row' : 'column', alignItems: 'center', gap: liggende ? 14 : 8 }}><Skjerm str={str} paa={tvPaa} /><View style={liggende ? { flex: 1 } : { alignItems: 'center' }}><Tx str={p.stor ? 28 : 21} vekt="800">{navnet(tv)}</Tx><Tx str={p.stor ? 18 : 16} svak midt={!liggende}>{tvStatus}</Tx></View>{liggende ? tvKn(true) : tvKn()}</View>{lysSkyver ? <View style={{ alignSelf: 'stretch' }}>{lysSkyver}</View> : null}</View> : null;
  const bokDel = (str: number, liggende?: boolean) => bok ? <View style={{ flex: 1, gap: 10, justifyContent: 'center', alignItems: liggende ? 'stretch' : 'center' }}><View style={{ flexDirection: liggende ? 'row' : 'column', alignItems: 'center', gap: liggende ? 14 : 8 }}><Bok str={str} /><View style={liggende ? { flex: 1 } : { alignItems: 'center' }}><Tx str={p.stor ? 28 : 20} vekt="800" midt={!liggende}>{tittel ?? 'Lydboka'}</Tx><Tx str={p.stor ? 18 : 16} svak midt={!liggende}>{bokUnder}</Tx></View></View>{svarer(bok) ? <Rad>{spill}{hopp}</Rad> : null}</View> : null;
  const strek = <View style={p.b > 1 || p.stor ? { width: 2, alignSelf: 'stretch', backgroundColor: 'rgba(255,255,255,.18)' } : { height: 2, backgroundColor: 'rgba(255,255,255,.18)' }} />;
  const begge = tv && bok, inni = !tv && !bok ? <Mangler p={p} hus={hus} ikon="tv.fill" hva="TV-en og lydboka" finner="Fant ingen TV eller lydbok i Home Assistant" />
    : f === 'liten' ? (begge ? <View style={{ flex: 1, justifyContent: 'space-evenly' }}>
      <Rad stil={{ gap: 12 }}><Skjerm str={56} paa={tvPaa} /><View style={{ flex: 1 }}><Tx str={18} vekt="800">{navnet(tv)}</Tx><Tx str={15} svak>{tvPaa && lys !== undefined ? `Lysstyrke ${Math.round(lys)} %` : tvStatus}</Tx></View>{tvPaa && lys !== undefined ? <Kn ikon="sun.max.fill" navn="Bytt lysstyrke" trykk={() => dimm(tv, lys > 60 ? 50 : lys > 30 ? 20 : 100)} /> : null}{tvKn(true)}</Rad>
      <Rad stil={{ gap: 12 }}><Bok str={56} /><View style={{ flex: 1 }}><Tx str={18} vekt="800">{tittel && tittel.length < 20 ? tittel : 'Lydboka'}</Tx>{svarer(bok) ? null : <Tx str={15} svak>{SVARER_IKKE}</Tx>}</View>{svarer(bok) ? spill : null}</Rad></View> : tv ? tvDel(84, true) : bokDel(66, true))
    : f === 'hoy' ? <>{tvDel(begge ? 96 : Math.min(200, H * 0.5), !!begge)}{begge ? strek : null}{bokDel(begge ? 76 : 150, !!begge)}</>
    : <View style={{ flex: 1, flexDirection: 'row', gap: p.stor ? 34 : 20 }}>{tvDel(p.stor ? 300 : f === 'bred' ? 70 : 130, f === 'bred')}{begge ? strek : null}{bokDel(p.stor ? 230 : f === 'bred' ? 64 : 104, f === 'bred')}</View>;
  return <Ramme p={p} farge="#3B2C6B" til="#75479A" ikon="tv.fill" tittel={begge ? 'TV og lydbok' : bok ? 'Lydbok' : 'TV'} g={g}>{inni}</Ramme>;
}

export const tvlydbok: FlisType = {
  type: 'tvlydbok', navn: 'TV og lydbok', ikon: 'tv.fill', farge: '#3B2C6B', under: 'Av og på, lysstyrke, og fortsett lydboka', kategori: 'Hjemme', b: 1, h: 2, populær: 62, kilder: ['hus'], Flis,
  valg: [{ id: 'vis', navn: 'Vis', slag: 'ett', standard: 'begge', mulige: [{ v: 'begge', navn: 'TV og lydbok' }, { v: 'tv', navn: 'Bare TV' }, { v: 'lydbok', navn: 'Bare lydbok' }] }, { id: 'tv', navn: 'TV', slag: 'fra', kilde: 'hus.tv' }, { id: 'lydbok', navn: 'Lydbokspiller', slag: 'fra', kilde: 'hus.lydbok' }, ...FELLES],
};
