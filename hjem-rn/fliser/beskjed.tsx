import { GlidUt, PAUSE, useStaa, UT_TID } from '../kryss';
import { type ReactNode, useState } from 'react';
import { Pressable, ScrollView, useColorScheme, View } from 'react-native';
import { type Beskjed, useHar, useKilde } from './data';
import { Filbilde } from './kan';
import type { FlisProps, FlisType } from './typer';
import { Streker, type Tegning } from './kjente2/tegning';
import { erMer, FELLES_VALG, Felt, FONT, FYLL, Ikon, Kn, Krymp, naar, paa, personFarge, Ramme, Skjold, type Stil, st, Symbolknapp, tallValg, tekstValg, Tomt, Tx, useAngre, useBlekk, useBorte, useNa, Vent } from './kjente2/verktoy';

type B = Beskjed & { tegning?: Tegning; festet?: boolean; lyd?: string; bilde?: string };
const LAPPER = ['#FFF08A', '#FFC9DE', '#BFE8FF', '#CDF2B8', '#FFD9A8'];
const lappFarge = (b: B) => LAPPER[[...b.id].reduce((a, c) => a + c.charCodeAt(0), 0) % LAPPER.length];

function Beskjeder(p: FlisProps) {
  const k = useKilde('beskjeder');
  const na = useNa(60000);
  const { gjor, bobla } = useAngre();
  const [alleApen, settAlle] = useState(false), [skriver, settSkriver] = useState(false), harLyd = useHar('beskjed.spill');
  const mork = useColorScheme() === 'dark';
  const look = tekstValg(p.valg.utseende, 'tradisjonell');
  const hvem = tekstValg(p.valg.hvem, 'alle'), forsvinn = tekstValg(p.valg.forsvinn, 'aldri');
  const mer = erMer(p, ['tradisjonell', 'livlig']);
  const kilden = (k.data ?? []) as B[];
  const borte = useBorte(kilden.map((b) => b.id));
  const forTidlig = new Date(na).getHours() < tallValg(p.valg.fraKl, 0);
  const passer = forTidlig ? [] : kilden.filter((b) => (hvem === 'alle' || b.fra === hvem) && (b.festet || forsvinn === 'aldri' || (forsvinn === 'lest' ? !b.sett : na - b.tid < 86400000)))
    .sort((a, b) => (mer ? Number(a.sett) - Number(b.sett) : 0) || Number(!!b.festet) - Number(!!a.festet) || b.tid - a.tid);
  const lest = useStaa(kilden, (b) => !!b.sett, () => passer, forsvinn === 'lest' ? UT_TID : PAUSE);
  const beskjeder = borte.vis(lest.vis);
  const fjern = async (b: B) => { if (!borte.ta(b.id)) return; const s = await gjor('beskjed.fjern', { id: b.id }, 'Beskjeden er tatt bort'); if (!s.ok) borte.tilbake(b.id); };
  const hjerte = (b: B) => gjor('beskjed.hjerte', { id: b.id, paa: !b.hjerte }, b.hjerte ? 'Hjertet er tatt bort' : 'Hjerte sendt');
  const fest = (b: B) => gjor('beskjed.fest', { id: b.id, paa: !b.festet }, b.festet ? 'Lappen er løsnet' : 'Lappen er festet øverst');
  const gjort: Handlinger = { fjern, hjerte, fest, sett: (b) => gjor('beskjed.sett', { id: b.id }, 'Merket som lest'), spill: (b) => gjor('beskjed.spill', { id: b.id }) };
  const lapp = look === 'lapp' || look === 'vegg';
  const forste = beskjeder[0];
  const stil: Stil = lapp ? { slag: 'naken' } : look === 'livlig' ? { slag: 'farge', farger: ['#9E2466', '#DB4D87'] } : look === 'kort' ? { slag: 'papir', farge: '#FFF7F2' } : { slag: 'system' };
  const tittel = !p.stor && forste && !lapp && !alleApen ? `Beskjed fra ${forste.fra} · ${naar(forste.tid, na)}` : 'Beskjeder';

  let inni: ReactNode;
  if (k.status !== 'klar') inni = <Vent kilde={k} navn="beskjedene" koble="beskjeder" ikon="message.fill" tekst="Lapper dere legger igjen til hverandre" p={p} />;
  else if (!beskjeder.length) inni = <Tomt tekst="Ingen beskjeder." ikon={lapp ? 'heart.fill' : undefined} />;
  else if (p.stor) inni = <Vegg erPaa={(id: string) => borte.erPaa(id) || (forsvinn === 'lest' && lest.holdt(id))} alle={beskjeder} na={na} gjort={gjort} skjev={paa(p.valg.skjev, true)} lapper={look !== 'tradisjonell' && look !== 'livlig'} b={p.bredde - 32} h={p.hoyde - 84} />;
  else if (lapp) {
    const kol = p.b > 1 ? 2 : 1, rekker = Math.max(1, Math.floor(p.h / 2 + 0.5));
    const antall = look === 'lapp' ? 1 : kol * (p.h === 1 ? 1 : p.h === 2 ? (p.b > 1 ? 1 : 2) : rekker);
    const vist = beskjeder.slice(0, antall), rk = Math.ceil(vist.length / kol);
    inni = (
      <View style={{ flex: 1, gap: 10 }}>
        {Array.from({ length: rk }, (_, r) => <View key={r} style={{ flex: 1, flexDirection: 'row', gap: 12 }}>{vist.slice(r * kol, r * kol + kol).map((b, i) => <Lapp key={b.id} b={b} na={na} skjev={paa(p.valg.skjev, true) ? (i + r) % 2 ? 1.6 : -1.6 : 0} gjort={gjort} maksimer={p.maksimer} gul={look === 'lapp'} />)}</View>)}
      </View>
    );
  } else if (alleApen && beskjeder.length > 1) {
    inni = (
        <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}><View style={{ gap: 14 }}>{beskjeder.map((b) => <View key={b.id} style={{ gap: 3 }}><Tx str={15} svak>{`${b.fra} · ${naar(b.tid, na)}`}</Tx>{b.tekst ? <Tx str={21} v="600">{b.tekst}</Tx> : null}{b.tegning ? <Tegn t={b.tegning} b={p.bredde - 32} h={160} /> : null}{b.bilde ? <Filbilde id={b.bilde} style={{ height: 160, borderRadius: 14 }} /> : null}</View>)}</View></ScrollView>
    );
  } else {
    inni = (
      <>
        {forste.tekst ? <Krymp tekst={forste.tekst} storrelser={mer && p.h > 1 ? [60, 50, 42, 36, 30, 25, 22, 19] : [36, 30, 25, 22, 19]} v="600" font={look === 'kort' ? FONT.serif : undefined} maksimer={p.maksimer} /> : null}
        {forste.bilde ? <Filbilde id={forste.bilde} style={{ flex: 1, borderRadius: 14 }} /> : null}
        {forste.tegning ? <Tegn t={forste.tegning} b={p.bredde - 32} h={p.hoyde - (p.h > 1 ? 120 : 70)} /> : null}
        {(forste.lyd && harLyd) || (look === 'kort' && p.h > 1) ? (
          <View style={[st.rad, { justifyContent: 'space-between' }]}>
            {forste.lyd && harLyd ? <Kn tekst="Hør" ikon="play.fill" trykk={() => gjort.spill(forste)} /> : <View />}
            {look === 'kort' && p.h > 1 ? <Symbolknapp ikon="heart.fill" navn={forste.hjerte ? 'Ta bort hjertet' : 'Send hjerte'} farge={forste.hjerte ? '#E0559A' : undefined} trykk={() => hjerte(forste)} /> : null}
          </View>
        ) : null}
      </>
    );
  }
  return (
    <Ramme p={p} stil={stil} ytre={lapp ? { backgroundColor: mork ? '#3A2B22' : '#B98B5E' } : undefined} bak={lapp ? <Kork b={p.bredde} h={p.hoyde} /> : undefined}
      aksent={stil.slag === 'system' ? '#E0407F' : undefined} ikon="heart.fill" tittel={lapp && !p.stor ? undefined : tittel} under={<>{!p.stor && !lapp && beskjeder.length > 1 && !paa(p.valg.bareSiste) ? <View style={{ position: 'absolute', right: 18, bottom: 18 }}><Symbolknapp ikon={alleApen ? 'chevron.up' : 'chevron.down'} navn={alleApen ? 'Bare den siste beskjeden' : 'Vis de eldre beskjedene'} str={18} farge="#98989F" trykk={() => settAlle(!alleApen)} /></View> : null}{bobla}</>} luft={lapp && !p.stor ? 18 : 16}
      hoyre={p.stor && k.status === 'klar' ? <Kn tekst="Ny beskjed" ikon="square.and.pencil" sterk trykk={() => settSkriver(!skriver)} /> : undefined}>
      {p.stor && skriver ? <Skriv gjor={gjor} ferdig={() => settSkriver(false)} /> : null}
      {inni}
    </Ramme>
  );
}

