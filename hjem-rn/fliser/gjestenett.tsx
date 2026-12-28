import { useState } from 'react';
import { type TextStyle, View } from 'react-native';
import { useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { NEON } from './huske';
import { WifiKode } from './kjente2/qr';
import { Bakbilde, erMer, FELLES_VALG, Felt, FYLL, glod, Ikon, Kn, passe, Ramme, Skjold, type Stil, tekstValg, tone, Tx, useBlekk } from './kjente2/verktoy';

const FARGE = '#3A3A3C';

function Gjestenett(p: FlisProps) {
  const besok = !!useKilde('skjerm').data?.besok;
  const [endrer, settEndrer] = useState(false);
  const nett = tekstValg(p.valg.nett), passord = tekstValg(p.valg.passord), hilsen = tekstValg(p.valg.hilsen, 'Velkommen!'), info = tekstValg(p.valg.info), bilde = tekstValg(p.valg.bilde);
  const look = tekstValg(p.valg.utseende, 'vanlig'), f = tekstValg(p.valg.farge, FARGE), navn = tekstValg(p.valg.navn, 'Gjestenett');
  const stil: Stil = look === 'neon' ? { slag: 'neon', farge: NEON } : look === 'velkommen' ? { slag: 'farge', farger: ['#0F6E6E', '#2BA59B'] } : { slag: 'farge', farger: [f, tone(f, 1.12, 14)] };
  const bak = bilde ? <Bakbilde adresse={bilde} mork={0.5} /> : undefined;
  if (!nett || endrer) return <Ramme p={p} stil={stil} bak={bak} ikon="wifi" tittel="Gjestenett"><Skjema p={p} nett={nett} passord={passord} info={info} ferdig={() => settEndrer(false)} /></Ramme>;
  const mer = erMer(p, ['vanlig']), hoy = mer && p.h > 1 && p.b === 1 && !p.stor, B = p.bredde - 32, H = p.hoyde - 32;
  // Når Besøk er på, blir koden så stor som flisa tåler
  const str = p.stor ? Math.min(H, 560) : hoy ? Math.min(B, H - (besok ? 60 : 84)) : Math.min(H, !mer ? p.bredde * 0.5 : besok ? B * 0.6 : B * 0.5);
  const lys = look === 'neon' ? glod(NEON) : undefined, visHilsen = (besok && mer) || look === 'velkommen', plass = hoy ? B : B - str - 18;
  return (
    <Ramme p={{ ...p, visTittel: false }} stil={stil} bak={bak}>
      <View style={{ flex: 1, flexDirection: hoy ? 'column' : 'row', alignItems: 'center', justifyContent: hoy ? 'center' : 'flex-start', gap: p.stor ? 34 : hoy ? 12 : 18 }}>
        <WifiKode nett={nett} passord={passord} str={str} />
        <View style={{ flex: hoy ? undefined : 1, gap: 4, alignItems: hoy ? 'center' : 'flex-start' }}>
          {p.stor ? <><Mer hilsen={hilsen} navn={navn} nett={nett} passord={passord} info={info} lys={lys} /><View style={{ paddingTop: 10 }}><Kn tekst="Endre" ikon="pencil" trykk={() => settEndrer(true)} /></View></> : (
            <>
              {visHilsen && !hoy ? <Tx str={passe(hilsen, plass, 40, 20)} v="800" stil={lys}>{hilsen}</Tx> : null}
              <Tx str={passe(visHilsen && hoy ? hilsen : navn, plass, !mer ? 20 : p.h > 1 || p.b > 1 ? 28 : 21, 17)} v="700" stil={lys} midt={hoy}>{visHilsen && hoy ? hilsen : navn}</Tx>
              <Tx str={17} svak midt={hoy}>{nett}</Tx>
              {p.b > 1 && mer ? <Tx str={17} svak>Pek med kameraet på telefonen</Tx> : null}
              {info && p.b > 1 && p.h > 1 ? <Tx str={20} stil={{ paddingTop: 10 }}>{info}</Tx> : null}
            </>
          )}
        </View>
      </View>
    </Ramme>
  );
}

/** Nettet skrives rett på flisa. Lagres når han går ut av feltet, så koden ikke tegnes midt i et ord. */
function Skjema({ p, nett, passord, info, ferdig }: { p: FlisProps; nett: string; passord: string; info: string; ferdig: () => void }) {
  const [n, settN] = useState(nett), [o, settO] = useState(passord);
  const lagre = () => { if (n.trim()) p.settValg({ nett: n.trim(), passord: o }); ferdig(); };
  const lav = p.h === 1 && !p.stor;
  return (
    <Skjold stil={{ flex: 1, gap: 8, justifyContent: 'center' }}>
      {lav ? null : <Tx str={p.stor ? 28 : 20} v="600">Skriv inn nettet, så lages QR-koden her.</Tx>}
      <Felt value={n} onChangeText={settN} onBlur={() => { if (o && n.trim()) lagre(); }} placeholder="Navnet på nettet" autoCapitalize="none" autoCorrect={false} accessibilityLabel="Navnet på nettet" />
      <View style={{ flexDirection: 'row', gap: 8 }}>
        <Felt value={o} onChangeText={settO} onSubmitEditing={lagre} placeholder="Passord" autoCapitalize="none" autoCorrect={false} accessibilityLabel="Passordet til gjestenettet" style={{ flex: 1 }} />
        <Kn tekst="Lag kode" sterk av={!n.trim()} trykk={lagre} />
      </View>
      {p.stor ? <Felt defaultValue={info} onChangeText={(v) => p.settValg({ info: v })} multiline placeholder="Godt å vite for gjestene: kaffe, håndklær og sånt" accessibilityLabel="Godt å vite" style={{ minHeight: 110, textAlignVertical: 'top' }} /> : null}
    </Skjold>
  );
}

function Mer({ hilsen, navn, nett, passord, info, lys }: { hilsen: string; navn: string; nett: string; passord: string; info: string; lys?: TextStyle }) {
  const b = useBlekk();
  const rad = (ikon: string, over: string, under: string) => <View style={{ flexDirection: 'row', gap: 14, alignItems: 'center', backgroundColor: b.felt, borderRadius: 18, borderCurve: 'continuous', padding: 14 }}><Ikon navn={ikon} str={26} /><View style={{ flex: 1 }}><Tx str={15} v="600" svak>{over}</Tx><Tx str={24} v="700">{under}</Tx></View></View>;
  return (
    <View style={{ gap: 12, alignSelf: 'stretch' }}>
      <Tx str={passe(hilsen, 400, 56, 28, 2)} v="800" stil={lys}>{hilsen}</Tx>
      <Tx str={20} svak>Pek med kameraet på telefonen, så er du på nett.</Tx>
      {rad('wifi', navn, nett)}
      {rad('lock.fill', 'Passord', passord || 'Åpent nett, ikke noe passord')}
      {info ? <Tx str={22} stil={{ paddingTop: 6 }}>{info}</Tx> : null}
    </View>
  );
}

export const gjestenett: FlisType = {
  type: 'gjestenett', navn: 'Gjestenett', ikon: 'wifi', farge: FARGE, under: 'QR-kode til wifi, stor når dere har besøk', kategori: 'Gjester', b: 1, h: 1, populær: 70,
  kilder: ['skjerm'], Flis: Gjestenett,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'vanlig', mulige: [{ v: 'vanlig', navn: 'Vanlig' }, { v: 'velkommen', navn: 'Velkommen' }, { v: 'neon', navn: 'Neonskilt' }] },
    { id: 'nett', navn: 'Nett', slag: 'tekst', hint: 'Navnet på wifi' }, { id: 'passord', navn: 'Passord', slag: 'tekst', hint: 'Tomt hvis nettet er åpent' },
    { id: 'hilsen', navn: 'Hilsen ved besøk', slag: 'tekst', hint: 'Velkommen!' }, { id: 'info', navn: 'Godt å vite', slag: 'tekst', hint: 'Kaffe, håndklær og sånt', flere: true },
    { id: 'bilde', navn: 'Bilde bak', slag: 'bilde' },
    FYLL, ...FELLES_VALG,
  ],
};
