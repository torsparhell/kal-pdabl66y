import { type ReactNode, useEffect, useState } from 'react';
import { ScrollView, View } from 'react-native';
import type { FlisProps, FlisType } from './typer';
import { stokket } from './bilder';
import { dagerMellom, dagnokkel, datoTekst, FELLES_VALG, Felt, FONT, Ikon, Kn, Krymp, Person, personFarge, Ramme, Skjold, Sprett, type Stil, st, tekstValg, Tx, useAngre, useBlekk, useNa } from './kjente2/verktoy';

type Svar = { q: string; Tor?: string; Elisabeth?: string };
const HVEM = ['Tor', 'Elisabeth'] as const;
/** Spørsmålet, og to ferdige svar når det er et valg. Alle kan svare noe annet. */
export const SPORSMAAL: [string, string?, string?][] = [
  ['Strand eller fjell i sommer?', 'Strand', 'Fjell'], ['Hva var det beste med i dag?'], ['Frokost på senga eller middag ute?', 'Frokost', 'Middag'], ['Hvilken sang minner deg om oss?'], ['Ett sted du vil at vi skal reise til?'], ['Film eller brettspill i kveld?', 'Film', 'Brettspill'],
  ['Hva gjorde jeg sist som gjorde deg glad?'], ['Tog eller fly på ferie?', 'Tog', 'Fly'], ['Hva skal vi feire neste gang, uten grunn?'], ['Hvilken rett skal vi lære oss å lage?'], ['Sommer eller vinter?', 'Sommer', 'Vinter'], ['Hvis vi fikk en helg helt fri: hva gjør vi?'],
  ['Hva tenkte du første gang du så meg?'], ['By eller hytte?', 'By', 'Hytte'], ['Hva er Monster best på?'], ['Tidlig opp eller lenge oppe?', 'Tidlig opp', 'Lenge oppe'], ['Hva vil du at vi skal gjøre oftere?'], ['Hvilken film kan du se om og om igjen?'],
  ['Kaffe ute eller kaffe i sofaen?', 'Ute', 'I sofaen'], ['Hva er en ting du gleder deg til?'], ['Pizza eller taco?', 'Pizza', 'Taco'], ['Hvilket minne fra i år skal vi ta vare på?'], ['Danse på kjøkkenet eller synge i bilen?', 'Danse', 'Synge'], ['Hva skulle du ønske du hadde mer tid til?'],
  ['Konsert eller museum?', 'Konsert', 'Museum'], ['Hva er det morsomste vi har gjort sammen?'], ['Hvem av oss sovner først?', 'Tor', 'Elisabeth'], ['Hva vil du lære deg neste år?'], ['Telt eller hotell?', 'Telt', 'Hotell'], ['Hvilken lukt minner deg om barndommen?'],
  ['Hva setter du mest pris på hjemme hos oss?'], ['Kake eller is?', 'Kake', 'Is'], ['Hva er en liten ting som gjør hverdagen bedre?'], ['Hvem av oss er mest sta?', 'Tor', 'Elisabeth'], ['Hvor er vi om ti år?'], ['Tur i regn eller film under teppe?', 'Tur', 'Teppe'],
  ['Hva er den beste gaven du har fått?'], ['Nord eller sør?', 'Nord', 'Sør'], ['Hvilken serie skal vi begynne på?'], ['Hva har du ombestemt deg om det siste året?'], ['Sjø eller skog?', 'Sjø', 'Skog'], ['Hva skal vi ha i den perfekte nistepakka?'],
  ['Hvilket dyr ligner jeg mest på?'], ['Overraskelse eller plan?', 'Overraskelse', 'Plan'], ['Hva er du stolt av akkurat nå?'], ['Hvem lager best kaffe?', 'Tor', 'Elisabeth'], ['En ting på ønskelista som ikke koster penger?'], ['Soloppgang eller solnedgang?', 'Soloppgang', 'Solnedgang'],
];
const lik = (a?: string, b?: string) => !!a && !!b && a.trim().toLowerCase() === b.trim().toLowerCase();

