import { useEffect, useRef, useState } from 'react';
import { Pressable, View } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { type Enhet, useKilde, utfor } from './data';
import { Delt, form, Ikon, isoDag, klokka, Kn, Knapper, KobleTil, Kolonne, Kolonner, Kort, naar, Rad, Ramme, Ring, Plakat, statusTekst, Stolpe, Tx, utseende, useAapent, useGjor, valgt } from './nye-felles';
import { dogn, nesteVakt } from './nye-vakt';
import { Sporliste, usePosisjoner, useReise } from './sporing';
import type { FlisProps, FlisType } from './typer';

// Bilen fra Home Assistant: batteri, rekkevidde, lading, varme, og lås, bagasjerom, frunk og ladeport (Tor 28.12.2026 kl. 12.02).
// Alt er ett trykk, med Angre etterpå (Tor kl. 13.43 og 13.44). Det som står åpent, synes på flisa til det er lukket.
/** Er skjermen meldt inn hos bilen? Mangler kilden, sier flisa ingenting om det. */
export type Styring = { tilstand: 'ingen' | 'venter' | 'godkjent' | 'avvist' };
const num = (e: Enhet | undefined, n: string) => (typeof e?.attr[n] === 'number' ? (e.attr[n] as number) : undefined);
/** Det som står åpent: tydelig og gult så lenge det varer, også på den minste flisa. Ett trykk setter det tilbake. */
type Aapent = { id: string; tekst: string; ikon: string; knapp?: string; gjor?: () => void };
function Merket({ x, lav, tett }: { x: Aapent; lav?: boolean; tett?: boolean }) {
  return (
    <Pressable onPress={x.gjor} disabled={!x.gjor} accessibilityRole="button" accessibilityLabel={x.knapp ? `${x.tekst}. ${x.knapp}` : x.tekst}
      style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: tett ? 34 : lav ? 40 : 52, paddingLeft: 14, paddingRight: 5, borderRadius: 26, backgroundColor: '#FFE08A', alignSelf: 'stretch' }, pressed && { opacity: 0.6 }]}>
      <Ikon navn={x.ikon} str={lav ? 17 : 20} farge="#1C1C1E" /><Tx str={lav ? 16 : 18} vekt="800" style={{ color: '#1C1C1E', flex: 1 }}>{x.tekst}</Tx>
      {x.knapp ? <View style={{ minHeight: tett ? 28 : lav ? 32 : 42, borderRadius: 21, paddingHorizontal: 14, justifyContent: 'center', backgroundColor: '#1C1C1E' }}><Tx str={lav ? 15 : 17} vekt="700" style={{ color: '#fff' }}>{x.knapp}</Tx></View> : null}
    </Pressable>
  );
}

