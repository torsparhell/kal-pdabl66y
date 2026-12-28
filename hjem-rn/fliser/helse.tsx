import { useState } from 'react';
import { ScrollView, View } from 'react-native';
import { type Ferdig, Ingen, MALINGER, maling, type Maling, medHelse, Mini, vakter } from './helse-felles';
import { FLATE, form, Ikon, Kn, Rad, Tx, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Samleflisa. Han velger selv hvilke målinger som vises, og i hvilken rekkefølge. Den første er den viktigste.
const U = { farge: '#0B5563', til: '#15727A', ikon: 'heart.text.square.fill', tittel: 'Helse' };
const STANDARD = ['skritt', 'sovn', 'hvilepuls'], PLASSER = MALINGER.map((_, i) => `plass${i + 1}`);
export const valgte = (p: FlisProps) => [...new Set(PLASSER.map((k, i) => valgt(p, k, STANDARD[i] ?? 'ingen')))].filter((x) => MALINGER.some((m) => m.v === x));

function Kort({ m, stor, vei }: { m: Maling; stor?: boolean; vei?: 'rad' }) {
  const tekst = <View style={vei ? { width: 158, justifyContent: 'center' } : undefined}><Rad stil={{ gap: 6 }}><Ikon navn={m.ikon} str={stor ? 22 : 17} farge={m.farge} /><Tx str={stor ? 19 : 16} vekt="700" svak>{m.navn}</Tx></Rad><Tx str={stor ? 38 : 27} vekt="800">{m.verdi}</Tx><Tx str={stor ? 17 : 15}>{m.under}</Tx></View>;
  return <View style={{ flex: 1, minWidth: 0, minHeight: 0, backgroundColor: FLATE, borderRadius: 20, padding: stor ? 18 : 12, gap: 8, flexDirection: vei ? 'row' : 'column' }}>{tekst}<View style={{ flex: 1, minHeight: 0 }}><Mini m={m} /></View>{stor ? <Tx str={15} svak>{[m.naar !== m.under && m.naar !== 'Trend' ? m.naar + '.' : '', m.bygger].filter(Boolean).join(' ')}</Tx> : null}</View>;
}

function Innhold({ p, h, na, l, g }: Ferdig) {
  const [velger, settVelger] = useState(false), ider = valgte(p), alle = ider.map((id) => ({ id, m: maling(id, h, l, na, vakter(p)) })), l2 = alle.flatMap((x) => (x.m ? [x.m] : [])), f = form(p);
  const lagre = (ny: string[], tekst: string) => { const som = (x: string[]) => Object.fromEntries(PLASSER.map((k, i) => [k, x[i] ?? 'ingen'])); p.settValg(som(ny)); g.vis({ tekst, angre: () => p.settValg(som(ider)) }); };
  if (p.stor && velger) {
    const flytt = (i: number, d: number) => { const n = [...ider]; [n[i], n[i + d]] = [n[i + d], n[i]]; lagre(n, 'Rekkefølgen er endret'); };
    const rad = (id: string, i: number) => { const m = MALINGER.find((x) => x.v === id)!, paa = i >= 0; return <Rad key={id} stil={{ gap: 12, backgroundColor: FLATE, borderRadius: 18, paddingHorizontal: 16, minHeight: 60 }}><Ikon navn={m.ikon} str={26} farge={m.farge} /><Tx str={20} vekt="700" style={{ flex: 1 }}>{m.navn}</Tx>{paa ? <><Kn ikon="chevron.up" navn={`Flytt ${m.navn} opp`} av={!i} trykk={() => flytt(i, -1)} /><Kn ikon="chevron.down" navn={`Flytt ${m.navn} ned`} av={i === ider.length - 1} trykk={() => flytt(i, 1)} /><Kn ikon="minus" navn={`Ta bort ${m.navn}`} av={ider.length === 1} trykk={() => lagre(ider.filter((x) => x !== id), `${m.navn} er tatt bort`)} /></> : <Kn ikon="plus" navn={`Vis ${m.navn}`} trykk={() => lagre([...ider, id], `${m.navn} er med`)} />}</Rad>; };
    return <View style={{ flex: 1, gap: 14 }}><Rad><Tx str={24} vekt="800" style={{ flex: 1 }}>Hva vil du se?</Tx><Kn ikon="checkmark" sterk tekst="Vis tallene" trykk={() => settVelger(false)} /></Rad><View style={{ flex: 1, flexDirection: 'row', gap: 24, minHeight: 0 }}><View style={{ flex: 1, gap: 10 }}><Tx str={20} vekt="700">Vises, i denne rekkefølgen</Tx><ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ gap: 8 }}>{ider.map(rad)}</ScrollView></View><View style={{ flex: 1, gap: 10 }}><Tx str={20} vekt="700">Kan være med</Tx><ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ gap: 8 }}>{MALINGER.filter((x) => !ider.includes(x.v)).map((x) => rad(x.v, -1))}</ScrollView></View></View></View>;
  }
  const knapp = <Kn ikon="slider.horizontal.3" tekst="Velg målinger" trykk={() => settVelger(true)} />;
  if (!l2.length) return p.stor ? <View style={{ flex: 1 }}><Ingen p={p} ikon={U.ikon} hva="Ingen tall fra Apple Helse ennå" /><Rad>{knapp}</Rad></View> : <Ingen p={p} ikon={U.ikon} hva="Ingen tall ennå" />;
  if (p.stor) {
    const borte = alle.filter((x) => !x.m).map((x) => MALINGER.find((m) => m.v === x.id)!.navn), kol = l2.length <= 2 ? l2.length : l2.length === 4 ? 2 : 3, rader = Array.from({ length: Math.ceil(l2.length / kol) }, (_, i) => l2.slice(i * kol, i * kol + kol));
    return <View style={{ flex: 1, gap: 14 }}>{rader.map((r, i) => <View key={i} style={{ flex: 1, flexDirection: 'row', gap: 14, minHeight: 0 }}>{r.map((m) => <Kort key={m.id} m={m} stor={l2.length <= 6} />)}</View>)}<Rad stil={{ gap: 16 }}><Tx str={17} svak style={{ flex: 1 }}>{borte.length ? `Ikke målt ennå: ${borte.join(', ')}` : 'Fra Apple Helse på denne iPaden'}</Tx>{knapp}</Rad></View>;
  }
  // Den første målingen stor, for ett blikk fra andre siden av rommet
  if (valgt(p, 'utseende', 'liste') === 'forst') {
    const m = l2[0], rest = l2.slice(1, p.h === 1 ? 3 : p.h === 2 ? 3 : 5), en = <View style={{ justifyContent: 'center' }}><Rad stil={{ gap: 6 }}><Ikon navn={m.ikon} str={18} farge={m.farge} /><Tx str={17} vekt="700" svak>{m.navn}</Tx></Rad><Tx str={Math.min(p.h === 1 ? 44 : 60, (p.b === 1 && p.h === 1 ? 170 : 300) / (m.verdi.length * 0.56))} vekt="800">{m.verdi}</Tx><Tx str={15}>{m.under}</Tx></View>;
    const smaa = rest.map((x) => <View key={x.id} style={{ justifyContent: 'center' }}><Rad stil={{ gap: 6 }}><Ikon navn={x.ikon} str={15} farge={x.farge} /><Tx str={15} svak>{x.navn}</Tx></Rad><Tx str={p.h === 1 ? 19 : 26} vekt="800">{x.verdi}</Tx></View>);
    return p.h === 1 ? <Rad stil={{ flex: 1, gap: 16, alignItems: 'stretch' }}><View style={{ width: p.b === 1 ? 170 : 220, justifyContent: 'center' }}>{en}</View>{p.b > 1 ? <Mini m={m} /> : null}<View style={{ justifyContent: 'space-evenly', width: p.b > 1 ? 160 : 132 }}>{smaa}</View></Rad>
      : <View style={{ flex: 1, gap: 12 }}>{en}<Mini m={m} /><View style={{ flexDirection: p.b > 1 ? 'row' : 'column', gap: p.b > 1 ? 40 : 8 }}>{smaa}</View></View>;
  }
  if (f === 'bred') { const v = l2.slice(0, 3); return <Rad stil={{ flex: 1, gap: 10, alignItems: 'stretch' }}>{v.map((m) => <View key={m.id} style={{ flex: 1, backgroundColor: FLATE, borderRadius: 18, paddingHorizontal: 12, justifyContent: 'center' }}><Rad stil={{ gap: 6 }}><Ikon navn={m.ikon} str={17} farge={m.farge} /><Tx str={16} vekt="700" svak>{m.navn}</Tx></Rad><Tx str={27} vekt="800">{m.verdi}</Tx><Tx str={15}>{m.under}</Tx></View>)}</Rad>; }
  if (f === 'liten') return <View style={{ flex: 1, justifyContent: 'space-evenly' }}>{l2.slice(0, 3).map((m) => <Rad key={m.id}><Ikon navn={m.ikon} str={20} farge={m.farge} /><Tx str={17} style={{ flex: 1 }}>{m.navn}</Tx><Tx str={20} vekt="800">{m.verdi}</Tx></Rad>)}</View>;
  if (f === 'midt') { const v = l2.slice(0, 4), to = v.length === 4 ? [v.slice(0, 2), v.slice(2)] : [v]; return <View style={{ flex: 1, gap: 10 }}>{to.map((r, i) => <View key={i} style={{ flex: 1, flexDirection: 'row', gap: 10, minHeight: 0 }}>{r.map((m) => <Kort key={m.id} m={m} vei={v.length === 4 || v.length === 1 ? 'rad' : undefined} />)}</View>)}</View>; }
  return <View style={{ flex: 1, gap: 8 }}>{l2.slice(0, p.h > 2 ? 5 : 3).map((m) => <Kort key={m.id} m={m} vei="rad" />)}</View>;
}

const mulige = [...MALINGER.map(({ v, navn }) => ({ v, navn })), { v: 'ingen', navn: 'Ingenting' }];
export const helse: FlisType = {
  type: 'helse', navn: 'Helse', ikon: U.ikon, farge: U.farge, under: 'Skritt, søvn, puls og det du ellers velger', kategori: 'Hjemme', b: 1, h: 1, populær: 85, kunTor: true, kunNaer: true, kilder: ['helse'],
  valg: [utseende(['liste', 'Alle like store'], ['forst', 'Den første stor']), ...['Først', 'Som nummer to', 'Som nummer tre', 'Som nummer fire'].map((navn, i) => ({ id: `plass${i + 1}`, navn, slag: 'ett' as const, standard: STANDARD[i] ?? 'ingen', mulige })), { id: 'vakter', navn: 'Ta hensyn til vakter i søvnpoenget', slag: 'bryter', standard: false }],
  Flis: medHelse(U, 'Skritt, søvn og hvilepuls', Innhold),
};
