import * as Haptics from 'expo-haptics';
import qrcode from 'qrcode-generator';
import { useEffect, useMemo, useRef, useState } from 'react';
import { Pressable, ScrollView, StyleSheet, TextInput, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { innhold, type Innhold, lagreInnhold, nyId, type Rad, si } from './bro';
import { FARGER, Flate, Ikon, Knapp, T } from './felles';

export const STANDARD: Record<Innhold['type'], { navn: string; ikon: string; farge: string; b: number; h: number }> = {
  nedtelling: { navn: 'Nedtelling', ikon: 'party.popper', farge: FARGER[0], b: 2, h: 2 },
  liste: { navn: 'Liste', ikon: 'checklist', farge: FARGER[1], b: 1, h: 3 },
  notat: { navn: 'Notat', ikon: 'note.text', farge: FARGER[2], b: 1, h: 1 },
  timer: { navn: 'Kjøkkentimer', ikon: 'timer', farge: FARGER[3], b: 1, h: 1 },
  gjestenett: { navn: 'Gjestenett', ikon: 'wifi', farge: FARGER[7], b: 1, h: 1 },
};

/** Teller sekunder, minutter eller dager uten å tegne oftere enn det trengs */
export function useNa(ms: number) {
  const [na, sett] = useState(Date.now());
  useEffect(() => {
    let u: ReturnType<typeof setTimeout>;
    const neste = () => { u = setTimeout(() => { sett(Date.now()); neste(); }, ms - (Date.now() % ms) + 5); };
    neste();
    return () => clearTimeout(u);
  }, [ms]);
  return na;
}

export const dagen = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
export const fraDag = (s: string) => { const [a, m, d] = s.split('-').map(Number); return new Date(a, m - 1, d, 12); };
export const dagerTil = (dato: string, na: number) => Math.round((fraDag(dato).getTime() - fraDag(dagen(new Date(na))).getTime()) / 86400000);

export function NyFlis({ id, b, h }: { id: string; b: number; h: number }) {
  const i = innhold(id);
  if (!i) return <Flate farge={FARGER[7]}><T>Denne flisa er slettet</T></Flate>;
  switch (i.type) {
    case 'nedtelling': return <Nedtelling i={i} b={b} h={h} />;
    case 'liste': return <Liste id={id} i={i} />;
    case 'notat': return <Notat i={i} />;
    case 'timer': return <Timer id={id} i={i} b={b} h={h} />;
    case 'gjestenett': return <Gjestenett i={i} b={b} h={h} />;
    default: return <Flate farge={FARGER[7]}><T>Ukjent flis</T></Flate>;
  }
}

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

function Liste({ id, i }: { id: string; i: Innhold }) {
  const [ny, settNy] = useState('');
  const rader = i.rader ?? [];
  const lagre = (r: Rad[]) => lagreInnhold(id, { rader: r });
  const leggTil = () => {
    const t = ny.trim();
    settNy('');
    if (t) lagre([...(innhold(id)?.rader ?? []), { id: nyId(), tekst: t, ferdig: false }]);
  };
  const igjen = rader.filter((r) => !r.ferdig).length;
  return (
    <Flate farge={farge(i)} ikon="checklist" tittel={i.navn || 'Liste'}>
      <ScrollView style={{ flex: 1 }} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false}>
        {rader.map((r) => (
          <Pressable key={r.id} accessibilityRole="checkbox" accessibilityState={{ checked: r.ferdig }} accessibilityLabel={r.tekst}
            onPress={() => { Haptics.selectionAsync(); lagre(rader.map((x) => (x.id === r.id ? { ...x, ferdig: !x.ferdig } : x))); }}
            style={({ pressed }) => [st.listerad, pressed && { opacity: 0.6 }]}>
            <Ikon navn={r.ferdig ? 'checkmark.circle.fill' : 'circle'} str={26} farge={r.ferdig ? 'rgba(255,255,255,.6)' : '#fff'} />
            <T style={[{ flex: 1 }, r.ferdig && { textDecorationLine: 'line-through', color: 'rgba(255,255,255,.6)' }]}>{r.tekst}</T>
          </Pressable>
        ))}
        {rader.length > 0 && igjen === 0 ? <T style={{ marginTop: 6, fontWeight: '600' }}>Alt er gjort!</T> : null}
      </ScrollView>
      <View style={st.rad}>
        <Ikon navn="plus" str={20} />
        <TextInput value={ny} onChangeText={settNy} onSubmitEditing={leggTil} onBlur={leggTil} submitBehavior="submit" placeholder="Legg til"
          placeholderTextColor="rgba(255,255,255,.75)" returnKeyType="done" maxFontSizeMultiplier={1.2} style={st.felt} accessibilityLabel="Legg til i lista" />
      </View>
    </Flate>
  );
}

function Notat({ i }: { i: Innhold }) {
  return (
    <Flate farge={farge(i)} ikon="note.text" tittel={i.navn || 'Notat'}>
      <ScrollView showsVerticalScrollIndicator={false}><T style={{ fontSize: 22 }}>{i.tekst || 'Tomt notat'}</T></ScrollView>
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
  listerad: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44, paddingVertical: 4 },
  felt: { flex: 1, minHeight: 44, color: '#fff', fontSize: 20, fontFamily: 'ui-rounded' },
});
