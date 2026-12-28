import { type ReactNode, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { useKilde } from './data';
import { Filbilde, Kan } from './kan';
import type { FlisProps, FlisType } from './typer';
import { NEON } from './huske';
import { Manedsrute } from './kjente2/dato';
import { WifiKode } from './kjente2/qr';
import { type Strek, Streker, Tegneflate } from './kjente2/tegning';
import { dagerMellom, dagnokkel, FELLES_VALG, Felt, FONT, fristTekst, glod, Ikon, Kn, kortDato, Krymp, passe, Ramme, Skjold, type Stil, st, Symbolknapp, tekstValg, Tx, useAngre, useBlekk, useNa } from './kjente2/verktoy';

type Innlegg = { id: string; navn: string; tekst?: string; streker?: Strek[]; bilde?: string; dato: string };
type Besok = { id: string; navn: string; fra: string; til?: string; rom?: string };
const PENNER = ['#2B2620', '#2F7FE0', '#D4589B', '#2E9E6B', '#E8743B'];
/** Tegningene i boka har dette forholdet mellom bredde og høyde */
const FORHOLD = 1.7;

function Gjestebok(p: FlisProps) {
  const na = useNa(60000), idag = dagnokkel(na), paaBesok = !!useKilde('skjerm').data?.besok, bilder = (useKilde('gjestebok.bilder').data ?? []) as { id: string; adresse: string }[];
  const { gjor, vis, bobla } = useAngre();
  const [side, settSide] = useState<'skriv' | 'besok' | null>(null);
  const look = tekstValg(p.valg.utseende, 'varm'), innlegg = (Array.isArray(p.valg.innlegg) ? p.valg.innlegg : []) as Innlegg[];
  const besok = ((Array.isArray(p.valg.besok) ? p.valg.besok : []) as Besok[]).filter((b) => (b.til ?? b.fra) >= idag).sort((a, b) => a.fra.localeCompare(b.fra));
  const her = besok.find((b) => b.fra <= idag), neste = besok.find((b) => b.fra > idag), framme = paaBesok || !!her;
  const hilsen = tekstValg(p.valg.hilsen) || (her ? `Hei, ${her.navn}!` : 'Velkommen!');
  const stil: Stil = look === 'bok' ? { slag: 'papir', farge: '#FBF4E4' } : look === 'neon' ? { slag: 'neon', farge: NEON } : { slag: 'farge', farger: ['#0F6E6E', '#2FA398'] };
  const lys = look === 'neon' ? glod(NEON) : undefined, lav = p.h === 1, B = p.bredde - 32;
  const skriv = () => { settSide('skriv'); p.maksimer(); };
  const adresse = (i: Innlegg) => bilder.find((b) => b.id === i.bilde)?.adresse;

  if (p.stor) return (
    <Ramme p={p} stil={stil} ikon="person.2.fill" tittel="Velkommen" under={bobla} gap={12}
      hoyre={<View style={[st.rad, { marginRight: 126 }]}><Kn tekst="Nytt besøk" ikon="calendar" valgt={side === 'besok'} trykk={() => settSide(side === 'besok' ? null : 'besok')} /><Kn tekst="Skriv i boka" ikon="pencil" sterk={side !== 'skriv'} valgt={side === 'skriv'} trykk={() => settSide(side === 'skriv' ? null : 'skriv')} /></View>}>
      {side === 'skriv' ? <Skriv navn={her?.navn ?? ''} gjor={gjor} bilder={bilder} ferdig={(i) => { if (i) { p.settValg({ innlegg: [i, ...innlegg] }); vis(`Takk, ${i.navn}!`, () => p.settValg({ innlegg })); } settSide(null); }} />
        : side === 'besok' ? <NyttBesok idag={idag} besok={besok} lagre={(b) => { p.settValg({ besok: b }); }} vis={vis} />
        : (
          <View style={{ flex: 1, flexDirection: 'row', gap: 26 }}>
            <ScrollView style={{ flex: 0.85 }} showsVerticalScrollIndicator={false}><Husinfo p={p} hilsen={hilsen} lys={lys} neste={neste} idag={idag} gjor={gjor} /></ScrollView>
            <ScrollView style={{ flex: 1.15 }} showsVerticalScrollIndicator={false}>
              <View style={{ gap: 14 }}>
                <Tx str={22} v="700">Hilsener</Tx>
                {!innlegg.length ? <Tx str={19} svak>Boka er tom. Den første hilsenen blir liggende her, også når besøket har dratt.</Tx> : null}
                {innlegg.map((i) => <Side key={i.id} i={i} b={(p.bredde - 58) * 0.575} bilde={i.bilde} adresse={adresse(i)} slett={() => { p.settValg({ innlegg: innlegg.filter((x) => x.id !== i.id) }); vis(`Hilsenen fra ${i.navn} er tatt bort`, () => p.settValg({ innlegg })); }} />)}
              </View>
            </ScrollView>
          </View>
        )}
    </Ramme>
  );

  const sist = innlegg[0];
  let inni: ReactNode;
  if (framme) inni = (
    <>
      <View style={{ flex: 1, justifyContent: 'center' }}><Tx str={passe(hilsen, B, lav ? 38 : 60, 24, lav ? 1 : 2)} v="800" stil={lys}>{hilsen}</Tx>{!lav && tekstValg(p.valg.info) ? <Tx str={20} stil={{ paddingTop: 8 }}>{tekstValg(p.valg.info)}</Tx> : null}</View>
      <View style={{ flexDirection: 'row' }}><Kn tekst="Skriv en hilsen" ikon="pencil" sterk trykk={skriv} /></View>
    </>
  );
  else if (neste && (lav || !sist)) inni = <><View style={{ flex: 1, justifyContent: 'center' }}><Tx str={passe(neste.navn, B, lav ? 34 : 50, 20)} v="800" stil={lys}>{neste.navn}</Tx><Tx str={lav ? 19 : 24} svak>{[`kommer ${fristTekst(neste.fra, idag).toLowerCase()}`, neste.rom].filter(Boolean).join(', ')}</Tx></View>{lav ? null : <View style={{ flexDirection: 'row' }}><Kn tekst="Skriv en hilsen" ikon="pencil" trykk={skriv} /></View>}</>;
  else if (sist) inni = (
    <>
      <View style={{ flex: 1, flexDirection: p.b > 1 ? 'row' : 'column', gap: 12 }}>
        {sist.bilde ? <Filbilde id={sist.bilde} adresse={adresse(sist)} style={{ width: lav ? 96 : 130, height: lav ? 96 : 130, borderRadius: 14 }} /> : null}
        {sist.tekst ? <Krymp tekst={`«${sist.tekst}»`} storrelser={lav ? [26, 22, 19, 17] : [40, 34, 28, 24, 20, 17]} v="600" font={look === 'neon' ? undefined : FONT.hand} stil={lys} maksimer={p.maksimer} />
          : sist.streker ? <View style={{ flex: 1, justifyContent: 'center' }}><Streker streker={sist.streker} b={Math.min(B, (p.hoyde - 100) * FORHOLD)} h={Math.min(B / FORHOLD, p.hoyde - 100)} blekk={stil.slag === 'papir' ? undefined : lysBlekk} /></View> : null}
      </View>
      <View style={st.rad}><Tx str={16} v="600" svak stil={{ flex: 1 }}>{`${sist.navn}, ${kortDato(sist.dato, true)}`}</Tx>{lav ? null : <Kn tekst="Skriv" ikon="pencil" trykk={skriv} />}</View>
    </>
  );
  else inni = <><View style={{ flex: 1, justifyContent: 'center' }}><Tx str={passe('Skriv en hilsen til oss', B, lav ? 27 : 44, 22, lav ? 1 : 2)} v="800" stil={lys}>Skriv en hilsen til oss</Tx>{lav ? null : <Tx str={19} svak stil={{ paddingTop: 6 }}>Tegn, skriv eller ta et bilde. Alt blir liggende i gjesteboka.</Tx>}</View><View style={{ flexDirection: 'row' }}><Kn tekst="Skriv i boka" ikon="pencil" sterk trykk={skriv} /></View></>;
  return <Ramme p={p} stil={stil} ikon="person.2.fill" tittel="Velkommen" under={bobla}>{inni}</Ramme>;
}

const lysBlekk = (c: string) => (c === PENNER[0] ? '#fff' : c);

function Husinfo({ p, hilsen, lys, neste, idag, gjor }: { p: FlisProps; hilsen: string; lys?: object; neste?: Besok; idag: string; gjor: ReturnType<typeof useAngre>['gjor'] }) {
  const b = useBlekk(), nett = useKilde('gjestenett').data as { nett: string; passord?: string } | undefined, [sang, settSang] = useState('');
  const onske = () => { const t = sang.trim(); settSang(''); if (t) gjor('musikk.onske', { tekst: t }, `${t} er lagt i køen`); };
  return (
    <View style={{ gap: 14 }}>
      <Tx str={passe(hilsen, 400, 54, 30, 2)} v="800" stil={lys as any}>{hilsen}</Tx>
      {nett ? <View style={[st.rad, { gap: 16, backgroundColor: b.felt, borderRadius: 20, padding: 12 }]}><WifiKode nett={nett.nett} passord={nett.passord} str={130} /><View style={{ flex: 1 }}><Tx str={21} v="700">Gjestenettet</Tx><Tx str={17} svak>Pek med kameraet på telefonen</Tx></View></View> : null}
      <Skjold stil={{ gap: 8 }}><Tx str={18} v="700">Godt å vite</Tx><Felt multiline defaultValue={tekstValg(p.valg.info)} onChangeText={(info) => p.settValg({ info })} placeholder="Skriv her: hvor kaffen og håndklærne er, og hva som skjer i kveld" accessibilityLabel="Godt å vite" style={{ minHeight: 96, textAlignVertical: 'top' }} /></Skjold>
      <Skjold stil={{ gap: 8 }}><Tx str={18} v="700">Musikkønske</Tx><View style={st.rad}><Felt value={sang} onChangeText={settSang} onSubmitEditing={onske} placeholder="Låt og artist" accessibilityLabel="Musikkønske" style={{ flex: 1 }} /><Kn ikon="plus" navn="Legg i køen" sterk av={!sang.trim()} trykk={onske} /></View></Skjold>
      {neste ? <Tx str={18} svak>{`Neste besøk: ${neste.navn}, ${fristTekst(neste.fra, idag).toLowerCase()}`}</Tx> : null}
    </View>
  );
}

/** En side i boka: teksten, tegningen og bildet */
function Side({ i, b, bilde, adresse, slett }: { i: Innlegg; b: number; bilde?: string; adresse?: string; slett: () => void }) {
  const w = Math.min(b - 32, 420);
  return (
    <View style={{ backgroundColor: '#FFFDF6', borderRadius: 14, padding: 16, gap: 8 }}>
      {bilde ? <Filbilde id={bilde} adresse={adresse} style={{ height: 180, borderRadius: 10 }} /> : null}
      {i.tekst ? <Tx str={26} v="600" farge="#2B2620" font={FONT.hand}>{i.tekst}</Tx> : null}
      {i.streker?.length ? <Streker streker={i.streker} b={w} h={w / FORHOLD} /> : null}
      <View style={st.rad}><Tx str={16} v="600" farge="rgba(43,38,32,.7)" stil={{ flex: 1 }}>{`${i.navn}, ${kortDato(i.dato, true)}`}</Tx><Symbolknapp ikon="minus.circle" navn={`Ta bort hilsenen fra ${i.navn}`} farge="rgba(43,38,32,.55)" trykk={slett} /></View>
    </View>
  );
}
function Skriv({ navn: forslag, gjor, bilder, ferdig }: { navn: string; gjor: ReturnType<typeof useAngre>['gjor']; bilder: { id: string; adresse: string }[]; ferdig: (i: Innlegg | null) => void }) {
  const [navn, settNavn] = useState(forslag), [tekst, settTekst] = useState(''), [streker, settStreker] = useState<Strek[]>([]), [penn, settPenn] = useState(PENNER[1]), [bilde, settBilde] = useState<string>();
  const noe = !!tekst.trim() || streker.length > 0 || !!bilde, foto = bilder.find((b) => b.id === bilde)?.adresse;
  return (
    <Skjold stil={{ flex: 1, flexDirection: 'row', gap: 20 }}>
      <View style={{ flex: 0.8, gap: 12 }}>
        <Felt value={navn} onChangeText={settNavn} str={24} placeholder="Hvem er du?" accessibilityLabel="Navnet ditt" />
        <Felt value={tekst} onChangeText={settTekst} str={24} multiline placeholder="Skriv en hilsen" accessibilityLabel="Hilsenen" style={{ flex: 1, textAlignVertical: 'top', padding: 16 }} />
        {bilde ? <Filbilde id={bilde} adresse={foto} style={{ height: 130, borderRadius: 14 }} /> : null}
        <View style={st.brikker}>
          <Kan navn="bilder.selfie"><Kn tekst={bilde ? 'Ta et nytt bilde' : 'Ta et bilde'} ikon="camera.fill" trykk={async () => { const k = await gjor('bilder.selfie', { til: 'gjestebok' }); if (k.ok && k.id) settBilde(k.id); }} /></Kan>
          <Kn tekst="Legg i boka" ikon="checkmark" sterk av={!noe} trykk={() => ferdig({ id: Date.now().toString(36), navn: navn.trim() || 'En gjest', ...(tekst.trim() ? { tekst: tekst.trim() } : {}), ...(streker.length ? { streker } : {}), ...(bilde ? { bilde } : {}), dato: dagnokkel(Date.now()) })} />
          <Kn tekst="Avbryt" trykk={() => ferdig(null)} />
        </View>
      </View>
      <View style={{ flex: 1.2, gap: 10, justifyContent: 'center' }}>
        <View style={{ aspectRatio: FORHOLD, backgroundColor: '#FFFDF6', borderRadius: 18, overflow: 'hidden' }}>
          {!streker.length ? <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, alignItems: 'center', justifyContent: 'center' }}><Tx str={24} farge="rgba(43,38,32,.35)" font={FONT.hand}>Tegn med fingeren her</Tx></View> : null}
          <Tegneflate streker={streker} farge={penn} tykkelse={9} ferdig={(s) => settStreker((x) => [...x, s])} />
        </View>
        <View style={st.rad}>{PENNER.map((c) => <Farge key={c} c={c} valgt={c === penn} trykk={() => settPenn(c)} />)}<View style={{ flex: 1 }} /><Kn ikon="arrow.uturn.backward" navn="Angre siste strek" av={!streker.length} trykk={() => settStreker((x) => x.slice(0, -1))} /></View>
      </View>
    </Skjold>
  );
}

