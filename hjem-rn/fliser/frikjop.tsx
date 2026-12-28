import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { dagerFra, Delt, form, Ikon, isoDag, Kn, Kolonne, Kolonner, Kort, mandag, Midt, MND, naar, omDager, Plakat, pluss, Rad, Ramme, Ring, Stor, tall, Tx, uke, useGjor, useK, useLager, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Frikjøp: 930-dagene, og orgperm for seg fordi arbeidsgiveren betaler dem. Fra TPO når det er koblet til, ellers trykker han dagene selv.
type Slag = 'fri' | 'sokt' | 'org';
const S: Record<Slag, [string, string]> = { fri: ['Frikjøp', '#8CF0A8'], sokt: ['Søkt', '#FFE08A'], org: ['Orgperm', '#9CC9FF'] };

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), k = useKilde('frikjop').data as { dato: string; slag: Slag }[] | undefined, l = useLager<{ dager: Record<string, Slag | 'nei'> }>('frikjop', { dager: {} }, g), [flytt, settFlytt] = useState(0);
  const idag = isoDag(na), dager: Record<string, Slag> = {};
  for (const x of k ?? []) dager[x.dato] = x.slag;
  // Godkjent i TPO slår «søkt» han har ført selv
  for (const [d, v] of Object.entries(l.v.dager)) { if (v === 'nei') delete dager[d]; else if (!(dager[d] === 'fri' && v === 'sokt')) dager[d] = v; }
  const aar = idag.slice(0, 4), nesteAarstall = String(Number(aar) + 1), liste = Object.entries(dager).sort(([a], [b]) => a.localeCompare(b)), antall = (s: Slag, filter: (d: string) => boolean) => liste.filter(([d, v]) => v === s && filter(d)).length;
  const kommer = liste.filter(([d, v]) => d >= idag && v !== 'org'), neste = kommer[0], maal = tall(p, 'maal', 0), tatt = antall('fri', (d) => d.startsWith(aar)), iAar = antall('fri', (d) => d >= idag && d.startsWith(aar)), nesteAar = antall('fri', (d) => d.startsWith(nesteAarstall));
  const bytt = (d: string) => l.gjor(null, (v) => { const n = dager[d], ny: Slag | 'nei' = n === undefined ? 'sokt' : n === 'sokt' ? 'fri' : n === 'fri' ? 'org' : 'nei', ut = { ...v.dager, [d]: ny }; if (ny === 'nei' && !k?.some((x) => x.dato === d)) delete ut[d]; return { dager: ut }; });
  const mnd = (skyv: number, str: number, trykkbar: boolean) => {
    const d = new Date(na), m = new Date(d.getFullYear(), d.getMonth() + skyv, 1, 12), forste = isoDag(m.getTime()), start = mandag(forste), denne = forste.slice(0, 7), luft = str > 50 ? 7 : 3;
    const rute = (x: string, i: number) => {
      if (!x.startsWith(denne)) return <View key={x} style={{ flex: 1, height: str }} />;
      const v = dager[x], stil = { flex: 1, height: str, borderRadius: str * 0.26, alignItems: 'center' as const, justifyContent: 'center' as const, backgroundColor: v ? S[v][1] : trykkbar ? 'rgba(255,255,255,.13)' : 'transparent', borderWidth: x === idag ? 2 : 0, borderColor: '#fff' };
      const t = <Tx str={str > 50 ? 20 : str > 30 ? 16 : 13} vekt="700" style={{ color: v ? '#1C1C1E' : i > 4 ? 'rgba(255,255,255,.7)' : '#fff' }}>{Number(x.slice(8))}</Tx>;
      return trykkbar ? <Pressable key={x} onPress={() => bytt(x)} accessibilityRole="button" accessibilityLabel={`${naar(x, na)}: ${v ? S[v][0] : 'vanlig dag'}`} style={stil}>{t}</Pressable> : <View key={x} style={stil}>{t}</View>;
    };
    return (
      <View style={{ gap: luft }}>
        <Tx str={trykkbar ? 26 : 16} vekt="800">{`${Stor(MND[m.getMonth()])} ${m.getFullYear()}`}</Tx>
        {Array.from({ length: 6 }, (_, i) => pluss(start, i * 7)).filter((x) => x.slice(0, 7) <= denne).map((u) => <Rad key={u} stil={{ gap: luft }}>{trykkbar ? <Tx str={14} svak style={{ width: 52 * kk }}>{`Uke ${uke(u)}`}</Tx> : null}{Array.from({ length: 7 }, (_, i) => rute(pluss(u, i), i))}</Rad>)}
      </View>
    );
  };
  const kk = useK(), visNeste = !maal && !iAar && !!nesteAar, tallet = maal ? Math.max(0, maal - tatt) : visNeste ? nesteAar : iAar;
  const tallTekst = maal ? `igjen av ${maal} i ${aar}` : visNeste ? `${tallet === 1 ? 'dag' : 'dager'} i ${nesteAarstall}` : `${tallet === 1 ? 'dag' : 'dager'} igjen i ${aar}`, tom = !liste.length;
  const nesteTekst = neste ? `${S[neste[1]][0]} ${naar(neste[0], na)}` : tom ? 'Trykk på dagene dine' : 'Ingen flere er lagt inn';
  const farge = (v: Slag, str = 14) => <View style={{ width: str, height: str, borderRadius: str * 0.35, backgroundColor: S[v][1] }} />;
  const forklar = <Rad stil={{ gap: 12, flexWrap: 'wrap' }}>{(Object.keys(S) as Slag[]).map((x) => <Rad key={x} stil={{ gap: 5 }}>{farge(x)}<Tx str={15}>{S[x][0]}</Tx></Rad>)}</Rad>;
  const stort = (str: number) => (maal ? <Ring andel={tatt / maal} str={str} tykk={str * 0.1} farge="#8CF0A8"><Tx str={str * 0.36} vekt="800">{tallet}</Tx></Ring> : <Tx str={str * 0.62} vekt="800">{tallet}</Tx>);
  return (
    <Ramme p={p} farge="#1F4E6B" til="#2E7480" ikon="calendar.badge.checkmark" tittel="Frikjøp" g={g}>
      {tom && (f === 'liten' || f === 'bred') ? <><Tx str={21} vekt="800">Hvilke dager har du frikjøp?</Tx><View style={{ flex: 1 }} /><Rad><Kn sterk ikon="calendar" tekst="Trykk på dagene" trykk={p.maksimer} /></Rad></>
        : valgt(p, 'utseende', 'tall') === 'plakat' && !p.stor && neste ? <Plakat p={p} bilde={(b) => <Ikon navn="calendar.badge.checkmark" str={b * 0.8} farge={S[neste[1]][1]} />} over={neste[1] === 'fri' ? 'Neste frikjøp' : 'Søkt frikjøp'} stort={omDager(dagerFra(na, neste[0]))} under={Stor(naar(neste[0], na))} />
        : tom && f !== 'stor' ? <Midt bilde={<Ikon navn="calendar.badge.checkmark" str={90} farge="#8CF0A8" />} hode="Hvilke dager har du frikjøp?"><Kn sterk ikon="calendar" tekst="Trykk på dagene" trykk={p.maksimer} /></Midt>
        : f === 'liten' ? <Rad stil={{ flex: 1, gap: 14 }}>{stort(96)}<View style={{ flex: 1 }}><Tx str={18} vekt="700">{tallTekst}</Tx><Tx str={16} svak>{nesteTekst}</Tx></View></Rad>
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 18 }}>{stort(108)}<View style={{ flex: 1 }}><Tx str={20} vekt="700">{tallTekst}</Tx><Tx str={17} svak>{nesteTekst}</Tx></View><View style={{ gap: 4 }}>{kommer.slice(0, 4).map(([d, v]) => <Rad key={d}>{farge(v)}<Tx str={17}>{Stor(naar(d, na))}</Tx></Rad>)}</View></Rad>
        : f === 'stor' ? (
          <Kolonner>
            <Kolonne del={1.8}>
              <Rad><Kn ikon="chevron.left" navn="Forrige måned" trykk={() => settFlytt(flytt - 1)} /><Kn ikon="chevron.right" navn="Neste måned" trykk={() => settFlytt(flytt + 1)} /></Rad>
              {mnd(flytt, 66, true)}{forklar}<Tx str={16} svak>Trykk på en dag: søkt, frikjøp, orgperm, vanlig.</Tx>
            </Kolonne>
            <Kolonne><Rad stil={{ gap: 16 }}>{stort(120)}<Tx str={22} style={{ flex: 1 }}>{tallTekst}</Tx></Rad>
              <Kort><Tx str={18}>{`Frikjøp i ${aar}: ${tatt}`}</Tx><Tx str={18}>{`Orgperm i ${aar}: ${antall('org', (d) => d.startsWith(aar))}`}</Tx>{nesteAar ? <Tx str={18}>{`Frikjøp i ${nesteAarstall}: ${nesteAar}`}</Tx> : null}</Kort>
              {kommer.length ? <Tx str={18} vekt="700" svak>Kommer</Tx> : null}{kommer.slice(0, 10).map(([d, v]) => <Rad key={d} stil={{ minHeight: 36 }}>{farge(v, 18)}<Tx str={19} style={{ flex: 1 }}>{Stor(naar(d, na))}</Tx><Tx str={16} svak>{S[v][0]}</Tx></Rad>)}
            </Kolonne>
          </Kolonner>
        ) : f === 'midt' ? <Delt venstre={<><Rad stil={{ gap: 14 }}>{stort(120)}<Tx str={20} vekt="700" style={{ flex: 1 }}>{tallTekst}</Tx></Rad>{kommer.slice(0, 4).map(([d, v]) => <Rad key={d}>{farge(v)}<Tx str={17}>{Stor(naar(d, na))}</Tx></Rad>)}</>} hoyre={<View style={{ flex: 1, justifyContent: 'center' }}>{mnd(0, 40, false)}</View>} />
        : <><Rad stil={{ gap: 12 }}>{stort(76)}<View style={{ flex: 1 }}><Tx str={17} vekt="700">{tallTekst}</Tx><Tx str={15} svak>{nesteTekst}</Tx></View></Rad><View style={{ flex: 1, justifyContent: 'center', gap: 12 }}>{mnd(0, p.h > 2 ? 30 : 21, false)}{p.h > 2 ? mnd(1, 24, false) : null}</View>{p.h > 2 ? forklar : null}</>}
    </Ramme>
  );
}

export const frikjop: FlisType = {
  type: 'frikjop', navn: 'Frikjøp', ikon: 'calendar.badge.checkmark', farge: '#1F4E6B', under: 'Dager igjen, neste dag og måneden', kategori: 'Jobb og reise', b: 1, h: 1, populær: 60, kunTor: true, kilder: ['lager.frikjop', 'frikjop'],
  valg: [utseende(['tall', 'Tall og måned'], ['plakat', 'Nedtelling til neste']), { id: 'maal', navn: 'Dager i året (0 er uten mål)', slag: 'tall', min: 0, maks: 200, standard: 0 }], Flis,
};
