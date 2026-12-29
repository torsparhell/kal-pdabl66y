import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { form, Ikon, isoDag, KobleTil, klokka, Midt, naar, Plakat, Rad, Rader, Ramme, statusTekst, Stor, Tx, utseende, valgt } from './nye-felles';
import { type Avgang, type Reisen, toget } from './nyregn';
import type { FlisProps, FlisType } from './typer';

// Neste tog: når han må gå hjemmefra. Er det kontordag eller styremøte, er det toget som er framme i tide som står stort (Tor 29.12.2026).
function Flis(p: FlisProps) {
  const na = useNa(20000), k = useKilde('reise'), r = k.data as Reisen | undefined, f = form(p), t = toget(r, na), dag = r?.dag;
  const forsinket = (a: Avgang) => Math.round((a.avgang - a.planlagt) / 60000), status = (a: Avgang) => (a.innstilt ? 'innstilt' : forsinket(a) >= 2 ? `${forsinket(a)} min sen` : 'i rute');
  const annenDag = !!t && isoDag(t.tog.avgang) !== isoDag(na), stort = t ? (annenDag || t.om > 90 ? klokka(t.tog.avgang) : t.om < 1 ? 'Gå nå' : `${t.om} min`) : '';
  const under = t ? (annenDag || t.om > 90 ? `Gå hjemmefra ${klokka(t.gaa)}` : t.om < 1 ? `Toget går ${klokka(t.tog.avgang)}` : `til du må gå, toget ${klokka(t.tog.avgang)}`) : '', hvorfor = dag && t?.plan ? `${dag.hvem}: ${dag.hva}` : r ? `Mot ${r.til}` : '';
  const rad = (a: Avgang) => <Rad stil={{ minHeight: 36 }}><Tx str={p.stor ? 24 : 18} vekt="700" style={{ width: p.stor ? 90 : 62 }}>{klokka(a.avgang)}</Tx><Tx str={p.stor ? 20 : 16} style={{ flex: 1 }}>{a.linje ?? ''}</Tx><Tx str={p.stor ? 20 : 16} vekt="600" style={{ color: a.innstilt || forsinket(a) >= 2 ? '#FFD166' : '#fff' }}>{status(a)}</Tx></Rad>;
  const hoved = t ? <View style={{ gap: 2 }}>{annenDag ? <Tx str={17} vekt="700">{Stor(naar(isoDag(t.tog.avgang), na))}</Tx> : null}<Tx str={p.stor ? 76 : f === 'liten' ? 38 : 50} vekt="800">{stort}</Tx><Tx str={p.stor ? 24 : 18} vekt="600">{under}</Tx>{f === 'liten' ? null : <Tx str={p.stor ? 20 : 16} svak>{`${hvorfor}, framme ${klokka(t.tog.framme)}`}</Tx>}</View> : null;
  const liste = <Rader p={p} rader={(r?.avganger ?? []).map((a) => ({ id: String(a.planlagt), rad: rad(a) }))} />;
  return (
    <Ramme p={p} farge="#4B3391" til="#6F4FB8" ikon="tram.fill" tittel="Neste tog">
      {!r || r.mangler ? <KobleTil p={p} ikon="tram.fill" hva="Når du må gå til toget" hvordan={statusTekst(k, 'Stasjonen er ikke valgt ennå.')} />
        : !t ? <Midt bilde={<Ikon navn="tram.fill" str={p.h > 1 ? 80 : 40} />} hode="Ingen tog nå" />
        : valgt(p, 'utseende', 'liste') === 'plakat' && !p.stor ? <Plakat p={p} bilde={(b) => <Ikon navn="tram.fill" str={b * 0.7} farge="#D4C1FF" />} over={annenDag ? Stor(naar(isoDag(t.tog.avgang), na)) : hvorfor} stort={stort} under={under} />
        : f === 'liten' ? <View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View>
        : f === 'hoy' ? <>{hoved}<View style={{ flex: 1, marginTop: 8 }}>{liste}</View></>
        : <Rad stil={{ flex: 1, gap: 26, alignItems: 'stretch' }}><View style={{ flex: 1, justifyContent: 'center' }}>{hoved}</View><View style={{ flex: 1 }}>{liste}</View></Rad>}
    </Ramme>
  );
}
export const nestetog: FlisType = {
  type: 'nestetog', navn: 'Neste tog', ikon: 'tram.fill', farge: '#4B3391', under: 'Når du må gå, på dagene du tar toget', kategori: 'Jobb og reise', b: 1, h: 2, populær: 74, kunTor: true, kilder: ['reise'], valg: [utseende(['liste', 'Med de neste togene'], ['plakat', 'Ett tog, stort'])], Flis,
};
