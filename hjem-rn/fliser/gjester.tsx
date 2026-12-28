import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { Boks, bytt, dagerFra, dato, Felt, form, fraIso, Ikon, isoDag, Kn, Kolonne, Kolonner, Kort, Kryss, naar, nyId, omDager, Plakat, pluss, Rad, Rader, Ramme, Stor, Tx, useGjor, useLager, uten, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Gjester som kommer: hvem, når og hvilket rom. Velkomsten og gjesteboka er egne fliser.
type Gjest = { id: string; navn: string; fra: string; til: string; rom?: string; klart: string[] };
const KLART = ['Rent sengetøy', 'Håndklær', 'Rydde badet'];

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), l = useLager<{ gjester: Gjest[] }>('gjester', { gjester: [] }, g), idag = isoDag(na);
  const kommer = l.v.gjester.filter((x) => x.til >= idag).sort((a, b) => a.fra.localeCompare(b.fra)), forst = kommer[0];
  const endre = (id: string, h: (x: Gjest) => Gjest) => l.gjor(null, (v) => ({ gjester: bytt(v.gjester, id, h) }));
  const nar = (x: Gjest) => (x.fra <= idag ? `Her til ${naar(x.til, na)}` : Stor(naar(x.fra, na)));
  const rad = (x: Gjest) => <Rad stil={{ minHeight: 48, gap: 12 }}><Boks str={42} farge="#FFE0B0" rund><Tx str={20} vekt="800" style={{ color: '#5C3A10' }}>{x.navn.charAt(0).toUpperCase()}</Tx></Boks><View style={{ flex: 1 }}><Tx str={19} vekt="700">{x.navn}</Tx><Tx str={16} svak>{[nar(x), x.rom].filter(Boolean).join(' · ')}</Tx></View></Rad>;
  const ny = <Felt hint="Hvem kommer?" ferdig={(t) => l.gjor(`${t} kommer i morgen`, (v) => ({ gjester: [...v.gjester, { id: nyId(), navn: t, fra: pluss(idag, 1), til: pluss(idag, 2), klart: [] }] }))} />;
  return (
    <Ramme p={p} farge="#7A4B1E" til="#9A6530" ikon="figure.2.arms.open" tittel={kommer.length > 1 ? `Gjester: ${kommer.length} besøk` : 'Gjester'} g={g}>
      {valgt(p, 'utseende', 'liste') === 'plakat' && !p.stor && forst ? <Plakat p={p} bilde={(b) => <Ikon navn="figure.2.arms.open" str={b * 0.8} farge="#FFE0B0" />} over={forst.navn} stort={forst.fra <= idag ? 'Er her nå' : omDager(dagerFra(na, forst.fra))} under={nar(forst)} />
        : f === 'liten' || f === 'bred' ? (forst ? <Rad stil={{ flex: 1, gap: 14 }}><Ikon navn="figure.2.arms.open" str={52} farge="#FFE0B0" /><View style={{ flex: 1 }}><Tx str={25} vekt="800">{forst.navn}</Tx><Tx str={17}>{nar(forst)}</Tx>{forst.rom ? <Tx str={15} svak>{forst.rom}</Tx> : null}</View></Rad> : <><Tx str={21} vekt="800">Ingen gjester på vei</Tx><View style={{ flex: 1 }} />{ny}</>)
        : f === 'stor' ? (
          <Kolonner>
            <Kolonne del={2}>
              {kommer.map((x) => (
                <Kort key={x.id}>
                  <Rad><View style={{ flex: 1 }}>{rad(x)}</View><Kn ikon="xmark" navn={`Ta bort ${x.navn}`} trykk={() => l.gjor(`${x.navn} er tatt bort`, (v) => ({ gjester: uten(v.gjester, x.id) }))} /></Rad>
                  <Rad stil={{ flexWrap: 'wrap' }}>
                    <Tx str={17}>Kommer</Tx><Kn ikon="minus" navn="Kommer en dag før" trykk={() => endre(x.id, (y) => (pluss(y.fra, -1) < idag ? y : { ...y, fra: pluss(y.fra, -1), til: pluss(y.til, -1) }))} /><Tx str={18} vekt="800">{dato(x.fra)}</Tx><Kn ikon="plus" navn="Kommer en dag seinere" trykk={() => endre(x.id, (y) => ({ ...y, fra: pluss(y.fra, 1), til: pluss(y.til, 1) }))} />
                    <Tx str={17} style={{ marginLeft: 14 }}>Netter</Tx><Kn ikon="minus" navn="En natt mindre" trykk={() => endre(x.id, (y) => (y.til <= y.fra ? y : { ...y, til: pluss(y.til, -1) }))} /><Tx str={18} vekt="800">{dagerFra(fraIso(x.fra), x.til)}</Tx><Kn ikon="plus" navn="En natt til" trykk={() => endre(x.id, (y) => ({ ...y, til: pluss(y.til, 1) }))} />
                  </Rad>
                  <Felt key={'rom' + x.id + x.rom} ikon="bed.double.fill" hint="Hvilket rom" start={x.rom ?? ''} ferdig={(t) => endre(x.id, (y) => ({ ...y, rom: t }))} />
                  {KLART.map((t) => <Kryss key={t} tekst={t} paa={x.klart.includes(t)} trykk={() => endre(x.id, (y) => ({ ...y, klart: y.klart.includes(t) ? y.klart.filter((k) => k !== t) : [...y.klart, t] }))} />)}
                </Kort>
              ))}
              {!kommer.length ? <Tx str={30} vekt="800">Ingen gjester på vei</Tx> : null}
            </Kolonne>
            <Kolonne tittel="Ny gjest">{ny}<Tx str={17} svak>Skriv navnet, og flytt datoen etterpå.</Tx></Kolonne>
          </Kolonner>
        ) : <>{kommer.length ? <Rader p={p} rader={kommer.map((x) => ({ id: x.id, rad: rad(x) }))} /> : <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 10 }}><Ikon navn="figure.2.arms.open" str={64} farge="#FFE0B0" /><Tx str={21} vekt="700" midt>Ingen gjester på vei</Tx></View>}{ny}</>}
    </Ramme>
  );
}

export const gjester: FlisType = { type: 'gjester', navn: 'Gjester', ikon: 'figure.2.arms.open', farge: '#7A4B1E', under: 'Hvem kommer, når, og hvilket rom', kategori: 'Gjester', b: 1, h: 1, populær: 30, kilder: ['lager.gjester'], valg: [utseende(['liste', 'Liste'], ['plakat', 'Nedtelling'])], Flis };
