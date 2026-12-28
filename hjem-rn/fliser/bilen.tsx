import * as Haptics from 'expo-haptics';
import { useRef, useState } from 'react';
import { Animated, Easing, Pressable, View } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { type Enhet, useKilde } from './data';
import { Delt, form, Ikon, isoDag, klokka, Kn, Knapper, KobleTil, Kolonne, Kolonner, Kort, naar, Rad, Ramme, Ring, Plakat, statusTekst, Stolpe, Tx, utseende, useAapent, useGjor, valgt } from './nye-felles';
import { dogn, nesteVakt } from './nye-vakt';
import { Sporliste, usePosisjoner, useReise } from './sporing';
import type { FlisProps, FlisType } from './typer';

// Bilen fra Home Assistant: batteri, rekkevidde, lading, varme, og lås, bagasjerom, frunk og ladeport (Tor 28.12.2026 kl. 12.02).
// Lås er ett trykk. Det som åpner bilen, må holdes inne et halvt sekund mens ringen fylles.
/** Skjermen må godkjennes én gang: han trykker på en fysisk knapp hjemme innen to minutter */
export type Styring = { tilstand: 'ingen' | 'venter' | 'godkjent' | 'avvist'; til?: number; grunn?: string };
const num = (e: Enhet | undefined, n: string) => (typeof e?.attr[n] === 'number' ? (e.attr[n] as number) : undefined);
const HOLD = 500, OMKRETS = 2 * Math.PI * 20;
const HoldRing = Animated.createAnimatedComponent(Circle);

/** Hold inne til ringen er full. Ringen er bare det han ser: Swift måler holdet selv før noe sendes til bilen. */
function HoldKn({ tekst, ikon, under, gjor, lys, bred }: { tekst: string; ikon: string; under?: string; gjor: () => void; lys?: boolean; bred?: boolean }) {
  const v = useRef(new Animated.Value(0)).current, [holder, sett] = useState(false);
  const inn = () => { sett(true); Haptics.selectionAsync(); v.setValue(0); Animated.timing(v, { toValue: 1, duration: HOLD, easing: Easing.linear, useNativeDriver: false }).start(({ finished }) => { if (!finished) return; Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Heavy); sett(false); v.setValue(0); gjor(); }); };
  const ut = () => { v.stopAnimation(); v.setValue(0); sett(false); };
  return (
    <Pressable onPress={() => {}} onPressIn={inn} onPressOut={ut} accessibilityRole="button" accessibilityLabel={tekst} accessibilityHint="Hold inne i et halvt sekund"
      style={{ flexDirection: 'row', alignItems: 'center', gap: 10, paddingRight: 16, paddingLeft: 4, minHeight: 52, borderRadius: 26, backgroundColor: lys ? '#FFE08A' : holder ? 'rgba(255,255,255,.34)' : 'rgba(255,255,255,.2)', alignSelf: bred ? 'stretch' : 'auto' }}>
      <View style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}>
        <Svg width={44} height={44} style={{ position: 'absolute' }}><Circle cx={22} cy={22} r={20} stroke={lys ? 'rgba(0,0,0,.2)' : 'rgba(255,255,255,.3)'} strokeWidth={4} fill="none" /><HoldRing cx={22} cy={22} r={20} stroke={lys ? '#1C1C1E' : '#fff'} strokeWidth={4} fill="none" strokeDasharray={`${OMKRETS} ${OMKRETS}`} strokeDashoffset={v.interpolate({ inputRange: [0, 1], outputRange: [OMKRETS, 0] })} transform="rotate(-90 22 22)" /></Svg>
        <Ikon navn={ikon} str={20} farge={lys ? '#1C1C1E' : '#fff'} />
      </View>
      <View style={{ flexShrink: 1 }}><Tx str={16} vekt="700" style={{ color: lys ? '#1C1C1E' : '#fff' }}>{holder ? 'Hold inne' : tekst}</Tx>{under ? <Tx str={14} style={{ color: lys ? '#1C1C1E' : 'rgba(255,255,255,.8)' }}>{under}</Tx> : null}</View>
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

