import { useState } from 'react';
import { View } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { type Enhet, useKilde } from './data';
import { form, Ikon, klokka, Kn, Knapper, KobleTil, Kolonne, Kolonner, Kort, naar, isoDag, Rad, Ramme, statusTekst, Stolpe, tall, Tx, useAapent, useGjor, valgt } from './nye-felles';
import { dogn, nesteVakt } from './nye-vakt';
import { Sporliste, usePosisjoner } from './sporing';
import type { FlisProps, FlisType } from './typer';

// Bilen: batteri, rekkevidde og om den er klar til vakta. Lås, dører og ladeluke er med vilje ikke her.
const num = (e: Enhet | undefined, n: string) => (typeof e?.attr[n] === 'number' ? (e.attr[n] as number) : undefined);

export function Bil({ b, batteri, varm, lader }: { b: number; batteri?: number; varm?: boolean; lader?: boolean }) {
  const a = Math.max(0, Math.min(1, (batteri ?? 0) / 100));
  return (
    <Svg width={b} height={b * 0.42} viewBox="0 0 300 126">
      <Path d="M18 84 Q16 62 44 57 L86 51 Q116 22 158 21 Q206 20 236 50 L268 58 Q286 63 285 84 Q285 95 274 95 L30 95 Q19 95 18 84Z" fill="#F3F6FA" />
      <Path d="M100 51 Q124 31 152 30 L152 51Z M160 30 Q198 30 222 51 L160 51Z" fill={varm ? '#FFB36B' : '#3B4B63'} />
      <Rect x={62} y={66} width={176} height={14} rx={7} fill="#CBD5E1" />
      <Rect x={62} y={66} width={176 * a} height={14} rx={7} fill={batteri != null && batteri < 20 ? '#FFC04D' : '#34C46B'} />
      <Path d="M276 66 l8 3 v8 l-8 0z" fill="#FFE08A" />
      {[80, 224].map((x) => <Circle key={x} cx={x} cy={95} r={21} fill="#1F2937" />)}
      {[80, 224].map((x) => <Circle key={'f' + x} cx={x} cy={95} r={10} fill="#9CA8B8" />)}
      {lader ? <Path d="M20 78 Q0 80 2 102 L2 124" stroke="#8CF0A8" strokeWidth={5} fill="none" strokeLinecap="round" /> : null}
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('hus'), v = nesteVakt(useKilde('vakter').data, na), pos = usePosisjoner(), aapent = useAapent(p, 'litt');
  const biler = (k.data ?? []).filter((x) => x.slag === 'bil'), [nr, settNr] = useState(0);
  const oensket = valgt(p, 'bil', ''), start = Math.max(0, biler.findIndex((x) => x.id === oensket)), bil = biler[(start + nr) % Math.max(1, biler.length)];
  const farge = '#175A66', til = '#2A8178';
  if (!bil) return <Ramme p={p} farge={farge} til={til} ikon="car.fill" tittel="Bilen"><KobleTil p={p} ikon="car.fill" hva="Batteri, varme og «klar til vakta»" hvordan={statusTekst(k, k.status === 'klar' ? 'Home Assistant sender ikke bilen ennå.' : 'Bilen kommer fra Home Assistant.')} /></Ramme>;
  const batteri = num(bil, 'batteri'), rekk = num(bil, 'rekkevidde'), inne = num(bil, 'inne'), grense = num(bil, 'ladegrense'), full = num(bil, 'full'), varm = bil.attr.varm === true, lader = bil.attr.lader === true;
  const gaa = v ? dogn(v, { sovn: 8, klar: 45, reise: tall(p, 'reise', 60) }).gaa : 0, varmTil = num(bil, 'varmTil');
  const kan = (h: string) => bil.kan.includes(h);
  // Nok strøm fram og tilbake med god margin
  const klar = rekk != null && gaa > na ? (rekk >= tall(p, 'km', 80) ? 'Klar til vakta' : lader ? 'Lader til vakta' : 'Bør lades før vakta') : lader ? 'Lader nå' : bil.tilstand === 'kjører' ? 'Kjører nå' : 'Parkert';
  const varme = kan('varme') ? <Kn sterk={!varm} paa={varm} ikon={varm ? 'thermometer.sun.fill' : 'thermometer.medium'} tekst={varm ? 'Slå av varmen' : 'Varm nå'} trykk={() => g.kjor(varm ? 'Varmen er slått av' : 'Bilen varmes opp', 'bil.varme', { id: bil.id, paa: !varm })} /> : null;
  const tilVakt = kan('varmTil') && gaa > na ? <Kn paa={varmTil === gaa} ikon="alarm.fill" tekst={`Varm til ${klokka(gaa)}`} trykk={() => g.kjor(varmTil === gaa ? 'Bilen varmes ikke til vakta' : `Varm til ${klokka(gaa)} ${naar(isoDag(gaa), na)}`, 'bil.varmTil', { id: bil.id, tid: varmTil === gaa ? null : gaa })} /> : null;
  const prosent = <Tx str={f === 'liten' ? 38 : p.stor ? 88 : 52} vekt="800">{batteri != null ? `${Math.round(batteri)} %` : '–'}</Tx>;
  const linje = [rekk != null ? `${Math.round(rekk)} km` : '', inne != null ? `${Math.round(inne)}° inne` : ''].filter(Boolean).join(' · ');
  const neste = biler.length > 1 ? <Kn ikon="chevron.right" navn="Neste bil" trykk={() => settNr(nr + 1)} /> : null;
  const spor = pos.alle.filter((x) => x.slag === 'bil' && (biler.length < 2 || x.navn === bil.navn));
  return (
    <Ramme p={p} farge={farge} til={til} ikon="car.fill" tittel={biler.length > 1 ? bil.navn : 'Bilen'} g={g}>
      {f === 'liten' ? (
        <><Rad stil={{ flex: 1 }}><View style={{ flex: 1 }}>{prosent}<Tx str={16}>{klar}</Tx></View><Bil b={150} batteri={batteri} varm={varm} lader={lader} /></Rad>{p.visTittel ? null : <Rad>{varme}{neste}</Rad>}</>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 18 }}><Bil b={220} batteri={batteri} varm={varm} lader={lader} /><View style={{ flex: 1 }}>{prosent}<Tx str={17}>{[klar, linje].join(' · ')}</Tx></View><View style={{ gap: 6 }}>{varme}{tilVakt}</View></Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne del={1.6} fast>
            <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Bil b={540} batteri={batteri} varm={varm} lader={lader} /></View>
            <Rad stil={{ gap: 24 }}>{prosent}<View style={{ flex: 1 }}><Tx str={26} vekt="700">{klar}</Tx><Tx str={20}>{linje}</Tx></View>{neste}</Rad>
            <Knapper>{varme}{tilVakt}</Knapper>
          </Kolonne>
          <Kolonne tittel="Lading">
            <Kort><Stolpe andel={(batteri ?? 0) / 100} farge="#8CF0A8" tykk={14} /><Tx str={18}>{lader ? (full ? `Ferdig ${klokka(full)}` : 'Lader nå') : grense != null ? `Lader til ${grense} %` : 'Lader ikke nå'}</Tx></Kort>
            {kan('ladegrense') ? <Knapper>{[80, 100].map((n) => <Kn key={n} tekst={`Lad til ${n} %`} paa={grense === n} trykk={() => g.kjor(`Bilen lader til ${n} %`, 'bil.ladegrense', { id: bil.id, prosent: n })} />)}</Knapper> : null}
            {gaa > na ? <Kort><Rad><Ikon navn="tram.fill" str={22} /><Tx str={18} style={{ flex: 1 }}>{`Du går ${naar(isoDag(gaa), na)} ${klokka(gaa)}`}</Tx></Rad></Kort> : null}
            {spor.length ? <><Tx str={18} vekt="700" svak>Hvor den er</Tx><Sporliste ting={spor} na={na} aapent={aapent} hjem={pos.hjem} /></> : null}
          </Kolonne>
        </Kolonner>
      ) : (
        <>
          <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Bil b={Math.min(p.bredde - 40, (p.hoyde - 220) / 0.42)} batteri={batteri} varm={varm} lader={lader} /></View>
          <Rad stil={{ gap: 16 }}>{prosent}<View style={{ flex: 1 }}><Tx str={18} vekt="700">{klar}</Tx><Tx str={16}>{linje}</Tx></View></Rad>
          <Knapper>{varme}{tilVakt}</Knapper>
        </>
      )}
    </Ramme>
  );
}

export const bilen: FlisType = {
  type: 'bilen', navn: 'Bilen', ikon: 'car.fill', farge: '#175A66', under: 'Batteri, varme og klar til vakta', kategori: 'Jobb og reise', b: 1, h: 2, populær: 80, kilder: ['hus'],
  valg: [
    { id: 'bil', navn: 'Vis først', slag: 'fra', kilde: 'biler' }, { id: 'reise', navn: 'Reisetid til jobb', slag: 'tall', min: 0, maks: 180, steg: 5, enhet: 'min', standard: 60 },
    { id: 'km', navn: 'Klar når den har minst', slag: 'tall', min: 20, maks: 300, steg: 10, enhet: 'km', standard: 80 },
  ],
  Flis,
};
