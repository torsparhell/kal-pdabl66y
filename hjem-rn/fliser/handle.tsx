import { Pressable, ScrollView, View } from 'react-native';
import { type Punkt, useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { FELLES_VALG, HeleRader, Ikon, Kn, paa, personFarge, Ramme, type Stil, st, Symbolknapp, tekstValg, Tomt, Tx, useAngre, useBlekk, useBorte, Vent } from './kjente2/verktoy';
import { AVDELINGER, vare } from './kjente2/varer';

const FARGER: [string, string] = ['#1A6B3D', '#339954'];

function Handle(p: FlisProps) {
  const k = useKilde('handleliste');
  const pleier = useKilde('handleliste.pleier');
  const { gjor, bobla } = useAngre();
  const alle: Punkt[] = (k.data ?? []).filter((v) => !v.ferdig);
  const borte = useBorte(alle.map((v) => v.id));
  const synlige = alle.filter((v) => !borte.erBorte(v.id));
  const look = tekstValg(p.valg.utseende, 'tradisjonell');
  const butikk = p.stor && paa(p.valg.butikkmodus);
  const etterButikk = butikk || tekstValg(p.valg.sortering, 'ny') === 'butikk';
  const varer = etterButikk ? synlige.map((v, i) => ({ v, i })).sort((a, b) => vare(a.v.tekst).avdeling - vare(b.v.tekst).avdeling || a.i - b.i).map((x) => x.v) : synlige;
  const kryss = async (v: Punkt) => {
    borte.ta(v.id);
    const s = await gjor('handleliste.kryss', { id: v.id }, `${v.tekst} er krysset av`);
    if (!s.ok) borte.tilbake(v.id);
  };
  const brikker: string[] = (pleier.data ?? []).map((x: { tekst: string }) => x.tekst).filter((t: string) => !alle.some((v) => v.tekst.toLowerCase() === t.toLowerCase()));
  const leggTil = (tekst: string) => gjor('handleliste.leggTil', { tekst }, `${tekst} er på lista`);
  const stil: Stil = look === 'tradisjonell' ? { slag: 'system' } : look === 'kassalapp' ? { slag: 'papir', farge: '#FBFAF4' } : { slag: 'farge', farger: FARGER };
  const symbol = paa(p.valg.symbol) || look === 'ruter';
  const tett = paa(p.valg.tett) && !butikk;
  const rad = (v: Punkt, str = tett ? 18 : 22) => <Vare key={v.id} v={v} str={str} symbol={symbol} hvem={paa(p.valg.hvem)} tett={tett} papir={look === 'kassalapp'} trykk={() => kryss(v)} />;

  const pleierRad = (n: number) => (brikker.length ? (
    <View style={{ gap: 6 }}>
      {p.stor ? <Tx str={16} v="700" svak>Pleier å kjøpe</Tx> : null}
      <View style={st.brikker}>{brikker.slice(0, n).map((t) => <Kn key={t} tekst={t} ikon="plus" trykk={() => leggTil(t)} />)}</View>
    </View>
  ) : null);

  let inni;
  if (k.status !== 'klar') inni = <Vent kilde={k} navn="handlelista" ikon="cart.fill" tekst="Varene dere skal ha, med avkryssing" koble="handleliste" p={p} />;
  else if (!varer.length) inni = <><Tomt tekst="Ingenting å handle." />{p.stor || p.h > 1 ? pleierRad(p.stor ? 12 : 3) : null}</>;
  else if (p.stor) inni = <Stor varer={varer} rad={rad} butikk={butikk} grupper={etterButikk} b={p.bredde} pleier={pleierRad(butikk ? 6 : 12)} ruter={look === 'ruter'} kryss={kryss} />;
  else if (look === 'ruter') inni = <Ruter varer={varer} b={p.bredde - 32} h={p.hoyde - 66} kryss={kryss} maksimer={p.maksimer} />;
  else {
    // To rader i bredden når flisa er bred, så plassen brukes
    const kol = p.b > 1 ? 2 : 1;
    const rader = kol === 1 ? varer.map((v) => ({ id: v.id, rad: rad(v) })) : varer.filter((_, i) => i % 2 === 0).map((v, i) => ({ id: v.id, rad: <View style={{ flexDirection: 'row', gap: 16 }}><View style={{ flex: 1 }}>{rad(v)}</View><View style={{ flex: 1 }}>{varer[i * 2 + 1] ? rad(varer[i * 2 + 1]) : null}</View></View> }));
    inni = (
      <>
        <HeleRader rader={rader} maksimer={p.maksimer} resten={(n) => `og ${varer.length - (rader.length - n) * kol} til`} />
        {paa(p.valg.pleier) && p.h > 1 ? pleierRad(p.b > 1 ? 5 : 2) : null}
      </>
    );
  }
  return (
    <Ramme p={p} stil={stil} aksent={look === 'tradisjonell' ? '#2E9E4F' : undefined} ikon="cart.fill" tittel={varer.length ? `Handleliste · ${varer.length}` : 'Handleliste'} under={bobla} skrift={look === 'kassalapp' ? 'American Typewriter' : undefined}
      hoyre={k.status === 'klar' ? <Symbolknapp ikon="plus" navn="Ny vare" trykk={() => gjor('handleliste.ny', {})} /> : undefined}>
      {inni}
    </Ramme>
  );
}

function Vare({ v, str, symbol, hvem, tett, papir, trykk }: { v: Punkt; str: number; symbol: boolean; hvem: boolean; tett: boolean; papir: boolean; trykk: () => void }) {
  const b = useBlekk();
  return (
    <Pressable onPress={trykk} accessibilityRole="checkbox" accessibilityState={{ checked: false }} accessibilityLabel={`Kryss av ${v.tekst}`}
      style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: Math.max(44, str * 1.9), paddingVertical: tett ? 0 : 3 }, papir && { borderBottomWidth: 1, borderStyle: 'dashed', borderBottomColor: b.strek }, pressed && { opacity: 0.5 }]}>
      <Ikon navn="circle" str={str * 1.08} farge={b.svak} />
      {symbol ? <Tx str={str * 1.1}>{vare(v.tekst).symbol}</Tx> : null}
      <Tx str={str} v="500" stil={{ flex: 1 }}>{v.tekst}</Tx>
      {hvem && v.av ? <View accessibilityLabel={`Lagt til av ${v.av}`} style={{ width: 11, height: 11, borderRadius: 6, backgroundColor: personFarge(v.av) }} /> : null}
    </Pressable>
  );
}

