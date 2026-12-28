import { Pressable, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { dagerFra, Delt, form, Hopp, Ikon, isoDag, KobleTil, Kolonne, Kolonner, Kort, mandag, naar, omDager, Plakat, Rad, Ramme, pluss, Stor, Tx, uke, UKEDAG, useAapent, useGjor, useK, useSkjerm, utseende, valgt } from './nye-felles';
import { type Luke, type Oss, useOss } from './nye-oss';
import type { FlisProps, FlisType } from './typer';

// Oss to: neste dag begge har fri, og fire uker med felles tid. Forslagene ligger i «Date Night-forslag».
const FARGE = { begge: '#FFB3D1', Tor: 'rgba(255,255,255,.3)', Elisabeth: 'rgba(255,255,255,.3)', ingen: 'rgba(0,0,0,.22)', ukjent: 'rgba(0,0,0,.1)' };

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), { profil } = useSkjerm(), o = useOss(na, g), aapent = useAapent(p, 'litt');
  const meg = profil === 'Elisabeth' ? 'Elisabeth' : 'Tor', andre = meg === 'Tor' ? 'Elisabeth' : 'Tor';
  const felles = o.luker.filter((x) => x.hvem === 'begge'), neste = felles[0], halv = o.luker.find((x) => x.hvem === 'Tor' || x.hvem === 'Elisabeth');
  const n = neste ? dagerFra(na, neste.iso) : 0, satt = o.avsatt[0];
  const bytt = (iso: string) => o.l.gjor(null, (x) => {
    const m = x.ledig[iso], har = m === 'begge' || m === meg, ledig: Oss['ledig'] = { ...x.ledig };
    const ny = har ? (m === 'begge' ? andre : undefined) : m === andre ? 'begge' : meg;
    if (ny) ledig[iso] = ny; else delete ledig[iso];
    return { ...x, ledig };
  });
  const rute = (x: Luke | undefined, i: number, str: number, trykkbar: boolean) => {
    if (!x) return <View key={'t' + i} style={{ flex: 1, height: str }} />;
    const d = Number(x.iso.slice(8)), avsatt = o.avsatt.some((a) => a.iso === x.iso), mork = x.hvem === 'begge';
    const innhold = <><Tx str={str > 50 ? 20 : 15} vekt="800" style={{ color: mork ? '#4A1030' : '#fff' }}>{d}</Tx>{avsatt ? <Ikon navn="heart.fill" str={trykkbar ? 20 : str > 50 ? 15 : 11} farge={mork ? '#B0225E' : '#FFB3D1'} /> : null}</>;
    const stil = { flex: 1, height: str, borderRadius: str * 0.24, backgroundColor: FARGE[x.hvem], alignItems: 'center' as const, justifyContent: 'center' as const, flexDirection: (str < 40 ? 'row' : 'column') as 'row' | 'column', gap: trykkbar ? 4 : 1, borderWidth: x.iso === isoDag(na) ? 2 : 0, borderColor: '#fff' };
    return trykkbar ? <Pressable key={x.iso} onPress={() => bytt(x.iso)} accessibilityRole="button" accessibilityLabel={`${naar(x.iso, na)}: ${x.hvem === 'begge' ? 'begge har fri' : x.hvem}`} style={stil}>{innhold}</Pressable> : <View key={x.iso} style={stil}>{innhold}</View>;
  };
  const kk = useK(), forste = mandag(isoDag(na));
  const uker = (antall: number, str: number, trykkbar: boolean) => (
    <View style={{ gap: str > 50 ? 8 : 5 }}>
      <Rad stil={{ gap: str > 50 ? 8 : 5 }}>{trykkbar ? <View style={{ width: 54 * kk }} /> : null}{[1, 2, 3, 4, 5, 6, 0].map((d) => <Tx key={d} str={14} vekt="700" svak midt style={{ flex: 1 }}>{Stor(UKEDAG[d].slice(0, trykkbar ? 3 : 1))}</Tx>)}</Rad>
      {Array.from({ length: antall }, (_, u) => <Rad key={u} stil={{ gap: str > 50 ? 8 : 5 }}>{trykkbar ? <Tx str={15} svak style={{ width: 54 * kk }}>{`Uke ${uke(pluss(forste, u * 7))}`}</Tx> : null}{Array.from({ length: 7 }, (_, i) => rute(o.luker.find((x) => x.iso === pluss(forste, u * 7 + i)), i, str, trykkbar))}</Rad>)}
    </View>
  );
  const hode = neste ? Stor(naar(neste.iso, na)) : halv ? `${halv.hvem} har fri ${naar(halv.iso, na)}` : 'Ingen felles kveld ennå';
  const under = neste ? (n > 1 ? `Om ${n} dager har dere begge fri` : 'Da har dere begge fri') : halv ? `Spør ${halv.hvem === 'Tor' ? 'Elisabeth' : 'Tor'}` : 'Trykk på dagene du har fri';
  const tomt = !o.kjenner && !Object.keys(o.l.v.ledig).length;
  return (
    <Ramme p={p} farge="#7A1F4D" til="#A5426B" ikon="heart.fill" tittel="Oss to" g={g}>
      {tomt && f !== 'stor' ? <KobleTil p={p} ikon="heart.fill" hva="Neste kveld dere begge har fri" hvordan={p.h > 1 ? 'Gjør flisa stor og trykk på dagene du har fri. Tors vakter kommer fra Jobb.' : 'Gjør flisa stor og velg dager.'} />
        : valgt(p, 'utseende', 'uker') === 'plakat' && !p.stor && neste ? <Plakat p={p} bilde={(b) => <Ikon navn="heart.fill" str={b * 0.8} farge="#FFB3D1" />} over="Dere har begge fri" stort={omDager(n)} under={Stor(naar(neste.iso, na))} />
        : f === 'liten' ? (
          <Rad stil={{ flex: 1, gap: 14 }}><Hopp ved={neste?.iso}><Ikon navn="heart.fill" str={62} farge="#FFB3D1" /></Hopp><View style={{ flex: 1 }}><Tx str={24} vekt="800">{hode}</Tx><Tx str={16}>{under}</Tx></View></Rad>
        ) : f === 'bred' ? (
          <Rad stil={{ flex: 1, gap: 18 }}><View style={{ flex: 1 }}><Tx str={26} vekt="800">{hode}</Tx><Tx str={16}>{under}</Tx></View><View style={{ flex: 1.2 }}>{uker(2, 34, false)}</View></Rad>
        ) : f === 'stor' ? (
          <Kolonner>
            <Kolonne del={1.7}>
              {uker(4, 96, true)}
              <Rad stil={{ gap: 16, flexWrap: 'wrap' }}>
                {([['begge', 'Begge har fri'], ['Tor', 'Én av dere'], ['ingen', 'Opptatt']] as const).map(([v, t]) => <Rad key={v}><View style={{ width: 18, height: 18, borderRadius: 6, backgroundColor: FARGE[v] }} /><Tx str={16}>{t}</Tx></Rad>)}
              </Rad>
              <Tx str={16} svak>{`Trykk på en dag for å vise at ${meg} har fri. Trykk igjen for å ta det bort.`}</Tx>
            </Kolonne>
            <Kolonne>
              <Tx str={34} vekt="800">{hode}</Tx><Tx str={20}>{under}</Tx>
              <Kort><Tx str={44} vekt="800">{felles.length}</Tx><Tx str={18}>felles kvelder de neste fire ukene</Tx></Kort>
              {o.avsatt.map((a) => <Kort key={a.id}><Rad><Ikon navn="heart.fill" str={22} farge="#FFB3D1" /><View style={{ flex: 1 }}><Tx str={19} vekt="700">{aapent ? a.tekst : 'Satt av til dere'}</Tx><Tx str={16} svak>{Stor(naar(a.iso, na))}</Tx></View></Rad></Kort>)}
            </Kolonne>
          </Kolonner>
        ) : f === 'midt' ? (
          <Delt venstre={<><Ikon navn="heart.fill" str={64} farge="#FFB3D1" /><Tx str={34} vekt="800">{hode}</Tx><Tx str={18}>{under}</Tx>{satt ? <Tx str={16} vekt="700">{`Satt av ${naar(satt.iso, na)}`}</Tx> : null}</>} hoyre={<View style={{ flex: 1, justifyContent: 'center' }}>{uker(4, 54, false)}</View>} />
        ) : (
          <><Tx str={25} vekt="800">{hode}</Tx><Tx str={17}>{under}</Tx>{satt ? <Rad><Ikon navn="heart.fill" str={18} farge="#FFB3D1" /><Tx str={16} vekt="700" style={{ flex: 1 }}>{`Satt av ${naar(satt.iso, na)}`}</Tx></Rad> : null}<View style={{ flex: 1 }} />{uker(4, p.h > 2 ? 58 : 28, false)}</>
        )}
    </Ramme>
  );
}

export const ossto: FlisType = {
  type: 'ossto', navn: 'Oss to', ikon: 'heart.fill', farge: '#7A1F4D', under: 'Neste dag dere begge har fri', kategori: 'Oss', b: 1, h: 2, populær: 88, kilder: ['lager.oss', 'vakter'], valg: [utseende(['uker', 'Fire uker'], ['plakat', 'Nedtelling'])], Flis,
};
