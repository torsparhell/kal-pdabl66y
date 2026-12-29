import { Image } from 'expo-image';
import { type ReactNode, useState } from 'react';
import { Pressable, View } from 'react-native';
import { type Enhet, useKilde } from '../../data';
import { Felt, Ikon, Kn, Skyver, st, trykkLett, Tx, useBlekk } from '../verktoy';
import { attr, borte, type EgenScene, erPaa, type Gjor, sceneIkon, slikNa, varmer } from './hus';

// Scener, varme, støvsuger, bil, musikk og tidsplan. Hver del står for seg.

export function Boks({ ikon, tittel, hoyre, children }: { ikon: string; tittel: string; hoyre?: ReactNode; children: ReactNode }) {
  const b = useBlekk();
  return <View style={{ backgroundColor: b.felt, borderRadius: 22, borderCurve: 'continuous', padding: 14, gap: 10 }}><View style={st.rad}><Ikon navn={ikon} str={20} farge={b.blekk} /><Tx str={20} v="700" stil={{ flex: 1 }}>{tittel}</Tx>{hoyre}</View>{children}</View>;
}

const SCENEFARGE = ['#7A4BD0', '#D2691E', '#1F6FB5', '#B53A78', '#1C8C7A', '#8A6A00'];
/** Stemningene som store knapper: de fra Home Assistant og de han har laget selv */
export function Scener({ hus, egne, gjor, h, kol, antall = 99, fjern }: { hus: Enhet[]; egne: EgenScene[]; gjor: Gjor; h: number; kol: number; antall?: number; fjern?: (s: EgenScene) => void }) {
  const alle = [...hus.filter((e) => e.slag === 'scene').map((e) => ({ id: e.id, navn: e.navn, ikon: sceneIkon(e.navn), egen: undefined as EgenScene | undefined })), ...egne.map((s) => ({ id: s.id, navn: s.navn, ikon: s.ikon, egen: s as EgenScene | undefined }))].slice(0, antall);
  const lys = hus.filter((e) => e.slag === 'lys');
  const kjor = (s: (typeof alle)[number]) => { const for_ = lys.map(slikNa), angre = () => { gjor('hus.flereLys', { lys: for_ }); }; if (s.egen) gjor('hus.flereLys', { lys: s.egen.lys }, `${s.navn} er på`, angre); else gjor('hus.scene', { id: s.id }, `${s.navn} er på`, angre); };
  if (!alle.length) return <Tx str={17} svak>Still lysene slik du liker dem, og lagre det som en stemning.</Tx>;
  return (
    <View style={{ gap: 8 }}>
      {Array.from({ length: Math.ceil(alle.length / kol) }, (_, r) => (
        <View key={r} style={{ flexDirection: 'row', gap: 8 }}>
          {alle.slice(r * kol, r * kol + kol).map((s, i) => (
            <Pressable key={s.id} onPress={() => { trykkLett(); kjor(s); }} accessibilityRole="button" accessibilityLabel={s.navn} style={({ pressed }) => [{ flex: 1, height: h, borderRadius: 18, borderCurve: 'continuous', backgroundColor: SCENEFARGE[(r * kol + i) % SCENEFARGE.length], alignItems: 'center', justifyContent: 'center', gap: 5 }, pressed && { opacity: 0.6, transform: [{ scale: 0.97 }] }]}>
              <Ikon navn={s.ikon} str={h > 80 ? 32 : 24} /><Tx str={h > 80 ? 19 : kol > 3 ? 15 : 16} v="700" farge="#fff" midt>{s.navn}</Tx>
              {fjern && s.egen ? <Pressable onPress={() => fjern(s.egen!)} accessibilityRole="button" accessibilityLabel={`Slett ${s.navn}`} style={{ position: 'absolute', right: 0, top: 0, width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="minus.circle" str={18} farge="rgba(255,255,255,.8)" /></Pressable> : null}
            </Pressable>
          ))}
          {Array.from({ length: kol - alle.slice(r * kol, r * kol + kol).length }, (_, i) => <View key={i} style={{ flex: 1 }} />)}
        </View>
      ))}
    </View>
  );
}

export function NyScene({ hus, lagre }: { hus: Enhet[]; lagre: (s: EgenScene) => void }) {
  const [navn, sett] = useState<string | null>(null);
  if (navn === null) return <View style={{ flexDirection: 'row' }}><Kn tekst="Lagre lyset slik det er nå" ikon="plus" trykk={() => sett('')} /></View>;
  const ferdig = () => { const n = navn.trim(); if (n) lagre({ id: Date.now().toString(36), navn: n, ikon: sceneIkon(n), lys: hus.filter((e) => e.slag === 'lys' && !borte(e)).map(slikNa) }); sett(null); };
  return <View style={st.rad}><Felt value={navn} onChangeText={sett} onSubmitEditing={ferdig} autoFocus placeholder="Hva heter stemningen?" accessibilityLabel="Navn på stemningen" style={{ flex: 1 }} /><Kn tekst="Lagre" sterk trykk={ferdig} /></View>;
}

export function Varme({ e, gjor }: { e: Enhet; gjor: Gjor }) {
  const naa = attr(e, 'current_temperature'), maal = attr(e, 'temperature') ?? 21, steg = attr(e, 'target_temp_step') ?? 1;
  const sett = (g: number) => { const n = Math.min(attr(e, 'max_temp') ?? 30, Math.max(attr(e, 'min_temp') ?? 7, g)); if (n !== maal) gjor('hus.varme', { id: e.id, grader: n }, `${e.navn}: ${n}°`, () => { gjor('hus.varme', { id: e.id, grader: maal }); }); };
  return (
    <Boks ikon="thermometer.medium" tittel={e.navn}>
      <View style={st.rad}>
        <View style={{ flex: 1 }}><Tx str={34} v="800" tall>{naa === undefined ? '–' : `${String(Math.round(naa * 10) / 10).replace('.', ',')}°`}</Tx><Tx str={15} svak>{borte(e) ? 'Svarer ikke' : erPaa(e) ? 'inne nå' : 'inne nå, varmen er av'}</Tx></View>
        <Kn ikon="minus" navn="Kaldere" trykk={() => sett(maal - steg)} /><Tx str={26} v="800" tall midt stil={{ width: 62 }}>{`${maal}°`}</Tx><Kn ikon="plus" navn="Varmere" trykk={() => sett(maal + steg)} />
      </View>
    </Boks>
  );
}

const STOV: Record<string, string> = { cleaning: 'Støvsuger', docked: 'I laderen', returning: 'På vei hjem', idle: 'Venter', paused: 'Pause', error: 'Trenger hjelp' };
export const stovAktiv = (e: Enhet) => ['cleaning', 'returning'].includes(e.tilstand);
export function Stovsuger({ e, gjor }: { e: Enhet; gjor: Gjor }) {
  const kart = useKilde('stovsugerkart').data as string | undefined, rom = (Array.isArray(e.attr.rom) ? e.attr.rom : []) as string[], aktiv = stovAktiv(e), bat = attr(e, 'battery_level');
  const send = (hva: string, felt = {}) => gjor('hus.stovsuger', { id: e.id, hva, ...felt });
  return (
    <Boks ikon="fan.fill" tittel="Støvsuger" hoyre={<Tx str={16} v="600" svak>{(STOV[e.tilstand] ?? e.tilstand) + (bat === undefined ? '' : ` · ${Math.round(bat)} %`)}</Tx>}>
      {kart ? <Image source={{ uri: kart }} style={{ height: 150, borderRadius: 14 }} contentFit="contain" accessibilityLabel="Kart fra støvsugeren" /> : null}
      <View style={st.brikker}>
        <Kn tekst={aktiv ? 'Send hjem' : 'Støvsug alt'} ikon={aktiv ? 'house.fill' : 'play.fill'} sterk trykk={() => send(aktiv ? 'hjem' : 'start')} />
        {e.tilstand === 'cleaning' ? <Kn tekst="Pause" ikon="pause.fill" trykk={() => send('pause')} /> : null}
        {e.kan.includes('finn') ? <Kn tekst="Finn den" ikon="bell.fill" trykk={() => send('finn')} /> : null}
        {!aktiv ? rom.map((r) => <Kn key={r} tekst={r} trykk={() => send('rom', { rom: r })} />) : null}
      </View>
    </Boks>
  );
}

export function Bil({ e, gjor }: { e: Enhet; gjor: Gjor }) {
  const b = useBlekk(), paa = varmer(e), inne = attr(e, 'current_temperature'), bat = attr(e, 'battery_level');
  return (
    <Boks ikon="car.fill" tittel={e.navn} hoyre={bat === undefined ? undefined : <Tx str={20} v="800" tall>{`${Math.round(bat)} %`}</Tx>}>
      {bat === undefined ? null : <View style={{ height: 8, borderRadius: 4, backgroundColor: b.felt }}><View style={{ height: 8, borderRadius: 4, width: `${bat}%`, backgroundColor: '#5BC77A' }} /></View>}
      <View style={st.rad}><Tx str={17} svak stil={{ flex: 1 }}>{borte(e) ? 'Bilen svarer ikke' : `${paa ? 'Varmer' : 'Varmen er av'}${inne === undefined ? '' : `, ${Math.round(inne)}° inne`}`}</Tx><Kn tekst={paa ? 'Stopp varmen' : 'Forvarm'} ikon="flame.fill" sterk av={borte(e)} trykk={() => gjor('hus.bil', { id: e.id, paa: !paa }, paa ? 'Varmen er av' : 'Bilen varmes opp', () => { gjor('hus.bil', { id: e.id, paa }); })} /></View>
    </Boks>
  );
}

export function Musikk({ alle, gjor }: { alle: Enhet[]; gjor: Gjor }) {
  const [valgt, sett] = useState<string | null>(null);
  const e = alle.find((x) => x.id === valgt) ?? alle.find((x) => x.tilstand === 'playing') ?? alle[0], spiller = e.tilstand === 'playing', send = (hva: string, felt = {}) => gjor('hus.musikk', { id: e.id, hva, ...felt });
  return (
    <Boks ikon="hifispeaker.fill" tittel="Musikk">
      {alle.length > 1 ? <View style={st.brikker}>{alle.map((x) => <Kn key={x.id} tekst={x.navn} valgt={x.id === e.id} trykk={() => sett(x.id)} />)}</View> : null}
      <View style={st.rad}>
        <View style={{ flex: 1 }}><Tx str={18} v="700">{String(e.attr.media_title ?? e.navn)}</Tx><Tx str={15} svak>{String(e.attr.media_artist ?? (spiller ? 'Spiller' : 'Står stille'))}</Tx></View>
        <Kn ikon="backward.fill" navn="Forrige" trykk={() => send('forrige')} /><Kn ikon={spiller ? 'pause.fill' : 'play.fill'} navn={spiller ? 'Pause' : 'Spill'} sterk trykk={() => send('spill')} /><Kn ikon="forward.fill" navn="Neste" trykk={() => send('neste')} />
      </View>
      {attr(e, 'volume_level') === undefined ? null : <Skyver navn="Volum" ikon="speaker.wave.2.fill" verdi={attr(e, 'volume_level')!} tekst={(v) => `${Math.round(v * 100)}`} slipp={(v) => send('volum', { volum: v })} />}
    </Boks>
  );
}

type Plan = { id: string; navn: string; tid: string; dager: string; paa: boolean };
/** Det huset gjør av seg selv, med av og på. Vises bare når kilden finnes. */
export function Tidsplan({ gjor }: { gjor: Gjor }) {
  const k = useKilde('hus.tidsplan'), rader = (k.data ?? []) as Plan[];
  if (!rader.length) return null;
  return <Boks ikon="clock.fill" tittel="Av seg selv">{rader.map((r) => <View key={r.id} style={st.rad}><Tx str={22} v="800" tall stil={{ width: 74 }}>{r.tid}</Tx><View style={{ flex: 1 }}><Tx str={17} v="600">{r.navn}</Tx><Tx str={15} svak>{r.dager}</Tx></View><Kn tekst={r.paa ? 'På' : 'Av'} valgt={r.paa} trykk={() => gjor('hus.tidsplan', { id: r.id, paa: !r.paa }, `${r.navn} er ${r.paa ? 'av' : 'på'}`, () => { gjor('hus.tidsplan', { id: r.id, paa: r.paa }); })} /></View>)}</Boks>;
}
