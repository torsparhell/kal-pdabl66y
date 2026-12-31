import { useState } from 'react';
import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { utfor } from './data';
import { dagerFra, Felt, form, FLATE, Ikon, isoDag, klokka, Kn, Kolonne, Kolonner, Kort, lengde, Midt, naar, nyId, Plakat, Rad, Ramme, Stor, stokk, tall, Tx, useAapent, useGjor, useK, useSkjerm, uten, utseende, valgt } from './nye-felles';
import { type Ide, IDEER, type Luke, useOss } from './nye-oss';
import type { FlisProps, FlisType } from './typer';

// Date Night-forslag (Tor 28.12.2026, navnet er hans): neste luke der begge har fri, og likestilte forslag som passer lengden og været.
const TIME = 3600000;

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), o = useOss(na, g), { profil } = useSkjerm(), aapent = useAapent(p, 'litt');
  const [runde, settRunde] = useState(0), [valgtDag, settDag] = useState<string | null>(null);
  const lukene = o.ledige.slice(0, 6), luke: Luke | undefined = lukene.find((x) => x.iso === valgtDag) ?? lukene[0];
  const vaer = luke ? o.regn(luke.iso) : undefined, timer = luke ? (luke.til - luke.fra) / TIME : 4;
  const passer = (i: Ide) => i.timer <= timer && (!i.ute || !(vaer?.vaatt || (vaer && vaer.maks < -8)));
  // Deres egne ideer kommer først, så resten. «Vis andre» går videre i samme rekkefølge.
  const bunke = [...stokk(o.l.v.ideer, isoDag(na)), ...stokk(IDEER, isoDag(na))].filter(passer), antall = f === 'hoy' && p.h < 3 ? 2 : 3;
  const tre = Array.from({ length: Math.min(antall, bunke.length) }, (_, i) => bunke[(runde * antall + i) % bunke.length]);
  const sett = async (i: Ide) => {
    if (!luke) return;
    const fra = Math.max(luke.fra, luke.dag ? luke.fra : luke.fra + TIME), id = nyId();
    const k = await utfor('kalender.ny', { tittel: `Date Night: ${i.tekst}`, start: fra, slutt: Math.min(luke.til, fra + i.timer * TIME), heldag: false, varsler: [] });
    o.l.gjor(k.ok ? `Satt av ${naar(luke.iso, na)}` : 'Satt av her. Kalenderen svarte ikke', (x) => ({ ...x, avsatt: [...x.avsatt, { id, iso: luke.iso, tekst: i.tekst }] }), k.angre);
  };
  const kk = useK(), satt = o.avsatt[0], siden = o.sist ? Math.floor(-dagerFra(na, o.sist) / 7) : null, uker = tall(p, 'uker', 7);
  const hvem = luke?.hvem === 'begge' ? 'Begge har fri' : luke ? `${luke.hvem} har fri. Spør ${luke.hvem === 'Tor' ? 'Elisabeth' : 'Tor'}` : '';
  const tid = luke ? `${klokka(luke.fra)}–${klokka(luke.til)}` : '';
  const forslag = (i: Ide) => (
    <View key={i.id} style={{ flex: f === 'midt' || p.stor ? 1 : undefined, backgroundColor: FLATE, borderRadius: 18, padding: p.stor ? 18 : 10, gap: 8, flexDirection: f === 'midt' || p.stor ? 'column' : 'row', alignItems: f === 'midt' || p.stor ? 'stretch' : 'center' }}>
      <Ikon navn={i.ikon ?? 'sparkles'} str={p.stor ? 44 : 26} farge="#FFD0A8" />
      <View style={{ flex: 1 }}><Tx str={p.stor ? 24 : 17} vekt="700">{i.tekst}</Tx>{p.stor ? <Tx str={16} svak>{[`Rundt ${i.timer} timer`, i.ute ? 'ute' : '', i.av ? `ønske fra ${i.av}` : ''].filter(Boolean).join(' · ')}</Tx> : null}</View>
      {luke ? <Kn tekst="Sett av" navn={`Sett av til ${i.tekst}`} trykk={() => { sett(i); }} /> : null}
    </View>
  );
  const andre = bunke.length > antall ? <Kn ikon="arrow.triangle.2.circlepath" tekst="Vis andre" trykk={() => settRunde(runde + 1)} /> : null;
  const hode = luke ? Stor(naar(luke.iso, na)) : 'Finn en kveld';
  const taBort = satt ? <Kn ikon="xmark" navn="Ta bort avtalen" trykk={() => o.l.gjor('Tatt bort her. Avtalen i kalenderen står', (x) => ({ ...x, avsatt: uten(x.avsatt, satt.id) }))} /> : null;
  const rytme = siden === null ? '' : siden >= uker ? 'Passer fint nå' : `Neste passer om ${uker - siden === 1 ? 'en uke' : `${uker - siden} uker`}`;
  return (
    <Ramme p={p} farge="#5B1F5E" til="#B0483F" ikon="wineglass.fill" tittel="Date Night-forslag" g={g}>
      {!aapent && p.h > 1 && !p.stor ? (
        <Midt bilde={<Ikon navn="wineglass.fill" str={100} farge="#FFD0A8" />} hode={satt ? Stor(naar(satt.iso, na)) : hode} under={satt ? 'Satt av til dere to' : luke ? hvem : 'Ingen kveld ennå'} />
      ) : !aapent && !p.stor ? (
        <Rad stil={{ flex: 1, gap: 14 }}><Ikon navn="wineglass.fill" str={56} farge="#FFD0A8" /><View style={{ flex: 1 }}><Tx str={24} vekt="800">{satt ? Stor(naar(satt.iso, na)) : hode}</Tx><Tx str={16}>{satt ? 'Satt av til dere to' : luke ? hvem : 'Ingen kveld ennå'}</Tx></View></Rad>
      ) : valgt(p, 'utseende', 'tre') === 'plakat' && !p.stor && tre[0] ? (
        <Plakat p={p} bilde={(b) => <Ikon navn={tre[0].ikon ?? 'sparkles'} str={b * 0.75} farge="#FFD0A8" />} over={luke ? `${hode} ${tid}` : 'En idé'} stort={tre[0].tekst} under={p.h > 1 ? hvem || undefined : undefined} knapp={<>{luke ? <Kn sterk tekst="Sett av" navn={`Sett av til ${tre[0].tekst}`} trykk={() => { sett(tre[0]); }} /> : null}{andre}</>} />
      ) : f === 'liten' ? (
        satt ? <Rad stil={{ flex: 1, gap: 14 }}><Ikon navn="heart.fill" str={52} farge="#FFD0A8" /><View style={{ flex: 1 }}><Tx str={24} vekt="800">{Stor(naar(satt.iso, na))}</Tx><Tx str={17}>{satt.tekst}</Tx></View></Rad>
          : <><Tx str={24} vekt="800">{hode}</Tx><Tx str={16}>{luke ? `${hvem}, ${tid}` : 'Vaktene er ikke hentet ennå'}</Tx><View style={{ flex: 1 }} /><Kn ikon="sparkles" tekst="Se tre forslag" trykk={p.maksimer} /></>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 16 }}><View style={{ flex: 1 }}><Tx str={26} vekt="800">{satt ? Stor(naar(satt.iso, na)) : hode}</Tx><Tx str={16}>{satt ? satt.tekst : luke ? `${hvem}, ${tid}` : 'Vaktene er ikke hentet ennå'}</Tx></View><View style={{ flex: 1.1, gap: 6 }}>{tre.slice(0, 2).map((i) => <Rad key={i.id}><Ikon navn={i.ikon ?? 'sparkles'} str={20} farge="#FFD0A8" /><Tx str={16} style={{ flex: 1 }}>{i.tekst}</Tx></Rad>)}<Kn tekst="Se alle forslag" trykk={p.maksimer} /></View></Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne del={2.1}>
            <Tx str={40} vekt="800">{luke ? `${hode} ${tid}` : 'Finn en kveld'}</Tx>
            <Tx str={20}>{luke ? [hvem, `${lengde(luke.til - luke.fra)} sammen`, vaer ? (vaer.vaatt ? 'regn, så inne passer best' : `opphold og ${Math.round(vaer.maks)}°`) : ''].filter(Boolean).join(' · ') : 'Vaktene er ikke hentet ennå. Trykk på dagene dere har fri i flisa «Oss to».'}</Tx>
            {lukene.length > 1 ? <Rad stil={{ flexWrap: 'wrap' }}>{lukene.map((x) => <Kn key={x.iso} tekst={Stor(naar(x.iso, na))} paa={x.iso === luke?.iso} ikon={x.hvem === 'begge' ? 'heart.fill' : undefined} trykk={() => settDag(x.iso)} />)}</Rad> : null}
            <Rad stil={{ alignItems: 'stretch', gap: 14, minHeight: 230 * kk }}>{tre.map(forslag)}</Rad>
            <Rad>{andre}</Rad>
          </Kolonne>
          <Kolonne tittel="Ønskelista vår">
            {satt ? <Kort><Rad><Ikon navn="heart.fill" str={22} farge="#FFD0A8" /><View style={{ flex: 1 }}><Tx str={18} vekt="700">{satt.tekst}</Tx><Tx str={16} svak>{Stor(naar(satt.iso, na))}</Tx></View>{taBort}</Rad></Kort> : null}
            <Felt hint="Noe dere vil gjøre" ferdig={(t) => o.l.gjor(`«${t}» er på ønskelista`, (x) => ({ ...x, ideer: [...x.ideer, { id: nyId(), tekst: t, timer: 3, av: profil }] }))} />
            {o.l.v.ideer.map((i) => <Rad key={i.id} stil={{ minHeight: 44 }}><View style={{ flex: 1 }}><Tx str={18}>{i.tekst}</Tx><Tx str={15} svak>{i.av ?? ''}</Tx></View><Kn ikon="xmark" navn={`Ta bort ${i.tekst}`} trykk={() => o.l.gjor(`«${i.tekst}» er tatt bort`, (x) => ({ ...x, ideer: uten(x.ideer, i.id) }))} /></Rad>)}
            {!o.l.v.ideer.length ? <Tx str={17} svak>Skriv det dere har lyst til. Det kommer først i forslagene.</Tx> : null}
            {rytme ? <Tx str={16} svak>{rytme}</Tx> : null}
            <Kn gjort ikon="checkmark" tekst="Vi hadde Date Night nå" trykk={() => o.l.gjor('Så fint!', (x) => ({ ...x, sist: isoDag(na) }))} />
          </Kolonne>
        </Kolonner>
      ) : (
        <>
          <Tx str={f === 'midt' ? 30 : 24} vekt="800">{satt ? `${Stor(naar(satt.iso, na))}: ${satt.tekst}` : hode}</Tx>
          <Tx str={16}>{satt ? luke ? `Satt av. Neste ledige er ${naar(luke.iso, na)}` : 'Satt av. Her er flere ideer' : luke ? `${hvem}, ${tid}` : 'Vaktene er ikke hentet ennå. Her er noen ideer'}</Tx>
          <View style={{ flex: 1, gap: 8, flexDirection: f === 'midt' ? 'row' : 'column' }}>{tre.map(forslag)}</View>
          <Rad>{andre}</Rad>
        </>
      )}
    </Ramme>
  );
}

export const datenight: FlisType = {
  type: 'datenight', navn: 'Date Night-forslag', ikon: 'wineglass.fill', farge: '#5B1F5E', under: 'Kvelder dere begge har fri, og tre ting å finne på', kategori: 'Oss', b: 1, h: 2, populær: 86, kilder: ['lager.oss', 'vakter'],
  valg: [utseende(['tre', 'Tre forslag'], ['plakat', 'Én idé, stort']), { id: 'uker', navn: 'Omtrent hvor ofte', slag: 'tall', min: 1, maks: 12, enhet: 'uker', standard: 7 }],
  Flis,
};