/** Det han har skrevet, blir stående om flisa lukkes før det er sendt */
let kladd = '';
function Skriv({ gjor, ferdig }: { gjor: ReturnType<typeof useAngre>['gjor']; ferdig: () => void }) {
  const profil = useKilde('skjerm').data?.profil ?? 'Tor', [tekst, sett] = useState(kladd), [til, settTil] = useState('Alle'), [sender, settSender] = useState(false);
  const heng = async () => {
    settSender(true);
    const k = await gjor('beskjed.ny', { tekst: tekst.trim(), til }, til === 'Alle' ? 'Beskjeden henger på veggen' : `Beskjeden til ${til} henger på veggen`);
    settSender(false);
    if (k.ok) { kladd = ''; ferdig(); }
  };
  return (
    <Skjold stil={{ gap: 12 }}>
      <Felt value={tekst} onChangeText={(x) => { kladd = x; sett(x); }} multiline autoFocus maxLength={1000} str={22} placeholder="Skriv en beskjed" accessibilityLabel="Beskjeden" style={{ minHeight: 96, textAlignVertical: 'top', padding: 14 }} />
      <View style={[st.rad, { gap: 8 }]}>
        <Tx str={16} svak>Til</Tx>{['Alle', 'Tor', 'Elisabeth'].filter((x) => x !== profil).map((x) => <Kn key={x} tekst={x} valgt={x === til} trykk={() => settTil(x)} />)}
        <View style={{ flex: 1 }} /><Kn tekst="Heng opp" ikon="paperplane.fill" sterk av={!tekst.trim() || sender} trykk={heng} />
      </View>
    </Skjold>
  );
}

