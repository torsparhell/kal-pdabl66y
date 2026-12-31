import { feir, Hake, Ton, useMyktVed, useNye, useStaa } from './kryss';
import * as Haptics from 'expo-haptics';
import qrcode from 'qrcode-generator';
import { type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { type LayoutChangeEvent, Pressable, ScrollView, StyleSheet, TextInput, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { innhold, type Innhold, lagreInnhold, nyId, type Rad, si } from './bro';
import { useTid } from './meny/tid';
import { FARGER, Flate, Ikon, Knapp, T } from './felles';

export const STANDARD: Record<Innhold['type'], { navn: string; ikon: string; farge: string; b: number; h: number }> = {
  nedtelling: { navn: 'Nedtelling', ikon: 'party.popper', farge: FARGER[0], b: 2, h: 2 },
  liste: { navn: 'Liste', ikon: 'checklist', farge: FARGER[1], b: 1, h: 3 },
  notat: { navn: 'Notat', ikon: 'note.text', farge: FARGER[2], b: 1, h: 1 },
  timer: { navn: 'Kjøkkentimer', ikon: 'timer', farge: FARGER[3], b: 1, h: 1 },
  gjestenett: { navn: 'Gjestenett', ikon: 'wifi', farge: FARGER[7], b: 1, h: 1 },
};

/** Klokka i flisene. Følger «Spol fram» for flisene som har noe å vise fram i tid (meny/tid.ts). */
export const useNa = (ms: number) => useTid(ms).naa;

export const dagen = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
export const fraDag = (s: string) => { const [a, m, d] = s.split('-').map(Number); return new Date(a, m - 1, d, 12); };
export const dagerTil = (dato: string, na: number) => Math.round((fraDag(dato).getTime() - fraDag(dagen(new Date(na))).getTime()) / 86400000);

/** `stor`: flisa er maksimert og viser alt. `maksimer`: «og N til» og «Les resten» åpner den slik. */
export function NyFlis({ id, b, h, stor, maksimer }: { id: string; b: number; h: number; stor: boolean; maksimer: () => void }) {
  const i = innhold(id);
  if (!i) return <Flate farge={FARGER[7]}><T>Denne flisa er slettet</T></Flate>;
  switch (i.type) {
    case 'nedtelling': return <Nedtelling i={i} b={b} h={h} />;
    case 'liste': return <Liste id={id} i={i} stor={stor} maksimer={maksimer} />;
    case 'notat': return <Notat i={i} stor={stor} maksimer={maksimer} />;
    case 'timer': return <Timer id={id} i={i} b={b} h={h} />;
    case 'gjestenett': return <Gjestenett i={i} b={b} h={h} />;
    default: return <Flate farge={FARGER[7]}><T>Ukjent flis</T></Flate>;
  }
}

/** Høyden på «og N til» og «Les resten». Trykkflaten er 44. */
const RESTEN = 28;
/** Skriftstørrelsene et notat prøver, størst først */
const NOTATSTR = [22, 19, 17];
const farge = (i: Innhold) => i.farge ?? STANDARD[i.type].farge;

function Nedtelling({ i, b, h }: { i: Innhold; b: number; h: number }) {
  const na = useNa(60000);
  const d = i.dato ? dagerTil(i.dato, na) : null;
  const stor = Math.min(h * 0.42, b * 0.4, 170);
  return (
    <Flate farge={farge(i)} stil={{ alignItems: 'center', justifyContent: 'center', gap: 0 }}>
      <View style={st.rad}><Ikon navn="party.popper" str={20} /><T style={{ fontWeight: '600', textAlign: 'center', flexShrink: 1 }}>{i.navn || 'Nedtelling'}</T></View>
      {d === null ? <T>Velg en dato</T> : (
        <>
          <T style={{ fontSize: d === 0 ? stor * 0.55 : stor, lineHeight: stor * 1.12, fontWeight: '800', fontVariant: ['tabular-nums'] }} maxFontSizeMultiplier={1} adjustsFontSizeToFit numberOfLines={1}>{d === 0 ? 'I dag!' : Math.abs(d)}</T>
          {d === 0 ? null : <T>{(Math.abs(d) === 1 ? 'dag ' : 'dager ') + (d > 0 ? 'igjen' : 'siden')}</T>}
        </>
      )}
    </Flate>
  );
}

const hoyden = (sett: (h: number) => void) => (e: LayoutChangeEvent) => sett(Math.ceil(e.nativeEvent.layout.height));

/** Det som ikke får plass: trykk maksimerer flisa, der alt vises */
function Resten({ tekst, trykk }: { tekst: string; trykk: () => void }) {
  return (
    <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={`${tekst}. Viser alt`} hitSlop={8} style={({ pressed }) => [st.resten, pressed && { opacity: 0.6 }]}>
      <T style={{ fontSize: 17, fontWeight: '600', color: 'rgba(255,255,255,.75)' }}>{tekst}</T>
    </Pressable>
  );
}

/** Bare hele rader. Hvor mange som ikke fikk plass, meldes med `skjult`. De skjulte radene måles fortsatt, så tallet stemmer når noe endres. */
function HeleRader({ rader, skjult }: { rader: { id: string; rad: ReactNode }[]; skjult: (n: number) => void }) {
  const [plass, settPlass] = useState(0);
  const [hoyder, settHoyder] = useState<Record<string, number>>({});
  const alle = rader.map((r) => hoyder[r.id]);
  const ider = rader.map((r) => r.id), ny = useNye()(ider);
  useMyktVed(ider.join());
  const maalt = plass > 0 && alle.every((h) => h !== undefined);
  let n = 0;
  if (maalt) for (let sum = 0; n < alle.length && sum + alle[n] <= plass; n++) sum += alle[n];
  const igjen = maalt ? alle.length - n : 0;
  useEffect(() => { skjult(igjen); }, [igjen]);
  return (
    <View style={{ flex: 1, overflow: 'hidden' }} onLayout={hoyden(settPlass)}>
      {rader.map((r, i) => (
        <View key={r.id} onLayout={hoyden((h) => settHoyder((f) => (f[r.id] === h ? f : { ...f, [r.id]: h })))}
          style={i < n ? undefined : st.skjult} pointerEvents={i < n ? 'auto' : 'none'} accessibilityElementsHidden={i >= n}><Ton ny={ny(r.id)} synlig={i < n}>{r.rad}</Ton></View>
      ))}
    </View>
  );
}

function Liste({ id, i, stor, maksimer }: { id: string; i: Innhold; stor: boolean; maksimer: () => void }) {
  const [ny, settNy] = useState('');
  const [skjult, settSkjult] = useState(0);
  const rader = i.rader ?? [];
  const lagre = (r: Rad[]) => lagreInnhold(id, { rader: r });
  const leggTil = () => {
    const t = ny.trim();
    settNy('');
    if (t) lagre([...(innhold(id)?.rader ?? []), { id: nyId(), tekst: t, ferdig: false }]);
  };
  const igjen = rader.filter((r) => !r.ferdig).length;
  const ordnet = useStaa(rader, (r) => r.ferdig, (a) => [...a.filter((r) => !r.ferdig), ...a.filter((r) => r.ferdig)]).vis;
  const punkter: { id: string; rad: ReactNode }[] = ordnet.map((r) => ({ id: r.id, rad: (
    <Pressable accessibilityRole="checkbox" accessibilityState={{ checked: r.ferdig }} accessibilityLabel={r.tekst}
      onPress={(e) => { if (r.ferdig) Haptics.selectionAsync(); else feir(e); lagre(rader.map((x) => (x.id === r.id ? { ...x, ferdig: !x.ferdig } : x))); }}
      style={({ pressed }) => [st.listerad, pressed && { opacity: 0.6 }]}>
      <Hake paa={r.ferdig}><Ikon navn={r.ferdig ? 'checkmark.circle.fill' : 'circle'} str={26} farge={r.ferdig ? 'rgba(255,255,255,.6)' : '#fff'} /></Hake>
      <T style={[{ flex: 1 }, r.ferdig && { textDecorationLine: 'line-through', color: 'rgba(255,255,255,.6)' }]}>{r.tekst}</T>
    </Pressable>
  ) }));
  if (rader.length > 0 && igjen === 0) punkter.push({ id: 'ferdig', rad: <T style={{ paddingTop: 6, fontWeight: '600' }}>Alt er gjort!</T> });
  return (
    <Flate farge={farge(i)} ikon="checklist" tittel={i.navn || 'Liste'}>
      {stor ? <ScrollView style={{ flex: 1 }} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false}>{punkter.map((p) => <View key={p.id}>{p.rad}</View>)}</ScrollView>
        : <HeleRader rader={punkter} skjult={settSkjult} />}
      {/* Trykk i skrivefeltet skal ikke minimere flisa */}
      <Pressable style={st.rad} accessible={false} onPress={() => {}}>
        <Ikon navn="plus" str={20} />
        <TextInput value={ny} onChangeText={settNy} onSubmitEditing={leggTil} onBlur={leggTil} submitBehavior="submit" placeholder="Legg til"
          placeholderTextColor="rgba(255,255,255,.75)" returnKeyType="done" maxFontSizeMultiplier={1.2} style={st.felt} accessibilityLabel="Legg til i lista" />
        {/* På samme linje, så en liten flis også har plass til en rad */}
        {!stor && skjult ? <Resten tekst={`og ${skjult} til`} trykk={maksimer} /> : null}
      </Pressable>
    </Flate>
  );
}

/** Lang tekst krymper før den deles. Får den ikke plass da heller, vises hele linjer og «Les resten». */
function Notat({ i, stor, maksimer }: { i: Innhold; stor: boolean; maksimer: () => void }) {
  const [plass, settPlass] = useState(0);
  const [maal, settMaal] = useState<Record<string, number>>({});
  const tekst = i.tekst || 'Tomt notat';
  const husk = (n: string) => hoyden((h) => settMaal((f) => (f[n] === h ? f : { ...f, [n]: h })));
  const str = NOTATSTR.find((s) => (maal[s] ?? Infinity) <= plass);
  const minste = NOTATSTR[NOTATSTR.length - 1], linje = maal.linje || minste * 1.3;
  const hele = Math.max(1, Math.floor((plass - RESTEN) / linje)) * linje;
  return (
    <Flate farge={farge(i)} ikon="note.text" tittel={i.navn || 'Notat'}>
      {stor ? <ScrollView showsVerticalScrollIndicator={false}><T style={{ fontSize: 22 }}>{tekst}</T></ScrollView> : (
        <View style={{ flex: 1, overflow: 'hidden' }} onLayout={hoyden(settPlass)}>
          {NOTATSTR.map((s) => <View key={s} style={st.skjult} pointerEvents="none" accessibilityElementsHidden onLayout={husk(String(s))}><T style={{ fontSize: s }}>{tekst}</T></View>)}
          <View style={st.skjult} pointerEvents="none" accessibilityElementsHidden onLayout={husk('linje')}><T style={{ fontSize: minste }}>A</T></View>
          {str ? <T style={{ fontSize: str }}>{tekst}</T> : plass && maal[minste] ? (
            <>
              <View style={{ height: hele, overflow: 'hidden' }}><T style={{ fontSize: minste }}>{tekst}</T></View>
              <Resten tekst="Les resten" trykk={maksimer} />
            </>
          ) : null}
        </View>
      )}
    </Flate>
  );
}

const klokke = (ms: number) => {
  const s = Math.max(0, Math.ceil(ms / 1000)), t = Math.floor(s / 3600);
  const mm = String(Math.floor((s % 3600) / 60)).padStart(2, '0'), ss = String(s % 60).padStart(2, '0');
  return t ? `${t}:${mm}:${ss}` : `${mm}:${ss}`;
};

function Timer({ id, i, b, h }: { id: string; i: Innhold; b: number; h: number }) {
  const gaar = i.slutt != null;
  const na = useNa(gaar ? 1000 : 60000);
  const lengde = i.lengde ?? 12 * 60000;
  const igjen = gaar ? i.slutt! - Date.now() : i.igjen ?? lengde;
  const ferdig = gaar && igjen <= 0;
  const ringt = useRef(0);
  // Ringer i et halvt minutt, bare på skjermer som er framme når tida går ut
  useEffect(() => {
    if (ferdig && igjen > -30000 && ringt.current !== na) { ringt.current = na; si({ type: 'lyd' }); }
  }, [na, ferdig, igjen]);
  const l = (e: Partial<Innhold>) => { Haptics.selectionAsync(); lagreInnhold(id, e); };
  const juster = (m: number) => {
    if (gaar) l({ slutt: Math.max(Date.now() + 1000, i.slutt! + m * 60000) });
    else if (i.igjen != null) l({ igjen: Math.max(60000, i.igjen + m * 60000) });
    else l({ lengde: Math.max(60000, lengde + m * 60000) });
  };
  return (
    <Flate farge={farge(i)} ikon="timer" tittel={i.navn || 'Kjøkkentimer'}>
      <T style={{ fontSize: Math.min(64, b / 4.6), fontWeight: '800', fontVariant: ['tabular-nums'] }} maxFontSizeMultiplier={1} numberOfLines={1} adjustsFontSizeToFit>{ferdig ? 'Ferdig!' : klokke(igjen)}</T>
      <View style={[st.rad, { flexWrap: 'wrap' }]}>
        {ferdig ? <Knapp tekst="Stopp" ikon="bell.slash.fill" sterk trykk={() => l({ slutt: null, igjen: null })} /> : (
          <>
            {gaar
              ? <Knapp tekst="Pause" ikon="pause.fill" sterk trykk={() => l({ slutt: null, igjen: Math.max(1000, i.slutt! - Date.now()) })} />
              : <Knapp tekst="Start" ikon="play.fill" sterk trykk={() => l({ slutt: Date.now() + (i.igjen ?? lengde), igjen: null })} />}
            {/* Lav flis har plass til én rad: «Nullstill» havnet utenfor flisa, så «−1» viker for den */}
            {h < 220 && (gaar || i.igjen != null) ? null : <Knapp tekst="−1" trykk={() => juster(-1)} />}
            <Knapp tekst="+1" trykk={() => juster(1)} />
            <Knapp tekst="+5" trykk={() => juster(5)} />
            {gaar || i.igjen != null ? (h < 220
              ? <Pressable onPress={() => l({ slutt: null, igjen: null })} accessibilityRole="button" accessibilityLabel="Nullstill" hitSlop={6} style={({ pressed }) => [st.rund, pressed && { opacity: 0.6 }]}><Ikon navn="arrow.counterclockwise" str={17} /></Pressable>
              : <Knapp tekst="Nullstill" trykk={() => l({ slutt: null, igjen: null })} />) : null}
          </>
        )}
      </View>
    </Flate>
  );
}

function Gjestenett({ i, b, h }: { i: Innhold; b: number; h: number }) {
  const sti = useMemo(() => {
    if (!i.nett) return null;
    const e = (t: string) => t.replace(/([\\;,":])/g, '\\$1');
    const q = qrcode(0, 'M');
    // Biblioteket tar bare latinske tegn: æøå må gjøres om til UTF-8 først
    const utf8 = (x: string) => encodeURIComponent(x).replace(/%(..)/g, (_, k) => String.fromCharCode(parseInt(k, 16)));
    q.addData(utf8(i.passord ? `WIFI:T:WPA;S:${e(i.nett)};P:${e(i.passord)};;` : `WIFI:T:nopass;S:${e(i.nett)};;`));
    q.make();
    const n = q.getModuleCount();
    let d = '';
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (q.isDark(y, x)) d += `M${x} ${y}h1v1h-1z`;
    return { d, n };
  }, [i.nett, i.passord]);
  const str = Math.min(h - 32, b * 0.5);
  return (
    <Flate farge={farge(i)} stil={{ flexDirection: 'row', alignItems: 'center', gap: 14 }}>
      {sti ? (
        <View style={{ backgroundColor: '#fff', padding: 8, borderRadius: 12 }} accessibilityLabel={`QR-kode til ${i.nett}`}>
          <Svg width={str - 16} height={str - 16} viewBox={`0 0 ${sti.n} ${sti.n}`}><Path d={sti.d} fill="#000" /></Svg>
        </View>
      ) : <Ikon navn="qrcode" str={48} />}
      <View style={{ flex: 1, gap: 4 }}>
        <T style={{ fontWeight: '600' }}>{i.navn || 'Gjestenett'}</T>
        <T style={{ fontSize: 16, color: 'rgba(255,255,255,.75)' }}>{i.nett || 'Trykk Rediger og blyanten for å skrive inn nettet'}</T>
      </View>
    </Flate>
  );
}

const st = StyleSheet.create({
  rund: { width: 40, height: 40, borderRadius: 20, alignItems: 'center', justifyContent: 'center', backgroundColor: 'rgba(255,255,255,.2)' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  resten: { height: RESTEN, justifyContent: 'center' },
  skjult: { position: 'absolute', left: 0, right: 0, bottom: 0, opacity: 0 },
  listerad: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44, paddingVertical: 4 },
  felt: { flex: 1, minHeight: 44, color: '#fff', fontSize: 20, fontFamily: 'ui-rounded' },
});
