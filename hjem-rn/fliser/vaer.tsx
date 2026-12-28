import { View } from 'react-native';
import Svg, { Path, Rect } from 'react-native-svg';
import { useVaerVed } from '../meny/tid';
import { useNa } from '../nyeFliser';
import { bryter, dagerMellom, Data, ett, FELLESVALG, FYLL, farger, FLISFARGE, kl, liste, merInnhold, midnatt, type Props, type Rad, Rader, Ramme, Stor, Sym, TIME, to, Tx, UKEDAG, useTema, v, varighet } from './deler-kjente1';
import { useKilde, type Vaersted, type Vaertime, type Vakt } from './data';
import type { FlisType } from './typer';
import { erNatt, Figur, framover, glatt, grad, Himmel, himmel, klaer, spenn, tort, vaernavn, Vaersymbol, varsel } from './vaerdeler-kjente1';

type Nedbor = { tid: number; mm: number }[];

function Naa({ s, na, str, bred, vind, uten }: { s: Vaersted; na: number; str: number; bred?: boolean; vind: boolean; uten?: boolean }) {
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 16 }}>
      {uten ? null : <Vaersymbol kode={s.naa.symbol} str={str} />}
      <View style={{ flex: 1 }}>
        <Tx s={str * 1.02} w="300" fast style={{ fontVariant: ['tabular-nums'], lineHeight: str * 1.12 }}>{grad(s.naa.temp)}</Tx>
        {bred || str < 74 ? <Tx s={bred ? 22 : 19} w="600" numberOfLines={1} adjustsFontSizeToFit>{[vaernavn(s.naa.symbol), spenn(s, na)].filter(Boolean).join(' · ')}</Tx>
          : <><Tx s={20} w="600">{vaernavn(s.naa.symbol)}</Tx>{spenn(s, na) ? <Tx s={17} svak>{spenn(s, na)}</Tx> : null}</>}
        {vind && s.naa.vind !== undefined ? <Tx s={16} svak>{`Vind ${Math.round(s.naa.vind)} m/s`}</Tx> : null}
      </View>
    </View>
  );
}

function Linje({ ikon, tekst, stor }: { ikon: string; tekst: string; stor?: boolean }) {
  const t = useTema();
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, backgroundColor: t.flate, borderRadius: 16, paddingHorizontal: 14, paddingVertical: stor ? 12 : 9 }}>
      <Sym navn={ikon} str={20} /><Tx s={stor ? 20 : 18} w="600" style={{ flex: 1 }}>{tekst}</Tx>
    </View>
  );
}

function Timerad({ timer, na }: { timer: Vaertime[]; na: number }) {
  return (
    <View style={{ flexDirection: 'row' }}>
      {timer.map((t, i) => (
        <View key={t.tid} style={{ flex: 1, alignItems: 'center', gap: 5 }}>
          <Tx s={16} svak fast>{i === 0 && t.tid <= na ? 'Nå' : to(new Date(t.tid).getHours())}</Tx>
          <Vaersymbol kode={t.symbol} str={28} />
          <Tx s={20} w="600" fast style={{ fontVariant: ['tabular-nums'] }}>{grad(t.temp)}</Tx>
        </View>
      ))}
    </View>
  );
}