/** Teller ned mens skjermen venter på den fysiske knappen */
function Venter({ til, kort }: { til?: number; kort: boolean }) {
  const na = useNa(1000), sek = til ? Math.max(0, Math.ceil((til - na) / 1000)) : null;
  return <Rad stil={{ minHeight: 44, gap: 10, flexShrink: 1 }}><Ring andel={sek == null ? 1 : sek / 120} str={42} tykk={5} farge="#FFE08A">{sek == null ? <Ikon navn="hand.tap.fill" str={20} /> : <Tx str={15} vekt="800">{sek}</Tx>}</Ring><Tx str={kort ? 15 : 17} vekt="700" style={{ flexShrink: 1 }}>Trykk på en av lysknappene hjemme</Tx></Rad>;
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('hus'), styring = useKilde('bil.styring').data as Styring | undefined, v = nesteVakt(useKilde('vakter').data, na), pos = usePosisjoner(), aapent = useAapent(p, 'litt');
  const biler = (k.data ?? []).filter((x) => x.slag === 'bil'), [nr, settNr] = useState(0), oensket = valgt(p, 'bil', '');
  const bil = biler[(Math.max(0, biler.findIndex((x) => x.id === oensket)) + nr) % Math.max(1, biler.length)];
  const reise = useReise(p, pos.alle.find((x) => x.slag === 'bil' && (biler.length < 2 || x.navn === bil?.navn)));
  const farge = '#175A66', til = '#247068';
  if (!bil) return <Ramme p={p} farge={farge} til={til} ikon="car.fill" tittel="Bilen"><KobleTil p={p} ikon="car.fill" hva="Batteri, varme og lås" hvordan={statusTekst(k, k.status === 'klar' ? 'Home Assistant sender ikke bilen ennå.' : 'Bilen kommer fra Home Assistant.')} /></Ramme>;
  const at = bil.attr, batteri = num(bil, 'batteri'), rekk = num(bil, 'rekkevidde'), inne = num(bil, 'inne'), ute = num(bil, 'ute'), full = num(bil, 'full'), effekt = num(bil, 'effekt'), kmt = num(bil, 'kmPerTime'), ankomst = num(bil, 'ankomst'), sist = num(bil, 'sist');
  const varm = at.varm === true, lader = at.lader === true, laast = typeof at.laast === 'boolean' ? at.laast : undefined, svarer = at.svarer !== false && bil.tilstand !== 'unavailable', aapen = (n: string) => at[n] === 'åpen';
  const gaa = v ? dogn(v, { sovn: 8, klar: 45, reise: reise.min }).gaa : 0, nok = rekk == null || rekk >= reise.km, snart = gaa > na && gaa - na < 45 * 60000;
  const status = !svarer ? 'Bilen svarer ikke' : ankomst && ankomst > na ? `Framme ${klokka(ankomst)}` : lader ? (full ? `Lader, full ${klokka(full)}` : 'Lader') : gaa > na && gaa - na < 20 * 3600000 ? (!nok ? 'Trenger lading før vakta' : snart && !varm ? 'Klar, men kald' : 'Klar til vakta') : bil.tilstand === 'kjører' ? 'Kjører' : 'Parkert';
  // Styringen er av til han slår den på for denne skjermen, og delene som åpner bilen vises bare når veggen er åpen
  const paa = styring?.tilstand === 'godkjent', venter = styring?.tilstand === 'venter', avvist = styring?.tilstand === 'avvist';
  const beOm = () => { g.kjor('Trykk på en av lysknappene hjemme', 'bil.styring', { paa: true }); };
  const slaaPaa = paa || !aapent ? null : venter ? <Venter til={styring?.til} kort={f === 'liten'} /> : <Kn ikon="car.fill" tekst={avvist ? 'Prøv igjen' : 'Styr bilen herfra'} navn="Styr bilen fra denne skjermen" trykk={beOm} />;
  const kan = (h: string) => paa && svarer && bil.kan.includes(h), gjor = (tekst: string, h: string, data = {}) => { g.kjor(tekst, `bil.${h}`, { id: bil.id, ...data }); };
  const varme = kan('varme') ? <Kn paa={varm} ikon={varm ? 'thermometer.sun.fill' : 'thermometer.medium'} tekst={f === 'liten' ? (varm ? 'Varm' : 'Varme') : varm ? 'Slå av varmen' : 'Varm bilen'} navn={varm ? 'Slå av varmen' : 'Varm bilen'} trykk={() => gjor(varm ? 'Varmen er slått av' : 'Bilen varmes opp', 'varme', { paa: !varm })} /> : null;
  const laas = !aapent || laast === undefined ? null : laast ? (kan('laasOpp') ? <HoldKn ikon="lock.fill" tekst="Lås opp" under={f === 'liten' ? undefined : 'Låst'} gjor={() => gjor('Bilen er låst opp', 'laasOpp')} /> : null) : kan('laas') ? <Kn sterk ikon="lock.open.fill" tekst="Lås" trykk={() => gjor('Bilen er låst', 'laas')} /> : null;
  const luke = (h: 'bagasjerom' | 'frunk', navn: string, ikon: string) => (aapent && kan(h) ? <HoldKn ikon={ikon} tekst={navn} under={aapen(h) ? 'Åpent' : 'Lukket'} lys={aapen(h)} gjor={() => gjor(`${navn}: sendt til bilen`, h)} /> : null);
  const port = aapent && kan('ladeport') ? <Kn paa={aapen('ladeport')} ikon="bolt.car.fill" tekst={aapen('ladeport') ? 'Lukk ladeporten' : 'Åpne ladeporten'} trykk={() => gjor(aapen('ladeport') ? 'Ladeporten lukkes' : 'Ladeporten åpnes', 'ladeport', { aapne: !aapen('ladeport') })} /> : null;
  const prosent = <Tx str={f === 'liten' ? 32 : p.stor ? 80 : 52} vekt="800">{batteri != null ? `${Math.round(batteri)} %` : '–'}</Tx>;
  const linje = [rekk != null ? `${Math.round(rekk)} km` : '', inne != null ? `${Math.round(inne)}° inne` : '', p.stor && ute != null ? `${Math.round(ute)}° ute` : ''].filter(Boolean).join(' · ');
  const neste = biler.length > 1 ? <Kn ikon="chevron.right" navn="Neste bil" trykk={() => settNr(nr + 1)} /> : null, spor = pos.alle.filter((x) => x.slag === 'bil' && (biler.length < 2 || x.navn === bil.navn));
  const tegning = (b: number) => <View style={{ opacity: svarer ? 1 : 0.5 }}><Bil b={b} batteri={batteri} varm={varm} lader={lader} /></View>;
  return (
    <Ramme p={p} farge={farge} til={til} ikon="car.fill" tittel={biler.length > 1 ? bil.navn : 'Bilen'} g={g}>
      {valgt(p, 'utseende', 'bil') === 'ring' && !p.stor && p.b * p.h > 1 ? (
        <Plakat p={p} bilde={(b) => <Ring andel={(batteri ?? 0) / 100} str={b} tykk={b * 0.1} farge={nok ? '#8CF0A8' : '#FFC04D'}><Ikon navn={lader ? 'bolt.car.fill' : 'car.fill'} str={b * 0.38} /></Ring>} over={status} stort={batteri != null ? `${Math.round(batteri)} %` : 'Ukjent'} under={linje} knapp={<>{varme}{laas}{slaaPaa}</>} />
      ) : valgt(p, 'utseende', 'bil') === 'ring' && f === 'liten' ? (
        <><Rad stil={{ flex: 1, gap: 12 }}><Ring andel={(batteri ?? 0) / 100} str={62} tykk={8} farge={nok ? '#8CF0A8' : '#FFC04D'}><Ikon navn="car.fill" str={26} /></Ring><View style={{ flex: 1 }}><Tx str={28} vekt="800">{batteri != null ? `${Math.round(batteri)} %` : 'Ukjent'}</Tx><Tx str={15}>{status}</Tx></View></Rad><Rad>{varme}{laas}{slaaPaa}</Rad></>
      ) : f === 'liten' ? (
        <><Rad stil={{ flex: 1 }}><View style={{ flex: 1 }}>{prosent}<Tx str={15}>{status}</Tx></View>{tegning(116)}</Rad><Rad>{varme}{laas}{slaaPaa}</Rad></>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 18 }}>{tegning(venter ? 150 : 210)}<View style={{ flex: 1 }}>{prosent}<Tx str={17}>{status}</Tx><Tx str={15} svak>{linje}</Tx></View><View style={{ gap: 6, maxWidth: 210 }}>{varme}{laas}{slaaPaa}</View></Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne del={1.9} fast>
            <Rad stil={{ gap: 24 }}>{prosent}<View style={{ flex: 1 }}><Tx str={28} vekt="700">{status}</Tx><Tx str={20}>{linje}</Tx></View>{neste}</Rad>
            <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>
              <View style={{ width: 620, height: 400, alignItems: 'center', justifyContent: 'center' }}>
                <View style={{ opacity: svarer ? 1 : 0.5 }}><Ovenfra b={560} varm={varm} lader={lader} bak={aapen('bagasjerom')} foran={aapen('frunk')} /></View>
                <View style={{ position: 'absolute', left: 0, bottom: 4 }}>{luke('bagasjerom', 'Bagasjerom', 'suitcase.fill')}</View>
                <View style={{ position: 'absolute', right: 0, bottom: 4 }}>{luke('frunk', 'Frunk', 'shippingbox.fill')}</View>
                <View style={{ position: 'absolute', left: 0, top: 4 }}>{port}</View>
                {laas ? <View style={{ position: 'absolute', top: 172, left: 213, width: 170, alignItems: 'center' }}><View style={{ backgroundColor: 'rgba(23,60,70,.94)', borderRadius: 28 }}>{laas}</View></View> : null}
              </View>
            </View>
            <Knapper>{varme}{slaaPaa}</Knapper>
            {!paa && aapent ? <Tx str={17} svak>{venter ? 'Da vet bilen at det er deg. Det gjøres én gang for hver skjerm.' : avvist ? `Skjermen ble ikke godkjent: ${styring?.grunn ?? 'ukjent grunn'}` : 'Varme, lås, bagasjerom, frunk og ladeport. Skjermen godkjennes med en av lysknappene hjemme.'}</Tx> : paa && !aapent ? <Tx str={16} svak>Lås og luker vises når veggen er låst opp.</Tx> : null}
          </Kolonne>
          <Kolonne tittel="Lading">
            <Kort><Stolpe andel={(batteri ?? 0) / 100} farge="#8CF0A8" tykk={14} /><Tx str={19}>{lader ? (full ? `Full ${klokka(full)}` : 'Lader nå') : 'Lader ikke'}</Tx>{lader && (effekt != null || kmt != null) ? <Tx str={17} svak>{[effekt != null ? `${effekt.toFixed(1).replace('.', ',')} kW` : '', kmt != null ? `${Math.round(kmt)} km i timen` : ''].filter(Boolean).join(' · ')}</Tx> : null}</Kort>
            {gaa > na ? <Kort><Rad><Ikon navn="tram.fill" str={24} /><View style={{ flex: 1 }}><Tx str={19} vekt="700">{`Du går ${naar(isoDag(gaa), na)} ${klokka(gaa)}`}</Tx><Tx str={16} svak>{nok ? `Nok strøm, turen trenger ${reise.km} km` : `Bør lade, turen trenger ${reise.km} km`}</Tx></View></Rad></Kort> : null}
            {spor.length ? <><Tx str={18} vekt="700" svak>Hvor den er</Tx><Sporliste ting={spor} na={na} aapent={aapent} hjem={pos.hjem} /></> : null}
            {sist && !svarer ? <Tx str={16} svak>{`Sist hørt fra ${naar(isoDag(sist), na)} ${klokka(sist)}`}</Tx> : null}
          </Kolonne>
        </Kolonner>
      ) : f === 'midt' ? (
        <Delt del={1.25} venstre={<View style={{ alignItems: 'center' }}>{tegning(340)}</View>} hoyre={<><View style={{ flex: 1, justifyContent: 'center' }}><Tx str={64} vekt="800">{batteri != null ? `${Math.round(batteri)} %` : '–'}</Tx><Tx str={22} vekt="700">{status}</Tx><Tx str={17}>{linje}</Tx></View><Knapper>{varme}{laas}{luke('bagasjerom', 'Bagasjerom', 'suitcase.fill')}{slaaPaa}</Knapper></>} />
      ) : (
        <>
          <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{tegning(Math.min(p.bredde - 40, Math.max(120, (p.hoyde - 230) / 0.42)))}</View>
          <Rad stil={{ gap: 14 }}>{prosent}<View style={{ flex: 1 }}><Tx str={18} vekt="700">{status}</Tx><Tx str={16}>{linje}</Tx></View></Rad>
          <Knapper>{varme}{laas}{p.h > 2 ? luke('bagasjerom', 'Bagasjerom', 'suitcase.fill') : null}{slaaPaa}</Knapper>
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
