import { type ReactNode, useEffect, useMemo, useState } from 'react';
import { View } from 'react-native';
import { useKilde } from '../fliser/data';
import type { FlisProps, FlisType } from '../fliser/typer';
import { Ikon } from '../felles';
import { Knp, Ramme, Tx, useToner } from './deler';
import { EKSEMPLER, LagFlis } from './lag';
import { type Beskrivelse, FARGENAVN, lesBeskrivelse, SYMBOLER } from './skjema/skjema';
import { skjermet, Tegner } from './tegner';

// Flisa «Lag din egen». Beskrivelsen ligger i valg.beskrivelse, og det flisa husker i valg.logg, valg.for og valg.kryss (SKJEMA.md).

function Egen(p: FlisProps) {
  const skjerm = useKilde('skjerm').data, livlig = p.valg.utseende !== 'tradisjonell';
  const raa = p.valg.beskrivelse, lest = useMemo(() => (raa ? lesBeskrivelse(raa) : null), [raa]);
  const [endrer, settEndrer] = useState(false), [forrige, settForrige] = useState<{ b: Beskrivelse | null } | null>(null);
  useEffect(() => { if (!p.stor) { settEndrer(false); settForrige(null); } }, [p.stor]);
  useEffect(() => { if (!forrige) return; const u = setTimeout(() => settForrige(null), 6000); return () => clearTimeout(u); }, [forrige]);
  const eget = typeof p.valg.navn === 'string' ? p.valg.navn.trim() : '';
  const bs = lest?.ok ? (eget ? { ...lest.b, navn: eget } : lest.b) : undefined, feil = !!lest && !lest.ok;
  const lagre = (b: Beskrivelse) => { settForrige({ b: bs ?? null }); p.settValg({ beskrivelse: b, utkast: '', ...(eget ? { navn: '' } : {}) }); };
  const angre = forrige ? <Knp tekst="Angre" ikon="arrow.uturn.backward" trykk={() => { p.settValg({ beskrivelse: forrige.b }); settForrige(null); }} /> : null;
  const lag = (tittel: string, hoyre: ReactNode) => (
    <Ramme farge={bs ? FARGENAVN[bs.farge] : FARGENAVN.grå} livlig={livlig} ikon={bs ? SYMBOLER[bs.symbol] : 'wand.and.stars'} tittel={tittel} hoyre={hoyre}>
      <LagFlis naa={bs} minne={bs ? { logg: p.valg.logg, for: p.valg.for, kryss: p.valg.kryss } : undefined} bredde={p.bredde - 32} hoyde={p.hoyde - 32 - 50} livlig={livlig} utkast={typeof p.valg.utkast === 'string' ? p.valg.utkast : ''} settUtkast={(utkast) => p.settValg({ utkast })} ferdig={lagre} />
    </Ramme>
  );
  if (!bs) return p.stor ? lag(feil ? 'Flisa kunne ikke leses. Lag den på nytt' : 'Lag din egen flis', <View />) : <Ramme farge={FARGENAVN.lilla} livlig={livlig}><Tom feil={feil} lav={p.hoyde < 220} hoy={p.hoyde > 300 || p.bredde > 600} /></Ramme>;
  const skjul = skjermet(bs, p.valg.naarLaast, skjerm);
  if (skjul) return <Ramme farge={FARGENAVN[bs.farge]} livlig={livlig}><Skjult bs={bs} skjul={skjul} besok={!!skjerm?.besok} str={Math.min(90, p.hoyde * 0.3)} /></Ramme>;
  if (p.stor && endrer) return lag(`Endre ${bs.navn}`, <>{angre}<Knp tekst="Ferdig" sterk trykk={() => settEndrer(false)} /></>);
  return <Tegner bs={bs} bredde={p.bredde} hoyde={p.hoyde} stor={p.stor} livlig={livlig} valg={p.valg} settValg={p.settValg} visTittel={p.visTittel} av={skjerm?.profil}
    hoyre={p.stor ? <>{angre}<Knp tekst="Endre" ikon="pencil" trykk={() => settEndrer(true)} /></> : undefined} />;
}

function Tom({ feil, lav, hoy }: { feil: boolean; lav: boolean; hoy: boolean }) {
  const t = useToner();
  return (
    <View style={{ flex: 1, flexDirection: lav ? 'row' : 'column', alignItems: lav ? 'center' : 'flex-start', justifyContent: 'center', gap: 14 }}>
      <Ikon navn={feil ? 'exclamationmark.bubble.fill' : 'wand.and.stars'} str={lav ? 52 : 76} farge={t.sterk} />
      <View style={{ flexShrink: 1, gap: 4 }}>
        <Tx style={{ fontSize: 24, fontWeight: '800' }}>{feil ? 'Flisa kunne ikke leses' : 'Lag din egen flis'}</Tx>
        <Tx svak style={{ fontSize: 17 }}>{feil ? 'Trykk for å lage den på nytt' : 'Trykk og si hva du vil ha'}</Tx>
      </View>
      {hoy && !feil ? <View style={{ gap: 8, flexShrink: 1, marginLeft: lav ? 24 : 0 }}>{EKSEMPLER.map((e) => <Tx key={e} style={{ fontSize: 17, lineHeight: 22, fontWeight: '600' }}>{`«${e}»`}</Tx>)}</View> : null}
    </View>
  );
}

/** Låst: hengelås. Besøk: bare symbolet, så gjestene ikke ser at noe er skjult. */
function Skjult({ bs, skjul, besok, str }: { bs: Beskrivelse; skjul: 'skjul' | 'litt'; besok: boolean; str: number }) {
  const t = useToner();
  return (
    <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 10 }}>
      <Ikon navn={skjul === 'skjul' && !besok ? 'lock.fill' : SYMBOLER[bs.symbol]} str={str} farge={t.sterk} />
      {skjul === 'litt' ? <Tx style={{ fontSize: 24, fontWeight: '700', textAlign: 'center' }}>{bs.navn}</Tx> : besok ? null : <Tx svak style={{ fontSize: 17 }}>Vises når veggen er åpen</Tx>}
    </View>
  );
}

export const egen: FlisType = {
  type: 'egen', navn: 'Lag din egen', ikon: 'wand.and.stars', farge: FARGENAVN.lilla, under: 'Si hva du vil ha, eller ta en ferdig', kategori: 'Moro', b: 1, h: 1, populær: 5, kilder: [],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', mulige: [{ v: 'livlig', navn: 'Livlig' }, { v: 'tradisjonell', navn: 'Tradisjonell' }], standard: 'livlig' }],
  Flis: (p) => <Egen {...p} />,
};
