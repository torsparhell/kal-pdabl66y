import { useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, ScrollView, View } from 'react-native';
import Svg, { Circle, G, Path, Text as SvgText } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { useNa } from '../nyeFliser';
import { Brikker, bryter, Data, ett, FELLESVALG, FYLL, farger, kl, Knapp, Konfettiregn, liste, merInnhold, midnatt, type Props, Rader, Ramme, Sym, Tx, useTema, v } from './deler-kjente1';
import { type Gjoremal, useKilde } from './data';
import { ordne } from './utsatt';
import { useLager } from '../meny/lager';
import { GRONN, HjemmeRing, Hjul, Hurtig, type Kryss, Oppgave, Plakaten, type Poeng, Poengtopp, tallord, useGrupper, useKryss, usePlakat, usePoeng } from './oppgavedeler-kjente1';
import type { FlisType } from './typer';

const TIDER = [{ v: '0', navn: 'Alt' }, { v: '5', navn: '5 min' }, { v: '15', navn: '15 min' }, { v: '30', navn: '30 min' }];
const HJULFARGER = ['#E8833A', '#2F9E77', '#3B7DD8', '#B5528F', '#D3A21B', '#6B5BC7', '#2A9BA8', '#C75B4A'];

/** Huset sett ovenfra. Et rom lyser når alt i rommet er gjort. Trykk viser oppgavene i rommet. */
function Plan({ alle, aapne, valgt, velg, h, na }: { alle: Gjoremal[]; aapne: Gjoremal[]; valgt: string | null; velg: (r: string | null) => void; h: number; na: number }) {
  const t = useTema(), rom = [...new Set(alle.map((g) => g.rom).filter((r): r is string => !!r))], iRad = rom.length > 6 ? 3 : 2, rader: string[][] = [];
  rom.forEach((r, i) => { if (i % iRad === 0) rader.push([]); rader[rader.length - 1].push(r); });
  if (!rom.length) return <Tx s={18} svak>Ingen av oppgavene har rom.</Tx>;
  const lav = h / rader.length < 58;
  return (
    <View style={{ height: h, borderRadius: 14, borderWidth: 4, borderColor: t.tekst === '#fff' ? 'rgba(255,255,255,.55)' : '#4A4A50', overflow: 'hidden' }} accessibilityLabel="Plantegning av huset">
      {rader.map((r, i) => (
        <View key={i} style={{ flex: 1, flexDirection: 'row', borderTopWidth: i ? 3 : 0, borderColor: t.tekst === '#fff' ? 'rgba(255,255,255,.55)' : '#4A4A50' }}>
          {r.map((n, j) => {
            const igjen = aapne.filter((g) => g.rom === n).length, gjort = alle.some((g) => g.rom === n && g.gjort && midnatt(g.gjort) === midnatt(na)), lys = !igjen;
            return (
              <Pressable key={n} onPress={() => velg(valgt === n ? null : n)} accessibilityRole="button" accessibilityLabel={`${n}: ${igjen ? `${igjen} igjen` : 'alt er gjort'}`}
                style={({ pressed }) => [{ flex: (i + j) % 2 ? 1 : 1.35, borderLeftWidth: j ? 3 : 0, borderColor: t.tekst === '#fff' ? 'rgba(255,255,255,.55)' : '#4A4A50', padding: 5, alignItems: 'center', justifyContent: 'center', flexDirection: lav ? 'row' : 'column', gap: lav ? 6 : 1, backgroundColor: valgt === n ? 'rgba(61,179,140,.45)' : lys ? '#FFD968' : gjort ? 'rgba(255,217,104,.28)' : t.flate }, pressed && { opacity: 0.6 }]}>
                <Tx s={15} w="700" fast farge={lys && valgt !== n ? '#4A3800' : undefined} style={{ textAlign: 'center' }}>{n}</Tx>
                {lys ? <Sym navn="lightbulb.fill" str={16} farge={valgt === n ? undefined : '#8A6500'} /> : <Tx s={15} fast svak>{lav ? igjen : `${igjen} igjen`}</Tx>}
              </Pressable>
            );
          })}
        </View>
      ))}
    </View>
  );
}

