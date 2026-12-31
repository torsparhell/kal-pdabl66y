import { feir, GlidUt, Hake } from '../kryss';
import { Pressable, ScrollView, View } from 'react-native';
import { type Punkt, useKilde } from './data';
import { RULLVALG, useRull } from './rulleliste';
import type { FlisProps, FlisType } from './typer';
import { erMer, FELLES_VALG, FYLL, iKolonner, Ikon, Kn, Liste, paa, personFarge, Ramme, Resten, type Stil, st, Symbolknapp, tekstValg, Tomt, Tx, useAngre, useBlekk, useBorte, Vent } from './kjente2/verktoy';
import { AVDELINGER, vare } from './kjente2/varer';

const FARGER: [string, string] = ['#1A6B3D', '#339954'];

function Handle(p: FlisProps) {
  const k = useKilde('handleliste');
  const pleier = useKilde('handleliste.pleier');
  const { gjor, bobla } = useAngre();
  const alle: Punkt[] = (k.data ?? []).filter((v) => !v.ferdig);
  const borte = useBorte(alle.map((v) => v.id));
  const synlige = borte.vis(alle);
  const look = tekstValg(p.valg.utseende, 'tradisjonell');
  const butikk = p.stor && paa(p.valg.butikkmodus);
  const etterButikk = butikk || tekstValg(p.valg.sortering, 'ny') === 'butikk';
  const varer = etterButikk ? synlige.map((v, i) => ({ v, i })).sort((a, b) => vare(a.v.tekst).avdeling - vare(b.v.tekst).avdeling || a.i - b.i).map((x) => x.v) : synlige;
  const kryss = async (v: Punkt) => {
    if (!borte.ta(v.id)) return;
    const s = await gjor('handleliste.kryss', { id: v.id }, `${v.tekst} er krysset av`);
    if (!s.ok) borte.tilbake(v.id);
  };
  const brikker: string[] = (pleier.data ?? []).map((x: { tekst: string }) => x.tekst).filter((t: string) => !alle.some((v) => v.tekst.toLowerCase() === t.toLowerCase()));
  const leggTil = (tekst: string) => gjor('handleliste.leggTil', { tekst }, `${tekst} er på lista`);
  const stil: Stil = look === 'tradisjonell' ? { slag: 'system' } : look === 'kassalapp' ? { slag: 'papir', farge: '#FBFAF4' } : { slag: 'farge', farger: FARGER };
  const mer = erMer(p, ['tradisjonell', 'livlig']);
  const rull = useRull(p.valg), rest = (n: number) => <Resten tekst={`og ${n} til`} trykk={p.maksimer} />;
  const symbol = paa(p.valg.symbol) || look === 'ruter';
  const tett = paa(p.valg.tett) && !butikk;
  const rad = (v: Punkt, str = tett ? 18 : 22, hoyde: number | undefined = p.trang ? 38 : undefined) => <Vare key={v.id} ut={borte.erPaa(v.id)} v={v} str={str} hoyde={hoyde} symbol={symbol} hvem={paa(p.valg.hvem)} tett={tett} papir={look === 'kassalapp'} trykk={() => kryss(v)} />;

  const pleierRad = (n: number) => (brikker.length ? <View style={st.brikker}>{brikker.slice(0, n).map((t) => <Kn key={t} tekst={t} ikon="plus" trykk={() => leggTil(t)} />)}</View> : null);

  let inni;
  if (k.status !== 'klar') inni = <Vent kilde={k} navn="handlelista" ikon="cart.fill" tekst="Varene dere skal ha, med avkryssing" koble="handleliste" p={p} />;
  else if (!varer.length) inni = <><Tomt tekst="Ingenting å handle." />{mer && (p.stor || p.h > 1) ? pleierRad(p.stor ? 12 : 3) : null}</>;
  else if (p.stor) inni = <Stor varer={varer} rad={rad} butikk={butikk} grupper={etterButikk} b={p.bredde - 32} h={p.hoyde - 60} pleier={butikk ? [] : brikker} leggTil={leggTil} ruter={look === 'ruter'} kryss={kryss} erPaa={borte.erPaa} />;
  else if (look === 'ruter') inni = <Ruter erPaa={borte.erPaa} varer={varer} b={p.bredde - 32} h={p.hoyde - 66} kryss={kryss} rull={rull} rest={rest} />;
  else {
    // To i bredden når flisa er bred, så plassen brukes
    const kol = p.b > 1 && mer ? 2 : 1;
    inni = (
      <>
        <Liste rader={iKolonner(varer, kol, (v) => rad(v))} rull={rull} rest={rest} />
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

function Vare({ v, str, hoyde, symbol, hvem, tett, papir, trykk, ut }: { ut: boolean; v: Punkt; str: number; hoyde?: number; symbol: boolean; hvem: boolean; tett: boolean; papir: boolean; trykk: () => void }) {
  const b = useBlekk();
  return (
    <GlidUt ut={ut}><Pressable onPress={(e) => { if (!ut) feir(e); trykk(); }} accessibilityRole="checkbox" accessibilityState={{ checked: ut }} accessibilityLabel={`Kryss av ${v.tekst}`}
      style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: hoyde ?? Math.max(44, str * 1.9), paddingVertical: tett ? 0 : 3 }, papir && { borderBottomWidth: 1, borderStyle: 'dashed', borderBottomColor: b.strek }, pressed && { opacity: 0.5 }]}>
      <Hake paa={ut}><Ikon navn={ut ? 'checkmark.circle.fill' : 'circle'} str={str * 1.08} farge={ut ? '#34C759' : b.svak} /></Hake>
      {symbol ? <Tx str={str * 1.1}>{vare(v.tekst).symbol}</Tx> : null}
      <Tx str={str} v="500" stil={{ flex: 1 }}>{v.tekst}</Tx>
      {hvem && v.av ? <View accessibilityLabel={`Lagt til av ${v.av}`} style={{ width: 11, height: 11, borderRadius: 6, backgroundColor: personFarge(v.av) }} /> : null}
    </Pressable></GlidUt>
  );
}

