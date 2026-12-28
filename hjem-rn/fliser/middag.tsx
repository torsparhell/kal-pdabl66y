import { useState } from 'react';
import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { bryter, dagerFra, Delt, Felt, FLATE, form, Ikon, isoDag, klokka, Kn, Knapper, Kolonne, Kolonner, naar, nyId, Plakat, pluss, Rad, Rader, Ramme, stokk, Stor, Tx, ukedag, useGjor, useK, useLager, uten, utseende, valgt } from './nye-felles';
import { type Rett, RETTER } from './nye-retter';
import type { FlisProps, FlisType } from './typer';

// Middag: hva dere skal ha, hvem som lager, og varene rett på handlelista. Uka føres på flisa.
type Dag = { rett: string; hvem?: string };
type Lager = { dager: Record<string, Dag>; retter: Rett[] };

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), l = useLager<Lager>('middag', { dager: {}, retter: [] }, g), vakter = useKilde('vakter').data;
  const idag = isoDag(na), [valgtDag, settValgt] = useState<string | null>(null), [runde, settRunde] = useState(0);
  const dag = valgtDag && valgtDag >= idag ? valgtDag : idag, alle = [...l.v.retter, ...RETTER], finn = (iso: string) => { const d = l.v.dager[iso]; return d ? { ...d, r: alle.find((x) => x.id === d.rett) } : null; };
  /** Kommer han hjem etter seks, eller er på jobb da, passer en rask rett */
  const sen = (iso: string) => !!vakter?.some((v) => isoDag(v.start) === iso && new Date(v.slutt).getTime() > new Date(v.start).setHours(17, 30));
  const nylig = new Set([-3, -2, -1, 1, 2, 3].map((n) => l.v.dager[pluss(dag, n)]?.rett));
  const bunke = stokk(alle, dag).filter((r) => r.id !== l.v.dager[dag]?.rett && !nylig.has(r.id) && (!sen(dag) || r.min <= 25)), kilde = bunke.length >= 3 ? bunke : alle;
  const tre = [0, 1, 2].map((i) => kilde[(runde * 3 + i) % kilde.length]);
  const velg = (r: Rett) => l.gjor(`${r.navn} ${naar(dag, na)}`, (x) => ({ ...x, dager: { ...Object.fromEntries(Object.entries(x.dager).filter(([d]) => dagerFra(na, d) > -30)), [dag]: { rett: r.id, hvem: x.dager[dag]?.hvem } } }));
  const hvem = (navn: string) => l.gjor(null, (x) => ({ ...x, dager: { ...x.dager, [dag]: { ...x.dager[dag], hvem: x.dager[dag]?.hvem === navn ? undefined : navn } } }));
  const d = finn(dag), i = finn(idag), im = finn(pluss(idag, 1));
  const handle = (r: Rett) => g.kjor(`${r.varer.length} varer er på handlelista`, 'handleliste.leggTil', { tekster: r.varer });
  const forslag = (r: Rett, stor = false) => <Kn key={r.id} fyll={!stor && f === 'bred'} ikon={r.ikon} tekst={r.navn} trykk={() => velg(r)} />;
  const byttKn = <Kn ikon="arrow.triangle.2.circlepath" navn="Vis tre andre retter" tekst={p.stor ? 'Vis tre andre' : undefined} trykk={() => settRunde(runde + 1)} />;
  const uke = Array.from({ length: 7 }, (_, n) => pluss(idag, n));
  const ukerad = (iso: string) => {
    const x = finn(iso);
    return (
      <Rad stil={{ minHeight: p.stor ? 50 : 34, gap: 10 }}>
        <Tx str={p.stor ? 18 : 16} vekt="700" svak style={{ width: (p.stor ? 88 : 78) * kk }}>{iso === idag ? 'I dag' : Stor(ukedag(iso))}</Tx>
        <View style={{ flex: 1 }}><Tx str={p.stor ? 20 : 17} vekt={x ? '700' : '500'} svak={!x}>{x?.r?.navn ?? (sen(iso) ? 'Noe raskt, sen vakt' : 'Ikke valgt')}</Tx>{p.stor && x?.hvem ? <Tx str={15} svak>{`${x.hvem} lager`}</Tx> : null}</View>
        {p.stor ? <Kn paa={iso === dag} ikon={iso === dag ? 'checkmark' : 'pencil'} navn={`Velg middag ${naar(iso, na)}`} trykk={() => { settValgt(iso); settRunde(0); }} /> : null}
      </Rad>
    );
  };
  const kk = useK(), oppskrift = bryter(p, 'oppskrift', true);
  return (
    <Ramme p={p} farge="#8F3A12" til="#B5621B" ikon="fork.knife" tittel="Middag" g={g}>
      {valgt(p, 'utseende', 'uke') === 'plakat' && !p.stor && i?.r ? (
        <Plakat p={p} bilde={(b) => <Ikon navn={i.r!.ikon} str={b * 0.8} farge="#FFE0B0" />} over="I kveld" stort={i.r.navn} under={i.hvem ? `${i.hvem} lager` : `Tar ${i.r.min} min`} knapp={<Kn ikon="cart.fill" tekst="Til handlelista" trykk={() => handle(i.r!)} />} />
      ) : f === 'liten' ? (
        i?.r ? <Rad stil={{ flex: 1, gap: 12 }}><View style={{ width: 70, height: 70, borderRadius: 35, backgroundColor: FLATE, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={i.r.ikon} str={38} farge="#FFE0B0" /></View><View style={{ flex: 1 }}><Tx str={24} vekt="800">{i.r.navn}</Tx><Tx str={16}>{i.hvem ? `${i.hvem} lager, ${i.r.min} min` : `Tar ${i.r.min} min`}</Tx></View></Rad>
          : <><Tx str={21} vekt="800">{sen(idag) ? 'Noe raskt i kveld?' : 'Hva frister i kveld?'}</Tx><View style={{ flex: 1 }} /><Rad stil={{ gap: 6 }}>{tre.slice(0, 2).map((r) => <Kn key={r.id} fyll tekst={r.navn} trykk={() => velg(r)} />)}{byttKn}</Rad></>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 18 }}>
          <View style={{ flex: 1 }}>{i?.r ? <><Tx str={30} vekt="800">{i.r.navn}</Tx><Tx str={17}>{i.hvem ? `${i.hvem} lager, ${i.r.min} min` : `Tar ${i.r.min} min`}</Tx></> : <Tx str={26} vekt="800">Hva frister i kveld?</Tx>}{im?.r ? <Tx str={16} svak>{`I morgen: ${im.r.navn}`}</Tx> : null}</View>
          <View style={{ flex: 1, gap: 6 }}>{i?.r ? <Kn ikon="cart.fill" tekst="Til handlelista" trykk={() => handle(i.r!)} /> : <Knapper>{tre.slice(0, 2).map((r) => forslag(r, true))}{byttKn}</Knapper>}</View>
        </Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne tittel="Uka">{uke.map((x) => <View key={x}>{ukerad(x)}</View>)}</Kolonne>
          <Kolonne tittel={Stor(naar(dag, na))}>
            <Tx str={34} vekt="800">{d?.r?.navn ?? (sen(dag) ? 'Noe raskt, sen vakt' : 'Hva frister?')}</Tx>
            {d?.r ? <><Knapper>{['Tor', 'Elisabeth'].map((n) => <Kn key={n} tekst={`${n} lager`} paa={d.hvem === n} trykk={() => hvem(n)} />)}</Knapper><Kn sterk ikon="cart.fill" tekst="Legg varene på handlelista" trykk={() => handle(d.r!)} /><Tx str={17} svak>{d.r.varer.join(', ')}</Tx></> : null}
            <Tx str={18} vekt="700" svak>{d?.r ? 'Eller bytt til' : 'Tre forslag'}</Tx>
            {tre.map((r) => <Rad key={r.id} stil={{ gap: 10 }}><View style={{ flex: 1 }}>{forslag(r, true)}</View><Tx str={16} svak>{`${r.min} min`}</Tx></Rad>)}
            {byttKn}
            <Felt hint="Ny rett" ferdig={(t) => { const r: Rett = { id: nyId(), navn: t, ikon: 'fork.knife', min: 30, varer: [], steg: [] }; l.gjor(`${t} ${naar(dag, na)}`, (x) => ({ dager: { ...x.dager, [dag]: { rett: r.id } }, retter: [...x.retter, r] })); }} />
          </Kolonne>
          {oppskrift && d?.r?.steg.length ? (
            <Kolonne tittel={`Slik gjør du, ${d.r.min} min`}>
              {d.r.steg.map((s, n) => <Rad key={n} stil={{ gap: 12, minHeight: 56 }}><Tx str={34} vekt="800" svak style={{ width: 30 * kk }}>{n + 1}</Tx><Tx str={21} style={{ flex: 1 }}>{s.tekst}</Tx>{s.min ? <Kn ikon="timer" tekst={`${s.min} min`} navn={`Start ${s.min} minutter`} trykk={() => g.kjor(`${s.min} minutter går, ferdig ${klokka(Date.now() + s.min! * 60000)}`, 'timer.start', { navn: s.tekst, minutter: s.min })} /> : null}</Rad>)}
            </Kolonne>
          ) : l.v.retter.length ? <Kolonne tittel="Egne retter">{l.v.retter.map((r) => <Rad key={r.id} stil={{ minHeight: 44 }}><Tx str={19} style={{ flex: 1 }}>{r.navn}</Tx><Kn ikon="xmark" navn={`Ta bort ${r.navn}`} trykk={() => l.gjor(`${r.navn} er tatt bort`, (x) => ({ ...x, retter: uten(x.retter, r.id) }))} /></Rad>)}</Kolonne> : null}
        </Kolonner>
      ) : f === 'midt' ? (
        <Delt venstre={<>{i?.r ? <View style={{ width: 84, height: 84, borderRadius: 42, backgroundColor: FLATE, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={i.r.ikon} str={46} farge="#FFE0B0" /></View> : null}<Tx str={34} vekt="800">{i?.r?.navn ?? 'Hva frister i kveld?'}</Tx>{i?.r ? <><Tx str={18}>{i.hvem ? `${i.hvem} lager, ${i.r.min} min` : `Tar ${i.r.min} min`}</Tx><Rad><Kn ikon="cart.fill" tekst="Til handlelista" trykk={() => handle(i.r!)} /></Rad></> : <Knapper>{tre.map((r) => forslag(r, true))}{byttKn}</Knapper>}</>} hoyre={<Rader p={p} rader={uke.slice(1).map((x) => ({ id: x, rad: ukerad(x) }))} />} />
      ) : (
        <>
          <Tx str={27} vekt="800">{i?.r?.navn ?? 'Hva frister i kveld?'}</Tx>
          {i?.r ? <Tx str={17}>{i.hvem ? `${i.hvem} lager, ${i.r.min} min` : `Tar ${i.r.min} min`}</Tx> : null}
          {i?.r ? <Rad><Kn ikon="cart.fill" tekst="Til handlelista" trykk={() => handle(i.r!)} /></Rad> : <Knapper>{tre.map((r) => forslag(r, true))}{byttKn}</Knapper>}
          <Rader p={p} rader={uke.slice(1).map((x) => ({ id: x, rad: ukerad(x) }))} />
        </>
      )}
    </Ramme>
  );
}

export const middag: FlisType = {
  type: 'middag', navn: 'Middag', ikon: 'fork.knife', farge: '#8F3A12', under: 'Uka, tre forslag og varene på handlelista', kategori: 'Mat og lister', b: 1, h: 2, populær: 89, kilder: ['lager.middag'],
  valg: [utseende(['uke', 'I kveld og uka'], ['plakat', 'Bare i kveld']), { id: 'oppskrift', navn: 'Vis stegene når den er stor', slag: 'bryter', standard: true }],
  Flis,
};