function Sporsmaal(p: FlisProps) {
  const idag = dagnokkel(useNa(60000)), { vis, bobla } = useAngre(), [hvem, settHvem] = useState<(typeof HVEM)[number] | null>(null), [skrevet, settSkrevet] = useState('');
  const alle = (p.valg.svar && typeof p.valg.svar === 'object' ? p.valg.svar : {}) as Record<string, Svar>, hopp = Number(p.valg.hopp) || 0;
  // Samme spørsmål på alle skjermene hele dagen. Alle er brukt før noen kommer igjen.
  const nr = dagerMellom('2026-01-01', idag) + hopp, n = SPORSMAAL.length, dagens = SPORSMAAL[stokket(n, Math.floor(nr / n) + 3)[((nr % n) + n) % n]];
  const naa = alle[idag], [q, a, b] = naa ? SPORSMAAL.find((x) => x[0] === naa.q) ?? [naa.q] : dagens;
  const begge = !!naa?.Tor && !!naa?.Elisabeth, look = tekstValg(p.valg.utseende, 'farge'), lav = p.h === 1 && !p.stor;
  const svarte = begge ? 'begge' : naa?.Tor ? 'Tor' : naa?.Elisabeth ? 'Elisabeth' : '';
  useEffect(() => { if (!p.stor) { settHvem(null); settSkrevet(''); } }, [p.stor]);
  const svar = (tekst: string) => { if (!hvem || !tekst.trim()) return; p.settValg({ svar: { ...alle, [idag]: { ...naa, q, [hvem]: tekst.trim() } } }); vis(`${hvem} har svart`, () => p.settValg({ svar: alle })); settHvem(null); settSkrevet(''); };
  const stil: Stil = look === 'kort' ? { slag: 'papir', farge: '#FFF4EC' } : look === 'tradisjonell' ? { slag: 'system' } : { slag: 'farge', farger: ['#8E2F63', '#D4589B'] };
  const status = svarte === '' ? 'Ingen har svart ennå' : begge ? '' : `${svarte} har svart. Venter på ${svarte === 'Tor' ? 'Elisabeth' : 'Tor'}`;
  const resultat = (str: number) => (
    <Sprett nr={begge ? 1 : 0}><View style={{ gap: 10 }}>
      {HVEM.map((x) => <View key={x} style={[st.rad, { gap: 12 }]}><Person navn={x} str={str * 1.5} /><Tx str={str} v="700" stil={{ flex: 1 }}>{naa?.[x] ?? ''}</Tx></View>)}
      {lik(naa?.Tor, naa?.Elisabeth) ? <View style={st.rad}><Ikon navn="heart.fill" str={str} farge={look === 'farge' ? '#fff' : '#E0559A'} /><Tx str={str * 0.85} v="700">Dere er enige!</Tx></View> : null}
    </View></Sprett>
  );
  const velg = (
    <View style={{ gap: 14 }}>
      {hvem ? (
        <Skjold stil={{ gap: 12 }}>
          <View style={st.rad}><Person navn={hvem} str={36} /><Tx str={20} v="600" stil={{ flex: 1 }}>{`${hvem} svarer. Ikke kikk!`}</Tx><Kn tekst="Bytt" trykk={() => settHvem(null)} /></View>
          {a && b ? <View style={{ flexDirection: 'row', gap: 12 }}><Kn tekst={a} bred sterk str={24} trykk={() => svar(a)} /><Kn tekst={b} bred sterk str={24} trykk={() => svar(b)} /></View> : null}
          <View style={st.rad}><Felt value={skrevet} onChangeText={settSkrevet} onSubmitEditing={() => svar(skrevet)} placeholder={a ? 'Eller noe helt annet' : 'Svaret ditt'} accessibilityLabel="Svaret ditt" style={{ flex: 1 }} /><Kn tekst="Svar" ikon="checkmark" sterk={!a} av={!skrevet.trim()} trykk={() => svar(skrevet)} /></View>
        </Skjold>
      ) : <><Tx str={18} svak>{status || 'Svarene vises når begge har svart'}</Tx><View style={st.brikker}>{HVEM.filter((x) => !naa?.[x]).map((x) => <Kn key={x} tekst={`${x} svarer`} str={22} sterk farge={look === 'farge' ? undefined : personFarge(x)} trykk={() => settHvem(x)} />)}</View></>}
    </View>
  );
  if (p.stor) {
    const for_ = Object.entries(alle).filter(([d, s]) => d < idag && s.Tor && s.Elisabeth).sort((x, y) => y[0].localeCompare(x[0])), enige = for_.filter(([, s]) => lik(s.Tor, s.Elisabeth)).length;
    return (
      <Ramme p={p} stil={stil} ikon="heart.fill" tittel="Dagens spørsmål" aksent="#D4589B" under={bobla}>
        <View style={{ flex: 1, flexDirection: 'row', gap: 30 }}>
          <View style={{ flex: 1.35, gap: 18 }}>
            <Krymp tekst={q} storrelser={[92, 80, 70, 60, 52, 44, 36]} v="800" midt font={look === 'kort' ? FONT.serif : undefined} />
            {hvem ? velg : <View style={{ flexDirection: 'row', gap: 16 }}>{HVEM.map((x) => <Svarkort key={x} navn={x} svar={naa?.[x]} vis={begge} svarNaa={() => settHvem(x)} />)}</View>}
            <View style={{ minHeight: 44, justifyContent: 'center' }}>{begge ? (lik(naa?.Tor, naa?.Elisabeth) ? <View style={st.rad}><Ikon navn="heart.fill" str={34} farge={look === 'farge' ? '#fff' : '#E0559A'} /><Tx str={30} v="800">Dere er enige!</Tx></View> : null) : !naa ? <View style={{ flexDirection: 'row' }}><Kn tekst="Et annet spørsmål" ikon="arrow.triangle.2.circlepath" trykk={() => p.settValg({ hopp: hopp + 1 })} /></View> : <Tx str={18} svak>Svarene vises når begge har svart</Tx>}</View>
          </View>
          <ScrollView style={{ flex: 0.8 }} showsVerticalScrollIndicator={false}><View style={{ gap: 12 }}>
            <Tx str={22} v="700">Før</Tx>{for_.length ? <Tx str={17} svak>{`Enige ${enige} av ${for_.length} ganger`}</Tx> : <Tx str={18} svak>Når begge har svart, samles svarene her, så dere kan le av dem om et år.</Tx>}
            {for_.slice(0, 40).map(([d, s]) => <Gammel key={d} d={d} s={s} />)}
          </View></ScrollView>
        </View>
      </Ramme>
    );
  }
  let bunn: ReactNode = null;
  if (begge && !lav) bunn = resultat(20);
  else if (!lav) bunn = <View style={[st.rad, { gap: 10 }]}>{HVEM.map((x) => naa?.[x] ? <View key={x} style={[st.rad, { gap: 6 }]}><Person navn={x} str={30} /><Ikon navn="checkmark.circle.fill" str={20} farge={look === 'farge' ? '#fff' : '#2E9E6B'} /></View> : null)}<Kn tekst={begge ? 'Se svarene' : 'Svar'} ikon="heart.fill" sterk trykk={p.maksimer} /></View>;
  else bunn = <Tx str={16} v="600" svak>{begge ? (lik(naa?.Tor, naa?.Elisabeth) ? 'Dere er enige!' : `Tor: ${naa!.Tor}. Elisabeth: ${naa!.Elisabeth}`) : svarte ? `${svarte} har svart` : 'Trykk for å svare'}</Tx>;
  return <Ramme p={p} stil={stil} ikon="heart.fill" tittel="Dagens spørsmål" aksent="#D4589B" under={bobla}><Krymp tekst={q} storrelser={lav ? [32, 28, 25, 22, 19] : [56, 48, 40, 34, 29, 25, 22]} v="800" font={look === 'kort' ? FONT.serif : undefined} midt={!lav} />{bunn}</Ramme>;
}

