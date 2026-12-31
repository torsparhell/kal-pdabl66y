import { feir, useSenere, PAUSE } from '../kryss';
import { type ReactNode, useMemo, useState } from 'react';
import { type LayoutChangeEvent, Pressable, useColorScheme, View, type ViewStyle } from 'react-native';
import Svg, { G, Line, Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { useKilde, utfor } from './data';
import { bryter, FLAGGERMUS, Flaggermus, form, type Gjor, Hjerte, Ikon, isoDag, Kn, mork, Rad, Rader, Ramme, Rolig, type Stil, Tx, useGjor, useSkjerm, useStil, valgt } from './elisabeth-felles';
import { type GjoryData, type Gjort, maanedNavn, type MedStatus, type Oppgave, type Person, Regn, rundtOpp, type Status, statusTekst, UKJENT } from './gjory-regning';
import type { FlisProps, Valg } from './typer';

// Drakten til Gjøry: plomme og rosa, bladform, nattmotiv per rom, og flaggermus som samler seg der noe bør gjøres.
const LYS: Stil = { bak: '#FFF6F0', kort: '#FBE8E8', kort2: '#F1D6DF', aksent: '#7A3563', paAksent: '#FFFFFF', aksent2: '#A8506F', tekst: '#4B1D3A', dempet: '#7A4A68', linje: '#E3CCD6', mork: false };
const MORK: Stil = { bak: '#1D1726', kort: '#2C2238', kort2: '#453653', aksent: '#F0B6DC', paAksent: '#3A1730', aksent2: '#C46C8B', tekst: '#F7E9F2', dempet: '#CFB7CB', linje: '#453653', mork: true };
/** Listene i appen: lyst på lilla */
const LISTE: Stil = { bak: '#5B3A86', kort: '#6B4A97', kort2: '#7C5BAA', aksent: '#FFF6F0', paAksent: '#4B1D3A', aksent2: '#F6A985', tekst: '#FFFFFF', dempet: '#E6DAF2', linje: '#8D70B6', mork: true };
const LISTE_MORK: Stil = { ...LISTE, bak: '#3B2659', kort: '#4A3469', kort2: '#5C4480', linje: '#6B5490' };
const ROMFARGER = ['#A8506F', '#96477A', '#7F4488', '#6A4C93', '#574285', '#4E3A6E'];
export const romFarge = (n: number) => ROMFARGER[Math.floor(n / 2) % ROMFARGER.length];
/** Samme farger i begge drakter, så teksten alltid er hvit på rommet */
export const paaRom = (farge: string): Stil => ({ ...LISTE, bak: farge, kort: mork(farge, 0.82), kort2: mork(farge, 0.68), linje: mork(farge, 1.3), dempet: '#F6E4EE' });
export const BLAD: ViewStyle = { borderTopLeftRadius: 6, borderTopRightRadius: 26, borderBottomRightRadius: 6, borderBottomLeftRadius: 26 };
export const LITE_BLAD: ViewStyle = { borderTopLeftRadius: 4, borderTopRightRadius: 15, borderBottomRightRadius: 4, borderBottomLeftRadius: 15 };
const PLOMME = '#3A1730';

const FIGUR: Record<string, string> = {
  maane: 'M15 3A10 10 0 1 0 21 15A8 8 0 0 1 15 3M18 5V9M16 7H20',
  flaggermus: 'M2 8Q7 5 9.500 9.500L10.500 7L12 8.500L13.500 7L14.500 9.500Q17 5 22 8Q19 10 19 14Q16 12 14.500 15L12 18L9.500 15Q8 12 5 14Q5 10 2 8Z',
  lys: 'M8 11H16V21H8ZM12 11V8M12 8Q9 6 12 2Q15 6 12 8M5 21H19',
  sopp: 'M3 12Q3 4 12 4Q21 4 21 12ZM10 12L9 20H15L14 12M8 8H8.200M13 7.500H13.200M17 9.500H17.200',
  fjaer: 'M4 20Q8 6 20 4Q19 15 8 16M4 20L14 10M10 14H14',
  krukke: 'M8 3H16M9 3V7Q5 10 5 14Q5 21 12 21Q19 21 19 14Q19 10 15 7V3M6 13H18',
};
const ROM: Record<string, string> = {
  kjokken: 'M8 40H112M14 40V58H106V40M45 40V58M76 40V58M22 40Q19 26 31 26Q43 26 40 40M31 26V22M42 31L48 28M84 40V30H104V40M87 30Q87 24 90 26M94 30Q94 22 98 25M100 30Q100 25 103 27',
  stue: 'M12 44Q12 34 22 34V28Q22 22 30 22H62Q70 22 70 28V34Q80 34 80 44V54H12ZM22 34V44H70V34M46 22V44M96 58V30M88 58H104M88 30L92 16H100L104 30Z',
  spisestue: 'M24 34H96M32 34V58M88 34V58M60 34V28M54 28H66M60 28V20M54 28V22M66 28V22M8 26V58M8 42H20V58M112 26V58M112 42H100V58',
  bibliotek: 'M18 6H102V58H18ZM18 23H102M18 40H102M26 23V10M32 23V12M38 23V9M58 23L66 10M80 23V11M86 23V9M28 40V28M34 40V26M54 40V29H68V40M88 40L82 27M26 58V45M32 58V44M46 58V46M78 58V45M84 58V43M90 58V46',
  soverom: 'M14 58V20M14 30Q24 22 34 30H14M14 38H98Q106 38 106 46V58M14 50H106M34 38Q50 28 70 34T98 38M84 16A7 7 0 1 0 92 24A6 6 0 0 1 84 16',
  spillrom: 'M28 8H92V38H28ZM60 38V46M44 46H76M38 58Q30 58 32 50Q34 46 40 48H52Q58 46 60 50Q62 58 54 58L50 55H42ZM42 18L52 24L42 30M58 30H72',
  bad: 'M12 34H84Q84 54 68 54H28Q12 54 12 34ZM22 54L18 59M74 54L78 59M20 34V16Q20 10 27 10Q33 10 33 16M29 16H37M46 26A3 3 0 1 0 46.100 26M56 20A4 4 0 1 0 56.100 20M66 27A2 2 0 1 0 66.100 27M98 20A9 11 0 1 0 98.100 20',
  gang: 'M16 12H72M24 12V20M40 12V22M56 12V18M36 22Q30 26 32 46H48Q50 26 44 22ZM86 58V30M82 58H100V36Q91 30 82 36M94 36L104 10M92 34L98 8',
  inngang: 'M40 58V20Q40 4 60 4Q80 4 80 20V58ZM48 26Q48 12 60 12Q72 12 72 26ZM74 38H74.200M28 58H92M14 58Q10 46 18 40Q26 46 22 58M102 58V44M96 44H108L106 34H98Z',
  vaskerom: 'M14 14H56V58H14ZM14 24H56M35 31A10 10 0 1 0 35.100 31M20 19H26M28 42Q32 38 35 42T42 42M68 12H112M76 12V34H88V12M96 12Q94 24 98 34M96 12H104Q106 24 102 34H98',
  kjeller: 'M10 58V46H28V36H46V26H64V16H82M10 58H110M76 58V38H104V58M76 48H104M88 38V32H98V38M96 10V16M92 16H100L98 24H94Z',
  hage: 'M8 58H112M26 58V38M26 38Q10 36 14 22Q18 8 28 10Q42 12 38 26Q40 38 26 38M62 58V44M62 50Q54 48 54 40M62 46Q70 44 70 36M84 58L88 40H108L112 58M88 40V30M108 40V30M86 48H110',
  hus: 'M20 28L60 6L100 28M28 24V58H92V24M50 58V40Q50 34 58 34Q66 34 66 40V58M36 32H46V42H36ZM74 32H84V42H74ZM78 15V6H86V20',
  annet: 'M34 58V22Q34 6 60 6Q86 6 86 22V58ZM60 6V58M34 34H86M22 58H98',
};
const STEDER = [[88, 2, 20], [4, 6, 15], [66, 24, 16], [30, 44, 17], [98, 34, 15], [46, 2, 13], [8, 28, 13], [72, 46, 14]];
/** Flaggermusene samler seg i rommet jo mer som bør gjøres. Er alt gjort, er rommet tomt og stille. */
export const RomTegning = ({ type, antall, farge = '#fff' }: { type: string; antall: number; farge?: string }) => (
  <Svg width="100%" height="100%" viewBox="-1 -1 122 62" accessibilityLabel={antall ? `${antall} flaggermus` : 'Rommet er i orden'}>
    <Path d={ROM[type] ?? ROM.annet} stroke={farge} strokeWidth={1.5} fill="none" strokeLinecap="round" strokeLinejoin="round" />
    {STEDER.slice(0, antall).map(([x, y, b], i) => <G key={i} transform={`translate(${x} ${y}) scale(${b / 30})`}><Path d={FLAGGERMUS} fill={farge} opacity={0.68} /></G>)}
  </Svg>
);
export const Figur = ({ figur, str, farge = PLOMME }: { figur: string; str: number; farge?: string }) => <Svg width={str} height={str} viewBox="0 0 24 24"><Path d={FIGUR[figur] ?? FIGUR.maane} stroke={farge} strokeWidth={1.8} fill="none" strokeLinecap="round" strokeLinejoin="round" /></Svg>;
export function PersonLapp({ x, navn = true, trykk, ekstra }: { x: Person; navn?: boolean; trykk?: () => void; ekstra?: string }) {
  const inni = <View style={[{ flexDirection: 'row', alignItems: 'center', gap: 5, backgroundColor: x.farge || '#F0B99F', paddingHorizontal: navn ? 10 : 6, paddingVertical: 5 }, trykk && { minHeight: 44, minWidth: 44, justifyContent: 'center' as const }, LITE_BLAD]}><Figur figur={x.figur} str={18} />{navn ? <Tx str={15} vekt="700" farge={PLOMME}>{ekstra ? `${x.navn} ${ekstra}` : x.navn}</Tx> : null}</View>;
  return trykk ? <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={`${x.navn} krysser av. Bytt person`}>{inni}</Pressable> : <View accessibilityLabel={x.navn}>{inni}</View>;
}
export const Hjerter = ({ n, farge, str = 13 }: { n: number; farge?: string; str?: number }) => { const s = useStil(); return n > 0 ? <View style={{ flexDirection: 'row', gap: 3 }} accessibilityLabel={`Innsats ${n}`}>{Array.from({ length: Math.min(n, 5) }, (_, i) => <Hjerte key={i} str={str} farge={farge ?? s.tekst} />)}</View> : null; };

const lum = (h: string) => [1, 3, 5].reduce((a, i, n) => a + parseInt(h.slice(i, i + 2), 16) * [0.3, 0.59, 0.11][n], 0);
/** Ti ruter. De to understrekede er tiden da oppgaven bør gjøres. */
export function Maler({ s, hoyde = 16 }: { s: Status; hoyde?: number }) {
  const st = useStil(), fyll = s.ruter > 7 ? (lum(st.bak) < 55 ? '#E58BB8' : '#4A0E28') : s.ruter > 5 ? '#F6A985' : '#F7E3A6';
  return (
    <View style={{ flexDirection: 'row', gap: 2, height: hoyde + 5 }} accessibilityLabel={`Måler ${s.ruter} av 10`}>
      {Array.from({ length: 10 }, (_, i) => <View key={i} style={{ flex: 1 }}><View style={{ height: hoyde, backgroundColor: i < s.ruter ? fyll : 'rgba(255,255,255,.26)' }} />{i === 5 || i === 6 ? <View style={{ height: 3, marginTop: 2, backgroundColor: '#fff' }} /> : null}</View>)}
    </View>
  );
}

// ---------- Data og avkryssing ----------
export type GjoryKjoer = { r: Regn; g: Gjor; hvem?: Person; bytt: () => void; gjort: (o: Oppgave) => void; taBort: (g: Gjort) => void };
/** Alle Gjøry-flisene går hit: kilden, hvem som krysser av, og avkryssing med Angre. */
export function Gjory({ p, tittel, liste, hva, children }: { p: FlisProps; tittel: string; liste?: boolean | string; hva: string; children: (x: GjoryKjoer) => ReactNode }) {
  const na = useNa(60000), k = useKilde('gjory') as { status: string; data?: GjoryData }, g = useGjor(), { profil } = useSkjerm(), [valgtPerson, settPerson] = useState<{ id: string; profil: string } | null>(null);
  const idag = isoDag(na), r = useMemo(() => (k.data ? new Regn(k.data, idag) : null), [k.data, idag]);
  const d = valgt(p, 'drakt', 'folg'), system = useColorScheme() === 'dark', m = d === 'mork' || (d === 'folg' && system);
  const stil = typeof liste === 'string' ? paaRom(m ? mork(liste, 0.8) : liste) : liste ? (m ? LISTE_MORK : LISTE) : m ? MORK : LYS;
  const ramme = (inni: ReactNode, hoyre?: ReactNode) => <Ramme p={p} stil={stil} tittel={tittel} ikon={<Flaggermus str={24} farge={stil.dempet} />} pynt={false} g={g} hoyre={hoyre}>{inni}</Ramme>;
  const mus = <Flaggermus str={p.h === 1 && !p.stor ? 66 : 110} farge={stil.aksent2} />;
  if (!r) return ramme(<Rolig p={p} bilde={mus} hode={k.status === 'henter' ? 'Henter rommene …' : k.status === 'feil' ? 'Fikk ikke hentet rommene' : hva} under={k.status === 'henter' || k.status === 'feil' ? undefined : 'Kobles til Gjøry.'}>{k.status === 'feil' ? <Kn ikon="arrow.clockwise" tekst="Prøv igjen" trykk={() => { utfor('gjory.hent'); }} /> : null}</Rolig>);
  if (!r.aktive.length) return ramme(<Rolig p={p} bilde={mus} hode="Ingen oppgaver ennå" under="Rom og oppgaver lages i appen Gjøry." />);
  // Den som er profil på veggen, krysser av. Trykk på lappen for å bytte.
  const navn = profil.toLowerCase(), hvem = r.person(valgtPerson?.profil === profil ? valgtPerson.id : '') ?? r.personer.find((x) => x.navn.toLowerCase() === navn) ?? r.personer.find((x) => x.navn.toLowerCase().startsWith(navn));
  const bytt = () => { const i = r.personer.findIndex((x) => x.id === hvem?.id), n = r.personer[(i + 1) % r.personer.length]; if (n) settPerson({ id: n.id, profil }); };
  const gjort = (o: Oppgave) => {
    if (!hvem) return g.vis({ tekst: 'Trykk på navnet på den som gjorde det først' });
    const x = r.avkryss(o, hvem.id);
    g.kjor(`${o.navn} er gjort av ${hvem.navn}`, 'gjory.gjort', { gjort: x.gjort, oppgave: o.id, endre: x.endre }, () => { g.kjor('', 'gjory.taBort', { gjort: x.gjort, oppgave: o.id, endre: x.tilbake }); });
  };
  const taBort = (y: Gjort) => { const x = r.taBort(y); g.kjor('Tatt bort fra historikken', 'gjory.taBort', { gjort: y, oppgave: y.oppgave_id, endre: x.endre }, () => { g.kjor('', 'gjory.gjort', { gjort: y, oppgave: y.oppgave_id, endre: x.tilbake }); }); };
  return ramme(
    <>
      {children({ r, g, hvem, bytt, gjort, taBort })}
      {k.status === 'feil' && p.stor ? <Rad><Tx str={16} svak style={{ flex: 1 }}>Viser det som var hentet sist.</Tx><Kn ikon="arrow.clockwise" tekst="Prøv igjen" trykk={() => { utfor('gjory.hent'); }} /></Rad> : null}
    </>);
}
export const Hvem = ({ x, navn = true }: { x: GjoryKjoer; navn?: boolean }) => (x.hvem ? <PersonLapp x={x.hvem} navn={navn} trykk={x.bytt} /> : <Kn tekst="Hvem?" trykk={x.bytt} />);

/** «Alle» sier ingenting nytt, og på en smal flis holder navnet */
export const hvemKort = (r: Regn, o: Oppgave, smal?: boolean) => { const t = r.hvemTekst(o); return t === 'Alle' ? '' : smal ? t.replace(' sin tur', '') : t; };
/** En rad fra appen: navn, hjerter, rom og hvem til venstre, måleren til høyre. Trykk på måleren krysser av. */
export function OppgaveRad({ x, m, rom = true, hvem = true, stor, smal, tett }: { x: GjoryKjoer; m: MedStatus; rom?: boolean; hvem?: boolean; stor?: boolean; smal?: boolean; tett?: boolean }) {
  const s = useStil(), { o } = m, under = [rom ? x.r.romFor(o)?.navn : '', hvem ? hvemKort(x.r, o, !stor) : ''].filter(Boolean).join(' · ');
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, borderBottomWidth: tett ? 0 : 1, borderColor: s.linje, minHeight: stor ? 66 : tett ? 50 : 54, paddingVertical: tett ? 1 : 4 }}>
      <View style={{ flex: 1, gap: 2 }}>
        <Tx str={stor ? 21 : tett ? 17 : 18} vekt="600">{o.navn}</Tx>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 7 }}>{x.r.innsats ? <Hjerter n={o.innsats} str={stor ? 14 : 12} /> : null}<Tx str={stor ? 16 : 14} svak style={{ flexShrink: 1 }}>{under}</Tx></View>
      </View>
      <GjortKnapp x={x} m={m} b={stor ? 170 : smal || tett ? 122 : 132} />
    </View>
  );
}
export function GjortKnapp({ x, m, b, hoy }: { x: GjoryKjoer; m: MedStatus; b?: number; hoy?: boolean }) {
  const senere = useSenere(), venter = senere.venter(m.o.id);
  return (
    <Pressable onPress={(e) => { if (!x.hvem) { x.gjort(m.o); return; } if (senere.ta(m.o.id, () => x.gjort(m.o), PAUSE)) feir(e); }} accessibilityRole="button" accessibilityLabel={`Gjort: ${m.o.navn}`} style={({ pressed }) => [{ width: b, minHeight: 48, justifyContent: 'center', paddingHorizontal: 9, paddingVertical: 6, backgroundColor: 'rgba(0,0,0,.2)' }, LITE_BLAD, pressed && { opacity: 0.55 }]}>
      {m.s.t === 'nar_som_helst' || m.s.t === 'pause' || m.s.t === 'utenfor' || m.s.t === 'ferie' ? null : <Maler s={m.s} hoyde={hoy ? 20 : 15} />}
      <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 5 }}><Ikon navn={venter ? 'checkmark.circle.fill' : 'checkmark.circle'} str={16} farge={venter ? '#B9F5C8' : '#fff'} /><Tx str={14} vekt="600" farge="#fff">{statusTekst(m.s)}</Tx></View>
    </Pressable>
  );
}
export const OppgaveRader = ({ x, l, p, rom, hvem, kol }: { x: GjoryKjoer; l: MedStatus[]; p: FlisProps; rom?: boolean; hvem?: boolean; kol?: number }) => <Rader p={p} kol={kol} luft={2} rader={l.map((m) => ({ id: m.o.id, rad: <OppgaveRad x={x} m={m} rom={rom} hvem={hvem} stor={p.stor} smal={p.b === 1} tett={p.h === 1 && !p.stor} /> }))} />;

