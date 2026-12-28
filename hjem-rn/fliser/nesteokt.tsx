import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { kg, LOFT, LoftTom, useLoft } from './loft-deler';
import { Delt, form, Ikon, isoDag, Kn, Kolonne, Kolonner, Kort, naar, Plakat, Rad, Rader, Ramme, Tx, useGjor, useK, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Neste økt: rutinen det er lengst siden, med vektene fra sist og litt til (samme regel som coachen i Løft).
function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), kk = useK(), { l } = useLoft(), n = l?.neste, aapne = () => { g.kjor('Åpner Løft', 'app.aapne', { app: 'loft' }); };
  if (!l || !n) return <Ramme p={p} farge={LOFT.farge} til={LOFT.til} ikon="dumbbell.fill" tittel="Neste økt" g={g}><LoftTom p={p} ikon="dumbbell.fill" hva="Økta som står for tur" aapne={aapne} /></Ramme>;
  const sist = n.sist ? `Sist ${naar(isoDag(n.sist), na)}` : 'Første gang', start = <Kn sterk ikon="play.fill" tekst="Åpne Løft" trykk={aapne} />;
  const vekt = (v: (typeof n.ovelser)[number]) => (v.kg ? `${kg(v.kg)} kg` : 'Kroppsvekt');
  const rad = (v: (typeof n.ovelser)[number]) => <Rad stil={{ minHeight: (p.stor ? 56 : 38) * kk, gap: 12 }}><Tx str={p.stor ? 22 : 17} vekt="700" style={{ flex: 1 }}>{v.navn}</Tx><Tx str={p.stor ? 20 : 16}>{`${v.sett} × ${v.reps}`}</Tx><View style={{ width: (p.stor ? 120 : 92) * kk, alignItems: 'flex-end' }}><Tx str={p.stor ? 22 : 17} vekt="800" style={{ color: LOFT.kurve }}>{vekt(v)}</Tx></View></Rad>;
  const rader = n.ovelser.map((v) => ({ id: v.navn, rad: rad(v) }));
  const uendret = l.ovelser.filter((o) => n.ovelser.some((v) => v.navn.toLowerCase() === o.navn.toLowerCase()));
  return (
    <Ramme p={p} farge={LOFT.farge} til={LOFT.til} ikon="dumbbell.fill" tittel={`Neste økt: ${n.ovelser.length} øvelser`} g={g}>
      {valgt(p, 'utseende', 'liste') === 'plakat' && !p.stor ? <Plakat p={p} bilde={(b) => <Ikon navn="dumbbell.fill" str={b * 0.8} farge={LOFT.kurve} />} over="Neste økt" stort={n.navn} under={sist} knapp={start} />
        : f === 'liten' ? <Rad stil={{ flex: 1, gap: 12 }}><Ikon navn="dumbbell.fill" str={54} farge={LOFT.kurve} /><View style={{ flex: 1 }}><Tx str={25} vekt="800">{n.navn}</Tx><Tx str={16}>{n.ovelser[0] ? `${n.ovelser[0].navn} ${vekt(n.ovelser[0])}` : sist}</Tx></View></Rad>
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 20, alignItems: 'stretch' }}><View style={{ flex: 0.8, justifyContent: 'center', gap: 4 }}><Tx str={28} vekt="800">{n.navn}</Tx><Tx str={16} svak>{sist}</Tx></View><View style={{ flex: 1.3 }}><Rader p={p} rader={rader} luft={0} /></View></Rad>
        : f === 'midt' ? <Delt venstre={<><Tx str={40} vekt="800">{n.navn}</Tx><Tx str={19}>{sist}</Tx><Tx str={17} svak>{n.grunn}</Tx><Rad>{start}</Rad></>} hoyre={<Rader p={p} rader={rader} />} del={0.7} />
        : f === 'hoy' ? <><Tx str={28} vekt="800">{n.navn}</Tx><Tx str={16} svak>{sist}</Tx><Rader p={p} rader={rader} luft={0} /><Rad>{start}</Rad></>
        : (
          <Kolonner>
            <Kolonne><Tx str={40} vekt="800">{n.navn}</Tx><Tx str={20}>{sist}</Tx><Tx str={18} svak>{n.grunn}</Tx><Rad>{start}</Rad><Kort><Tx str={18} vekt="700">Kroppen i dag</Tx><Tx str={18}>{`${l.forslag.navn}. ${l.forslag.hvorfor}.`}</Tx></Kort></Kolonne>
            <Kolonne del={1.9} fyll>{n.ovelser.map((v) => { const o = uendret.find((x) => x.navn.toLowerCase() === v.navn.toLowerCase()); return <View key={v.navn}>{rad(v)}{o ? <Tx str={16} svak>{`Sist ${o.sist.sett.map((s) => `${kg(s.kg)} × ${s.reps}`).join(', ')}. ${o.neste.hvorfor}`}</Tx> : null}</View>; })}</Kolonne>
          </Kolonner>
        )}
    </Ramme>
  );
}

export const nesteokt: FlisType = { type: 'nesteokt', navn: 'Neste økt', ikon: 'dumbbell.fill', farge: LOFT.farge, under: 'Øvelser, sett og vekt fra Løft', kategori: 'Hjemme', b: 1, h: 2, populær: 68, kunTor: true, kilder: ['loft'], valg: [utseende(['liste', 'Øvelsene'], ['plakat', 'Bare navnet'])], Flis };
