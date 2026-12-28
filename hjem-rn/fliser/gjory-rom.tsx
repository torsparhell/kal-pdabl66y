import { View } from 'react-native';
import { useKilde } from './data';
import { Flaggermus, Kn, Rad, Spalte, Spalter, StilPaa, Tx } from './elisabeth-felles';
import { BLAD, DRAKT, form, GjortKnapp, Gjory, type GjoryKjoer, gjortIDag, Hvem, MaanedGraf, OppgaveRader, paaRom, graffarge, romFarge, RomTegning, sumTekst, Tall, useHusket, valgt } from './gjory-felles';
import { type GjoryData, Regn } from './gjory-regning';
import type { FlisProps, FlisType } from './typer';

// Ett rom i detalj. Uten valg: rommet som trenger det mest akkurat nå.
function finn(r: Regn, id: string) { const bor = (x: string) => r.aktive.reduce((a, o) => a + (o.rom_id === x ? Math.max(0, r.status(o).ruter - 5) : 0), 0); return r.rom.find((x) => x.id === id) ?? [...r.rom].sort((a, b) => bor(b.id) - bor(a.id))[0]; }

function Inni({ p, x }: { p: FlisProps; x: GjoryKjoer }) {
  const f = form(p), { r } = x, fast = valgt(p, 'rom', ''), [id, velg] = useHusket(p, fast), rom = finn(r, p.stor ? id ?? fast : fast), tegning = valgt(p, 'utseende', 'tegning') === 'tegning';
  const l = r.sortert(r.aktive.filter((o) => o.rom_id === rom.id)), bor = l.filter((m) => m.s.bor), ider = new Set(l.map((m) => m.o.id)), farge = romFarge(r.romNr(rom.id));
  const tegn = <RomTegning type={rom.type} antall={bor.length} />, hode = bor.length ? `${bor.length} bør gjøres` : 'Alt er i orden';
  const tall = <><Tall n={gjortIDag(r, r.idag, (g) => ider.has(g.oppgave_id))} ord="gjort i dag" hjerte={r.innsats} str={18} /><Tall n={bor.reduce((a, m) => a + r.vekt(m.o.innsats), 0)} ord="igjen" hjerte={r.innsats} str={18} /></>;
  if (f === 'liten') return <Rad stil={{ flex: 1, gap: 12, alignItems: 'stretch' }}>{tegning || !bor[0] ? <View style={{ flex: 1 }}>{tegn}</View> : null}<View style={{ flex: 1, justifyContent: 'space-between' }}><View><Tx str={20} vekt="700">{rom.navn}</Tx><Tx str={15} svak>{bor[0]?.o.navn ?? hode}</Tx></View>{bor[0] ? <GjortKnapp x={x} m={bor[0]} /> : null}</View></Rad>;
  const topp = <Rad><View style={{ flex: 1 }}><Tx str={p.stor ? 30 : 22} vekt="700">{rom.navn}</Tx><Tx str={p.stor ? 18 : 15} svak>{hode}</Tx></View><Hvem x={x} navn={p.b > 1} /></Rad>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 16, alignItems: 'stretch' }}><View style={{ flex: 0.6 }}>{topp}{tegning ? <View style={{ flex: 1 }}>{tegn}</View> : null}</View><View style={{ flex: 1 }}><OppgaveRader x={x} p={p} l={l} rom={false} /></View></Rad>;
  if (f === 'hoy') return <>{topp}{tegning && p.h > 2 ? <View style={{ height: 140 }}>{tegn}</View> : null}<OppgaveRader x={x} p={p} l={l} rom={false} /></>;
  if (f === 'midt') return <Rad stil={{ flex: 1, gap: 22, alignItems: 'stretch' }}><View style={{ flex: 0.8, gap: 10 }}>{topp}{tegning ? <View style={{ flex: 1 }}>{tegn}</View> : <View style={{ flex: 1 }} />}<Rad stil={{ justifyContent: 'space-between' }}>{tall}</Rad></View><View style={{ flex: 1 }}><OppgaveRader x={x} p={p} l={l} rom={false} /></View></Rad>;
  const m = r.idag.slice(0, 7), her = new Regn({ ...r.d, historikk: r.d.historikk.filter((g) => ider.has(g.oppgave_id)) }, r.idag), med = her.personerI(her.iMaaned(m)), v = her.perDag(m, med), sum = v.reduce((a, y) => a + y.reduce((b, c) => b + c, 0), 0);
  return (
    <>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>{r.rom.map((y) => <Kn key={y.id} tekst={y.navn} paa={y.id === rom.id} trykk={() => { velg(y.id); if (fast) p.settValg({ rom: y.id }); }} />)}</View>
      <Spalter>
        <Spalte del={0.85}>{topp}<View style={{ flex: 1.1, minHeight: 0 }}>{tegn}</View><StilPaa stil={{ ...paaRom(farge), linje: 'rgba(255,255,255,.35)' }}><View style={[{ flex: 1, backgroundColor: 'rgba(0,0,0,.18)', padding: 14, gap: 6 }, BLAD]}><Tx str={17} vekt="700">{sum ? sumTekst(r, sum, m) : 'Ikke gjort noe her denne måneden'}</Tx>{sum ? <MaanedGraf verdier={v} farger={med.map(graffarge)} slag="samlet" til={Number(r.idag.slice(8, 10))} enkel /> : <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Flaggermus str={90} farge="rgba(255,255,255,.5)" /></View>}</View></StilPaa></Spalte>
        <Spalte><OppgaveRader x={x} p={p} l={l} rom={false} /><Rad stil={{ justifyContent: 'space-between' }}>{tall}{fast === rom.id ? <Kn ikon="arrow.uturn.backward" tekst="Vis der det trengs" trykk={() => p.settValg({ rom: '' })} /> : <Kn ikon="pin.fill" tekst="Vis alltid dette" trykk={() => p.settValg({ rom: rom.id })} />}</Rad></Spalte>
      </Spalter>
    </>
  );
}

function Flis(p: FlisProps) {
  const d = (useKilde('gjory') as { data?: GjoryData }).data, fast = valgt(p, 'rom', '');
  // Flisa har fargen til rommet, som i appen
  const r = d ? new Regn(d, new Date().toISOString().slice(0, 10)) : null, farge = r?.rom.length ? romFarge(r.romNr(finn(r, fast).id)) : ROM_STD;
  return <Gjory p={p} tittel="Gjøry" liste={farge} hva="Ett rom, med alt som gjøres der">{(x) => <Inni p={p} x={x} />}</Gjory>;
}
const ROM_STD = '#7F4488';
export const gjoryRom: FlisType = {
  type: 'gjory-rom', navn: 'Gjøry: ett rom', ikon: 'bed.double.fill', farge: '#6A4C93', under: 'Alt som gjøres i rommet du velger', kategori: 'Hjemme', b: 1, h: 2, populær: 72, kilder: ['gjory'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tegning', mulige: [{ v: 'tegning', navn: 'Med tegningen' }, { v: 'liste', navn: 'Bare lista' }] }, { id: 'rom', navn: 'Rom', slag: 'fra', kilde: 'gjory.rom' }, DRAKT],
  Flis,
};