/** «12 ♥ gjort» */
export const Tall = ({ n, ord, hjerte, str = 22 }: { n: number; ord: string; hjerte: boolean; str?: number }) => <View style={{ flexDirection: 'row', alignItems: 'center', gap: 5 }}><Tx str={str} vekt="700">{n}</Tx>{hjerte ? <Hjerte str={str * 0.7} farge={useStil().tekst} /> : null}<Tx str={Math.max(14, str * 0.72)}>{ord}</Tx></View>;

// ---------- Grafene ----------
export const graffarge = (x: Person) => mork(x.farge || UKJENT.farge, 0.92);
/** «Samlet i måneden» (flatene bygger oppå hverandre) og «Hver dag» (søylene ligger oppå hverandre), som i appen */
export function MaanedGraf({ verdier, farger, slag, til, hoyde, enkel }: { verdier: number[][]; farger: string[]; slag: 'samlet' | 'dag'; til: number; hoyde?: number; enkel?: boolean }) {
  const s = useStil(), [m, sett] = useState({ b: 0, h: 0 }), dager = verdier[0]?.length ?? 30, sum = verdier.reduce((x, v) => x + v.slice(0, til).reduce((a, c) => a + c, 0), 0);
  const topp = rundtOpp(slag === 'samlet' ? sum : Math.max(1, ...Array.from({ length: dager }, (_, i) => verdier.reduce((x, v) => x + v[i], 0))));
  const aks = enkel ? 0 : 34, bunn = m.h - 20, bb = (m.b - aks) / dager, h = bunn - 6, linjer = enkel ? [2, 4] : [1, 2, 3, 4];
  const flate = (p: number) => { let n = 0, d = `M0 ${bunn}`; for (let i = 0; i < Math.min(til, dager); i++) { for (let q = 0; q <= p; q++) n += verdier[q][i]; const y = bunn - (h * n) / topp; d += `L${i * bb} ${y}L${(i + 1) * bb} ${y}`; } return `${d}L${Math.min(til, dager) * bb} ${bunn}Z`; };
  return (
    <View style={{ flex: hoyde ? undefined : 1, height: hoyde, minHeight: 0 }} onLayout={(e: LayoutChangeEvent) => sett({ b: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height })} accessibilityLabel={slag === 'samlet' ? `Samlet innsats, ${sum} i alt` : 'Innsats hver dag'}>
      {m.b ? <>
        <Svg width={m.b} height={m.h} style={{ position: 'absolute' }}>
          {linjer.map((i) => <Line key={i} x1={0} x2={m.b} y1={bunn - (h * i) / 4} y2={bunn - (h * i) / 4} stroke={s.linje} />)}
          {slag === 'samlet' ? verdier.map((_, i) => verdier.length - 1 - i).map((p) => <Path key={p} d={flate(p)} fill={farger[p]} />)
            : Array.from({ length: dager }, (_, i) => { let y = bunn; return verdier.map((v, p) => { const hh = (h * v[i]) / topp; if (!hh) return null; y -= hh; return <Rect key={`${i}-${p}`} x={i * bb + bb * 0.14} y={y} width={bb * 0.72} height={hh} fill={farger[p]} />; }); })}
          <Line x1={0} x2={m.b} y1={bunn} y2={bunn} stroke={s.tekst} strokeWidth={1.5} />
        </Svg>
        {enkel ? null : linjer.map((i) => <Tx key={i} str={14} svak style={{ position: 'absolute', right: 0, top: bunn - (h * i) / 4 + 1 }}>{(topp * i) / 4}</Tx>)}
        {[1, 7, 14, 21, 28].map((x) => <Tx key={x} str={14} svak midt style={{ position: 'absolute', width: 30, left: Math.max(-8, (x - 0.5) * bb - 15), top: bunn + 3 }}>{x}</Tx>)}
      </> : null}
    </View>
  );
}
/** Hvem som har gjort hvor mye, på fargen til hver */
export function Andeler({ x, m, rad = true }: { x: Regn; m: string; rad?: boolean }) {
  const l = x.iMaaned(m), med = x.personerI(l), v = x.perDag(m, med).map((y) => y.reduce((a, b) => a + b, 0)), sum = v.reduce((a, b) => a + b, 0);
  return (
    <View style={{ flexDirection: rad ? 'row' : 'column', gap: 8 }}>
      {med.map((y, i) => <View key={y.id} style={[{ flex: rad ? 1 : undefined, backgroundColor: y.farge || UKJENT.farge, paddingHorizontal: 13, paddingVertical: 7 }, LITE_BLAD]}><Tx str={15} farge={PLOMME}>{y.navn}</Tx><Tx str={21} vekt="700" farge={PLOMME}>{sum ? `${v[i]} · ${Math.round((v[i] * 100) / sum)} %` : '0'}</Tx></View>)}
    </View>
  );
}
export const sumTekst = (x: Regn, n: number, m: string) => `${n} ${x.innsats ? (n === 1 ? 'hjerte' : 'hjerter') : n === 1 ? 'oppgave' : 'oppgaver'} i ${maanedNavn(m, false)}`;
export const gjortIDag = (x: Regn, idag: string, med: (g: Gjort) => boolean = () => true) => x.d.historikk.filter((g) => x.dag(g) === idag && med(g)).reduce((a, g) => a + x.vekt(g.innsats), 0);

/** Husker hvilket rom eller hvilken oppgave som ble trykket på, til flisa er blitt stor */
const husket = new Map<string, string>();
export function useHusket(p: FlisProps, std: string | undefined) { const [v, sett] = useState(husket.get(p.id)); return [v ?? std, (id: string) => { husket.set(p.id, id); sett(id); }] as const; }

export const DRAKT: Valg = { id: 'drakt', navn: 'Drakt', slag: 'ett', standard: 'folg', mulige: [{ v: 'folg', navn: 'Følg iPaden' }, { v: 'lys', navn: 'Lys' }, { v: 'mork', navn: 'Mørk' }] };
export { bryter, form, valgt };