/** Lykkehjulet som trekker en oppgave */
function Lykkehjul({ aapne, x, str, ved }: { aapne: Gjoremal[]; x: Kryss; str: number; ved?: boolean }) {
  const t = useTema(), rolig = useRolig(), felt = aapne.slice(0, 8), n = Math.max(1, felt.length), a = useRef(new Animated.Value(0)).current, vinkel = useRef(0), [trukket, sett] = useState<string | null>(null), [snurrer, settSnurrer] = useState(false);
  const g = felt.find((q) => q.id === trukket);
  const snurr = () => {
    if (snurrer) return;
    const i = Math.floor(Math.random() * n), maal = Math.ceil(vinkel.current / 360) * 360 + 1440 - (i + 0.5) * (360 / n);
    settSnurrer(true); sett(null); vinkel.current = maal;
    Animated.timing(a, { toValue: maal, duration: rolig ? 0 : 2600, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start(() => { sett(felt[i].id); settSnurrer(false); });
  };
  const c = 100, pkt = (gr: number, r: number) => { const q = ((gr - 90) * Math.PI) / 180; return `${c + r * Math.cos(q)} ${c + r * Math.sin(q)}`; };
  return (
    <View style={{ flex: 1, flexDirection: ved ? 'row' : 'column', alignItems: 'center', gap: ved ? 20 : 10 }}>
      <Pressable onPress={snurr} accessibilityRole="button" accessibilityLabel="Snurr hjulet" style={{ width: str, height: str }}>
        <Animated.View style={{ width: str, height: str, transform: [{ rotate: a.interpolate({ inputRange: [0, 360], outputRange: ['0deg', '360deg'] }) }] }}>
          <Svg width={str} height={str} viewBox="0 0 200 200">
            {n === 1 ? <Circle cx={c} cy={c} r={96} fill={HJULFARGER[0]} /> : felt.map((q, i) => <Path key={q.id} d={`M${c} ${c}L${pkt((i * 360) / n, 96)}A96 96 0 0 1 ${pkt(((i + 1) * 360) / n, 96)}Z`} fill={HJULFARGER[i]} opacity={trukket && trukket !== q.id ? 0.45 : 1} />)}
            {felt.map((q, i) => { const [px, py] = pkt(((i + 0.5) * 360) / n, 66).split(' ').map(Number); return <SvgText key={q.id} x={px} y={py + 7} fontSize={20} fontWeight="700" fill="#fff" textAnchor="middle" transform={`rotate(${((i + 0.5) * 360) / n} ${px} ${py})`}>{q.poeng ? `+${q.poeng}` : i + 1}</SvgText>; })}
            <Circle cx={c} cy={c} r={20} fill="#fff" />
          </Svg>
        </Animated.View>
        <Svg width={28} height={26} style={{ position: 'absolute', top: -6, left: str / 2 - 14 }}><G><Path d="M3 2h22L14 24z" fill={t.tekst} /></G></Svg>
      </Pressable>
      <View style={{ flex: ved ? 1 : undefined, alignSelf: 'stretch', gap: 8, justifyContent: 'center' }}>
        <Tx s={ved ? 21 : 20} w="700" style={{ textAlign: ved ? 'left' : 'center' }}>{g ? g.tekst : snurrer ? 'Hvem blir det?' : 'Snurr og få en oppgave'}</Tx>
        <View style={{ flexDirection: 'row', gap: 8 }}>{g ? <Knapp gjort tekst="Gjort" ikon="checkmark" sterk bred trykk={() => { void x.kryss(g); sett(null); }} /> : null}<Knapp tekst={g ? 'Igjen' : 'Snurr'} navn={g ? 'Snurr igjen' : 'Snurr hjulet'} ikon="arrow.triangle.2.circlepath" sterk={!g} bred trykk={snurr} /></View>
      </View>
    </View>
  );
}

/** Poengene deres sammen mot et felles mål. Laget vinner, ikke én av dere. */
function Lag({ poeng, liten, siste }: { poeng: Poeng; liten?: boolean; siste: boolean }) {
  const t = useTema(), folk = poeng.personer ?? [], sum = folk.reduce((s, q) => s + q.uka, 0), farge = ['#E8A13A', '#B77BE0', '#4FB3D9'];
  if (!folk.length) return <Tx s={17} svak>Poeng per person vises når Gjøreliste sender dem.</Tx>;
  return (
    <View style={{ gap: liten ? 6 : 12 }}>
      <View style={{ flexDirection: 'row', alignItems: 'baseline', gap: 8 }}><Tx s={liten ? 38 : 50} w="800" fast>{sum}</Tx><Tx s={liten ? 16 : 18} w="600" style={{ flex: 1 }}>{poeng.lagmaal ? `av ${poeng.lagmaal} sammen denne uka` : 'poeng sammen denne uka'}</Tx></View>
      <View style={{ height: 18, borderRadius: 9, backgroundColor: t.strek, flexDirection: 'row', overflow: 'hidden' }}>{folk.map((q, i) => <View key={q.navn} style={{ width: `${(q.uka / Math.max(1, poeng.lagmaal ?? sum, sum)) * 100}%`, backgroundColor: farge[i % 3] }} />)}</View>
      <View style={{ flexDirection: 'row', gap: 14 }}>{folk.map((q, i) => <View key={q.navn} style={{ flex: 1, gap: 1 }}><View style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}><View style={{ width: 11, height: 11, borderRadius: 6, backgroundColor: farge[i % 3] }} /><Tx s={17} w="700">{`${q.navn} ${q.uka}`}</Tx></View>{!liten && siste && q.siste ? <Tx s={15} svak>{`Sist: ${q.siste}`}</Tx> : null}</View>)}</View>
      {!liten && poeng.premie ? <View style={{ flexDirection: 'row', gap: 8, alignItems: 'center' }}><Sym navn="gift.fill" str={18} farge="#E8A13A" /><Tx s={17} w="600" style={{ flex: 1 }}>{`Premie: ${poeng.premie}`}</Tx></View> : null}
    </View>
  );
}

function Husarbeid(p: Props) {
  useLager();
  const na = useNa(60000), k = useKilde('gjoremal'), x = useKryss(), hus = (k.data ?? []).filter((g) => g.husarbeid), poeng = usePoeng(k.data ?? [], na), grupper = useGrupper(p, liste(p, 'knapper'));
  const tid = Number(v(p, 'tid', '0')), aapne = ordne(x.igjen(hus.filter((g) => !g.gjort && !(tid && (g.minutter ?? 999) > tid))), na);
  const plakat = usePlakat();
  if (plakat) return <Ramme p={{ ...p, visTittel: false }} farger={null} bunn="system" standard="livlig" luft={0}><Plakaten plakat={plakat} x={x} lav={p.h === 1 && !p.stor} />{x.vis}</Ramme>;
  return (
    <Ramme p={p} tittel="Husarbeid" ikon="house.fill" farger={null} bunn="system" standard="livlig" aksent={GRONN} luft={p.h === 2 && !p.stor ? 12 : 16} tone={poeng.hjemmeMaal && (poeng.hjemmeGjort ?? 0) >= poeng.hjemmeMaal ? 'rgba(52,199,89,.26)' : 'rgba(31,107,84,.10)'}>
      <Data k={k} navn="gjoremal" p={p} ikon="house.fill" viser="Husarbeidet" koble="Gjøreliste må kobles til flisa.">{() => <Innhold p={p} na={na} hus={hus} aapne={aapne} poeng={poeng} x={x} grupper={grupper} />}</Data>
      {x.vis}
    </Ramme>
  );
}

function Innhold({ p, na, hus, aapne, poeng, x, grupper }: { p: Props; na: number; hus: Gjoremal[]; aapne: Gjoremal[]; poeng: Poeng; x: Kryss; grupper: ReturnType<typeof useGrupper> }) {
  const t = useTema(), rolig = useRolig(), stil = v(p, 'stil', 'standard'), siste = v(p, 'siste', false), lav = p.h === 1 && !p.stor, pp = poeng.hjemmePoeng ?? 0;
  const [bla, settBla] = useState(0), [vist, settVist] = useState(0), [spinn, settSpinn] = useState<string[][] | null>(null), [fest, settFest] = useState(0), [rom, settRom] = useState<string | null>(null);
  const fast = aapne.filter((g) => (g as Gjoremal & { fast?: boolean }).fast), loese = aapne.filter((g) => !fast.includes(g)), start = loese.length ? bla % loese.length : 0, resten = [...loese.slice(start), ...loese.slice(0, start)], rekke = [...fast, ...resten], nye = Math.max(0, vist - fast.length), spalter = p.b > 1 ? 2 : 1, neste = aapne.length - vist > 0;
  const tid = useRef<ReturnType<typeof setTimeout>[]>([]);
  useEffect(() => () => tid.current.forEach(clearTimeout), []);
  const andre = () => {
    if (spinn) return;
    if (rolig) { settBla(start + nye); return; }
    settSpinn(Array.from({ length: vist }, (_, i) => (i < fast.length ? [rekke[i]] : [resten[(nye + i - fast.length) % resten.length], ...Array.from({ length: 7 + i * 3 }, () => resten[Math.floor(Math.random() * resten.length)]), rekke[i]]).map((g) => g.tekst)));
    tid.current.push(setTimeout(() => { settBla(start + nye); settSpinn(null); settFest((f) => f + 1); }, 900 + (vist - 1) * 300));
  };
  const gjort = hus.filter((g) => g.gjort).sort((a, b) => b.gjort! - a.gjort!), sist = siste && gjort[0] ? <Tx s={15} svak>{`Sist: ${gjort[0].av ? gjort[0].av + ', ' : ''}${gjort[0].tekst.toLowerCase()} ${midnatt(gjort[0].gjort!) === midnatt(na) ? kl(gjort[0].gjort!) : 'tidligere'}`}</Tx> : null;
  const tomt = <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 8 }}><Sym navn="sparkles" str={44} farge="#34C759" /><Tx s={19} w="700">Ikke noe husarbeid nå</Tx></View>;

  if (p.stor) {
    const utvalg = rom ? aapne.filter((g) => g.rom === rom) : aapne;
    return (
      <View style={{ flex: 1, flexDirection: 'row', gap: 26 }}>
        <View style={{ width: '46%', gap: 14 }}>
          <Poengtopp tall={pp} tekst="poeng hjemme i dag" p={poeng} />
          {stil === 'hjul' && aapne.length ? <Lykkehjul aapne={aapne} x={x} str={250} /> : <Plan alle={hus} aapne={aapne} valgt={rom} velg={settRom} h={poeng.personer?.length ? 290 : 440} na={na} />}
          {stil !== 'hjul' && poeng.personer?.length ? <Lag poeng={poeng} siste /> : null}
        </View>
        <View style={{ flex: 1, gap: 14 }}>
          <Hurtig grupper={grupper} x={x} hvit hoyde={70} />
          <Brikker mulige={TIDER} valgt={v(p, 'tid', '0')} velg={(q) => p.settValg({ tid: q })} />
          {rom ? <Tx s={19} w="700">{rom}</Tx> : null}
          {utvalg.length ? <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ gap: 4, paddingBottom: 60 }}>{utvalg.map((g) => <Oppgave key={g.id} g={g} x={x} str={19} hus={false} />)}</ScrollView> : tomt}
        </View>
      </View>
    );
  }
  const topH = p.hoyde - (p.h === 2 ? 24 : 32) - (p.visTittel ? 28 : 0);
  if (stil === 'plan') return <View style={{ flex: 1, gap: 10 }}><Plan alle={hus} aapne={aapne} valgt={rom} velg={settRom} h={lav ? topH : Math.min(topH * 0.62, 300)} na={na} />{lav ? null : <Rader rader={(rom ? aapne.filter((g) => g.rom === rom) : aapne).map((g) => ({ id: g.id, rad: <Oppgave g={g} x={x} hus={false} /> }))} spalter={spalter} mellom={2} />}</View>;
  if (stil === 'hjul' && aapne.length) return <Lykkehjul aapne={aapne} x={x} str={lav ? topH : p.b > 1 ? Math.min(topH, 280) : Math.min(p.bredde - 70, topH - 100)} ved={lav || p.b > 1} />;
  if (stil === 'lag') return <View style={{ flex: 1, gap: 14 }}><Lag poeng={poeng} liten={lav} siste={siste || p.h > 2} />{lav ? null : <Rader rader={aapne.map((g) => ({ id: g.id, rad: <Oppgave g={g} x={x} hus={false} /> }))} spalter={spalter} mellom={2} />}</View>;
  if (lav) {
    const tall = <View style={{ justifyContent: 'center', flex: p.b > 1 ? undefined : 1 }}><Tx s={44} w="800" fast style={{ lineHeight: 48 }}>{pp}</Tx><Tx s={18} w="700">poeng hjemme i dag</Tx>{poeng.hjemmeMaal ? <View style={{ flexDirection: 'row', gap: 6, alignItems: 'center' }}><Sym navn="house.fill" str={14} farge={t.svak} /><Tx s={16} svak>{`${poeng.hjemmeGjort ?? 0} av ${poeng.hjemmeMaal} hjemme`}</Tx></View> : null}</View>;
    return p.b > 1 && merInnhold(p) ? <View style={{ flex: 1, flexDirection: 'row', gap: 22 }}>{tall}<Rader rader={rekke.map((g) => ({ id: g.id, rad: <Oppgave g={g} x={x} hus={false} /> }))} mellom={2} /></View> : tall;
  }
  return (
    <>
      {t.livlig ? <Poengtopp tall={pp} tekst="poeng hjemme i dag" p={poeng} lav={p.h === 2} /> : <View style={{ flexDirection: 'row', alignItems: 'center' }}><Tx s={20} w="700" style={{ flex: 1 }}>{`${pp} poeng hjemme i dag`}</Tx><HjemmeRing p={poeng} str={60} /></View>}
      <Hurtig grupper={grupper} x={x} hvit={t.livlig} hoyde={p.h === 2 ? 48 : 64} />
      {v(p, 'personer', false) && p.h > 2 ? <Lag poeng={poeng} liten siste={false} /> : null}
      {sist}
      {!rekke.length ? tomt : (
        <View style={{ flex: 1 }}>
          <View style={{ flex: 1, opacity: spinn ? 0 : 1 }} pointerEvents={spinn ? 'none' : 'auto'}><Rader rader={rekke.map((g) => ({ id: g.id, rad: <Oppgave g={g} x={x} hus={false} /> }))} spalter={spalter} mellom={4} luft={20} antall={settVist} /></View>
          {spinn ? <View style={{ position: 'absolute', left: 0, right: 0, top: 0, flexDirection: 'row', flexWrap: 'wrap' }}>{spinn.map((s, i) => <View key={i} style={{ width: `${100 / spalter}%`, marginBottom: 4 }}><Hjul tekster={s} h={44} nr={i} /></View>)}</View> : null}
          {fest ? <Konfettiregn key={fest} b={p.bredde - 32} h={p.hoyde * 0.5} /> : null}
        </View>
      )}
      {nye > 0 && neste ? <View style={{ alignItems: 'center' }}><Knapp tekst={`Vis ${tallord(nye)} andre`} ikon="dice.fill" sterk trykk={andre} /></View> : null}
    </>
  );
}

const flis: FlisType = {
  type: 'husarbeid', navn: 'Husarbeid', ikon: 'house.fill', farge: '#299466', under: 'Poeng, rom for rom eller lykkehjul', kategori: 'Hjemme', b: 1, h: 3, populær: 46, kunTor: true, kilder: ['gjoremal'],
  valg: [
    ett('stil', 'Utseende', 'standard', [['standard', 'Vanlig'], ['plan', 'Plantegning'], ['hjul', 'Lykkehjul'], ['lag', 'Laget vårt']]), farger('livlig'), ett('tid', 'Hvor lang tid', '0', TIDER.map((x) => [x.v, x.navn])),
    { id: 'knapper', navn: 'Hurtigknapper', slag: 'fra', kilde: 'kjeder', flere: true }, FYLL, bryter('personer', 'Poeng per person'), bryter('siste', 'Hvem gjorde noe sist'), ...FELLESVALG,
  ],
  Flis: Husarbeid,
};
export default flis;
