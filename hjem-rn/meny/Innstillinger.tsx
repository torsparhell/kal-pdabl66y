import { type ReactNode, useEffect, useState } from 'react';
import { Pressable, View } from 'react-native';
import { si } from '../bro';
import { useDraValg } from '../dra/innstilling';
import { DraInnstillinger } from '../dra/innstillinger';
import { Ikon } from '../felles';
import { type Kilde, useKilde, utfor } from '../fliser/data';
import { tema } from '../tema/temaer';
import { KISide } from '../smart/KISide';
import { kanStyre } from '../telefon/tilgang';
import { Tilgangsside } from '../telefon/Tilgangsside';
import { boble } from './butikk';
import { Ark, Brikke, Brikker, Bryterrad, Gruppe, Lenke, Rad, Sokefelt, st, Stepper, Tekstfelt, Tk, useFarger, useNav } from './deler';
import { EttValg, Valgrad } from './Endre';
import { useLager } from './lager';
import { regler } from './regler';
import { Regelside } from './Regelside';
import { profil, profilnavn, stemninger, stemningNaa, visStil } from './vegg';
import { Feiringside, Gjortside, Lagretside, Lydside, Modusside, Overgangsside, Profilside, Temaside } from './VeggSider';
import { settVeggvalg, TALLVALG, VEGGGRUPPER, type VeggGruppe, veggvalg, VEGGSTANDARD, type VeggValg } from './veggvalg';

// Innstillinger i React Native, lik InnstillingerView.swift. Det appen eier, kommer som en liste fra broen (kilden «innstillinger»),
// så nye valg i Swift dukker opp her av seg selv. Det som gjelder veggen, bor i React Native.

export type InnRad =
  | { id: string; navn: string; under?: string } & (
    | { slag: 'ett'; verdi: string; mulige: { v: string; navn: string }[] }
    | { slag: 'bryter'; verdi: boolean }
    | { slag: 'tall'; verdi: number; min: number; maks: number; steg?: number; enhet?: string }
    | { slag: 'tekst'; verdi: string; hint?: string }
    | { slag: 'vis'; verdi?: string }
    /** Gjør noe med en gang. `henter`: jobber nå. `farlig`: Logg ut */
    | { slag: 'knapp'; henter?: boolean; farlig?: boolean; ikon?: string }
    /** Åpner en side som må være i Swift, som innlogging */
    | { slag: 'side'; verdi?: string; ikon?: string }
    /** En gul melding: noe virket ikke */
    | { slag: 'feil' }
    /** Bluetooth-enhet: detaljer og knapper bretter seg ut */
    | { slag: 'enhet'; detaljer: { navn: string; verdi: string }[]; valg?: { v: string; navn: string }[]; verdi?: string }
  );
export type InnGruppe = { id: string; navn?: string; fot?: string; rader: InnRad[]; /** Vis så mange, resten bak «Se alle» */ vis?: number };
export type Tilgang = { id: string; status: 'ja' | 'nei' | 'spor' | 'finnesIkke' };