type Handlinger = Record<'fjern' | 'hjerte' | 'fest' | 'sett' | 'spill', (b: B) => unknown>;

/** Svake prikker i korktavla */
function Kork({ b, h }: { b: number; h: number }) {
  return <View style={{ flex: 1 }}>{Array.from({ length: 46 }, (_, i) => <View key={i} style={{ position: 'absolute', left: (i * 173) % Math.max(1, b), top: (i * 101) % Math.max(1, h), width: 4 + (i % 3), height: 3, borderRadius: 2, backgroundColor: i % 2 ? 'rgba(255,255,255,.12)' : 'rgba(60,30,0,.16)' }} />)}</View>;
}

function Tegn({ t, b, h }: { t: Tegning; b: number; h: number }) {
  const f = useBlekk();
  const forhold = t.w / Math.max(t.h, 0.1), bredde = Math.min(b, h * forhold);
  // Svarte streker må synes på mørk flis
  return <View style={{ width: bredde, height: bredde / forhold, borderRadius: 10, backgroundColor: f.felt }}><Streker streker={t.strokes} b={bredde} h={bredde / forhold} blekk={(c) => (f.mork && /^#(0|1|2)/.test(c) ? '#fff' : c)} /></View>;
}

/** Gul lapp med tegnestift. Hjertet og stiften er knapper. */
function Lapp({ b, na, skjev, gjort, maksimer, fast, gul }: { b: B; na: number; skjev: number; gjort: Handlinger; maksimer?: () => void; fast?: boolean; gul?: boolean }) {
  const [mal, sett] = useState({ b: 0, h: 0 }), harLyd = useHar('beskjed.spill');
  const blekk = '#33291C';
  const liten = mal.h > 0 && mal.h < 150;
  return (
    <View onLayout={(e) => sett({ b: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height })}
      style={{ flex: 1, transform: [{ rotate: `${skjev}deg` }], backgroundColor: gul ? LAPPER[0] : lappFarge(b), borderRadius: 5, paddingHorizontal: 14, paddingTop: liten ? 10 : 18, paddingBottom: 8, shadowColor: '#000', shadowOpacity: 0.28, shadowRadius: 7, shadowOffset: { width: 0, height: 4 } }} pointerEvents="box-none">
      <View style={{ position: 'absolute', top: -5, left: '50%', width: 15, height: 15, borderRadius: 8, backgroundColor: personFarge(b.fra), borderWidth: 2, borderColor: 'rgba(255,255,255,.65)' }} />
      {b.tekst ? <Lapptekst tekst={b.tekst} maksimer={maksimer} /> : <View style={{ flex: 1 }}>{b.tegning && mal.b ? <Tegn t={b.tegning} b={mal.b - 28} h={mal.h - 64} /> : b.bilde ? <Filbilde id={b.bilde} style={{ flex: 1, borderRadius: 6 }} /> : null}</View>}
      <View style={[st.rad, { gap: 4 }]}>
        <Tx str={14} v="600" farge="rgba(51,41,28,.75)" font={FONT.hand} stil={{ flex: 1 }}>{`${b.fra} · ${naar(b.tid, na)}`}</Tx>
        {b.lyd && harLyd ? <Symbolknapp ikon="play.fill" navn="Hør beskjeden" farge={blekk} trykk={() => gjort.spill(b)} /> : null}
        {fast ? <><View style={{ width: 12 }} /><Symbolknapp ikon="pin.fill" navn={b.festet ? 'Løsne lappen' : 'Fest lappen øverst'} farge={b.festet ? '#C2410C' : 'rgba(51,41,28,.4)'} trykk={() => gjort.fest(b)} /><View style={{ width: 16 }} /><Symbolknapp ikon="archivebox" navn="Ta bort beskjeden" farge="rgba(51,41,28,.55)" trykk={() => gjort.fjern(b)} /><View style={{ width: 16 }} /></> : null}
        <Symbolknapp ikon={b.hjerte ? 'heart.fill' : 'heart'} navn={b.hjerte ? 'Ta bort hjertet' : 'Send hjerte'} farge={b.hjerte ? '#D6336C' : 'rgba(51,41,28,.4)'} trykk={() => gjort.hjerte(b)} />
      </View>
    </View>
  );
}
function Lapptekst({ tekst, maksimer }: { tekst: string; maksimer?: () => void }) { return <Krymp tekst={tekst} storrelser={[52, 44, 38, 32, 28, 24, 20, 17]} v="600" stil={{ color: '#33291C', fontFamily: FONT.hand }} maksimer={maksimer} />; }

/** Maksimert: alle beskjedene, med hjerte, fest og ta bort på hver */
function Vegg({ alle, na, gjort, skjev, lapper, b, h, erPaa }: { erPaa: (id: string) => boolean; alle: B[]; na: number; gjort: Handlinger; skjev: boolean; lapper: boolean; b: number; h: number }) {
  const f = useBlekk();
  const kol = alle.length === 1 ? 1 : lapper && alle.length > 4 ? 3 : 2, bredde = (b - (kol - 1) * 16) / kol, rekker = Math.ceil(alle.length / kol), hoyde = Math.max(250, (h - 12 - (rekker - 1) * 16) / rekker);
  return (
    <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 16, paddingTop: 10, paddingBottom: 12 }}>
        {alle.map((x, i) => lapper ? <GlidUt key={x.id} ut={erPaa(x.id)} stil={{ width: bredde, height: hoyde }}><Lapp b={x} na={na} skjev={skjev ? (i % 2 ? 1.2 : -1.2) : 0} gjort={gjort} fast /></GlidUt> : (
          <GlidUt key={x.id} ut={erPaa(x.id)}><View style={{ width: bredde, height: hoyde, backgroundColor: f.felt, borderRadius: 22, borderCurve: 'continuous', padding: 18, gap: 8 }}>
            <View style={st.rad}><View style={{ width: 12, height: 12, borderRadius: 6, backgroundColor: personFarge(x.fra) }} /><Tx str={16} v="600" svak stil={{ flex: 1 }}>{`${x.fra} · ${naar(x.tid, na)}`}</Tx>{x.festet ? <Ikon navn="pin.fill" str={16} farge={f.svak} /> : null}</View>
            {x.tekst ? <Krymp tekst={x.tekst} storrelser={[56, 48, 42, 36, 31, 27, 23, 20]} v="600" /> : null}
            {x.tegning ? <View style={{ flex: 1 }}><Tegn t={x.tegning} b={bredde - 36} h={hoyde - 140} /></View> : null}
            <View style={[st.brikker, { paddingTop: 4 }]}>
              {x.lyd ? <Kn tekst="Hør" ikon="play.fill" trykk={() => gjort.spill(x)} /> : null}
              <Kn tekst="Hjerte" ikon="heart.fill" valgt={!!x.hjerte} farge="#D6457F" trykk={() => gjort.hjerte(x)} />
              <Kn tekst={x.festet ? 'Løsne' : 'Fest'} ikon="pin.fill" trykk={() => gjort.fest(x)} />
              {!x.sett ? <Kn gjort tekst="Lest" ikon="checkmark" trykk={() => gjort.sett(x)} /> : null}
              <Kn tekst="Ta bort" ikon="archivebox" trykk={() => gjort.fjern(x)} />
            </View>
          </View></GlidUt>
        ))}
      </View>
    </ScrollView>
  );
}