/** Store ruter med symbol. Bare hele ruter, den siste sier hvor mange som ikke fikk plass. */
function Ruter({ varer, b, h, kryss, maksimer, rull }: { varer: Punkt[]; b: number; h: number; kryss: (v: Punkt) => void; maksimer?: () => void; rull?: boolean }) {
  const f = useBlekk();
  const kol = Math.max(3, Math.round(b / 116)), bredde = (b - (kol - 1) * 8) / kol;
  const rekker = Math.max(1, Math.floor((h + 8) / 96)), hoyde = rull ? 104 : (h - (rekker - 1) * 8) / rekker;
  const plass = rull ? Infinity : kol * rekker;
  const n = varer.length > plass ? plass - 1 : varer.length;
  const rute = { width: bredde, height: hoyde, borderRadius: 16, borderCurve: 'continuous' as const, backgroundColor: f.felt, alignItems: 'center' as const, justifyContent: 'center' as const, padding: 6 };
  return (
    <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>
      {varer.slice(0, n).map((v) => (
        <Pressable key={v.id} onPress={() => kryss(v)} accessibilityRole="checkbox" accessibilityState={{ checked: false }} accessibilityLabel={`Kryss av ${v.tekst}`} style={({ pressed }) => [rute, pressed && { opacity: 0.5 }]}>
          <Tx str={Math.min(38, hoyde * 0.38)}>{vare(v.tekst).symbol}</Tx>
          <Tx str={v.tekst.length > 14 ? 14 : 16} v="600" midt>{v.tekst}</Tx>
        </Pressable>
      ))}
      {n < varer.length ? <Pressable onPress={maksimer} accessibilityRole="button" style={rute}><Tx str={24} v="800">{`+${varer.length - n}`}</Tx><Tx str={15} svak>til</Tx></Pressable> : null}
    </View>
  );
}