/** Fra siden, til de mindre flisene */
function Bil({ b, batteri, varm, lader }: { b: number; batteri?: number; varm?: boolean; lader?: boolean }) {
  const a = Math.max(0, Math.min(1, (batteri ?? 0) / 100));
  return (
    <Svg width={b} height={b * 0.42} viewBox="0 0 300 126">
      <Path d="M18 84 Q16 62 44 57 L86 51 Q116 22 158 21 Q206 20 236 50 L268 58 Q286 63 285 84 Q285 95 274 95 L30 95 Q19 95 18 84Z" fill="#F3F6FA" />
      <Path d="M100 51 Q124 31 152 30 L152 51Z M160 30 Q198 30 222 51 L160 51Z" fill={varm ? '#FFB36B' : '#3B4B63'} />
      <Rect x={62} y={66} width={176} height={14} rx={7} fill="#CBD5E1" /><Rect x={62} y={66} width={176 * a} height={14} rx={7} fill={batteri != null && batteri < 20 ? '#FFC04D' : '#34C46B'} />
      {[80, 224].map((x) => <Circle key={x} cx={x} cy={95} r={21} fill="#1F2937" />)}{[80, 224].map((x) => <Circle key={'f' + x} cx={x} cy={95} r={10} fill="#9CA8B8" />)}
      {lader ? <Path d="M20 78 Q0 80 2 102 L2 124" stroke="#8CF0A8" strokeWidth={5} fill="none" strokeLinecap="round" /> : null}
    </Svg>
  );
}
/** Ovenfra, til den store: delene han kan trykke på ligger oppå */
function Ovenfra({ b, varm, lader, bak, foran }: { b: number; varm?: boolean; lader?: boolean; bak?: boolean; foran?: boolean }) {
  return (
    <Svg width={b} height={b * 0.46} viewBox="0 0 560 258">
      {[[104, 6], [392, 6], [104, 226], [392, 226]].map(([x, y]) => <Rect key={`${x}${y}`} x={x} y={y} width={76} height={26} rx={12} fill="#1F2937" />)}
      <Path d="M70 20 H430 Q520 24 540 84 Q548 129 540 174 Q520 234 430 238 H70 Q26 232 20 176 Q14 129 20 82 Q26 26 70 20Z" fill="#E9EEF5" />
      <Path d="M368 44 Q414 82 414 129 Q414 176 368 214 L330 194 Q346 160 346 129 Q346 98 330 64Z M150 48 L182 66 Q172 98 172 129 Q172 160 182 192 L150 210 Q124 172 124 129 Q124 86 150 48Z" fill={varm ? '#FFB36B' : '#3B4B63'} />
      <Path d="M186 62 H326 Q340 96 340 129 Q340 162 326 196 H186 Q176 162 176 129 Q176 96 186 62Z" fill="#CBD5E1" />
      {bak ? <Path d="M22 70 Q14 129 22 188 L2 200 Q-8 129 2 58Z" fill="#FFE08A" /> : null}{foran ? <Path d="M538 74 Q552 129 538 184 L558 194 Q566 129 558 64Z" fill="#FFE08A" /> : null}
      <Path d="M532 72 l10 22 M532 186 l10 -22" stroke="#FFD166" strokeWidth={7} strokeLinecap="round" />
      {lader ? <Path d="M64 22 Q60 2 30 2 L0 2" stroke="#34C46B" strokeWidth={8} fill="none" strokeLinecap="round" /> : null}
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const spurt = useRef(false);
  const na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('hus'), styring = useKilde('bil.styring').data as Styring | undefined, v = nesteVakt(useKilde('vakter').data, na), pos = usePosisjoner(), aapent = useAapent(p, 'litt');
  // Første gang bilen er stor, meldes skjermen inn, så det er gjort når han trykker
  const ikkeInne = !!styring && styring.tilstand !== 'godkjent';
  useEffect(() => { if (p.stor && ikkeInne && !spurt.current) { spurt.current = true; utfor('bil.styring', {}); } }, [p.stor, ikkeInne]);
  const biler = (k.data ?? []).filter((x) => x.slag === 'bil'), [nr, settNr] = useState(0), oensket = valgt(p, 'bil', '');
  const bil = biler[(Math.max(0, biler.findIndex((x) => x.id === oensket)) + nr) % Math.max(1, biler.length)];
  const reise = useReise(p, pos.alle.find((x) => x.slag === 'bil' && (biler.length < 2 || x.navn === bil?.navn)));
  const farge = '#175A66', til = '#247068';
  if (!bil) return <Ramme p={p} farge={farge} til={til} ikon="car.fill" tittel="Bilen"><KobleTil p={p} ikon="car.fill" hva="Batteri, varme og lås" hvordan={statusTekst(k, k.status === 'klar' ? 'Home Assistant sender ikke bilen ennå.' : 'Bilen kommer fra Home Assistant.')} /></Ramme>;
  const at = bil.attr, batteri = num(bil, 'batteri'), rekk = num(bil, 'rekkevidde'), inne = num(bil, 'inne'), ute = num(bil, 'ute'), full = num(bil, 'full'), effekt = num(bil, 'effekt'), kmt = num(bil, 'kmPerTime'), ankomst = num(bil, 'ankomst'), sist = num(bil, 'sist');
  const varm = at.varm === true, lader = at.lader === true, laast = typeof at.laast === 'boolean' ? at.laast : undefined, svarer = at.svarer !== false && bil.tilstand !== 'unavailable', aapen = (n: string) => at[n] === 'åpen';
  const gaa = v ? dogn(v, { sovn: 8, klar: 45, reise: reise.min }).gaa : 0, nok = rekk == null || rekk >= reise.km, snart = gaa > na && gaa - na < 45 * 60000;
  const status = !svarer ? 'Bilen svarer ikke' : ikkeInne ? 'Kobles til bilen når du trykker' : ankomst && ankomst > na ? `Framme ${klokka(ankomst)}` : lader ? (full ? `Lader, full ${klokka(full)}` : 'Lader') : gaa > na && gaa - na < 20 * 3600000 ? (!nok ? 'Trenger lading før vakta' : snart && !varm ? 'Klar, men kald' : 'Klar til vakta') : bil.tilstand === 'kjører' ? 'Kjører' : 'Parkert';
  const kan = (h: string) => svarer && bil.kan.includes(h);
  // Angre kommer med kvitteringen, og bare når bilen kan gjøre det motsatte
  const gjor = (tekst: string, h: string, data = {}) => { g.kjor(tekst, `bil.${h}`, { id: bil.id, ...data }); };
  const laasNaa = () => gjor('Bilen er låst', 'laas'), laasOppNaa = () => gjor('Bilen er låst opp', 'laasOpp');
  const bagasje = (aapne: boolean) => gjor(aapne ? 'Bagasjerommet er åpent' : 'Bagasjerommet er lukket', 'bagasjerom', { aapne });
  const ladeport = (aapne: boolean) => gjor(aapne ? 'Ladeporten er åpen' : 'Ladeporten er lukket', 'ladeport', { aapne });
  // Å låse og lukke går alltid. Å åpne vises når veggen er åpen.
  const staar: Aapent[] = svarer ? [
    ...(laast === false && bil.tilstand !== 'kjører' ? [{ id: 'laas', tekst: 'Ulåst', ikon: 'lock.open.fill', ...(kan('laas') ? { knapp: 'Lås', gjor: laasNaa } : {}) }] : []),
    ...(aapen('bagasjerom') ? [{ id: 'bagasjerom', tekst: 'Bagasjerommet er åpent', ikon: 'suitcase.fill', ...(kan('bagasjeromLukk') ? { knapp: 'Lukk', gjor: () => bagasje(false) } : {}) }] : []),
    ...(aapen('frunk') ? [{ id: 'frunk', tekst: 'Frunken er åpen', ikon: 'shippingbox.fill' }] : []),
  ] : [];
  const merker = staar.length ? <View style={{ gap: f === 'liten' && staar.length > 2 ? 4 : 6, alignSelf: 'stretch' }}>{staar.map((x) => <Merket key={x.id} x={x} lav={f === 'liten' || f === 'bred' || (f === 'midt' && staar.length > 1)} tett={f === 'liten' && staar.length > 2} />)}</View> : null;
  const varme = kan('varme') ? <Kn paa={varm} ikon={varm ? 'thermometer.sun.fill' : 'thermometer.medium'} tekst={f === 'liten' ? (varm ? 'Varm' : 'Varme') : varm ? 'Slå av varmen' : 'Varm bilen'} navn={varm ? 'Slå av varmen' : 'Varm bilen'} trykk={() => gjor(varm ? 'Varmen er slått av' : 'Bilen varmes opp', 'varme', { paa: !varm })} /> : null;
  const laas = aapent && laast && kan('laasOpp') ? <Kn ikon="lock.fill" tekst="Lås opp" trykk={laasOppNaa} /> : null;
  const luke = (h: 'bagasjerom' | 'frunk') => (!aapent || !kan(h) || aapen(h) ? null : h === 'bagasjerom' ? <Kn ikon="suitcase.fill" tekst="Åpne bagasjerommet" trykk={() => bagasje(true)} />
    : <View style={{ alignItems: 'flex-end', gap: 2 }}><Kn ikon="shippingbox.fill" tekst="Åpne frunken" trykk={() => gjor('Frunken er åpen. Den må lukkes for hånd', 'frunk')} /><Tx str={14} svak>Lukkes for hånd</Tx></View>);
  const port = (aapen('ladeport') ? kan('ladeportLukk') : aapent && kan('ladeport')) ? <Kn paa={aapen('ladeport')} ikon="bolt.car.fill" tekst={aapen('ladeport') ? 'Lukk ladeporten' : 'Åpne ladeporten'} trykk={() => ladeport(!aapen('ladeport'))} /> : null;
  const prosent = <Tx str={f === 'liten' ? 32 : p.stor ? 80 : 52} vekt="800">{batteri != null ? `${Math.round(batteri)} %` : '–'}</Tx>;
  const linje = [rekk != null ? `${Math.round(rekk)} km` : '', inne != null ? `${Math.round(inne)}° inne` : '', p.stor && ute != null ? `${Math.round(ute)}° ute` : ''].filter(Boolean).join(' · ');
  const neste = biler.length > 1 ? <Kn ikon="chevron.right" navn="Neste bil" trykk={() => settNr(nr + 1)} /> : null, spor = pos.alle.filter((x) => x.slag === 'bil' && (biler.length < 2 || x.navn === bil.navn));
  const tegning = (b: number) => <View style={{ opacity: svarer ? 1 : 0.5 }}><Bil b={b} batteri={batteri} varm={varm} lader={lader} /></View>;
  return (
    <Ramme p={p} farge={farge} til={til} ikon="car.fill" tittel={biler.length > 1 ? bil.navn : 'Bilen'} g={g}>
      {f === 'liten' && merker ? (
        <>{staar.length > 2 ? null : <Rad stil={{ flex: 1, gap: 10 }}><Tx str={staar.length > 1 ? 20 : 28} vekt="800">{batteri != null ? `${Math.round(batteri)} %` : 'Bilen'}</Tx><Tx str={15} style={{ flex: 1 }}>{status}</Tx>{staar.length > 1 ? null : varme}</Rad>}{merker}</>
      ) : valgt(p, 'utseende', 'bil') === 'ring' && !p.stor && p.b * p.h > 1 ? (
        <Plakat p={p} bilde={(b) => <Ring andel={(batteri ?? 0) / 100} str={b} tykk={b * 0.1} farge={nok ? '#8CF0A8' : '#FFC04D'}><Ikon navn={lader ? 'bolt.car.fill' : 'car.fill'} str={b * 0.38} /></Ring>} over={status} stort={batteri != null ? `${Math.round(batteri)} %` : 'Ukjent'} under={linje} knapp={<>{merker}{varme}{laas}</>} />
      ) : valgt(p, 'utseende', 'bil') === 'ring' && f === 'liten' ? (
        <><Rad stil={{ flex: 1, gap: 12 }}><Ring andel={(batteri ?? 0) / 100} str={62} tykk={8} farge={nok ? '#8CF0A8' : '#FFC04D'}><Ikon navn="car.fill" str={26} /></Ring><View style={{ flex: 1 }}><Tx str={28} vekt="800">{batteri != null ? `${Math.round(batteri)} %` : 'Ukjent'}</Tx><Tx str={15}>{status}</Tx></View></Rad><Rad>{varme}{laas}</Rad></>
      ) : f === 'liten' ? (
        <><Rad stil={{ flex: 1 }}><View style={{ flex: 1 }}>{prosent}<Tx str={15}>{status}</Tx></View>{tegning(116)}</Rad><Rad>{varme}{laas}</Rad></>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 18 }}>{tegning(210)}<View style={{ flex: 1 }}>{prosent}<Tx str={17}>{status}</Tx><Tx str={15} svak>{linje}</Tx></View><View style={{ gap: 6, width: merker ? 268 : undefined, maxWidth: merker ? 268 : 210 }}>{merker}{staar.length > 1 ? null : varme}{laas}</View></Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne del={1.9} fast>
            <Rad stil={{ gap: 24 }}>{prosent}<View style={{ flex: 1 }}><Tx str={28} vekt="700">{status}</Tx><Tx str={20}>{linje}</Tx></View>{neste}</Rad>
            <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>
              <View style={{ width: 620, height: 400, alignItems: 'center', justifyContent: 'center' }}>
                <View style={{ opacity: svarer ? 1 : 0.5 }}><Ovenfra b={560} varm={varm} lader={lader} bak={aapen('bagasjerom')} foran={aapen('frunk')} /></View>
                <View style={{ position: 'absolute', left: 0, bottom: 4 }}>{luke('bagasjerom')}</View>
                <View style={{ position: 'absolute', right: 0, bottom: 4 }}>{luke('frunk')}</View>
                <View style={{ position: 'absolute', left: 0, top: 4 }}>{port}</View>
                {laas ? <View style={{ position: 'absolute', top: 172, left: 213, width: 170, alignItems: 'center' }}><View style={{ backgroundColor: 'rgba(23,60,70,.94)', borderRadius: 28 }}>{laas}</View></View> : null}
              </View>
            </View>
            <Rad stil={{ gap: 6 }}>{staar.length > 2 ? null : varme}{staar.map((x) => <View key={x.id} style={{ flex: x.id === 'bagasjerom' ? 2 : 1.1 }}><Merket x={x} lav={staar.length > 1} /></View>)}</Rad>
          </Kolonne>
          <Kolonne tittel="Lading">
            <Kort><Stolpe andel={(batteri ?? 0) / 100} farge="#8CF0A8" tykk={14} /><Tx str={19}>{lader ? (full ? `Full ${klokka(full)}` : 'Lader nå') : 'Lader ikke'}</Tx>{lader && (effekt != null || kmt != null) ? <Tx str={17} svak>{[effekt != null ? `${effekt.toFixed(1).replace('.', ',')} kW` : '', kmt != null ? `${Math.round(kmt)} km i timen` : ''].filter(Boolean).join(' · ')}</Tx> : null}</Kort>
            {gaa > na ? <Kort><Rad><Ikon navn="tram.fill" str={24} /><View style={{ flex: 1 }}><Tx str={19} vekt="700">{`Du går ${naar(isoDag(gaa), na)} ${klokka(gaa)}`}</Tx><Tx str={16} svak>{nok ? `Nok strøm, turen trenger ${reise.km} km` : `Bør lade, turen trenger ${reise.km} km`}</Tx></View></Rad></Kort> : null}
            {spor.length ? <><Tx str={18} vekt="700" svak>Hvor den er</Tx><Sporliste ting={spor} na={na} aapent={aapent} hjem={pos.hjem} /></> : null}
            {sist && !svarer ? <Tx str={16} svak>{`Sist hørt fra ${naar(isoDag(sist), na)} ${klokka(sist)}`}</Tx> : null}
          </Kolonne>
        </Kolonner>
      ) : f === 'midt' ? (
        <Delt del={1.25} venstre={<View style={{ alignItems: 'center' }}>{tegning(340)}</View>} hoyre={<><View style={{ flex: 1, justifyContent: 'center' }}><Tx str={64} vekt="800">{batteri != null ? `${Math.round(batteri)} %` : '–'}</Tx><Tx str={22} vekt="700">{status}</Tx><Tx str={17}>{linje}</Tx></View>{merker}<Knapper>{varme}{laas}{luke('bagasjerom')}</Knapper></>} />
      ) : (
        <>
          <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{tegning(Math.min(p.bredde - 40, Math.max(120, (p.hoyde - 230 - staar.length * 58) / 0.42)))}</View>
          <Rad stil={{ gap: 14 }}>{prosent}<View style={{ flex: 1 }}><Tx str={18} vekt="700">{status}</Tx><Tx str={16}>{linje}</Tx></View></Rad>
          {merker}<Knapper>{varme}{laas}{p.h > 2 ? luke('bagasjerom') : null}</Knapper>
        </>
      )}
    </Ramme>
  );
}

export const bilen: FlisType = {
  type: 'bilen', navn: 'Bilen', ikon: 'car.fill', farge: '#175A66', under: 'Batteri, varme, lås og klar til vakta', kategori: 'Jobb og reise', b: 1, h: 1, populær: 80, kilder: ['hus'],
  valg: [
    utseende(['bil', 'Tegnet bil'], ['ring', 'Batteriring']),
    { id: 'bil', navn: 'Vis først', slag: 'fra', kilde: 'biler' }, { id: 'reise', navn: 'Reisetid til jobb (0 regner den ut)', slag: 'tall', min: 0, maks: 180, steg: 5, enhet: 'min', standard: 0 },
    { id: 'km', navn: 'Klar når den har minst (0 regner det ut)', slag: 'tall', min: 0, maks: 300, steg: 10, enhet: 'km', standard: 0 },
  ],
  Flis,
};