export const beskjed: FlisType = {
  type: 'beskjed', navn: 'Beskjeder', ikon: 'message.fill', farge: '#DB4D87', under: 'Lapper til hverandre, med hjerte tilbake', kategori: 'Oss', b: 1, h: 1, populær: 88,
  kilder: ['beskjeder'], Flis: Beskjeder,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tradisjonell', mulige: [{ v: 'tradisjonell', navn: 'Rolig' }, { v: 'livlig', navn: 'Farget' }, { v: 'lapp', navn: 'Gul lapp' }, { v: 'vegg', navn: 'Mange lapper' }, { v: 'kort', navn: 'Kort' }] },
    { id: 'hvem', navn: 'Vis beskjeder fra', slag: 'ett', standard: 'alle', mulige: [{ v: 'alle', navn: 'Alle' }, { v: 'Tor', navn: 'Tor' }, { v: 'Elisabeth', navn: 'Elisabeth' }] },
    { id: 'forsvinn', navn: 'Forsvinner', slag: 'ett', standard: 'aldri', mulige: [{ v: 'aldri', navn: 'Når den tas bort' }, { v: 'lest', navn: 'Når den er lest' }, { v: 'dogn', navn: 'Etter et døgn' }] },
    { id: 'bareSiste', navn: 'Bare den siste', slag: 'bryter', standard: false },
    { id: 'skjev', navn: 'Lappene henger litt skjevt', slag: 'bryter', standard: true },
    { id: 'fraKl', navn: 'Vises fra klokka', slag: 'tall', min: 0, maks: 23, enhet: '.00', standard: 0 },
    FYLL, ...FELLES_VALG,
  ],
};