function Stor({ varer, rad, butikk, grupper, b, pleier, ruter, kryss }: { varer: Punkt[]; rad: (v: Punkt, str?: number) => React.ReactNode; butikk: boolean; grupper: boolean; b: number; pleier: React.ReactNode; ruter: boolean; kryss: (v: Punkt) => void }) {
  const deler = grupper ? AVDELINGER.map((navn, i) => ({ navn, varer: varer.filter((v) => vare(v.tekst).avdeling === i) })).filter((d) => d.varer.length) : [{ navn: '', varer }];
  const kol = butikk ? 2 : grupper ? 3 : Math.min(3, Math.max(2, Math.ceil(varer.length / 9)));
  // Fordel avdelingene på kolonnene uten å dele en avdeling. Uten avdelinger deles lista likt.
  const kolonner: { navn: string; varer: Punkt[] }[][] = Array.from({ length: kol }, () => []);
  if (grupper) { const hoyde = Array(kol).fill(0); for (const d of deler) { const i = hoyde.indexOf(Math.min(...hoyde)); kolonner[i].push(d); hoyde[i] += d.varer.length + 1; } }
  else { const per = Math.max(6, Math.ceil(varer.length / kol)); for (let i = 0; i < kol; i++) { const d = varer.slice(i * per, (i + 1) * per); if (d.length) kolonner[i].push({ navn: '', varer: d }); } }
  return (
    <>
      <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}>
        {ruter && !butikk ? <Ruter varer={varer} b={b - 32} h={0} kryss={kryss} rull /> : (
          <View style={{ flexDirection: 'row', gap: 26, paddingTop: 6 }}>
            {kolonner.map((k, i) => <View key={i} style={{ flex: 1, gap: 14 }}>{k.map((d) => <View key={d.navn}>{d.navn ? <Tx str={16} v="700" svak>{d.navn}</Tx> : null}{d.varer.map((v) => rad(v, butikk ? 36 : kol === 2 ? 30 : 24))}</View>)}</View>)}
          </View>
        )}
      </ScrollView>
      {pleier}
    </>
  );
}

export const handle: FlisType = {
  type: 'handle', navn: 'Handleliste', ikon: 'cart.fill', farge: '#339954', under: 'Den felles handlelista, med avkryssing', kategori: 'Mat og lister', b: 1, h: 2, populær: 96,
  kilder: ['handleliste', 'handleliste.pleier'], Flis: Handle,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tradisjonell', mulige: [{ v: 'tradisjonell', navn: 'Rolig' }, { v: 'livlig', navn: 'Farget' }, { v: 'ruter', navn: 'Store ruter' }, { v: 'kassalapp', navn: 'Kassalapp' }] },
    { id: 'sortering', navn: 'Rekkefølge', slag: 'ett', standard: 'ny', mulige: [{ v: 'ny', navn: 'Som lista' }, { v: 'butikk', navn: 'Som i butikken' }] },
    { id: 'symbol', navn: 'Symbol på hver vare', slag: 'bryter', standard: false },
    { id: 'pleier', navn: 'Vis «Pleier å kjøpe» på liten flis', slag: 'bryter', standard: false },
    { id: 'hvem', navn: 'Farge etter hvem som la til', slag: 'bryter', standard: false },
    { id: 'tett', navn: 'Tett liste', slag: 'bryter', standard: false },
    { id: 'butikkmodus', navn: 'Kjempestor skrift når den er stor', slag: 'bryter', standard: false },
    ...FELLES_VALG,
  ],
};
