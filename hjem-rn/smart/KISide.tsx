import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { Ikon } from '../felles';
import { type Kilde, useKilde, utfor } from '../fliser/data';
import { boble } from '../meny/butikk';
import { Bryterrad, Gruppe, Lenke, Rad, Stepper, Tk, useFarger } from '../meny/deler';
import { dagord, kl } from '../meny/tid';
import { prov } from '../meny/vegg';
import { brytere, glemAlt, laert, regien, settKiValg, useKiValg } from './lager';
import { dagstak, HAIKU, kostnad, minutter, perMaaned, type Pris, SENDES, SENDES_ALDRI, TAK, type Tokens } from './regi/regi';

// Innstillinger → «Claude på veggen»: på og av, modell, tider, pris og hva som sendes. Alt ligger i databasen og gjelder alle veggene.

/** Kilden «ki.status» (databasefunksjonen hjem_ki_status) */
export type KiStatus = {
  modeller: { id: string; navn: string; under: string; inn: number; ut: number; dato?: string }[];
  tokens: Record<'regi' | 'flis', Tokens & { n: number }>; brukt: Record<'regi' | 'flis', number>; tak: Record<'regi' | 'flis', number>;
  siste?: { tid: number; ok: boolean; onsket: string; brukt?: string; feil?: string } | null;
};
const penger = (d: number) => (d < 0.005 ? 'under én cent' : d < 1 ? `${Math.max(1, Math.round(d * 100))} cent` : `${d.toFixed(d < 10 ? 2 : 0).replace('.', ',')} dollar`);
const tekst = (min: number) => `${String(Math.floor(min / 60)).padStart(2, '0')}:${String(min % 60).padStart(2, '0')}`;

function Modeller({ s, valgt, sett, pris, navn, fot }: { navn: string; fot: string; s: KiStatus; valgt: string; sett: (id: string, navn: string) => void; pris: (p: Pris) => string }) {
  const f = useFarger();
  return <Gruppe navn={navn} fot={fot}>{s.modeller.map((m) => <Rad key={m.id} navn={m.navn} under={m.under} verdi={pris(m)} trykk={() => sett(m.id, m.navn)} hoyre={<View style={{ width: 28, alignItems: 'flex-end' }}>{m.id === valgt ? <Ikon navn="checkmark" str={18} farge={f.bla} /> : null}</View>} />)}</Gruppe>;
}

