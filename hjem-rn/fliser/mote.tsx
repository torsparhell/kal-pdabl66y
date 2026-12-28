import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { dagerFra, Fast, form, Ikon, isoDag, klokka, Kn, KobleTil, Kolonne, Kolonner, Kort, Kryss, lengde, Midt, MND, naar, omDager, Plakat, Rad, Rader, Ramme, statusTekst, Stor, tall, Tx, useAapent, useGjor, useK, useLager, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Neste møte: tid, sted og saker fra Møter, og det han vil ha gjort før. «Litt»: bare tid og antall saker.
const FOR = ['Lese sakspapirene', 'Skrive standpunkt', 'Pakke PC og lader'];

function Flis(p: FlisProps) {
  const kk = useK(), na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('moter'), aapent = useAapent(p, 'litt'), l = useLager<{ gjort: Record<string, string[]> }>('moteforberedt', { gjort: {} }, g);
  const alle = (k.data ?? []).filter((m) => m.start > na - 4 * 3600000).sort((a, b) => a.start - b.start), m = alle[0];
  const farge = '#3A3F8F', til = '#5A55B0';
  if (!m) return <Ramme p={p} farge={farge} til={til} ikon="person.3.fill" tittel="Neste møte"><KobleTil p={p} ikon={k.status === 'klar' ? 'checkmark.circle.fill' : 'person.3.fill'} hva={k.status === 'klar' ? 'Ingen møter på vei' : 'Tid, sted og saker'} hvordan={statusTekst(k, k.status === 'klar' ? 'Nye møter kommer fra Møter.' : 'Møtene kommer fra Møter.')} /></Ramme>;
  const iso = isoDag(m.start), gjort = l.v.gjort[m.id] ?? [], pagar = m.start <= na, nar = `${Stor(naar(iso, na))} ${klokka(m.start)}`, antall = m.saker.length ? `${m.saker.length} ${m.saker.length === 1 ? 'sak' : 'saker'}` : 'Sakslista er ikke klar', navn = aapent ? m.navn : 'Møte';
  const app = <Kn sterk={p.stor} ikon="arrow.up.forward.app.fill" tekst="Åpne i Møter" trykk={() => { g.kjor('Åpner Møter', 'app.aapne', { app: 'moter', id: m.id }); }} />;
  const gjor = (t: string) => l.gjor(null, (v) => ({ gjort: { ...Object.fromEntries(Object.entries(v.gjort).slice(-10)), [m.id]: gjort.includes(t) ? gjort.filter((x) => x !== t) : [...gjort, t] } }));
  // Klokkeslettene i sakslista når varigheten er kjent for alle sakene
  let tid = m.start;
  const kjent = m.saker.length > 0 && m.saker.every((s) => s.minutter), saker = m.saker.map((s) => { const t = tid; tid += (s.minutter ?? 0) * 60000; return { ...s, tid: t }; });
  const sak = (s: (typeof saker)[number], i: number) => ({ id: `${i}`, rad: <Rad stil={{ alignItems: 'flex-start', minHeight: p.stor ? 40 : 28, gap: 12 }}><Tx str={p.stor ? 19 : 16} vekt="800" style={{ width: (kjent ? 58 : 34) * kk }}>{kjent ? klokka(s.tid) : s.nr ?? i + 1}</Tx><Tx str={p.stor ? 20 : 17} style={{ flex: 1 }}>{s.tittel}</Tx></Rad> });
  const hode = pagar ? 'Møtet er i gang' : nar;
  const blad = (str0: number) => { const str = str0 * kk; return <Fast><View style={{ width: str, height: str, borderRadius: str * 0.22, overflow: 'hidden', backgroundColor: '#fff', alignItems: 'center' }}><View style={{ alignSelf: 'stretch', backgroundColor: '#FFB454', paddingVertical: str * 0.04 }}><Tx str={str * 0.19} vekt="800" midt style={{ color: '#1C1C1E' }}>{MND[new Date(m.start).getMonth()].slice(0, 3).toUpperCase()}</Tx></View><Tx str={str * 0.5} vekt="800" style={{ color: '#1C1C1E' }}>{new Date(m.start).getDate()}</Tx></View></Fast>; };
  return (
    <Ramme p={p} farge={farge} til={til} ikon="person.3.fill" tittel="Neste møte" g={g}>
      {valgt(p, 'utseende', 'saker') === 'plakat' && !p.stor ? <Plakat p={p} bilde={(b) => blad(b * 0.9)} over={navn} stort={pagar ? 'I gang nå' : omDager(dagerFra(na, iso))} under={`${klokka(m.start)}, ${antall.charAt(0).toLowerCase()}${antall.slice(1)}`} />
        : f === 'liten' ? <Rad stil={{ flex: 1, gap: 14 }}>{blad(82)}<View style={{ flex: 1 }}><Tx str={20} vekt="800">{hode}</Tx><Tx str={16}>{navn}</Tx><Tx str={15} svak>{antall}</Tx></View></Rad>
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 18 }}>{blad(98)}<View style={{ flex: 1 }}><Tx str={24} vekt="800">{hode}</Tx><Tx str={18}>{navn}</Tx><Tx str={16} svak>{[aapent ? m.sted : '', antall].filter(Boolean).join(' · ')}</Tx></View>{aapent ? app : null}</Rad>
        : f === 'stor' ? (
          <Kolonner>
            <Kolonne>{blad(130)}<View><Tx str={30} vekt="800">{hode}</Tx>{pagar ? null : <Tx str={18} svak>{`Om ${lengde(m.start - na)}`}</Tx>}</View><Tx str={24} vekt="700">{navn}</Tx>{aapent && m.sted ? <Rad><Ikon navn="mappin.and.ellipse" str={20} /><Tx str={19} style={{ flex: 1 }}>{m.sted}</Tx></Rad> : null}{aapent ? <Rad>{app}</Rad> : null}
              <Tx str={18} vekt="700" svak>Før møtet</Tx>{FOR.map((t) => <Kryss key={t} tekst={t} paa={gjort.includes(t)} trykk={() => gjor(t)} />)}</Kolonne>
            <Kolonne del={1.4} tittel={antall}>{aapent ? saker.map(sak).map((x) => <View key={x.id}>{x.rad}</View>) : <Tx str={19} svak>Sakene vises når veggen er låst opp.</Tx>}</Kolonne>
            {alle.length > 1 ? <Kolonne tittel="Senere">{alle.slice(1, tall(p, 'antall', 6) + 1).map((x) => <Kort key={x.id}><Tx str={18} vekt="700">{`${Stor(naar(isoDag(x.start), na))} ${klokka(x.start)}`}</Tx><Tx str={17}>{aapent ? x.navn : 'Møte'}</Tx></Kort>)}</Kolonne> : null}
          </Kolonner>
        ) : !aapent ? <Midt bilde={blad(120)} hode={hode} under={antall} />
        : <><Rad stil={{ gap: 14 }}>{blad(76)}<View style={{ flex: 1 }}><Tx str={21} vekt="800">{hode}</Tx><Tx str={17}>{navn}</Tx></View></Rad>{aapent && m.sted ? <Tx str={16} svak>{m.sted}</Tx> : null}{aapent && saker.length ? <Rader p={p} rader={saker.map(sak)} /> : <Tx str={19} vekt="700">{antall}</Tx>}</>}
    </Ramme>
  );
}

export const mote: FlisType = { type: 'mote', navn: 'Neste møte', ikon: 'person.3.fill', farge: '#3A3F8F', under: 'Tid, saksliste og det du vil ha gjort før', kategori: 'Jobb og reise', b: 1, h: 1, populær: 72, kunTor: true, kilder: ['moter'], valg: [utseende(['saker', 'Tid og saker'], ['plakat', 'Nedtelling']), { id: 'antall', navn: 'Møter framover', slag: 'tall', min: 1, maks: 12, standard: 6 }], Flis };
