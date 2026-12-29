import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { type Flis } from '../bro';
import { Ikon } from '../felles';
import type { FlisType } from '../fliser/typer';
import { boble } from '../meny/butikk';
import { Brikke, Brikker, Bryterrad, Gruppe, Lenke, Merke, Rad, Sokefelt, Stepper, Tk, useFarger, useNav } from '../meny/deler';
import { finnType } from '../meny/katalog';
import { useLager } from '../meny/lager';
import { iMapper, mappenavn } from '../meny/mapper';
import { leggSmart, settValg, smartflisa, valgFor, variantFor } from '../meny/vegg';
import { FRA_START, type Variant, VARIANT, VARIANTER } from './variant';
import { giver } from './kort';
import { KISide } from './KISide';
import { kiValg } from './lager';
import { klokke, minutter } from './regi/regi';
import { lesOppsett, medStandard, type Naar, naarFor, regeltekst, type SmartOppsett, type SmartRegel, TIMEVALG } from './regler';
import { erMed, kanVaereMed, navnet, typen } from './Smart';

// Det som ligger bak blyanten på Smartflisa. Tegnes av meny/Endre.tsx, under utseendene. Ingenting her må åpnes for at flisa skal virke.

const tekst = (m: number) => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
export function SmartValg({ f }: { f: Flis }) {
  useLager();
  const nav = useNav(), valg = valgFor(f), o = lesOppsett(valg.smart), fest = typeof valg.festKort === 'string' ? valg.festKort : null, k = kolonner(f);
  const sett = (e: Record<string, unknown>, t: string) => boble(t, settValg(f, e));
  // De vanligste, og alt han har slått på i en av dem
  const mulige = kanVaereMed(o), vis = [...new Set([...FRA_START.aapen, ...mulige.filter((n) => k.some((x) => x.f && med(x.f, n)))])].filter((n) => mulige.includes(n));
  return (
    <>
      <Gruppe>
        <Toppen k={k} />
        {vis.map((n) => <Valgrad key={n} n={n} k={k} />)}
        <Rad key="alle" navn="Alle flisene" pil trykk={() => nav.aapne('Alle flisene', <Allefliser f={f} />)} />
      </Gruppe>
      <Gruppe>
        <Bryterrad navn="Fast størrelse" under={valg.fastStr === true ? 'Fyller alltid hele ramma' : 'Bruker bare den plassen den trenger'} paa={valg.fastStr === true} sett={(x) => sett({ fastStr: x }, x ? 'Flisa har fast størrelse' : 'Flisa bruker plassen den trenger')} />
        <Bryterrad navn="Levende tegninger" under="Tegning til det øverste, som beveger seg litt" paa={valg.motiver !== false} sett={(x) => sett({ motiver: x }, x ? 'Tegningene er på' : 'Tegningene er av')} />
        {fest ? <Rad key="fest" navn="Ett kort er festet" under="Flisa bytter ikke før du slipper det" hoyre={<Brikke navn="La den bytte" trykk={() => sett({ festKort: null }, 'Flisa bytter selv igjen')} />} /> : null}
        <Rad navn="Regler" verdi={o.regler.length ? String(o.regler.length) : 'Ingen'} pil trykk={() => nav.aapne('Regler', <Regler f={f} />)} />
        <Rad navn="Claude på veggen" verdi={kiValg().paa ? 'På' : 'Av'} pil trykk={() => nav.aapne('Claude på veggen', <KISide />)} />
      </Gruppe>
    </>
  );
}

// ---------- Låst og åpen ved siden av hverandre (Tor 29.12.2026). Samme side fra begge flisene. ----------
type Kolonne = { v: Variant | null; /** Mangler når Smartflisa ikke står på den veggen */ f?: Flis };
const kolonner = (f: Flis): Kolonne[] => { const naa = variantFor(f); return naa ? VARIANTER.map((v) => ({ v, f: v === naa ? f : smartflisa(v) })) : [{ v: null, f }]; };
const med = (f: Flis, n: string) => { const v = valgFor(f); return erMed(v, n, lesOppsett(v.smart)); };
const KOL = 76;

