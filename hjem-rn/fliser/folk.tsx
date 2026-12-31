import { GlidUt, useSenere } from '../kryss';
import { useState } from 'react';
import { Share, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { Boks, bytt, dato, Felt, form, Ikon, isoDag, Kn, Knapper, Kolonne, Kolonner, Kort, MND, naar, nyId, Plakat, pluss, Rad, Rader, Ramme, stokk, Stor, Tx, useGjor, useLager, uten, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Folk vi savner: en god dag og et ferdig utkast. Aldri «på etterskudd», aldri telling. Ingenting sendes: Del-arket åpnes, og han sender selv.
type Person = { id: string; navn: string; hva: string; sist?: string; ting: string[] };
const HVA: [string, string, string][] = [['tur', 'figure.hiking', 'en tur'], ['kaffe', 'cup.and.saucer.fill', 'en kaffe'], ['middag', 'fork.knife', 'middag'], ['prat', 'phone.fill', 'en prat på telefonen']];
const FARGER = ['#FFC48A', '#C5F277', '#9CC9FF', '#FFB3D1', '#D4C1FF'];

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), vakter = useKilde('vakter').data, kalender = useKilde('kalender').data, l = useLager<{ folk: Person[] }>('folk', { folk: [] }, g), [valgtId, velg] = useState<string | null>(null), [hopp, settHopp] = useState(0), senere = useSenere();
  const idag = isoDag(na), siste = vakter?.length ? isoDag(Math.max(...vakter.map((v) => v.start))) : '';
  // Dager uten vakt og uten avtaler, så langt vaktene er kjent. Ellers helgene, som et forslag.
  const ledige = Array.from({ length: 28 }, (_, i) => pluss(idag, i + 2)).filter((d) => (siste ? d <= siste && !vakter!.some((v) => isoDag(v.start) === d || (isoDag(v.slutt) === d && v.slag === 'natt')) && !kalender?.some((h) => !h.heldag && isoDag(h.start) === d) : [0, 6].includes(new Date(`${d}T12:00`).getDay())));
  const folk = stokk(l.v.folk, idag), forst = folk[0], hva = (x: Person) => HVA.find((h) => h[0] === x.hva) ?? HVA[0];
  const dag = (x: Person, n = 0) => (ledige.length ? ledige[(l.v.folk.indexOf(x) + n) % ledige.length] : undefined);
  const utkast = (x: Person, d?: string) => `Hei ${x.navn}! Har du lyst på ${hva(x)[2]}${d ? ` ${naar(d, na)}` : ' en av de neste dagene'}? Hadde vært hyggelig å treffes.`;
  const del = async (x: Person, d?: string) => { try { await Share.share({ message: utkast(x, d) }); } catch { g.vis({ tekst: 'Fikk ikke åpnet deling her' }); } };
  const merke = (x: Person, str: number) => <Boks str={str} farge={FARGER[l.v.folk.indexOf(x) % FARGER.length]} rund><Tx str={str * 0.44} vekt="800" style={{ color: '#1C1C1E' }}>{x.navn.charAt(0).toUpperCase()}</Tx></Boks>;
  const setning = (x: Person) => { const d = dag(x); return `${Stor(hva(x)[2])}${d ? ` ${naar(d, na)}?` : '?'}`; };
  const ny = <Felt ikon="person.fill.badge.plus" hint="Hvem vil du treffe?" ferdig={(t) => l.gjor(`${t} er lagt til`, (v) => ({ folk: [...v.folk, { id: nyId(), navn: t, hva: 'tur', ting: [] }] }))} />;
  const aktiv = l.v.folk.find((x) => x.id === valgtId) ?? forst, d = aktiv ? dag(aktiv, hopp) : undefined, endre = (h: (x: Person) => Person) => l.gjor(null, (v) => ({ folk: bytt(v.folk, aktiv!.id, h) }));
  const rad = (x: Person) => <Rad stil={{ minHeight: 50, gap: 12 }}>{merke(x, 44)}<View style={{ flex: 1 }}><Tx str={19} vekt="700">{x.navn}</Tx><Tx str={16}>{setning(x)}</Tx></View>{p.stor ? <Kn paa={x.id === aktiv?.id} ikon="chevron.right" navn={`Vis ${x.navn}`} trykk={() => { velg(x.id); settHopp(0); }} /> : <Kn ikon="square.and.arrow.up" navn={`Utkast til ${x.navn}`} trykk={() => { del(x, dag(x)); }} />}</Rad>;
  return (
    <Ramme p={p} farge="#8A3B52" til="#A65538" ikon="person.2.fill" tittel="Folk vi savner" g={g}>
      {!forst && f !== 'stor' ? <><Tx str={p.h === 1 ? 18 : 26} vekt="800">En dag du har fri, og en ferdig invitasjon</Tx><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{p.h > 1 ? <Ikon navn="person.2.fill" str={90} farge="#FFD9C2" /> : null}</View>{ny}</>
        : valgt(p, 'utseende', 'liste') === 'plakat' && !p.stor ? <Plakat p={p} bilde={(b) => merke(forst, b * 0.9)} over={Stor(hva(forst)[2])} stort={forst.navn} under={dag(forst) ? `${Stor(naar(dag(forst)!, na))}?` : undefined} knapp={<Kn sterk ikon="square.and.arrow.up" tekst="Lag utkast" navn={`Utkast til ${forst.navn}`} trykk={() => { del(forst, dag(forst)); }} />} />
        : f === 'liten' || f === 'bred' ? <Rad stil={{ flex: 1, gap: 14 }}>{merke(forst, 64)}<View style={{ flex: 1 }}><Tx str={23} vekt="800">{forst.navn}</Tx><Tx str={17}>{setning(forst)}</Tx></View><Kn sterk ikon="square.and.arrow.up" tekst={f === 'bred' ? 'Lag utkast' : undefined} navn={`Utkast til ${forst.navn}`} trykk={() => { del(forst, dag(forst)); }} /></Rad>
        : f === 'stor' ? (
          <Kolonner>
            <Kolonne tittel="Folkene våre">{l.v.folk.map((x) => <View key={x.id}>{rad(x)}</View>)}{ny}</Kolonne>
            {aktiv ? (
              <Kolonne del={1.6}>
                <Rad stil={{ gap: 16 }}>{merke(aktiv, 76)}<View style={{ flex: 1 }}><Tx str={38} vekt="800">{aktiv.navn}</Tx>{aktiv.sist ? <Tx str={18} svak>{`Sist i ${MND[Number(aktiv.sist.slice(5, 7)) - 1]}`}</Tx> : null}</View><Kn ikon="xmark" navn={`Ta bort ${aktiv.navn}`} trykk={() => l.gjor(`${aktiv.navn} er tatt bort`, (v) => ({ folk: uten(v.folk, aktiv.id) }))} /></Rad>
                <Knapper>{HVA.map(([id, ikon, navn]) => <Kn key={id} ikon={ikon} tekst={Stor(navn)} paa={aktiv.hva === id} trykk={() => endre((x) => ({ ...x, hva: id }))} />)}</Knapper>
                <Kort><Tx str={16} vekt="700" svak>{d ? `Utkast til ${dato(d)}` : 'Utkast'}</Tx><Tx str={23}>{utkast(aktiv, d)}</Tx></Kort>
                <Knapper><Kn sterk ikon="square.and.arrow.up" tekst="Send selv" navn="Åpne utkastet i Del" trykk={() => { del(aktiv, d); }} />{ledige.length > 1 ? <Kn ikon="calendar" tekst="En annen dag" trykk={() => settHopp(hopp + 1)} /> : null}<Kn gjort ikon="checkmark" tekst="Vi traff hverandre" trykk={() => l.gjor('Så hyggelig!', (v) => ({ folk: bytt(v.folk, aktiv.id, (x) => ({ ...x, sist: idag })) }))} /></Knapper>
                <Tx str={18} vekt="700" svak>Ting å ta opp</Tx>
                {aktiv.ting.map((t, i) => <GlidUt key={t + i} ut={senere.venter(`${aktiv.id}|${t}`)}><Rad stil={{ minHeight: 44 }}><Tx str={19} style={{ flex: 1 }}>{t}</Tx><Kn gjort ikon="checkmark" navn={`${t} er tatt opp`} trykk={() => senere.ta(`${aktiv.id}|${t}`, () => l.gjor(`«${t}» er tatt opp`, (v) => ({ folk: bytt(v.folk, aktiv.id, (x) => ({ ...x, ting: x.ting.filter((_, n) => n !== i) })) })))} /></Rad></GlidUt>)}
                <Felt key={aktiv.id} hint="Noe å snakke om" ferdig={(t) => endre((x) => ({ ...x, ting: [...x.ting, t] }))} />
              </Kolonne>
            ) : <Kolonne del={1.6}><Tx str={24}>Skriv et navn, så finner flisa en dag du har fri og lager en invitasjon du kan sende selv.</Tx></Kolonne>}
          </Kolonner>
        ) : <><Rader p={p} rader={folk.map((x) => ({ id: x.id, rad: rad(x) }))} />{ny}</>}
    </Ramme>
  );
}

export const folk: FlisType = { type: 'folk', navn: 'Folk vi savner', ikon: 'person.2.fill', farge: '#8A3B52', under: 'En dag du har fri, og en ferdig invitasjon', kategori: 'Oss', b: 1, h: 1, populær: 54, kilder: ['lager.folk'], valg: [utseende(['liste', 'Alle'], ['plakat', 'Én person om dagen'])], Flis };