/** Store ruter med symbol. `alt`: stor visning, der alle vises. */
function Ruter({ varer, b, h, kryss, rull, rest, alt, erPaa }: { erPaa: (id: string) => boolean; varer: Punkt[]; b: number; h: number; kryss: (v: Punkt) => void; rull?: boolean; rest?: (n: number) => React.ReactNode; alt?: boolean }) {
  const f = useBlekk(), rekker = Math.max(1, Math.floor((h + 8) / 96));
  let kol = Math.max(3, Math.round(b / 116));
  // Står det bare én utenfor, blir rutene litt smalere, så den også får plass
  if (!alt && !rull && varer.length - kol * rekker === 1) kol++;
  const flere = varer.length > kol * rekker, bredde = (b - (kol - 1) * 8) / kol, hoyde = alt ? 104 : rull && flere ? Math.floor((h - rekker * 8) / (rekker + 0.5)) : Math.floor((h - (flere && !rull ? 24 : 0) - (rekker - 1) * 8) / rekker);
  const rader = Array.from({ length: Math.ceil(varer.length / kol) }, (_, i) => varer.slice(i * kol, i * kol + kol)).map((r) => ({ id: r[0].id, n: r.length, rad: (
    <View style={{ flexDirection: 'row', gap: 8 }}>{r.map((v) => (
      <GlidUt key={v.id} ut={erPaa(v.id)}><Pressable onPress={(e) => { if (!erPaa(v.id)) feir(e); kryss(v); }} accessibilityRole="checkbox" accessibilityState={{ checked: erPaa(v.id) }} accessibilityLabel={`Kryss av ${v.tekst}`} style={({ pressed }) => [{ width: bredde, height: hoyde, borderRadius: 16, borderCurve: 'continuous', backgroundColor: f.felt, alignItems: 'center', justifyContent: 'center', padding: 6 }, pressed && { opacity: 0.5 }]}>
        <Hake paa={erPaa(v.id)}>{erPaa(v.id) ? <Ikon navn="checkmark.circle.fill" str={Math.min(38, hoyde * 0.38)} farge="#34C759" /> : <Tx str={Math.min(38, hoyde * 0.38)}>{vare(v.tekst).symbol}</Tx>}</Hake>
        <Tx str={v.tekst.length > 14 ? 14 : 16} v="600" midt>{v.tekst}</Tx>
      </Pressable></GlidUt>
    ))}</View>
  ) }));
  return alt ? <View style={{ gap: 8 }}>{rader.map((r) => <View key={r.id}>{r.rad}</View>)}</View> : <Liste rader={rader} rull={!!rull} rest={rest} gap={8} />;
}