export function Farge({ c, valgt, trykk, str = 34 }: { c: string; valgt: boolean; trykk: () => void; str?: number }) {
  const b = useBlekk();
  return <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={`Farge ${c}`} accessibilityState={{ selected: valgt }} style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}><View style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: c, borderWidth: valgt ? 4 : 1, borderColor: valgt ? b.blekk : b.strek }} /></Pressable>;
}

function NyttBesok({ idag, besok, lagre, vis }: { idag: string; besok: Besok[]; lagre: (b: Besok[]) => void; vis: (t: string, a?: () => void) => void }) {
  const blekk = useBlekk(), [navn, settNavn] = useState(''), [rom, settRom] = useState(''), [fra, settFra] = useState<string>(), [til, settTil] = useState<string>();
  // Første trykk er dagen de kommer, neste er dagen de drar
  const velg = (d: string) => { if (!fra || til || d <= fra) { settFra(d); settTil(undefined); } else settTil(d); };
  const netter = fra && til ? dagerMellom(fra, til) : 0;
  return (
    <Skjold stil={{ flex: 1, flexDirection: 'row', gap: 26 }}>
      <View style={{ flex: 1, gap: 12 }}>
        <Felt value={navn} onChangeText={settNavn} str={24} placeholder="Hvem kommer?" accessibilityLabel="Hvem kommer" />
        <Felt value={rom} onChangeText={settRom} placeholder="Hvor sover de? (kan stå tomt)" accessibilityLabel="Rom" />
        <Tx str={18} svak>{!fra ? 'Trykk på dagen de kommer.' : !til ? `Kommer ${kortDato(fra)}. Trykk på dagen de drar, eller lagre.` : `${kortDato(fra)} til ${kortDato(til)}, ${netter} ${netter === 1 ? 'natt' : 'netter'}`}</Tx>
        <View style={{ flexDirection: 'row' }}><Kn tekst="Lagre besøket" ikon="checkmark" sterk av={!navn.trim() || !fra} trykk={() => { lagre([...besok, { id: Date.now().toString(36), navn: navn.trim(), fra: fra!, ...(til ? { til } : {}), ...(rom.trim() ? { rom: rom.trim() } : {}) }]); vis(`${navn.trim()} er lagt inn`, () => lagre(besok)); settNavn(''); settRom(''); settFra(undefined); settTil(undefined); }} /></View>
        <View style={{ gap: 6, paddingTop: 8 }}>{besok.map((b) => <View key={b.id} style={st.rad}><Ikon navn="person.2.fill" str={20} farge={blekk.blekk} /><View style={{ flex: 1 }}><Tx str={20} v="600">{b.navn}</Tx><Tx str={16} svak>{[b.til ? `${kortDato(b.fra)} til ${kortDato(b.til)}` : kortDato(b.fra), b.rom].filter(Boolean).join(', ')}</Tx></View><Kn ikon="minus.circle" navn={`Ta bort ${b.navn}`} trykk={() => { lagre(besok.filter((x) => x.id !== b.id)); vis(`${b.navn} er tatt bort`, () => lagre(besok)); }} /></View>)}</View>
      </View>
      <View style={{ flex: 1 }}><Manedsrute valgt={til ?? fra} start={fra ?? idag} idag={idag} fraIdag velg={velg} /></View>
    </Skjold>
  );
}
export const gjestebok: FlisType = {
  type: 'gjestebok', navn: 'Velkommen', ikon: 'person.2.fill', farge: '#0F6E6E', under: 'Gjesteboka, og alt gjestene lurer på', kategori: 'Gjester', b: 1, h: 1, populær: 78,
  kilder: ['skjerm', 'gjestenett', 'gjestebok.bilder'], Flis: Gjestebok,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'varm', mulige: [{ v: 'varm', navn: 'Varm' }, { v: 'bok', navn: 'Bok' }, { v: 'neon', navn: 'Neonskilt' }] },
    { id: 'hilsen', navn: 'Hilsen', slag: 'tekst', hint: 'Lages av seg selv' }, { id: 'info', navn: 'Godt å vite', slag: 'tekst', hint: 'Kaffe, håndklær, planen', flere: true },
    ...FELLES_VALG,
  ],
};