/** Ett stort kort per person: svaret, at det er svart, eller knappen */
function Svarkort({ navn, svar, vis, svarNaa }: { navn: string; svar?: string; vis: boolean; svarNaa: () => void }) {
  const b = useBlekk();
  return (
    <View style={{ flex: 1, height: 250, borderRadius: 24, borderCurve: 'continuous', backgroundColor: b.felt, padding: 18, gap: 12, alignItems: 'center', justifyContent: 'center' }}>
      <Person navn={navn} str={76} />
      {vis && svar ? <Krymp tekst={svar} storrelser={[44, 36, 30, 25, 21, 18]} v="800" midt /> : <Tx str={26} v="700">{navn}</Tx>}
      {vis ? null : svar ? <View style={st.rad}><Ikon navn="checkmark.circle.fill" str={26} farge={b.blekk} /><Tx str={20} v="600">Har svart</Tx></View> : <Kn tekst="Svar" ikon="heart.fill" str={22} sterk trykk={svarNaa} />}
    </View>
  );
}

function Gammel({ d, s }: { d: string; s: Svar }) {
  const b = useBlekk();
  return <View style={{ backgroundColor: b.felt, borderRadius: 18, borderCurve: 'continuous', padding: 14, gap: 6 }}><Tx str={22} v="700">{s.q}</Tx>{HVEM.map((x) => <View key={x} style={st.rad}><Person navn={x} str={28} /><Tx str={20} stil={{ flex: 1 }}>{s[x]}</Tx></View>)}<Tx str={14} svak>{datoTekst(d, true)}</Tx></View>;
}

export const sporsmaal: FlisType = {
  type: 'sporsmaal', navn: 'Dagens spørsmål', ikon: 'heart.fill', farge: '#8E2F63', under: 'Begge svarer, så vises svarene', kategori: 'Oss', b: 1, h: 2, populær: 66,
  kilder: [], Flis: Sporsmaal,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'farge', mulige: [{ v: 'farge', navn: 'Farget' }, { v: 'kort', navn: 'Kort' }, { v: 'tradisjonell', navn: 'Rolig' }] }, ...FELLES_VALG],
};