/** Maksimert: varene til venstre, så store som plassen tåler, og «Pleier å kjøpe» som store knapper til høyre */
function Stor({ varer, rad, butikk, grupper, b, h, pleier, leggTil, ruter, kryss, erPaa }: { erPaa: (id: string) => boolean; varer: Punkt[]; rad: (v: Punkt, str?: number, hoyde?: number) => React.ReactNode; butikk: boolean; grupper: boolean; b: number; h: number; pleier: string[]; leggTil: (t: string) => void; ruter: boolean; kryss: (v: Punkt) => void }) {
  const f = useBlekk(), panel = pleier.length ? Math.min(330, b * 0.32) : 0, B = b - (panel ? panel + 24 : 0);
  const deler = grupper ? AVDELINGER.map((navn, i) => ({ navn, varer: varer.filter((v) => vare(v.tekst).avdeling === i) })).filter((d) => d.varer.length) : [];
  const kol = grupper || varer.length > 7 ? 2 : 1, kolonner: { navn: string; varer: Punkt[] }[][] = Array.from({ length: kol }, () => []);
  // Fordel avdelingene på kolonnene uten å dele en avdeling. Uten avdelinger deles lista likt.
  if (grupper) { const sum = Array(kol).fill(0); for (const d of deler) { const i = sum.indexOf(Math.min(...sum)); kolonner[i].push(d); sum[i] += d.varer.length + 0.6; } }
  else { const per = Math.ceil(varer.length / kol); for (let i = 0; i < kol; i++) kolonner[i].push({ navn: '', varer: varer.slice(i * per, (i + 1) * per) }); }
  const rader = Math.max(...kolonner.map((k) => k.reduce((s, d) => s + d.varer.length + (d.navn ? 0.6 : 0), 0))), hoyde = Math.max(butikk ? 64 : 46, Math.min(96, h / rader)), str = Math.min(butikk ? 42 : 38, hoyde * 0.52), n = Math.min(pleier.length, 8), ph = Math.min(76, (h - 36 - (n - 1) * 8) / Math.max(1, n));
  return (
    <View style={{ flex: 1, flexDirection: 'row', gap: 24 }}>
      <ScrollView style={{ width: B }} showsVerticalScrollIndicator={false}>
        {ruter && !butikk ? <Ruter erPaa={erPaa} varer={varer} b={B} h={0} kryss={kryss} alt /> : <View style={{ flexDirection: 'row', gap: 26 }}>{kolonner.map((k, i) => <View key={i} style={{ flex: 1 }}>{k.map((d) => <View key={d.navn}>{d.navn ? <Tx str={Math.max(16, str * 0.55)} v="700" svak>{d.navn}</Tx> : null}{d.varer.map((v) => rad(v, str, hoyde))}</View>)}</View>)}</View>}
      </ScrollView>
      {panel ? (
        <View style={{ width: panel, gap: 8 }}>
          <Tx str={20} v="700">Pleier å kjøpe</Tx>
          {pleier.slice(0, n).map((t) => (
            <Pressable key={t} onPress={() => leggTil(t)} accessibilityRole="button" accessibilityLabel={`Legg ${t} på lista`} style={({ pressed }) => [st.rad, { height: ph, gap: 14, paddingHorizontal: 16, borderRadius: 20, borderCurve: 'continuous', backgroundColor: f.felt }, pressed && { opacity: 0.6 }]}>
              <Tx str={ph * 0.42}>{vare(t).symbol}</Tx><Tx str={Math.min(25, ph * 0.36)} v="600" stil={{ flex: 1 }}>{t}</Tx><Ikon navn="plus" str={22} farge={f.blekk} />
            </Pressable>
          ))}
        </View>
      ) : null}
    </View>
  );
}

export const handle: FlisType = {
  type: 'handle', navn: 'Handleliste', ikon: 'cart.fill', farge: '#339954', under: 'Den felles handlelista, med avkryssing', kategori: 'Mat og lister', b: 1, h: 2, populær: 96,
  kilder: ['handleliste', 'handleliste.pleier'], Flis: Handle,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tradisjonell', mulige: [{ v: 'tradisjonell', navn: 'Rolig' }, { v: 'livlig', navn: 'Farget' }, { v: 'ruter', navn: 'Store ruter' }, { v: 'kassalapp', navn: 'Kassalapp' }] },
    { id: 'sortering', navn: 'Rekkefølge', slag: 'ett', standard: 'ny', mulige: [{ v: 'ny', navn: 'Som lista' }, { v: 'butikk', navn: 'Som i butikken' }] },
    RULLVALG,
    { id: 'symbol', navn: 'Symbol på hver vare', slag: 'bryter', standard: false },
    { id: 'pleier', navn: 'Vis «Pleier å kjøpe» på liten flis', slag: 'bryter', standard: false },
    { id: 'hvem', navn: 'Farge etter hvem som la til', slag: 'bryter', standard: false },
    { id: 'tett', navn: 'Tett liste', slag: 'bryter', standard: false },
    { id: 'butikkmodus', navn: 'Kjempestor skrift når den er stor', slag: 'bryter', standard: false },
    FYLL, ...FELLES_VALG,
  ],
};
