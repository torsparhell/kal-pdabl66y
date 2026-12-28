import { useEffect, useState } from 'react';
import { ScrollView, Switch, View } from 'react-native';
import { start, useTilstand } from '../bro';
import type { FlisType } from '../fliser/typer';
import { Bryterrad, Gruppe, Rad, Sokefelt, tikk, Tk, useNav } from '../meny/deler';
import { useLager } from '../meny/lager';
import { type App, APPER, appFor, appPaa, flisPaa, settApp, settFlis, kanStyre, oppdaterTilgang, styrbare, tilgang } from './tilgang';
import { useRaa } from './raa';
import { PLASS, Skall } from './skall';

// «Elisabeths fliser» i Innstillinger, bare på telefonen til Tor. Bryteren til en app gjelder også fliser som kommer senere.

const Bryter = ({ navn, paa, sett }: { navn: string; paa: boolean; sett: (v: boolean) => void }) => <Switch value={paa} onValueChange={(v) => { tikk(); sett(v); }} accessibilityLabel={navn} trackColor={{ true: '#34A853' }} {...({ thumbColor: undefined, activeThumbColor: '#fff' } as object)} />;
const Flisrad = ({ t, app }: { t: FlisType; app?: string }) => <Bryterrad navn={t.navn} under={app ?? t.under} ikon={t.ikon} farge={t.farge} paa={flisPaa(t)} sett={(v) => settFlis(t, v)} />;

/** I arket på den indre skjermen */
export function Tilgangsside() { const nav = useNav(); return <Oversikt aapne={(a) => nav.aapne(a.navn, <Appside a={a} />)} />; }
/** Som egen side på telefonen (siden «tilgang») */
export function TilgangTelefon({ lukk }: { lukk: () => void }) {
  useEffect(() => start(), []);
  const klar = useTilstand().klar, [a, sett] = useState<App | null>(null);
  if (!klar || !kanStyre()) return null;
  const rull = (el: React.ReactNode) => <ScrollView contentContainerStyle={{ padding: PLASS, paddingTop: 4, paddingBottom: 90, gap: 18 }} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag">{el}</ScrollView>;
  // Oversikten blir liggende under, så den står der han slapp den
  return <View style={{ flex: 1 }}><Skall tittel="Elisabeths fliser" under="Det hun kan bygge veggen sin med" tilbake={lukk}>{rull(<Oversikt aapne={sett} />)}</Skall>{a ? <View style={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0 }}><Skall tittel={a.navn} tilbake={() => sett(null)}>{rull(<Appside a={a} />)}</Skall></View> : null}</View>;
}
function Oversikt({ aapne }: { aapne: (a: App) => void }) {
  useLager(); useRaa();
  useEffect(() => { oppdaterTilgang(); }, []);
  const [sok, settSok] = useState(''), s = sok.trim().toLowerCase(), alle = styrbare(), v = tilgang();
  const apper = APPER.map((a) => ({ a, l: alle.filter((t) => appFor(t) === a.id) })).filter((x) => x.l.length);
  const unntak = (a: App, l: FlisType[]) => {
    const p = appPaa(a.id, v), u = l.filter((t) => flisPaa(t, v) !== p);
    return u.length ? `${p ? 'Uten' : 'Bare'} ${u.length > 2 ? `${u.length} av ${l.length} fliser` : u.map((t) => t.navn).join(' og ')}` : undefined;
  };
  const rad = ({ a, l }: { a: App; l: FlisType[] }) => <Rad key={a.id} ikon={a.ikon} farge={a.farge} navn={a.navn} under={unntak(a, l)} pil trykk={() => aapne(a)} hoyre={<Bryter navn={a.navn} paa={appPaa(a.id, v)} sett={(x) => settApp(a, x)} />} />;
  const treff = s ? alle.filter((t) => `${t.navn} ${t.under}`.toLowerCase().includes(s) || APPER.find((a) => a.id === appFor(t))!.navn.toLowerCase().includes(s)) : [];
  return (
    <>
      <Sokefelt verdi={sok} sett={settSok} hint="Søk i fliser og apper" />
      {s ? treff.length ? <Gruppe>{treff.map((t) => <Flisrad key={t.type} t={t} app={APPER.find((a) => a.id === appFor(t))!.navn} />)}</Gruppe> : <View style={{ alignItems: 'center', padding: 24 }}><Tk svak>Ingen fliser passer</Tk></View>
        : <><Gruppe fot="Gjelder profilen hennes på alle skjermene.">{apper.filter((x) => !x.a.av).map(rad)}</Gruppe><Gruppe navn="Dine egne ting" fot="Er noe på, ser hun det som står der. Nye fliser følger appen.">{apper.filter((x) => x.a.av).map(rad)}</Gruppe></>}
    </>
  );
}
function Appside({ a }: { a: App }) {
  useLager(); useRaa();
  return <><Gruppe><Bryterrad navn={`Hele ${a.navn}`} under="Også fliser som kommer senere" paa={appPaa(a.id)} sett={(x) => settApp(a, x)} /></Gruppe><Gruppe>{styrbare().filter((t) => appFor(t) === a.id).map((t) => <Flisrad key={t.type} t={t} />)}</Gruppe></>;
}