const TILGANGER: Record<string, { navn: string; ikon: string; farge: string; til: string }> = {
  mikrofon: { navn: 'Mikrofon', ikon: 'mic.fill', farge: '#C2410C', til: 'Beskjeder med stemmen' }, tale: { navn: 'Talegjenkjenning', ikon: 'waveform', farge: '#5E3AA8', til: 'Si hva flisa skal vise' },
  kamera: { navn: 'Kamera', ikon: 'camera.fill', farge: '#3A3A3C', til: 'Selfie og gjesteboka' }, bilder: { navn: 'Bilder', ikon: 'photo.fill', farge: '#8E2F63', til: 'Bildeflisa og bakgrunnen' },
  posisjon: { navn: 'Posisjon', ikon: 'location.fill', farge: '#1C4E80', til: 'Været der du er' }, varsler: { navn: 'Varsler', ikon: 'bell.badge.fill', farge: '#A8432A', til: 'Beskjeder og lister' },
  bluetooth: { navn: 'Bluetooth', ikon: 'dot.radiowaves.left.and.right', farge: '#2F6FA8', til: 'Åpner når du er nær' }, lokaltnett: { navn: 'Lokalt nettverk', ikon: 'network', farge: '#0F6E6E', til: 'Høyttalere og enheter hjemme' },
  kalender: { navn: 'Kalender', ikon: 'calendar', farge: '#C2410C', til: 'Avtaler fra telefonen' }, paaminnelser: { navn: 'Påminnelser', ikon: 'checklist', farge: '#8A6A00', til: 'Lister fra telefonen' }, kontakter: { navn: 'Kontakter', ikon: 'person.crop.circle.fill', farge: '#5E5040', til: 'Bilder og bursdager' },
  bevegelse: { navn: 'Bevegelse', ikon: 'figure.walk', farge: '#1F7A4D', til: 'Merker at noen kommer' }, helse: { navn: 'Helse', ikon: 'heart.fill', farge: '#AE3D57', til: 'Treningen din' }, musikk: { navn: 'Musikk', ikon: 'music.note', farge: '#8E2F63', til: 'Musikkbiblioteket' }, hjem: { navn: 'Hjem', ikon: 'house.fill', farge: '#B06A00', til: 'Lys og enheter i HomeKit' }, ansikt: { navn: 'Face ID og Touch ID', ikon: 'touchid', farge: '#1F7A4D', til: 'Åpner veggen' }, nfc: { navn: 'NFC', ikon: 'wave.3.right', farge: '#636366', til: 'Merker du holder telefonen mot' },
};

type Side = { id: string; navn: string; ikon: string; farge: string; verdi?: string; ord: string; el: ReactNode };
export function Innstillinger({ lukk }: { lukk: () => void }) { return <Ark tittel="Innstillinger" lukk={lukk}><Forside /></Ark>; }

function useSider(): Side[] {
  useLager();
  const g = (id: string) => VEGGGRUPPER.find((x) => x.id === id)!, gs = (id: string, verdi?: string): Side => { const x = g(id); return { id, navn: x.navn, ikon: x.ikon, farge: x.farge, verdi, ord: x.valg.map((v) => v.navn).join(' '), el: <Veggvalgside g={x} /> }; };
  const n = regler().filter((r) => r.paa).length, dra = useDraValg().paa;
  return [
    { id: 'tema', navn: 'Tema og bakgrunn', ikon: 'paintpalette.fill', farge: '#7A2B5C', verdi: tema(visStil().tema).navn, ord: 'farger skrift hjørner glass himmel bilde høytid jul', el: <Temaside /> },
    { id: 'modus', navn: 'Moduser', ikon: 'sparkles', farge: '#5E3AA8', verdi: stemninger().find((s) => s.id === stemningNaa())?.navn, ord: 'stemning fest film gjester ferie bortreist morgen sen vakt lys musikk', el: <Modusside /> },
    { id: 'regler', navn: 'Når – så', ikon: 'bolt.fill', farge: '#B06A00', verdi: n ? (n === 1 ? '1 på' : `${n} på`) : 'Av', ord: 'regler automatikk selv', el: <Regelside /> },
    { id: 'lagret', navn: 'Lagrede vegger', ikon: 'bookmark.fill', farge: '#1F7A4D', ord: 'oppsett historikk i går maler kjøkken gang stue', el: <Lagretside /> },
    { id: 'profiler', navn: 'Profiler', ikon: 'person.2.fill', farge: '#1C4E80', verdi: profilnavn(profil()), ord: 'tor elisabeth oss gjest navn hilsen', el: <Profilside /> },
    ...(kanStyre() ? [{ id: 'elisabeth', navn: 'Elisabeths fliser', ikon: 'person.crop.square.fill', farge: '#7A2B5C', ord: 'tilgang apper brev budsjett jobb', el: <Tilgangsside /> }] : []),
    { id: 'lyd', navn: 'Lyd og stille tider', ikon: 'speaker.wave.2.fill', farge: '#A8432A', ord: 'stemme pling natt sover', el: <Lydside /> },
    { id: 'overgang', navn: 'Overganger', ikon: 'square.on.square.dashed', farge: '#0F6E6E', ord: 'åpning animasjon fart sprett vend', el: <Overgangsside /> },
    { id: 'feiring', navn: 'Feiringer', ikon: 'party.popper.fill', farge: '#8E2F63', ord: 'konfetti bursdag', el: <Feiringside /> },
    ...['besok', 'naer', 'lister', 'fingre', 'stor', 'varsle', 'rediger', 'topp', 'hvem', 'spol'].map((id) => gs(id)),
    { id: 'dra', navn: 'Dra mellom fliser', ikon: 'hand.draw.fill', farge: '#A8432A', verdi: dra ? 'På' : 'Av', ord: 'e-post gjøreliste lag flis slippe', el: <DraInnstillinger /> },
    { id: 'ki', navn: 'Claude på veggen', ikon: 'sparkles', farge: '#A8432A', ord: 'smart modell haiku sonnet når pris', el: <KISide /> },
    { id: 'gjort', navn: 'Nylig gjort', ikon: 'arrow.uturn.backward', farge: '#5E5040', ord: 'angre siste historikk', el: <Gjortside /> },
    { id: 'tilgang', navn: 'Tilganger', ikon: 'hand.raised.fill', farge: '#2F6FA8', ord: Object.values(TILGANGER).map((t) => t.navn).join(' '), el: <Tilgangside /> },
  ];
}
const FORST = ['tema', 'modus', 'lagret', 'profiler', 'regler'], NESTE = ['lyd', 'besok', 'naer', 'overgang', 'feiring'];

