import { View } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { form, Ikon, klokka, Kn, Knapper, lengde, Plakat, Ramme, Ring, Tx, useGjor, useLager, useSkjerm, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Stille i huset: «Tor sover til 14.00». Raden lager.sover leses av alle veggene, og den som spiller lyd eller leser opp, skal være stille så lenge den gjelder.
const TIME = 3600000;
type Sover = { fra?: number; til?: number; hvem?: string };

/** Halvmåne og stjerner bak innholdet */
function Himmel({ natt, maane }: { natt: boolean; maane: boolean }) {
  return (
    <Svg width="100%" height="100%" viewBox="0 0 350 170" preserveAspectRatio="xMaxYMid slice">
      {natt ? <>{maane ? <Path d="M318 26a34 34 0 1 0 14 54a28 28 0 1 1 -14 -54z" fill="#FFE9A8" opacity={0.9} /> : null}{[[40, 22], [92, 140], [150, 18], [214, 44], [246, 128], [190, 150], [16, 96]].map(([x, y], i) => <Circle key={i} cx={x} cy={y} r={i % 3 ? 1.6 : 2.6} fill="#fff" opacity={maane ? 0.5 : 0.25} />)}</>
        : <Path d="M318 26a34 34 0 1 0 14 54a28 28 0 1 1 -14 -54z" fill="#fff" opacity={0.16} />}
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(30000), g = useGjor(), f = form(p), { profil } = useSkjerm(), vakter = useKilde('vakter').data;
  const l = useLager<Sover>('sover', {}, g), { fra = 0, til = 0, hvem = profil } = l.v, natt = til > na;
  // Nettopp hjemme fra nattevakt: foreslå en lang nok søvn
  const etterNatt = vakter?.find((v) => v.slag === 'natt' && na > v.slutt && na - v.slutt < 6 * TIME), halv = (t: number) => Math.ceil(t / 1800000) * 1800000;
  const start = (tim: number) => l.gjor(`Stille til ${klokka(halv(Date.now() + tim * TIME))}`, () => ({ fra: Date.now(), til: halv(Date.now() + tim * TIME), hvem: profil }));
  const forleng = <Kn ikon="plus" tekst="30 min" navn="Sov 30 minutter til" trykk={() => l.gjor('30 minutter til', (x) => ({ ...x, til: (x.til ?? na) + TIME / 2 }))} />;
  const vaken = <Kn sterk ikon="sun.max.fill" tekst="Våken nå" trykk={() => l.gjor('God morgen!', (x) => ({ ...x, til: Date.now() }))} />;
  const valg = <Knapper>{(p.stor || f === 'midt' ? [1, 2, 4, 6, 8] : etterNatt ? [6, 7] : [2, 8]).map((n) => <Kn key={n} tekst={`${n} timer`.replace('1 timer', '1 time')} ikon={p.h === 1 && p.b === 1 ? undefined : 'moon.fill'} trykk={() => start(n)} />)}</Knapper>;
  return (
    <Ramme p={p} farge={natt ? '#151A3C' : '#3C4A78'} til={natt ? '#2B2F66' : '#5B6BA0'} ikon="moon.zzz.fill" tittel="Stille i huset" g={g} bak={natt || (p.h === 1 && !p.stor) ? <Himmel natt={natt} maane={p.h === 1 && !p.stor && !(natt && valgt(p, 'utseende', 'ring') === 'plakat')} /> : undefined}>
      {natt && valgt(p, 'utseende', 'ring') === 'plakat' && !p.stor ? (
        <Plakat p={p} bilde={(b) => <Ikon navn="moon.zzz.fill" str={b * 0.8} farge="#FFE9A8" />} over={`${hvem} sover til`} stort={klokka(til)} under={`${lengde(til - na)} igjen`} knapp={<>{forleng}{vaken}</>} />
      ) : natt ? (
        f === 'liten' || f === 'bred' ? (
          <><Tx str={24} vekt="800" style={{ marginRight: 74 }}>{`${hvem} sover til ${klokka(til)}`}</Tx><View style={{ flex: 1 }} /><Knapper>{forleng}{vaken}</Knapper></>
        ) : (
          <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: p.stor ? 24 : 12 }}>
            <Ring andel={(til - na) / Math.max(1, til - fra)} str={p.stor ? 340 : Math.min(p.bredde - 60, p.hoyde - 190, 230)} tykk={p.stor ? 22 : 12} farge="#C9C2FF">
              <Tx str={p.stor ? 26 : 16} vekt="700" svak>{`${hvem} sover til`}</Tx><Tx str={p.stor ? 84 : 42} vekt="800">{klokka(til)}</Tx><Tx str={p.stor ? 22 : 15} svak>{`${lengde(til - na)} igjen`}</Tx>
            </Ring>
            {p.stor ? <Tx str={20} midt>Lyd og opplesing er dempet på alle veggene. Lysene er som før.</Tx> : null}
            <Knapper>{forleng}{vaken}</Knapper>
          </View>
        )
      ) : (
        <View style={{ flex: 1, justifyContent: p.h === 1 && !p.stor ? 'space-between' : 'center', gap: 12, alignItems: p.stor ? 'center' : undefined }}>
          {p.stor || p.h > 1 ? <View style={{ alignItems: p.stor ? 'center' : 'flex-start' }}><Ikon navn="moon.zzz.fill" str={p.stor ? 230 : 84} farge="#FFE9A8" /></View> : null}
          <View><Tx str={p.stor ? 72 : p.h > 1 ? 28 : 22} vekt="800" midt={p.stor}>{etterNatt ? 'Hjemme fra nattevakt?' : 'Skal noen sove?'}</Tx>{p.h > 1 || p.stor || p.b > 1 ? <Tx str={p.stor ? 26 : 17} midt={p.stor}>Da er veggene stille, og alle ser hvor lenge.</Tx> : null}</View>
          {valg}
        </View>
      )}
    </Ramme>
  );
}

export const sover: FlisType = {
  type: 'sover', navn: 'Stille i huset', ikon: 'moon.zzz.fill', farge: '#3C4A78', under: '«Tor sover til 14.00», og veggene er stille', kategori: 'Hjemme', b: 1, h: 1, populær: 62, kilder: ['lager.sover'], valg: [utseende(['ring', 'Måne og ring'], ['plakat', 'Stor klokke'])], Flis,
};
