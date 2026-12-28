import { Pressable, View } from 'react-native';
import { Rad, Spalte, Spalter, StilPaa, Tx } from './elisabeth-felles';
import { BLAD, DRAKT, form, Gjory, type GjoryKjoer, gjortIDag, Hvem, Maler, OppgaveRader, paaRom, romFarge, RomTegning, Tall, useHusket, valgt } from './gjory-felles';
import type { Rom, Status } from './gjory-regning';
import type { FlisProps, FlisType } from './typer';

// Forsiden i Gjøry: rommene som blader. Flaggermusene samler seg der noe bør gjøres.
const TOM: Status = { t: 'venter', igjen: 0, ruter: 0, bor: false };

function Blad({ x, r, maler, valgt: v, trykk, tett }: { x: GjoryKjoer; r: Rom; maler: boolean; valgt?: boolean; trykk: () => void; tett?: boolean }) {
  const l = x.r.sortert(x.r.aktive.filter((o) => o.rom_id === r.id)), bor = l.filter((m) => m.s.bor).length;
  return (
    <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={`${r.navn}, ${bor ? `${bor} bør gjøres` : 'i orden'}`} style={({ pressed }) => [{ flex: 1, backgroundColor: romFarge(x.r.romNr(r.id)), paddingHorizontal: 12, paddingVertical: tett ? 6 : 8, gap: 3 }, BLAD, v && { borderWidth: 3, borderColor: '#F6A985' }, pressed && { opacity: 0.7 }]}>
      <View style={{ flexDirection: 'row', alignItems: 'flex-start', gap: 6 }}>
        <Tx str={17} vekt="700" farge="#fff" style={{ flex: 1 }}>{r.navn}</Tx>
        {bor ? <View style={{ backgroundColor: '#FFF6F0', borderRadius: 6, paddingHorizontal: 8, marginRight: 5 }}><Tx str={16} vekt="700" farge="#4B1D3A">{bor}</Tx></View> : null}
      </View>
      {maler ? <View style={{ flex: 1, justifyContent: 'center' }}><Maler s={l[0]?.s ?? TOM} /></View> : <View style={{ flex: 1, minHeight: 0 }}><RomTegning type={r.type} antall={bor} /></View>}
    </Pressable>
  );
}

function Inni({ p, x }: { p: FlisProps; x: GjoryKjoer }) {
  const f = form(p), maler = valgt(p, 'utseende', 'tegning') === 'maler', { r } = x, bor = (id: string) => r.aktive.filter((o) => o.rom_id === id && r.status(o).bor).length;
  const orden = valgt(p, 'orden', 'mest') === 'mest' ? [...r.rom].sort((a, b) => bor(b.id) - bor(a.id)) : r.rom, [rom, velg] = useHusket(p, orden[0]?.id);
  const rutenett = (l: Rom[], kol: number, rader: number) => {
    const vis = l.slice(0, kol * rader), linjer = Array.from({ length: Math.ceil(vis.length / kol) }, (_, i) => vis.slice(i * kol, (i + 1) * kol));
    return <View style={{ flex: 1, gap: 8 }}>{linjer.map((lin, i) => <View key={i} style={{ flex: 1, flexDirection: 'row', gap: 8, minHeight: 0 }}>{lin.map((y) => <Blad key={y.id} x={x} r={y} maler={maler} tett={p.stor || p.h > 1} valgt={p.stor && y.id === rom} trykk={() => { velg(y.id); if (!p.stor) p.maksimer(); }} />)}{i && lin.length < kol ? Array.from({ length: kol - lin.length }, (_, n) => <View key={n} style={{ flex: 1 }} />) : null}</View>)}</View>;
  };
  if (f !== 'stor') { const kol = p.b === 1 ? 2 : 4, rader = p.h === 1 ? 1 : p.h === 2 ? 3 : 5; return rutenett(orden, kol, rader); }
  const n = r.romNr(rom ?? ''), her = r.rom[n], l = r.sortert(r.aktive.filter((o) => o.rom_id === her?.id)), ider = new Set(l.map((m) => m.o.id)), s = paaRom(romFarge(n)), kol = r.rom.length > 12 ? 3 : 2;
  return (
    <Spalter>
      <Spalte del={1.05}>{rutenett(orden, kol, Math.max(4, Math.ceil(r.rom.length / kol)))}</Spalte>
      <Spalte>
        <StilPaa stil={s}><View style={[{ flex: 1, backgroundColor: s.bak, padding: 18, gap: 10 }, BLAD]}>
          <Rad><Tx str={28} vekt="700" farge="#fff" style={{ flex: 1 }}>{her?.navn}</Tx><Hvem x={x} /></Rad>
          <OppgaveRader x={x} p={p} l={l} rom={false} />
          <Rad stil={{ justifyContent: 'space-evenly' }}><Tall n={gjortIDag(r, r.idag, (g) => ider.has(g.oppgave_id))} ord="gjort i dag" hjerte={r.innsats} /><Tall n={l.filter((m) => m.s.bor).reduce((a, m) => a + r.vekt(m.o.innsats), 0)} ord="igjen" hjerte={r.innsats} /></Rad>
        </View></StilPaa>
      </Spalte>
    </Spalter>
  );
}

export const gjory: FlisType = {
  type: 'gjory', navn: 'Gjøry', ikon: 'house.fill', farge: '#96477A', under: 'Rommene, og hvor det trengs', kategori: 'Hjemme', b: 1, h: 2, populær: 80, kilder: ['gjory'],
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tegning', mulige: [{ v: 'tegning', navn: 'Rommene tegnet' }, { v: 'maler', navn: 'Rommene med måler' }] },
    { id: 'orden', navn: 'Rekkefølge', slag: 'ett', standard: 'mest', mulige: [{ v: 'mest', navn: 'Der det trengs mest' }, { v: 'app', navn: 'Som i Gjøry' }] }, DRAKT,
  ],
  Flis: (p) => <Gjory p={p} tittel="Gjøry" hva="Rommene deres, og hvor det trengs">{(x) => <Inni p={p} x={x} />}</Gjory>,
};