function Toppen({ k }: { k: Kolonne[] }) {
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', minHeight: 64, paddingLeft: 16 }}>
      <Tk fet style={{ flex: 1 }}>Smartflis viser</Tk>
      {k.map((x) => { const V = x.v && VARIANT[x.v]; return !V ? <View key="en" style={{ width: KOL }} /> : x.f ? <View key={x.v} style={{ width: KOL, alignItems: 'center', gap: 3 }}><Ikon navn={V.ikon} str={20} farge={V.farge} /><Tk s={15} fet>{V.kort}</Tk></View>
        : <Pressable key={x.v} onPress={() => { leggSmart(x.v!); }} accessibilityRole="button" accessibilityLabel={`Legg til ${V.navn}`} style={({ pressed }) => [{ width: KOL, minHeight: 60, alignItems: 'center', justifyContent: 'center', gap: 3 }, pressed && { opacity: 0.5 }]}><Ikon navn="plus.circle.fill" str={22} farge={V.farge} /><Tk s={15} fet>{V.kort}</Tk></Pressable>; })}
    </View>
  );
}
function Valgrad({ n, k }: { n: string; k: Kolonne[] }) {
  const c = useFarger(), t = typen(n), T = finnType(t), g = giver(t);
  const bytt = (x: Kolonne) => { const p = !med(x.f!, n), hvor = x.v ? ` i ${VARIANT[x.v].navn}` : ''; boble(p ? `${navnet(n)} vises${hvor}` : `${navnet(n)} er tatt ut${hvor ? ` av ${VARIANT[x.v!].navn}` : ''}`, settValg(x.f!, { med: { ...((valgFor(x.f!).med as object) ?? {}), [n]: p } })); };
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 52, paddingLeft: 16 }}>
      <Merke ikon={T?.ikon ?? g?.ikon ?? 'square.fill'} farge={T?.farge ?? g?.farge} /><Tk style={{ flex: 1 }}>{navnet(n)}</Tk>
      <View style={{ flexDirection: 'row' }}>{k.map((x) => { const paa = !!x.f && med(x.f, n); return !x.f ? <View key={x.v} style={{ width: KOL }} /> : (
        <Pressable key={x.v ?? 'en'} onPress={() => bytt(x)} accessibilityRole="checkbox" accessibilityState={{ checked: paa }} accessibilityLabel={`${navnet(n)}${x.v ? `, ${VARIANT[x.v].kort.toLowerCase()}` : ''}`} style={({ pressed }) => [{ width: KOL, height: 52, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Ikon navn={paa ? 'checkmark.circle.fill' : 'circle'} str={26} farge={paa ? '#34A853' : c.svak} /></Pressable>); })}</View>
    </View>
  );
}

/** Alle flisene, i mapper etter appen de kommer fra */
function Allefliser({ f }: { f: Flis }) {
  useLager();
  const [sok, settSok] = useState(''), k = kolonner(f), s = sok.trim().toLowerCase();
  const alle = kanVaereMed(lesOppsett(valgFor(f).smart)).map((n) => { const t = typen(n), g = giver(t); return { ...(finnType(t) ?? { kategori: 'Hjemme', kilder: g?.kilder ?? [], under: '' } as unknown as FlisType), type: t, n, navn: navnet(n) }; }).sort((a, b) => a.navn.localeCompare(b.navn, 'nb'));
  const mapper = iMapper(alle).map(({ m, l }) => ({ m, l: l.filter((t) => !s || `${t.navn} ${t.under} ${mappenavn(m.id)}`.toLowerCase().includes(s)) })).filter((x) => x.l.length);
  return (
    <>
      <Sokefelt verdi={sok} sett={settSok} hint="Søk i flisene" />
      <Gruppe><Toppen k={k} /></Gruppe>
      {mapper.map(({ m, l }) => <Gruppe key={m.id} navn={mappenavn(m.id)}>{l.map((t) => <Valgrad key={t.n} n={t.n} k={k} />)}</Gruppe>)}
      {mapper.length ? null : <View style={{ alignItems: 'center', padding: 24 }}><Tk svak>Ingen fliser passer</Tk></View>}
    </>
  );
}

/** Reglene, som i appen: den øverste teller mest */
function Regler({ f }: { f: Flis }) {
  useLager();
  const c = useFarger(), o = lesOppsett(valgFor(f).smart), [aapen, settAapen] = useState<string | null>(null), [ny, settNy] = useState(false);
  const sett = (n: SmartOppsett, t: string) => boble(t, settValg(f, { smart: n }));
  const endre = (r: SmartRegel) => sett({ ...o, regler: o.regler.map((x) => (x.id === r.id ? medStandard(r) : x)) }, 'Regelen er endret');
  const typer = kanVaereMed(o).filter((t) => !t.includes('#') && !o.regler.some((r) => r.flis === t)).sort((a, b) => navnet(a).localeCompare(navnet(b), 'nb'));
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