function Forside() {
  const nav = useNav(), sider = useSider(), k = useKilde('innstillinger') as Kilde<InnGruppe[]>, kan = useKan(), [sok, settSok] = useState(''), [flere, settFlere] = useState(false), s = sok.trim().toLowerCase();
  const synlig = sider.filter((x) => { const g = VEGGGRUPPER.find((y) => y.id === x.id); return !g || g.valg.some((v) => !v.krever || kan.includes(v.krever)); });
  const rad = (x: Side) => <Rad key={x.id} ikon={x.ikon} farge={x.farge} navn={x.navn} verdi={x.verdi} pil trykk={() => nav.aapne(x.navn, x.el)} />;
  const app = (k.data ?? []).map((g) => ({ ...g, rader: g.rader.filter((r) => r.id !== 'apning') })).filter((g) => g.rader.length);
  if (s) {
    const treff = synlig.filter((x) => `${x.navn} ${x.ord}`.toLowerCase().includes(s)), valg = VEGGGRUPPER.flatMap((g) => g.valg.filter((v) => (!v.krever || kan.includes(v.krever)) && v.navn.toLowerCase().includes(s))), grupper = app.map((g) => ({ ...g, vis: undefined, rader: g.rader.filter((r) => `${g.navn ?? ''} ${r.navn}`.toLowerCase().includes(s)) })).filter((g) => g.rader.length);
    return (
      <>
        <Sokefelt verdi={sok} sett={settSok} hint="Søk i innstillinger" />
        {valg.length ? <Gruppe>{valg.map((v) => <Veggrad key={v.id} v={v} />)}</Gruppe> : null}
        {treff.length ? <Gruppe>{treff.map(rad)}</Gruppe> : null}
        {grupper.map((g) => <Appgruppe key={g.id} g={g} />)}
        {!valg.length && !treff.length && !grupper.length ? <Tk svak style={{ textAlign: 'center', padding: 24 }}>Fant ingenting for «{sok.trim()}»</Tk> : null}
      </>
    );
  }
  return (
    <>
      <Sokefelt verdi={sok} sett={settSok} hint="Søk i innstillinger" />
      <Gruppe navn="Veggen">{synlig.filter((x) => FORST.includes(x.id)).map(rad)}</Gruppe>
      <Gruppe>
        {synlig.filter((x) => NESTE.includes(x.id)).map(rad)}
        {flere ? synlig.filter((x) => ![...FORST, ...NESTE, 'tilgang'].includes(x.id)).map(rad) : null}
        <Lenke key="flere" tekst={flere ? 'Vis færre valg' : 'Flere valg'} ikon={flere ? 'chevron.up' : 'chevron.down'} trykk={() => settFlere(!flere)} />
      </Gruppe>
      {app.map((g) => <Appgruppe key={g.id} g={g} />)}
      {k.status !== 'klar' ? <Gruppe navn="Denne enheten" fot={k.status === 'henter' ? undefined : 'Hvem som bruker den, været, varsler, nærhet og konto.'}><Lenke tekst="Åpne appens innstillinger" ikon="gearshape.fill" trykk={() => { nav.lukk(); setTimeout(() => si({ type: 'aapneInnstillinger' }), 600); }} /></Gruppe> : null}
      <Gruppe>{synlig.filter((x) => x.id === 'tilgang').map(rad)}</Gruppe>
    </>
  );
}