export function KISide() {
  const v = useKiValg(), k = useKilde('ki.status') as Kilde<KiStatus>, s = k.data, [tenker, settTenker] = useState(false), naa = Date.now();
  const sett = (e: object, t: string) => { const for_ = Object.fromEntries(Object.keys(e).map((n) => [n, v[n as keyof typeof v]])); settKiValg(e); boble(t, () => settKiValg(for_)); };
  // Er modellen han valgte tatt ut av lista, brukes Haiku. Da er det den som vises som valgt.
  const finnes = (id: string) => (!s || s.modeller.some((m) => m.id === id) ? id : HAIKU), modell = finnes(v.modell), flis = finnes(v.flisModell), plan = regien(naa);
  const tenk = async () => { settTenker(true); const r = await utfor('ki.tenk'); settTenker(false); boble(r.ok ? 'Claude har tenkt på nytt' : r.feil ?? 'Claude svarte ikke. Reglene gjelder som før'); };
  const feil = s?.siste && !s.siste.ok ? 'Sist gikk det ikke. Reglene velger så lenge.' : s?.siste?.brukt && s.siste.brukt !== s.siste.onsket ? `${s.modeller.find((m) => m.id === s.siste!.onsket)?.navn ?? 'Modellen'} svarte ikke sist, så Haiku tok over.` : null;
  const flytt = (i: number, min: number) => { const t = tekst(((min % 1440) + 1440) % 1440); if (!v.tider.includes(t)) settKiValg({ tider: v.tider.map((x, n) => (n === i ? t : x)) }); };
  const ny = () => { const ledig = ['12:00', '09:00', '17:00', '21:30', '07:30', '14:00', '18:00', '23:00'].find((t) => !v.tider.includes(t)); if (ledig) sett({ tider: [...v.tider, ledig] }, `Lagt til ${ledig}`); };
  return (
    <>
      <Gruppe fot="Uten Claude velger faste regler. De virker alltid, også uten nett.">
        <Bryterrad navn="La Claude velge rekkefølgen" under="I Smartflisa" paa={v.paa} sett={(x) => sett({ paa: x }, x ? 'Claude velger fra neste klokkeslett' : 'Reglene velger')} ikon="sparkles" farge="#5E3AA8" />
        {v.paa ? <Rad key="st" navn={plan ? `Sist ${dagord(plan.tid)} ${kl(plan.tid)}` : 'Ikke tenkt ennå'} under={feil ?? undefined} dempet /> : null}
        {v.paa ? <Lenke key="tenk" tekst={tenker ? 'Claude tenker' : 'Tenk på nytt nå'} ikon="arrow.clockwise" trykk={() => { if (!tenker) tenk(); }} /> : null}
      </Gruppe>
      {v.paa ? (
        <Gruppe key="t" navn="Når" fot={`Én gang per klokkeslett, også med flere vegger. Høyst ${s?.tak.regi ?? dagstak(v)} ganger i døgnet uansett hva som skjer${s ? `, ${s.brukt.regi} brukt det siste døgnet` : ''}.`}>
          {v.tider.map((t, i) => <View key={i} style={{ flexDirection: 'row', alignItems: 'center', minHeight: 52, paddingHorizontal: 16, gap: 12 }}><Tk style={{ flex: 1 }}>{minutter(t) < 600 ? 'Morgen' : minutter(t) < 1020 ? 'Dag' : 'Kveld'}</Tk><Stepper verdi={minutter(t)} min={-15} maks={1440} steg={15} vis={(m) => tekst((m + 1440) % 1440)} sett={(m) => flytt(i, m)} />
            <Knappminus navn={`Fjern ${t}`} trykk={() => sett({ tider: v.tider.filter((x) => x !== t) }, `${t} er tatt bort`)} /></View>)}
          {v.tider.length < TAK.tider ? <Lenke key="ny" tekst="Legg til klokkeslett" ikon="plus" trykk={ny} /> : null}
        </Gruppe>
      ) : null}
      {!s ? <Gruppe><Rad navn={k.status === 'henter' ? 'Henter modellene' : 'Modeller og priser vises når veggen har nett'} dempet /></Gruppe> : (
        <>
          {v.paa ? <Modeller navn="Modell" fot={`Anslått pris i måneden med ${v.tider.length === 1 ? 'ett klokkeslett' : `${v.tider.length} klokkeslett`}, ${s.tokens.regi.n >= 3 ? 'regnet av det den har brukt' : 'før den er målt'}. Prisene er fra ${dato(s)}.`} s={s} valgt={modell} sett={(id, n) => sett({ modell: id }, `${n} velger fra neste gang`)} pris={(p) => penger(perMaaned(v, s.tokens.regi, p))} /> : null}
          <Modeller navn="Lag din egen flis" fot={`Pris for hver gang du ber om forslag. Høyst ${s.tak.flis} ganger i døgnet, ${s.brukt.flis} brukt det siste døgnet.`} s={s} valgt={flis} sett={(id, n) => sett({ flisModell: id }, `${n} lager forslagene`)} pris={(p) => penger(kostnad(s.tokens.flis, p))} />
        </>
      )}
      {brytere().vegg && v.paa ? (
        <Gruppe navn="Hele veggen" fot="Et forslag du kan prøve eller la være. Veggen bytter aldri oppsett selv.">
          <Bryterrad navn="Foreslå oppsett for veggen" paa={v.forslagVegg} sett={(x) => sett({ forslagVegg: x }, x ? 'Claude foreslår et oppsett neste gang' : 'Ingen forslag til veggen')} />
          {v.forslagVegg && plan?.plan.vegg ? <Rad key="f" navn={plan.plan.vegg.navn} under={plan.plan.vegg.grunn} /> : null}
          {v.forslagVegg && plan?.plan.vegg ? <Lenke key="p" tekst="Prøv oppsettet" ikon="square.grid.2x2" trykk={() => { const w = plan.plan.vegg!; prov({ navn: w.navn, ikon: 'sparkles', fliser: w.fliser.map((x) => ({ ...x, id: x.type })) }); }} /> : null}
        </Gruppe>
      ) : null}
      <Gruppe navn="Det den har lært" fot="Kort du trykker på, kommer oftere. Det brukes også når reglene velger.">
        {Object.keys(laert()).length ? <Lenke tekst="Glem hva jeg liker" ikon="arrow.counterclockwise" trykk={glemAlt} /> : <Rad navn="Den har ikke lært noe ennå" dempet />}
      </Gruppe>
      <Gruppe navn="Dette sendes til Claude">{SENDES.map((x) => <Rad key={x.felt} navn={x.felt} under={x.hva} />)}</Gruppe>
      <Gruppe navn="Dette sendes aldri">{SENDES_ALDRI.map((x) => <Rad key={x} navn={x} hoyre={<Ikon navn="hand.raised.fill" str={16} farge="#8A8A90" />} />)}</Gruppe>
    </>
  );
}
const dato = (s: KiStatus) => { const d = s.modeller.map((m) => m.dato).filter(Boolean).sort()[0]; return d ? new Date(`${d}T12:00`).toLocaleDateString('nb-NO', { day: 'numeric', month: 'long', year: 'numeric' }) : 'databasen'; };
function Knappminus({ navn, trykk }: { navn: string; trykk: () => void }) {
  const f = useFarger();
  return <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={navn} style={({ pressed }) => [{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Ikon navn="minus.circle" str={22} farge={f.svak} /></Pressable>;
}
