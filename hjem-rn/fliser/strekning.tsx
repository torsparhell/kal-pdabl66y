import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { Boks, form, Ikon, klokka, KobleTil, isoDag, Midt, naar, Plakat, Rad, Rader, Ramme, statusTekst, Tx, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// På min strekning: avvik der han kjører og pendler. Rolig når alt går som normalt.
export type Avvik = { id: string; bane: string; strekning?: string; tekst: string; slag: 'sakte' | 'stans' | 'forsinket' | 'buss' | 'arbeid' | 'annet'; fra?: number; til?: number; oppdatert?: number };
const SLAG: Record<Avvik['slag'], [string, string]> = { sakte: ['tortoise.fill', 'Saktekjøring'], stans: ['hand.raised.fill', 'Innstilt'], forsinket: ['clock.badge.exclamationmark.fill', 'Forsinket'], buss: ['bus.fill', 'Buss for tog'], arbeid: ['wrench.and.screwdriver.fill', 'Arbeid på sporet'], annet: ['info.circle.fill', 'Melding'] };

function Flis(p: FlisProps) {
  const na = useNa(60000), k = useKilde('avvik'), f = form(p);
  const baner = valgt(p, 'baner', '').toLowerCase().split(/[,\n]/).map((x) => x.trim()).filter(Boolean);
  const alle = ((k.data ?? []) as Avvik[]).filter((a) => (!a.til || a.til > na) && (!baner.length || baner.some((b) => `${a.bane} ${a.strekning ?? ''} ${a.tekst}`.toLowerCase().includes(b))));
  const rad = (a: Avvik) => {
    const [ikon, navn] = SLAG[a.slag] ?? SLAG.annet;
    return (
      <Rad stil={{ gap: 12, alignItems: 'flex-start', minHeight: 44 }}>
        <Boks str={40} farge="#FFD166" rund><Ikon navn={ikon} str={21} farge="#1C1C1E" /></Boks>
        <View style={{ flex: 1 }}>
          <Tx str={p.stor ? 23 : 18} vekt="800">{`${navn}${a.strekning ? ` ${a.strekning}` : ''}`}</Tx>
          {p.stor || p.b > 1 ? <Tx str={p.stor ? 19 : 16}>{a.tekst}</Tx> : null}
          <Tx str={15} svak>{[a.bane, a.til ? `til ${isoDag(a.til) === isoDag(na) ? '' : `${naar(isoDag(a.til), na)} `}${klokka(a.til)}` : ''].filter(Boolean).join(' · ')}</Tx>
        </View>
      </Rad>
    );
  };
  return (
    <Ramme p={p} farge={alle.length ? '#6B4A12' : '#1F5E4B'} til={alle.length ? '#8A6420' : '#2D7A5E'} ikon="tram.fill" tittel="På min strekning">
      {k.status !== 'klar' && !k.data ? <KobleTil p={p} ikon="tram.fill" hva="Avvik der du kjører" hvordan={statusTekst(k, 'Koble til trafikkmeldingene, og velg banene bak blyanten.')} />
        : valgt(p, 'utseende', 'liste') === 'plakat' && !p.stor ? <Plakat p={p} bilde={(b) => <Boks str={b * 0.85} farge={alle.length ? '#FFD166' : '#B9F5C8'} rund><Ikon navn={alle.length ? (SLAG[alle[0].slag] ?? SLAG.annet)[0] : 'checkmark'} str={b * 0.45} farge="#1C1C1E" /></Boks>} over={alle.length ? alle[0].strekning ?? alle[0].bane : undefined} stort={alle.length ? (SLAG[alle[0].slag] ?? SLAG.annet)[1] : 'Alt går som normalt'} under={alle.length ? (alle[0].til ? `Til ${isoDag(alle[0].til) === isoDag(na) ? '' : `${naar(isoDag(alle[0].til), na)} `}${klokka(alle[0].til)}` : undefined) : `Sjekket ${klokka(k.hentet ?? na)}`} />
        : !alle.length && p.h > 1 && !p.stor ? <Midt bilde={<Ikon navn="checkmark.circle.fill" str={96} farge="#B9F5C8" />} hode="Alt går som normalt" under={`Sjekket ${klokka(k.hentet ?? na)}`} />
        : !alle.length ? (
          <Rad stil={{ flex: 1, gap: 14, justifyContent: p.stor ? 'center' : undefined }}>
            <Ikon navn="checkmark.circle.fill" str={p.stor ? 80 : 46} farge="#B9F5C8" />
            <View style={{ flexShrink: 1 }}><Tx str={p.stor ? 40 : 22} vekt="800">Alt går som normalt</Tx><Tx str={p.stor ? 20 : 16} svak>{`Sjekket ${klokka(k.hentet ?? na)}`}</Tx></View>
          </Rad>
        ) : <Rader p={p} luft={p.stor ? 12 : 8} rader={alle.map((a) => ({ id: a.id, rad: rad(a) }))} />}
      {f === 'stor' && baner.length ? <Tx str={16} svak>{`Viser: ${baner.join(', ')}`}</Tx> : null}
    </Ramme>
  );
}

export const strekning: FlisType = {
  type: 'strekning', navn: 'På min strekning', ikon: 'tram.fill', farge: '#1F5E4B', under: 'Saktekjøring, forsinkelser og buss for tog', kategori: 'Jobb og reise', b: 1, h: 1, populær: 48, kilder: ['avvik'],
  valg: [utseende(['liste', 'Liste'], ['plakat', 'Ett varsel, stort']), { id: 'baner', navn: 'Baner og steder', slag: 'tekst', flere: true, hint: 'Hovedbanen, Gardermobanen' }],
  Flis,
};