/** Det broen sier at appen kan. Valg som ikke virker ennå, vises ikke. */
export function useKan(): string[] { return ((useKilde('broen') as Kilde<{ kan?: string[] }>).data?.kan) ?? []; }
function Veggvalgside({ g }: { g: VeggGruppe }) {
  useLager();
  const kan = useKan(), v = veggvalg();
  return <Gruppe fot={g.fot}>{g.valg.filter((x) => (!x.krever || kan.includes(x.krever)) && (!x.naar || x.naar(v))).map((x) => <Veggrad key={x.id} v={x} />)}</Gruppe>;
}
function Veggrad({ v }: { v: VeggGruppe['valg'][number] }) {
  useLager();
  const id = v.id as keyof VeggValg, naa = veggvalg()[id], tall = TALLVALG.has(v.id);
  return <Valgrad v={v} verdi={tall ? String(naa) : naa} sett={(x) => { settVeggvalg({ [id]: tall ? Number(x) : x ?? VEGGSTANDARD[id] }); boble(`${v.navn} er endret`, () => settVeggvalg({ [id]: naa })); }} />;
}

// ---------- Det appen eier ----------
function Appgruppe({ g }: { g: InnGruppe }) {
  const [alle, sett] = useState(false), l = g.vis && !alle ? g.rader.slice(0, g.vis) : g.rader;
  return <Gruppe navn={g.navn} fot={g.fot}>{l.map((r) => <Apprad key={r.id} r={r} />)}{g.vis && g.rader.length > g.vis ? <Lenke tekst={alle ? 'Se færre' : `Se alle ${g.rader.length}`} ikon={alle ? 'chevron.up' : 'chevron.down'} trykk={() => sett(!alle)} /> : null}</Gruppe>;
}
function Apprad({ r }: { r: InnRad }) {
  const f = useFarger(), [aapen, settAapen] = useState(false), [venter, settVenter] = useState<{ v: unknown } | null>(null), verdi = 'verdi' in r ? r.verdi : undefined;
  // Viser det han valgte med en gang, til broen svarer
  useEffect(() => settVenter(null), [verdi]);
  const sett = async (v: unknown) => { settVenter({ v }); const k = await utfor('innstilling.sett', { id: r.id, verdi: v }); if (!k.ok) { settVenter(null); boble(`${r.navn} ble ikke lagret: ${k.feil ?? 'ukjent feil'}`); } }, naa = venter ? venter.v : verdi;
  switch (r.slag) {
    case 'bryter': return <Bryterrad navn={r.navn} under={r.under} paa={!!naa} sett={sett} />;
    case 'ett': return <EttValg navn={r.navn} mulige={r.mulige} valgt={String(naa)} sett={sett} />;
    case 'tall': return <View style={st.rad}><Tk style={{ flex: 1 }}>{r.navn}</Tk><Stepper verdi={Number(naa)} min={r.min} maks={r.maks} steg={r.steg} vis={(n) => `${n}${r.enhet ? ' ' + r.enhet : ''}`} sett={sett} /></View>;
    case 'tekst': return <Tekstfelt navn={r.navn} hint={r.hint} verdi={r.verdi} sett={sett} />;
    case 'vis': return <Rad navn={r.navn} under={r.under} verdi={r.verdi} />;
    case 'feil': return <View style={[st.rad, { paddingVertical: 10 }]}><Ikon navn="exclamationmark.triangle.fill" str={18} farge="#E08A00" /><Tk s={15} style={{ flex: 1 }}>{r.navn}</Tk></View>;
    case 'side': return <Rad navn={r.navn} under={r.under} verdi={r.verdi} ikon={r.ikon} pil trykk={() => utfor('innstilling.side', { id: r.id })} />;
    case 'knapp': return <Pressable disabled={r.henter} onPress={() => utfor('innstilling.trykk', { id: r.id }).then((k) => { if (!k.ok) boble(k.feil ?? `${r.navn} virket ikke`); })} accessibilityRole="button" style={({ pressed }) => [st.rad, pressed && { opacity: 0.5 }]}>{r.ikon ? <Ikon navn={r.ikon} str={19} farge={f.bla} /> : null}<View style={{ flex: 1, paddingVertical: 8 }}><Tk style={{ color: r.farlig ? '#D70015' : r.henter ? f.svak : f.bla }}>{r.navn}</Tk>{r.under ? <Tk s={15} svak>{r.under}</Tk> : null}</View>{r.henter ? <Tk s={15} svak>Henter</Tk> : null}</Pressable>;
    case 'enhet': return (
      <View>
        <Rad navn={r.navn} under={r.under} trykk={() => settAapen(!aapen)} hoyre={<><Tk s={15} svak>{r.verdi ? r.valg?.find((x) => x.v === r.verdi)?.navn : ''}</Tk><Ikon navn={aapen ? 'chevron.up' : 'chevron.down'} str={14} farge={f.svak} /></>} />
        {aapen ? <View style={{ paddingHorizontal: 16, paddingBottom: 14, gap: 12 }}>
          {r.valg?.length ? <Brikker>{r.valg.map((x) => <Brikke key={x.v} navn={x.v === r.verdi ? `Knyttet til ${x.navn}` : `Knytt til ${x.navn}`} ikon="link" valgt={naa === x.v} trykk={() => sett(x.v)} />)}{r.verdi ? <Brikke navn="Fjern koblingen" ikon="nosign" trykk={() => sett(null)} /> : null}</Brikker> : null}
          <View style={{ gap: 6 }}>{r.detaljer.map((d) => <View key={d.navn} style={{ flexDirection: 'row', gap: 12 }}><Tk s={15} svak style={{ width: 150 }}>{d.navn}</Tk><Tk s={15} style={{ flex: 1 }}>{d.verdi}</Tk></View>)}</View>
        </View> : null}
      </View>
    );
  }
}

