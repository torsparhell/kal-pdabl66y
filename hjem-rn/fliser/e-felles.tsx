import type { ReactNode } from 'react';
import { View } from 'react-native';
import { type Kilde, useKilde, useKildeFinnes, utfor } from './data';
import { bryter, Chibi, type Gjor, Hjerte, Kn, Rad, Ramme, Rolig, Skalle, TEMA, Tx, useGjor, useSkjerm, valgt } from './elisabeth-felles';
import type { FlisProps, FlisType, Valg } from './typer';

// Elisabeths egne fliser. Innholdet er hennes, og ingen andre skal se det:
// - Egen innlogging for henne. Veggen er logget inn som Tor, og hans innlogging kan ikke lese noe av dette.
// - Vises bare når hun er profil, veggen er åpen og Besøk er av. Er noe av det ukjent, er flisa lukket.
// - Vil hun dele en flis, velger hun det selv på flisa. Valget lagres hos henne, ikke i oppsettet til veggen.

/** Slik skal flisene behandles av veggen og «Legg til». Står utenfor FlisType til avtalen har feltene. */
export type PrivatFlis = FlisType & { naarLaast: 'skjul'; bareProfil: 'Elisabeth' };

export const TEMAVALG: Valg = {
  id: 'tema', navn: 'Tema', slag: 'ett', standard: 'app',
  mulige: [{ v: 'app', navn: 'Som i appene' }, { v: 'CREEPY_CUTE', navn: 'Creepy-cute' }, { v: 'SOT_GOTH', navn: 'Søt goth' }, { v: 'STJERNE', navn: 'Stjernehimmel' }, { v: 'HALLOWEEN', navn: 'Halloween' }, { v: 'LILLA', navn: 'Mørk lilla' }, { v: 'MORK_LIME', navn: 'Mørk lime' }, { v: 'KAWAII', navn: 'Kawaii' }, { v: 'LYST', navn: 'Lyst' }, { v: 'GROENN', navn: 'Grønn' }],
};
export const PYNT: Valg = { id: 'pynt', navn: 'Pynt', slag: 'bryter', standard: true };

type Inni<D> = (d: D, o: { g: Gjor; /** Falsk når flisa er delt og en annen er her: da kan den bare ses */ kan: boolean; pynt: boolean }) => ReactNode;
type Oppsett<D> = { p: FlisProps; app: string; tittel: string; hva: string; children: Inni<D> };

export function Privat<D>(x: Oppsett<D>) {
  const { kjent, profil, naer, besok } = useSkjerm();
  if (!kjent || besok) return <Dekke p={x.p} />;
  if (profil !== 'Elisabeth') return <Delt {...x} />;
  return naer ? <Egen {...x} /> : <Dekke p={x.p} laast />;
}

/** Det alle andre ser: en tegning, ingenting om hva flisa er */
function Dekke({ p, laast }: { p: FlisProps; laast?: boolean }) {
  return (
    <Ramme p={{ ...p, visTittel: false, valg: {} }} stil={TEMA.CREEPY_CUTE} tittel="">
      <View style={{ flex: 1, flexDirection: p.h === 1 && !p.stor ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: 14 }}>
        <Chibi str={p.h === 1 && !p.stor ? 104 : p.stor ? 220 : 150} /><View style={{ alignItems: 'center', gap: 10 }}><Tx str={p.stor ? 26 : 18} vekt="700">Elisabeth sin flis</Tx>{laast ? <Kn ikon="lock.open.fill" tekst="Lås opp" trykk={() => { utfor('elisabeth.laasOpp'); }} /> : null}</View>
      </View>
    </Ramme>
  );
}

function Delt<D>(x: Oppsett<D>) {
  // Broen fyller denne bare når hun har slått på deling for akkurat denne flisa
  const k = useKilde('elisabeth.delt.' + x.p.id) as Kilde<D>;
  return k.status === 'klar' && k.data ? <Klar x={x} k={k} kan={false} /> : <Dekke p={x.p} />;
}
function Egen<D>(x: Oppsett<D>) {
  const k = useKilde('elisabeth.' + x.app) as Kilde<D>;
  return k.status === 'laast' ? <Dekke p={x.p} laast /> : <Klar x={x} k={k} kan />;
}

function Klar<D>({ x, k, kan }: { x: Oppsett<D>; k: Kilde<D>; kan: boolean }) {
  const { p } = x, g = useGjor(), app = (useKilde('elisabeth.tema') as Kilde<{ tema: string; pynt?: boolean }>).data, v = valgt(p, 'tema', 'app');
  const stil = TEMA[v] ?? TEMA[app?.tema ?? ''] ?? TEMA.CREEPY_CUTE, pynt = bryter(p, 'pynt', app?.pynt ?? true), lav = p.h === 1 && !p.stor, str = lav ? 84 : p.stor ? 190 : 130;
  const mus = stil.skog ? <Chibi str={str} /> : <Skalle str={str} ben={stil.tekst} hull={stil.bak} sloyfe={stil.aksent} />;
  // Før koblingen kan fylle flisa, hjelper det ikke å logge inn. Da sier flisa det rolig, uten knapp.
  const finnes = useKildeFinnes('elisabeth.' + x.app);
  const igjen = () => { utfor('elisabeth.hent', { kilde: x.app }); };
  return (
    <Ramme p={p} stil={pynt ? stil : { ...stil, skog: false }} tittel={x.tittel} ikon={<Hjerte str={15} farge={stil.aksent} />} pynt={pynt} g={g}>
      {k.data ? x.children(k.data, { g, kan, pynt })
        : k.status === 'henter' ? <Rolig p={p} bilde={mus} hode="Henter" />
        : k.status === 'feil' ? <Rolig p={p} bilde={mus} hode="Fikk ikke hentet"><Kn ikon="arrow.clockwise" tekst="Prøv igjen" trykk={igjen} /></Rolig>
        : !finnes ? <Rolig p={p} bilde={mus} hode={x.hva} under="Kommer når appen din er koblet til." />
        : <Rolig p={p} bilde={mus} hode={x.hva}><Kn sterk ikon="person.fill" tekst="Elisabeth logger inn" trykk={() => { utfor('elisabeth.loggInn'); }} /></Rolig>}
      {k.data && p.stor && kan ? <Rad>{k.status === 'feil' ? <><Tx str={16} svak>Viser det som var hentet sist.</Tx><Kn ikon="arrow.clockwise" tekst="Prøv igjen" trykk={igjen} /></> : null}<View style={{ flex: 1 }} /><Deling p={p} app={x.app} g={g} /></Rad> : null}
    </Ramme>
  );
}

/** «Vis også når Tor er her», av til hun selv slår det på. Lagres på hennes egen konto. */
function Deling({ p, app, g }: { p: FlisProps; app: string; g: Gjor }) {
  const k = useKilde('elisabeth.deling') as Kilde<Record<string, boolean>>;
  // Vann og dagen er satt sammen av de andre appene og har ikke noe eget å dele
  if (!k.data || app === 'vann' || app === 'dagen') return null;
  const paa = !!k.data[p.id], sett = (v: boolean) => g.kjor(v ? 'Flisa vises også når Tor er her' : 'Flisa vises bare for deg', 'elisabeth.del', { flis: p.id, kilde: app, paa: v }, () => { g.kjor('', 'elisabeth.del', { flis: p.id, kilde: app, paa: !v }); });
  return <Kn ikon={paa ? 'person.2.fill' : 'lock.fill'} tekst={paa ? 'Vises også når Tor er her' : 'Vis også når Tor er her'} paa={paa} trykk={() => sett(!paa)} />;
}
