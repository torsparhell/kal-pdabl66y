import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { type Flis } from '../bro';
import { Ikon } from '../felles';
import { boble } from '../meny/butikk';
import { Brikke, Brikker, Gruppe, Lenke, Rad, Stepper, useFarger, useNav } from '../meny/deler';
import { finnType } from '../meny/katalog';
import { useLager } from '../meny/lager';
import { settValg, valgFor } from '../meny/vegg';
import { giver } from './kort';
import { KISide } from './KISide';
import { kiValg, minnet } from './lager';
import { klokke, minutter } from './regi/regi';
import { lesOppsett, medStandard, type Naar, naarFor, regeltekst, type SmartOppsett, type SmartRegel, TIMEVALG } from './regler';
import { erMed, kanVaereMed } from './Smart';

// Det som ligger bak blyanten på Smartflisa. Tegnes av meny/Endre.tsx, under utseendene. Ingenting her må åpnes for at flisa skal virke.

const navnet = (t: string) => giver(t)?.navn ?? finnType(t)?.navn ?? t;
const tekst = (m: number) => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
export function SmartValg({ f }: { f: Flis }) {
  useLager();
  const nav = useNav(), valg = valgFor(f), o = lesOppsett(valg.smart), typer = kanVaereMed(o).sort((a, b) => navnet(a).localeCompare(navnet(b), 'nb')), fest = typeof valg.festKort === 'string' ? valg.festKort : null;
  const sett = (e: Record<string, unknown>, t: string) => boble(t, settValg(f, e));
  return (
    <>
      <Gruppe navn="Viser det beste fra" luft><Brikker>{typer.map((t) => <Brikke key={t} navn={navnet(t)} valgt={erMed(valg, t)} trykk={() => { const p = !erMed(valg, t); sett({ med: { ...((valg.med as object) ?? {}), [t]: p } }, p ? `${navnet(t)} er med` : `${navnet(t)} er ikke med`); }} />)}</Brikker></Gruppe>
      <Gruppe>
        {fest ? <Rad key="fest" navn="Ett kort er festet" under="Flisa bytter ikke før du slipper det" hoyre={<Brikke navn="La den bytte" trykk={() => sett({ festKort: null }, 'Flisa bytter selv igjen')} />} /> : null}
        <Rad navn="Regler" verdi={o.regler.length ? String(o.regler.length) : 'Ingen'} pil trykk={() => nav.aapne('Regler', <Regler f={f} />)} />
        <Rad navn="Claude på veggen" verdi={kiValg().paa ? 'På' : 'Av'} pil trykk={() => nav.aapne('Claude på veggen', <KISide />)} />
      </Gruppe>
    </>
  );
}

/** Reglene, som i appen: den øverste teller mest */
function Regler({ f }: { f: Flis }) {
  useLager();
  const c = useFarger(), o = lesOppsett(valgFor(f).smart), [aapen, settAapen] = useState<string | null>(null), [ny, settNy] = useState(false);
  const sett = (n: SmartOppsett, t: string) => boble(t, settValg(f, { smart: n }));
  const endre = (r: SmartRegel) => sett({ ...o, regler: o.regler.map((x) => (x.id === r.id ? medStandard(r) : x)) }, 'Regelen er endret');
  const typer = kanVaereMed(o).filter((t) => !o.regler.some((r) => r.flis === t));
  const knapp = (ikon: string, navn: string, trykk: () => void) => <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={navn} style={({ pressed }) => [{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Ikon navn={ikon} str={20} farge={c.svak} /></Pressable>;
  const NAVN: Record<Naar, string> = { vakt: 'Før vakt', spiller: 'Når noe spilles', liste: 'Når det står noe der', tid: 'Fast tid', alltid: 'Alltid' };
  return (
    <>
      <Gruppe fot="Den øverste teller mest når flere passer.">
        {o.regler.map((r, i) => (
          <View key={r.id}>
            <Rad navn={navnet(r.flis)} under={regeltekst(r)} trykk={() => settAapen(aapen === r.id ? null : r.id)} hoyre={<View style={{ flexDirection: 'row' }}>{i ? knapp('arrow.up', `Flytt ${navnet(r.flis)} opp`, () => { const l = [...o.regler]; [l[i - 1], l[i]] = [l[i], l[i - 1]]; sett({ ...o, regler: l }, `${navnet(r.flis)} er flyttet opp`); }) : null}{knapp('minus.circle', `Fjern ${navnet(r.flis)}`, () => sett({ ...o, regler: o.regler.filter((x) => x.id !== r.id) }, `${navnet(r.flis)} er tatt bort`))}</View>} />
            {aapen === r.id ? (
              <View style={{ paddingHorizontal: 16, paddingBottom: 14, gap: 12 }}>
                <Brikker>{naarFor(r.flis).map((n) => <Brikke key={n} navn={NAVN[n]} valgt={r.naar === n} trykk={() => endre({ ...r, naar: n })} />)}</Brikker>
                {r.naar === 'vakt' ? <Brikker>{TIMEVALG.map((t) => <Brikke key={t} navn={`${t} timer før`} valgt={r.timer === t} trykk={() => endre({ ...r, timer: t })} />)}</Brikker> : null}
                {r.naar === 'tid' ? (['fra', 'til'] as const).map((k) => <View key={k} style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' }}><Rad navn={k === 'fra' ? 'Fra' : 'Til'} /><Stepper verdi={minutter(klokke(r[k]) ?? '06:00')} min={-15} maks={1440} steg={15} vis={(m) => tekst((m + 1440) % 1440)} sett={(m) => settValg(f, { smart: { ...o, regler: o.regler.map((x) => (x.id === r.id ? { ...x, [k]: tekst(((m % 1440) + 1440) % 1440) } : x)) } })} /></View>) : null}
              </View>
            ) : null}
          </View>
        ))}
        <Lenke key="ny" tekst="Legg til regel" ikon={ny ? 'chevron.up' : 'plus'} trykk={() => settNy(!ny)} />
      </Gruppe>
      {ny ? <Gruppe luft><Brikker>{typer.map((t) => <Brikke key={t} navn={navnet(t)} trykk={() => { settNy(false); sett({ ...o, regler: [...o.regler, medStandard({ id: `${t}${Date.now().toString(36)}`, flis: t, naar: naarFor(t)[0] })] }, `${navnet(t)} er lagt til`); }} />)}</Brikker></Gruppe> : null}
      <Gruppe navn="Når ingenting annet passer" luft><Brikker>{[...new Set(['bilder', 'klokke', o.ellers])].filter((t) => finnType(t)).map((t) => <Brikke key={t} navn={navnet(t)} valgt={o.ellers === t} trykk={() => sett({ ...o, ellers: t }, `${navnet(t)} vises når ingenting annet passer`)} />)}</Brikker></Gruppe>
    </>
  );
}