function Tilgangside() {
  const k = useKilde('tilganger') as Kilde<Tilgang[]>, l = (k.data ?? []).filter((t) => t.status !== 'finnesIkke' && TILGANGER[t.id]), spor = l.filter((t) => t.status === 'spor');
  if (!l.length) return <Tk svak style={{ textAlign: 'center', padding: 30 }}>{k.status === 'henter' ? 'Henter' : 'Kommer med neste versjon av appen.'}</Tk>;
  return (
    <>
      {spor.length > 1 ? <Gruppe fot="iPaden spør om én og én."><Lenke tekst="Gi alle tilganger nå" ikon="checkmark.shield.fill" trykk={async () => { for (const t of spor) await utfor('tilgang.be', { id: t.id }); }} /></Gruppe> : null}
      <Gruppe>{l.map((t) => { const m = TILGANGER[t.id]; return <Rad key={t.id} ikon={m.ikon} farge={m.farge} navn={m.navn} under={m.til} hoyre={t.status === 'ja' ? <Ikon navn="checkmark.circle.fill" str={24} farge="#34A853" /> : t.status === 'spor' ? <Brikke navn="Gi tilgang" valgt trykk={() => { utfor('tilgang.be', { id: t.id }); }} /> : <Brikke navn="Åpne iOS" ikon="arrow.up.right" trykk={() => { utfor('tilgang.aapne', { id: t.id }); }} />} />; })}</Gruppe>
      {l.some((t) => t.status === 'nei') ? <Tk s={14} svak style={{ paddingHorizontal: 16 }}>En tilgang som er avslått, kan bare slås på igjen i iOS. Knappen går rett dit.</Tk> : null}
    </>
  );
}
