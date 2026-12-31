import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { Boks, bytt, dagerFra, dato, Felt, form, Ikon, isoDag, Kn, Knapper, Kolonne, Kolonner, naar, nyId, Plakat, pluss, Rad, Rader, Ramme, Stor, Tx, useGjor, useLager, uten, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Hentes og tømmes: hvilken dunk som skal ut, og pakker som ligger klare. Kan føres selv til kommunens kalender er koblet til.
type Runde = { id: string; slag: string; dato: string; uker: number };
type Pakke = { id: string; navn: string; sted?: string; frist?: string };
const SLAG: Record<string, [string, string]> = { Restavfall: ['trash.fill', '#D8D8DC'], Papir: ['newspaper.fill', '#9CC9FF'], Plast: ['waterbottle.fill', '#D4C1FF'], Matavfall: ['leaf.fill', '#A9E08A'], 'Glass og metall': ['wineglass.fill', '#8EE3C8'], Hageavfall: ['tree.fill', '#C5F277'] };

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), idag = isoDag(na), avfall = useKilde('avfall').data as { id: string; slag: string; dato: string }[] | undefined, pk = useKilde('pakker').data as Pakke[] | undefined;
  const l = useLager<{ runder: Runde[]; pakker: Pakke[]; ute: string[] }>('hentes', { runder: [], pakker: [], ute: [] }, g);
  // Egne runder rulles fram til neste gang av seg selv
  const egne = l.v.runder.flatMap((r) => { let d = r.dato; while (d < idag) d = pluss(d, 7 * Math.max(1, r.uker)); return [0, 1, 2].map((n) => ({ id: r.id, slag: r.slag, dato: pluss(d, 7 * r.uker * n) })); });
  const alle = (avfall?.length ? avfall : egne).filter((x) => x.dato >= idag).sort((a, b) => a.dato.localeCompare(b.dato)), dag = alle[0]?.dato, forst = alle.filter((x) => x.dato === dag);
  const pakker = [...(pk ?? []), ...l.v.pakker].filter((x) => !l.v.ute.includes('p' + x.id)), nokkel = (x: { slag: string; dato: string }) => x.slag + x.dato, ute = !!forst.length && forst.every((x) => l.v.ute.includes(nokkel(x))), snart = !!dag && dagerFra(na, dag) <= 1;
  const info = (s: string) => SLAG[s] ?? ['trash.fill', '#FFE08A'];
  const sattUt = snart && !ute ? <Kn gjort sterk ikon="checkmark" tekst="Satt ut" trykk={() => l.gjor('Satt ut. Godt jobba!', (v) => ({ ...v, ute: [...v.ute.slice(-20), ...forst.map(nokkel)] }))} /> : null;
  const dunk = (s: string, str: number) => <Boks key={s} str={str} farge={info(s)[1]}><Ikon navn={info(s)[0]} str={str * 0.56} farge="#1C1C1E" /></Boks>;
  const nyRunde = (slag: string) => <Kn key={slag} ikon={f === 'liten' ? undefined : info(slag)[0]} tekst={slag} trykk={() => l.gjor(`${slag} hentes i morgen, så hver 2. uke`, (v) => ({ ...v, runder: [...v.runder, { id: nyId(), slag, dato: pluss(idag, 1), uker: 2 }] }))} />;
  const pakkerad = (x: Pakke) => <Rad stil={{ minHeight: 44, gap: 12 }}><Boks str={40} farge="#E7C39A"><Ikon navn="shippingbox.fill" str={22} farge="#1C1C1E" /></Boks><View style={{ flex: 1 }}><Tx str={18} vekt="700">{x.navn}</Tx>{x.sted || x.frist ? <Tx str={15} svak>{[x.sted, x.frist ? `innen ${naar(x.frist, na)}` : ''].filter(Boolean).join(', ')}</Tx> : null}</View><Kn gjort tekst="Hentet" navn={`${x.navn} er hentet`} trykk={() => l.gjor(`${x.navn} er hentet`, (v) => ({ ...v, pakker: uten(v.pakker, x.id), ute: [...v.ute.slice(-20), 'p' + x.id] }))} /></Rad>;
  const tomrad = (x: { slag: string; dato: string }, stor = false) => <Rad stil={{ minHeight: stor ? 52 : 40, gap: 12 }}>{dunk(x.slag, stor ? 44 : 34)}<Tx str={stor ? 21 : 18} vekt="700" style={{ flex: 1 }}>{x.slag}</Tx><Tx str={stor ? 19 : 16} svak>{Stor(naar(x.dato, na))}</Tx></Rad>;
  const hode = forst.length ? forst.map((x) => x.slag).join(' og ') : 'Hva hentes i morgen?', pakketekst = pakker.length ? `${pakker.length} ${pakker.length === 1 ? 'pakke' : 'pakker'} til henting` : '';
  return (
    <Ramme p={p} farge="#2F5D3A" til="#4F7F42" ikon="trash.fill" tittel="Hentes og tømmes" g={g}>
      {valgt(p, 'utseende', 'liste') === 'plakat' && !p.stor && forst.length ? (
        <Plakat p={p} bilde={(b) => dunk(forst[0].slag, b * 0.9)} over={hode} stort={ute ? 'Satt ut' : Stor(naar(dag, na))} under={pakketekst || undefined} knapp={sattUt} />
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne tittel="Framover"><Tx str={34} vekt="800">{hode}</Tx>{dag ? <Tx str={20}>{ute ? 'Satt ut' : Stor(naar(dag, na))}</Tx> : null}<Rad>{sattUt}</Rad>{alle.slice(0, 8).map((x) => <View key={nokkel(x)}>{tomrad(x, true)}</View>)}</Kolonne>
          <Kolonne tittel="Pakker">{pakker.map((x) => <View key={x.id}>{pakkerad(x)}</View>)}{!pakker.length ? <Tx str={18} svak>Ingen pakker venter.</Tx> : null}<Felt ikon="shippingbox.fill" hint="Pakke som ligger klar" ferdig={(t) => l.gjor(`${t} er lagt til`, (v) => ({ ...v, pakker: [...v.pakker, { id: nyId(), navn: t }] }))} /></Kolonne>
          {avfall?.length ? null : (
            <Kolonne tittel="Hva som hentes, og hvor ofte">
              {l.v.runder.map((r) => { const d = egne.find((x) => x.id === r.id)!.dato, flytt = (n: number) => l.gjor(null, (v) => ({ ...v, runder: bytt(v.runder, r.id, (x) => ({ ...x, dato: pluss(d, n) < idag ? idag : pluss(d, n) })) })); return (
                <View key={r.id} style={{ gap: 6 }}><Rad>{dunk(r.slag, 34)}<Tx str={19} vekt="700" style={{ flex: 1 }}>{r.slag}</Tx><Kn ikon="xmark" navn={`Ta bort ${r.slag}`} trykk={() => l.gjor(`${r.slag} er tatt bort`, (v) => ({ ...v, runder: uten(v.runder, r.id) }))} /></Rad>
                  <Rad><Tx str={16} style={{ flex: 1 }}>{dato(d)}</Tx><Kn ikon="minus" navn="En dag før" trykk={() => flytt(-1)} /><Kn ikon="plus" navn="En dag seinere" trykk={() => flytt(1)} /><Kn tekst={r.uker === 1 ? 'Hver uke' : `Hver ${r.uker}. uke`} trykk={() => l.gjor(null, (v) => ({ ...v, runder: bytt(v.runder, r.id, (x) => ({ ...x, dato: d, uker: (x.uker % 4) + 1 })) }))} /></Rad></View>
              ); })}
              <Tx str={17} svak>Legg til</Tx><Knapper>{Object.keys(SLAG).filter((s) => !l.v.runder.some((r) => r.slag === s)).map(nyRunde)}</Knapper>
            </Kolonne>
          )}
        </Kolonner>
      ) : f === 'liten' || f === 'bred' ? (
        !forst.length && !pakker.length ? <><Tx str={21} vekt="800">{hode}</Tx><View style={{ flex: 1 }} /><Knapper>{(f === 'bred' ? ['Restavfall', 'Papir', 'Plast', 'Matavfall'] : ['Restavfall', 'Papir', 'Plast']).map(nyRunde)}</Knapper></>
          : <Rad stil={{ flex: 1, gap: 12 }}>{forst.length ? dunk(forst[0].slag, f === 'liten' ? 54 : 64) : <Ikon navn="shippingbox.fill" str={56} farge="#E7C39A" />}<View style={{ flex: 1 }}><Tx str={f === 'liten' ? 19 : 24} vekt="800">{forst.length ? hode : pakketekst}</Tx>{dag ? <Tx str={17}>{ute ? 'Satt ut' : Stor(naar(dag, na))}</Tx> : null}{pakketekst && forst.length ? <Tx str={15} svak>{pakketekst}</Tx> : null}</View>{f === 'bred' ? sattUt : sattUt ? <Kn gjort sterk ikon="checkmark" navn="Satt ut" trykk={() => sattUt.props.trykk()} /> : null}</Rad>
      ) : (
        <>{forst.length ? <Rad stil={{ gap: 14 }}>{forst.slice(0, 2).map((x) => dunk(x.slag, 58))}<View style={{ flex: 1 }}><Tx str={21} vekt="800">{hode}</Tx><Tx str={17}>{ute ? 'Satt ut' : Stor(naar(dag, na))}</Tx></View></Rad> : <><Tx str={23} vekt="800">{hode}</Tx><Knapper>{['Restavfall', 'Papir', 'Plast', 'Matavfall'].map(nyRunde)}</Knapper></>}
          {sattUt ? <Rad>{sattUt}</Rad> : null}
          {!alle.length && !pakker.length ? <View style={{ flex: 1, flexDirection: 'row', gap: 14, alignItems: 'center', justifyContent: 'center' }}>{['Restavfall', 'Papir', 'Matavfall'].map((x) => dunk(x, f === 'midt' ? 96 : 76))}</View> : null}
          {alle.length || pakker.length ? <Rader p={p} rader={[...pakker.map((x) => ({ id: 'p' + x.id, rad: pakkerad(x) })), ...alle.filter((x) => x.dato !== dag).slice(0, 5).map((x) => ({ id: nokkel(x), rad: tomrad(x) }))]} /> : null}</>
      )}
    </Ramme>
  );
}

export const hentes: FlisType = { type: 'hentes', navn: 'Hentes og tømmes', ikon: 'trash.fill', farge: '#2F5D3A', under: 'Dunken som skal ut, og pakker som venter', kategori: 'Hjemme', b: 1, h: 1, populær: 56, kilder: ['lager.hentes', 'avfall', 'pakker'], valg: [utseende(['liste', 'Liste'], ['plakat', 'Bare neste dunk'])], Flis };
