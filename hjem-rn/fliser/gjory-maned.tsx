import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { Kn, Rad, Spalte, Spalter, Stor, Tx, useStil } from './elisabeth-felles';
import { Andeler, DRAKT, form, Gjory, type GjoryKjoer, graffarge, MaanedGraf, sumTekst, valgt } from './gjory-felles';
import { dagerI, maaned, maanedNavn, type Regn } from './gjory-regning';
import type { FlisProps, FlisType } from './typer';

// Grafene i Gjøry, måned for måned: «Samlet i måneden» og «Hver dag».
function Maaneder({ r, naa, valgt: v, velg }: { r: Regn; naa: string; valgt: string; velg: (m: string) => void }) {
  const s = useStil(), [h, sett] = useState(0), alle = Array.from({ length: 12 }, (_, i) => maaned(naa, i - 11)), med = r.personerI(r.d.historikk);
  const tall = alle.map((m) => r.perDag(m, med).map((y) => y.reduce((a, b) => a + b, 0))), topp = Math.max(1, ...tall.map((t) => t.reduce((a, b) => a + b, 0))), plass = Math.max(0, h - 46);
  return (
    <View style={{ flex: 1, flexDirection: 'row', alignItems: 'flex-end', gap: 4 }} onLayout={(e) => sett(e.nativeEvent.layout.height)}>
      {h ? alle.map((m, i) => { const sum = tall[i].reduce((a, b) => a + b, 0); return (
        <Pressable key={m} onPress={() => velg(m)} accessibilityRole="button" accessibilityLabel={`${maanedNavn(m)}: ${sum}`} style={({ pressed }) => [{ flex: 1, height: h, justifyContent: 'flex-end', alignItems: 'center', gap: 3, borderRadius: 8, backgroundColor: m === v ? s.kort2 : undefined }, pressed && { opacity: 0.6 }]}>
          {sum ? <Tx str={14} vekt="700">{sum}</Tx> : null}
          <View style={{ width: '72%' }}>{med.map((_, q) => med.length - 1 - q).map((q) => <View key={q} style={{ height: (plass * tall[i][q]) / topp, backgroundColor: graffarge(med[q]) }} />)}</View>
          <Tx str={14} vekt={m === v ? '700' : '500'} svak={m !== v}>{Stor(maanedNavn(m, false).slice(0, 3))}</Tx>
        </Pressable>); }) : null}
    </View>
  );
}

const tekst = (r: Regn, sum: number, m: string) => (sum ? sumTekst(r, sum, m) : `Ikke gjort noe i ${maanedNavn(m, false)}`);
function Inni({ p, x }: { p: FlisProps; x: GjoryKjoer }) {
  const f = form(p), { r } = x, naa = r.idag.slice(0, 7), [v, velg] = useState(naa), m = p.stor ? v : naa, slag = valgt(p, 'utseende', 'samlet') as 'samlet' | 'dag';
  const med = r.personerI(r.iMaaned(m)), verdier = r.perDag(m, med), farger = med.map(graffarge), til = m === naa ? Number(r.idag.slice(8, 10)) : dagerI(m), sum = verdier.reduce((a, y) => a + y.reduce((b, c) => b + c, 0), 0);
  const graf = (sl: 'samlet' | 'dag', enkel?: boolean) => <MaanedGraf verdier={verdier} farger={farger} slag={sl} til={til} enkel={enkel} />, navn = slag === 'samlet' ? 'Samlet i måneden' : 'Hver dag';
  if (f === 'liten') return <View style={{ flex: 1, gap: 4 }}><Tx str={18} vekt="700">{tekst(r, sum, m)}</Tx>{graf(slag, true)}</View>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 18, alignItems: 'stretch' }}><View style={{ flex: 0.62, justifyContent: 'space-between' }}><Tx str={18} vekt="700">{tekst(r, sum, m)}</Tx><Andeler x={r} m={m} /></View><View style={{ flex: 1 }}>{graf(slag)}</View></Rad>;
  if (f === 'hoy') return <><Tx str={20} vekt="700">{tekst(r, sum, m)}</Tx>{graf(slag)}{p.h > 2 ? <><Tx str={15} vekt="700" svak>{slag === 'samlet' ? 'Hver dag' : 'Samlet i måneden'}</Tx>{graf(slag === 'samlet' ? 'dag' : 'samlet')}</> : null}<Andeler x={r} m={m} /></>;
  if (f === 'midt') return <><Rad stil={{ gap: 20 }}><Tx str={22} vekt="700" style={{ flex: 1 }}>{tekst(r, sum, m)}</Tx><View style={{ flex: 1 }}><Andeler x={r} m={m} /></View></Rad><Spalter><Spalte><Tx str={15} vekt="700" svak>Samlet i måneden</Tx>{graf('samlet')}</Spalte><Spalte><Tx str={15} vekt="700" svak>Hver dag</Tx>{graf('dag')}</Spalte></Spalter></>;
  const eldst = r.d.historikk.reduce((a, g) => (g.tid < a ? g.tid : a), '9').slice(0, 7);
  return (
    <>
      <Rad stil={{ gap: 14 }}><Kn ikon="chevron.left" navn="Forrige måned" av={m <= eldst} trykk={() => velg(maaned(m, -1))} /><Tx str={26} vekt="700" midt style={{ minWidth: 210 }}>{Stor(maanedNavn(m))}</Tx><Kn ikon="chevron.right" navn="Neste måned" av={m >= naa} trykk={() => velg(maaned(m, 1))} /><Tx str={20} style={{ flex: 1 }}>{tekst(r, sum, m)}</Tx><View style={{ flex: 1.2 }}><Andeler x={r} m={m} /></View></Rad>
      <Spalter><Spalte del={1.25} tittel={navn}>{graf(slag)}</Spalte><Spalte tittel={slag === 'samlet' ? 'Hver dag' : 'Samlet i måneden'}>{graf(slag === 'samlet' ? 'dag' : 'samlet')}</Spalte></Spalter>
      <View style={{ height: 190, gap: 8 }}><Tx str={18} vekt="700" svak>Måned for måned</Tx><Maaneder r={r} naa={naa} valgt={m} velg={velg} /></View>
    </>
  );
}

export const gjoryManed: FlisType = {
  type: 'gjory-maned', navn: 'Gjøry: måneden', ikon: 'chart.bar.fill', farge: '#A8506F', under: 'Hvem har gjort hva, måned for måned', kategori: 'Hjemme', b: 2, h: 2, populær: 81, kilder: ['gjory'],
  valg: [{ id: 'utseende', navn: 'Graf', slag: 'ett', standard: 'samlet', mulige: [{ v: 'samlet', navn: 'Samlet i måneden' }, { v: 'dag', navn: 'Hver dag' }] }, DRAKT],
  Flis: (p) => <Gjory p={p} tittel="Måneden" hva="Måneden som graf, og hvem som gjorde hva">{(x) => <Inni p={p} x={x} />}</Gjory>,
};