/** Temperaturen som kurve og nedbøren som søyler under */
function Graf({ timer, b, h, na }: { timer: Vaertime[]; b: number; h: number; na: number }) {
  const t = useTema();
  if (timer.length < 2) return null;
  const n = timer.length, lav = Math.min(...timer.map((x) => x.temp)), hoy = Math.max(...timer.map((x) => x.temp)), gh = h - 26, topp = 26, bunn = gh - 8;
  const x = (i: number) => (i + 0.5) * (b / n), y = (d: number) => topp + ((hoy - d) / Math.max(1, hoy - lav)) * (bunn - topp - gh * 0.2), mest = Math.max(2, ...timer.map((q) => q.nedbor));
  const linje = timer.map((q, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)} ${y(q.temp).toFixed(1)}`).join('');
  const steg = Math.max(1, Math.ceil(n / Math.floor(b / 52)));
  return (
    <View style={{ width: b, height: h }}>
      <Svg width={b} height={gh} style={{ position: 'absolute' }}>
        {timer.map((q, i) => (q.nedbor > 0.05 ? <Rect key={i} x={x(i) - (b / n) * 0.36} y={gh - (q.nedbor / mest) * gh * 0.42} width={(b / n) * 0.72} height={(q.nedbor / mest) * gh * 0.42} rx={3} fill={t.tekst === '#fff' ? 'rgba(170,220,255,.75)' : '#4A9BFF'} /> : null))}
        <Path d={`${linje}L${x(n - 1)} ${gh}L${x(0)} ${gh}Z`} fill={t.tekst === '#fff' ? 'rgba(255,255,255,.13)' : 'rgba(255,149,0,.12)'} />
        <Path d={linje} stroke={t.tekst === '#fff' ? '#fff' : '#F08A00'} strokeWidth={3.5} fill="none" strokeLinejoin="round" strokeLinecap="round" />
      </Svg>
      {timer.map((q, i) => (i % steg === 0 ? (
        <View key={i} style={{ position: 'absolute', left: x(i) - 24, width: 48, top: 0, height: h, alignItems: 'center' }}>
          <Tx s={16} w="700" fast style={{ position: 'absolute', top: Math.max(0, y(q.temp) - 25) }}>{grad(q.temp)}</Tx>
          <Tx s={14} svak fast style={{ position: 'absolute', bottom: 0 }}>{i === 0 && q.tid <= na ? 'Nå' : to(new Date(q.tid).getHours())}</Tx>
        </View>
      ) : null))}
    </View>
  );
}

function Uke({ s, na, stor }: { s: Vaersted; na: number; stor?: boolean }) {
  const t = useTema(), lav = Math.min(...s.dager.map((d) => d.min)), hoy = Math.max(...s.dager.map((d) => d.maks)), sp = Math.max(1, hoy - lav);
  const rader: Rad[] = s.dager.map((d) => {
    const [a, m, dd] = d.dato.split('-').map(Number), ms = new Date(a, m - 1, dd, 12).getTime(), n = dagerMellom(na, ms);
    return { id: d.dato, rad: (
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: stor ? 44 : 34 }}>
        <Tx s={stor ? 19 : 17} w="600" style={{ width: stor ? 84 : 62 }} fast>{n === 0 ? 'I dag' : Stor(UKEDAG[new Date(ms).getDay()]).slice(0, stor ? 9 : 3)}</Tx>
        <Vaersymbol kode={d.symbol} str={stor ? 28 : 24} />
        <Tx s={stor ? 18 : 16} svak fast style={{ width: 36, textAlign: 'right' }}>{grad(d.min)}</Tx>
        <View style={{ flex: 1, height: 7, borderRadius: 4, backgroundColor: t.strek }}>
          <View style={{ position: 'absolute', height: 7, borderRadius: 4, left: `${((d.min - lav) / sp) * 100}%`, width: `${Math.max(6, ((d.maks - d.min) / sp) * 100)}%`, backgroundColor: d.maks <= 0 ? '#8CCBFF' : d.maks < 12 ? '#7EE0B5' : '#FFC24B' }} />
        </View>
        <Tx s={stor ? 18 : 16} w="700" fast style={{ width: 36 }}>{grad(d.maks)}</Tx>
      </View>
    ) };
  });
  return <Rader rader={rader} mellom={2} />;
}

/** Regn de neste 90 minuttene, i steg på fem minutter. Uten den kilden: time for time. */
function Regn({ s, na, naer, b, h }: { s: Vaersted; na: number; naer?: Nedbor; b: number; h: number }) {
  const t = useTema(), minutter = !!naer?.length;
  const punkter = minutter ? naer!.filter((x) => x.tid > na - 5 * 60000 && x.tid <= na + 90 * 60000) : framover(s, na, 12).map((x) => ({ tid: x.tid, mm: x.nedbor }));
  const forste = punkter.find((x) => x.mm > 0.05), slutt = forste && punkter.find((x) => x.tid > forste.tid && x.mm <= 0.05), mest = Math.max(1, ...punkter.map((x) => x.mm));
  const tekst = !forste ? (minutter ? 'Opphold de neste 90 minuttene' : 'Opphold de neste tolv timene')
    : forste.tid <= na ? (slutt ? `Gir seg om ${varighet(slutt.tid - na)}` : 'Det holder på en stund') : `Nedbør om ${varighet(forste.tid - na)}`;
  const sh = Math.max(30, h - (b < 400 ? 34 : 40) - 30), n = punkter.length;
  return (
    <View style={{ gap: 8 }}>
      <Tx s={b < 400 ? 21 : 26} w="800" fast numberOfLines={1} adjustsFontSizeToFit>{tekst}</Tx>
      <View style={{ height: sh, flexDirection: 'row', alignItems: 'flex-end', gap: 3 }}>
        {punkter.map((x) => <View key={x.tid} style={{ flex: 1, height: Math.max(5, (x.mm / mest) * sh), borderRadius: 4, backgroundColor: x.mm > 0.05 ? (t.tekst === '#fff' ? '#BFE6FF' : '#2F86F0') : t.strek }} />)}
      </View>
      <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}>
        {[0, 1, 2, 3].map((i) => { const x = punkter[Math.round((i * (n - 1)) / 3)]; return x ? <Tx key={i} s={14} svak fast>{i === 0 ? 'Nå' : minutter ? `${Math.round((x.tid - na) / 60000)} min` : to(new Date(x.tid).getHours())}</Tx> : null; })}
      </View>
    </View>
  );
}

function viktige(s: Vaersted, na: number, vakt?: Vakt): { id: string; ikon: string; tekst: string; under: string }[] {
  const ut: { id: string; ikon: string; tekst: string; under: string }[] = [];
  const ved = vakt && s.timer.find((t) => Math.abs(t.tid - (vakt.start - TIME)) <= TIME / 2);
  if (vakt && ved) {
    const naar = `${dagerMellom(na, vakt.start) === 0 ? 'I dag' : dagerMellom(na, vakt.start) === 1 ? 'I morgen' : Stor(UKEDAG[new Date(vakt.start).getDay()])} før ${kl(vakt.start)}`;
    ut.push(ved.nedbor >= 0.2 ? { id: 'vei', ikon: /snow/.test(ved.symbol) ? 'snowflake' : 'umbrella.fill', tekst: `${/snow/.test(ved.symbol) ? 'Snø' : 'Regn'} på vei til jobb`, under: `${naar}, ${grad(ved.temp)}` } : { id: 'vei', ikon: 'figure.walk', tekst: 'Tørt på vei til jobb', under: `${naar}, ${grad(ved.temp)}` });
    if (ved.temp <= 0.5) ut.push({ id: 'rute', ikon: 'car.fill', tekst: 'Is på ruta', under: 'Varm bilen før du går' });
  }
  const g = glatt(s, na);
  if (g) ut.push({ id: 'glatt', ikon: 'exclamationmark.triangle.fill', tekst: g.tid <= na ? 'Kan være glatt nå' : `Kan være glatt fra ${kl(g.tid)}`, under: 'Vått og rundt null grader' });
  const reg = varsel(s, na);
  ut.push(reg ? { id: 'regn', ikon: reg.ikon, tekst: reg.tekst.replace('. Ta med paraply', ''), under: reg.regn ? 'Ta med paraply' : 'Det neste døgnet' } : { id: 'regn', ikon: 'sun.max.fill', tekst: 'Opphold det neste døgnet', under: 'Paraplyen kan stå' });
  const t = tort(s, na);
  if (t) ut.push({ id: 'ute', ikon: 'hammer.fill', tekst: 'Tørt nok til å jobbe ute', under: `${dagerMellom(na, t.fra) === 0 ? 'I dag' : dagerMellom(na, t.fra) === 1 ? 'I morgen' : 'Overmorgen'} ${kl(t.fra)}–${kl(t.til)}` });
  return ut;
}

function Vaer(p: Props) {
  const na = useNa(60000), k = useVaerVed(useKilde('vaer'), na), naer = useKilde('nedbor90'), vk = useKilde('vakter');
  const stil = v(p, 'stil', 'standard'), W = p.bredde - 32;
  const alle = k.data ?? [], valgt = liste(p, 'steder'), steder = valgt.length ? valgt.map((n) => alle.find((s) => s.sted === n)).filter((s): s is Vaersted => !!s) : alle;
  const s = steder[0], andre = steder[1], natt = !!s && erNatt(s.naa.symbol);
  const vakt = (vk.data ?? []).filter((x) => x.start > na).sort((a, b) => a.start - b.start)[0];
  const levende = stil === 'levende' && !!s && v(p, 'utseende', 'livlig') === 'livlig';
  const visTo = v(p, 'to', false) && !!andre;
  return (
    <Ramme p={p} tittel={'Været' + (s?.sted ? ` · ${s.sted}` : '')} farger={levende ? himmel(s!, na) : natt ? FLISFARGE.vaerNatt : FLISFARGE.vaerDag} standard="livlig"
      bak={levende ? <View style={{ position: 'absolute', left: 0, top: 0, right: 0, bottom: 0 }}><Himmel kode={s!.naa.symbol} b={p.bredde} h={p.hoyde} /></View> : null}>
      <Data k={k} navn="vaer" p={p} ikon="cloud.sun.fill" viser="Været" koble="Velg stedet i Innstillinger, så kommer varselet fra Yr hit.">
        {() => (s ? <Innhold p={p} s={s} andre={visTo || p.stor ? andre : undefined} na={na} stil={stil} W={W} vakt={vakt} naer={naer.data as Nedbor | undefined} />
          : <Tx s={19} w="600">Velg stedet i Innstillinger, så kommer varselet fra Yr hit.</Tx>)}
      </Data>
    </Ramme>
  );
}

function Innhold({ p, s, andre, na, stil, W, vakt, naer }: { p: Props; s: Vaersted; andre?: Vaersted; na: number; stil: string; W: number; vakt?: Vakt; naer?: Nedbor }) {
  const t = useTema(), vind = v(p, 'vind', false), topp = p.visTittel ? 28 : 0, H = p.hoyde - 32 - topp, lav = p.h === 1 && !p.stor;
  const reg = varsel(s, na), g = v(p, 'glatt', false) ? glatt(s, na) : null;
  const vedVakt = v(p, 'vedVakt', false) && vakt ? s.timer.find((x) => Math.abs(x.tid - vakt.start) <= TIME / 2) : undefined;
  const linjer = ([
    reg && { id: 'reg', rad: <Linje ikon={reg.ikon} tekst={reg.tekst} /> },
    g && { id: 'glatt', rad: <Linje ikon="exclamationmark.triangle.fill" tekst={g.tid <= na ? 'Kan være glatt nå' : `Kan være glatt fra ${kl(g.tid)}`} /> },
    vedVakt && { id: 'vakt', rad: <Linje ikon="tram.fill" tekst={`${grad(vedVakt.temp)} og ${vaernavn(vedVakt.symbol).toLowerCase()} når vakta begynner ${kl(vakt!.start)}`} /> },
  ] as (Rad | null | undefined | '')[]).filter((x): x is Rad => !!x);
  const sted2 = andre ? (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10 }}>
      <Vaersymbol kode={andre.naa.symbol} str={30} /><Tx s={26} w="700" fast>{grad(andre.naa.temp)}</Tx>
      <View style={{ flex: 1 }}><Tx s={17} w="600">{andre.sted}</Tx><Tx s={15} svak>{vaernavn(andre.naa.symbol)}</Tx></View>
    </View>
  ) : null;
  const h3 = framover(s, na, 60).filter((_, i) => i % 3 === 0), klesplagg = klaer(framover(s, na, 10).length ? framover(s, na, 10) : [s.naa]);

  if (p.stor) {
    const hb = W * 0.6;
    return (
      <View style={{ flex: 1, flexDirection: 'row', gap: 28 }}>
        <View style={{ width: hb, gap: 14 }}>
          <Naa s={s} na={na} str={92} bred vind />
          {reg ? <Linje ikon={reg.ikon} tekst={reg.tekst} stor /> : null}
          {glatt(s, na) ? <Linje ikon="exclamationmark.triangle.fill" tekst={(() => { const q = glatt(s, na)!; return q.tid <= na ? 'Kan være glatt nå' : `Kan være glatt fra ${kl(q.tid)}`; })()} stor /> : null}
          <Timerad timer={framover(s, na, 14).slice(0, 10)} na={na} />
          <View style={{ flex: 1, minHeight: 120 }}><Graf timer={framover(s, na, 24)} b={hb} h={Math.max(120, H - 240 - (reg ? 62 : 0) - (glatt(s, na) ? 62 : 0) - 28)} na={na} /></View>
        </View>
        <View style={{ flex: 1, gap: 14 }}>
          <View style={{ flexDirection: 'row', gap: 14, alignItems: 'center' }}>
            <Figur k={klesplagg} h={170} />
            <View style={{ flex: 1, gap: 4 }}>{klesplagg.liste.map((x) => <Tx key={x} s={20} w="600">{x}</Tx>)}</View>
          </View>
          <View style={{ height: 1, backgroundColor: t.strek }} />
          <Uke s={s} na={na} stor />
          {sted2}
          {s.opp && s.ned ? <View style={{ flexDirection: 'row', gap: 18 }}>{([['sunrise.fill', s.opp], ['sunset.fill', s.ned]] as const).map(([i, tid]) => <View key={i} style={{ flexDirection: 'row', gap: 8, alignItems: 'center' }}><Sym navn={i} str={24} flere /><Tx s={19} w="600">{kl(tid)}</Tx></View>)}</View> : null}
        </View>
      </View>
    );
  }
  if (stil === 'graf') {
    const bh = lav ? H : H - 84;
    return <>{lav ? null : <Naa s={s} na={na} str={54} vind={vind} />}<Graf timer={framover(s, na, p.b > 1 ? 24 : lav ? 12 : 18)} b={W} h={bh} na={na} /></>;
  }
  if (stil === 'uke' && s.dager.length) {
    if (!lav) return <><Naa s={s} na={na} str={p.b > 1 ? 54 : 48} vind={vind} /><Uke s={s} na={na} /></>;
    return (
      <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center' }}>
        {s.dager.slice(0, p.b > 1 ? 7 : 4).map((d) => { const [a, m, dd] = d.dato.split('-').map(Number), ms = new Date(a, m - 1, dd, 12); return (
          <View key={d.dato} style={{ flex: 1, alignItems: 'center', gap: 5 }}>
            <Tx s={16} svak fast w="600">{midnatt(ms.getTime()) === midnatt(na) ? 'I dag' : Stor(UKEDAG[ms.getDay()]).slice(0, 3)}</Tx><Vaersymbol kode={d.symbol} str={32} />
            <Tx s={21} w="700" fast>{grad(d.maks)}</Tx><Tx s={15} svak fast>{grad(d.min)}</Tx>
          </View>
        ); })}
      </View>
    );
  }
  if (stil === 'klaer') {
    const fh = lav ? H : Math.min(H * 0.62, 240);
    return (
      <View style={{ flex: 1, flexDirection: 'row', gap: 16, alignItems: 'center' }}>
        <Figur k={klesplagg} h={fh} />
        <View style={{ flex: 1, gap: lav ? 2 : 8 }}>
          <Tx s={lav ? 32 : 44} w="700" fast>{grad(s.naa.temp)}</Tx>
          {klesplagg.liste.slice(0, lav ? 3 : 7).map((x) => <Tx key={x} s={lav ? 17 : 21} w="600">{x}</Tx>)}
        </View>
        {p.b > 1 ? <View style={{ width: W * 0.5, height: '100%', justifyContent: 'center' }}>{lav ? <Timerad timer={h3.slice(0, 5)} na={na} /> : <Uke s={s} na={na} />}</View> : null}
      </View>
    );
  }
  if (stil === 'regn') return <View style={{ flex: 1, gap: 10 }}>{lav ? null : <Naa s={s} na={na} str={54} vind={vind} />}<Regn s={s} na={na} naer={naer} b={W} h={lav ? H : H - 100} /></View>;
  if (stil === 'viktig') {
    return <Rader spalter={p.b > 1 && lav ? 2 : 1} mellom={14} fyll={!lav} rader={viktige(s, na, vakt).map((x) => ({ id: x.id, rad: (
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
        <View style={{ width: 44, height: 44, borderRadius: 22, backgroundColor: t.flate, alignItems: 'center', justifyContent: 'center' }}><Sym navn={x.ikon} str={22} /></View>
        <View style={{ flex: 1 }}><Tx s={19} w="700">{x.tekst}</Tx><Tx s={15} svak>{x.under}</Tx></View>
      </View>
    ) }))} />;
  }
  // Standard og levende: som Swift-flisa
  const mer = merInnhold(p) || stil === 'levende';
  if (lav && p.b > 1 && mer) return <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 20 }}><View style={{ width: '46%' }}><Naa s={s} na={na} str={68} vind={vind} uten={stil === 'levende'} /></View><View style={{ flex: 1 }}><Timerad timer={h3.slice(0, 5)} na={na} /></View></View>;
  // Høye fliser får uka, og store flater får kurven, så ingenting står tomt
  const uke = mer && p.h > 2 && s.dager.length > 1, kurve = mer && !lav && !uke && p.b > 1;
  return (
    <>
      <Naa s={s} na={na} str={lav ? 72 : 80} bred={p.b > 1} vind={vind} uten={stil === 'levende' && t.livlig} />
      {lav ? null : uke || kurve ? <View style={{ gap: 8 }}>{[...linjer, ...(sted2 ? [{ id: 'sted2', rad: sted2 }] : [])].map((x) => <View key={x.id}>{x.rad}</View>)}</View> : <Rader rader={[...linjer, ...(sted2 ? [{ id: 'sted2', rad: sted2 }] : [])]} />}
      {uke ? <Uke s={s} na={na} /> : null}
      {kurve ? <View style={{ flex: 1, justifyContent: 'flex-end' }}><Graf timer={framover(s, na, 24)} b={W} h={Math.max(90, H - 128 - (linjer.length + (sted2 ? 1 : 0)) * 52)} na={na} /></View> : lav ? null : <Timerad timer={h3.slice(0, p.b > 1 ? 6 : 5)} na={na} />}
    </>
  );
}

const flis: FlisType = {
  type: 'vaer', navn: 'Vær', ikon: 'cloud.sun.fill', farge: '#0A6FE8', under: 'Varselet fra Yr, klærne og regnet', kategori: 'Tid og vær', b: 1, h: 2, populær: 45, kilder: ['vaer'],
  valg: [
    ett('stil', 'Utseende', 'standard', [['standard', 'Vanlig'], ['levende', 'Levende himmel'], ['graf', 'Graf'], ['uke', 'Uke'], ['klaer', 'Hva tar jeg på meg'], ['regn', 'Regn de neste 90 min'], ['viktig', 'Bare det som betyr noe']]),
    { id: 'steder', navn: 'Steder', slag: 'fra', kilde: 'vaersteder', flere: true }, bryter('to', 'Vis to steder'), bryter('glatt', 'Varsle om glatt'), farger('livlig'), FYLL, bryter('vind', 'Vind'), bryter('vedVakt', 'Været når vakta begynner'), ...FELLESVALG,
  ],
  Flis: Vaer,
};
export default flis;
