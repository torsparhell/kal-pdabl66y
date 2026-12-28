import { useState } from 'react';
import { type LayoutChangeEvent, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { bryter, Delt, form, Hopp, klokka, Kn, KobleTil, Kolonne, Kolonner, Kort, Midt, Plakat, Rad, Ramme, statusTekst, Tx, useAapent, useGjor, useK, useSkjerm, utseende, valgt } from './nye-felles';
import { Merke, Rundt, SistSett, Sporliste, stedTekst, Strekning, togplass, usePosisjoner, useReise, velgKilde } from './sporing';
import type { FlisProps, FlisType } from './typer';

// Hvor er Tor nå: automatisk toget når han er på vakt, bilen når den kjører, ellers telefonen.
// «Litt» (låst eller Besøk): bare «Hjemme ca. 17.40», aldri sted.

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), vakter = useKilde('vakter'), { alle, hjem, ...k } = usePosisjoner(), aapent = useAapent(p, 'litt'), { profil } = useSkjerm();
  const reise = useReise(p).min, [str, settStr] = useState(0);
  const kilde = valgt(p, 'kilde', 'auto'), tog = togplass(vakter.data, na);
  const egen = alle.filter((x) => ['tog', 'telefon', 'bil', 'klokke'].includes(x.slag));
  const pos = kilde === 'auto' ? velgKilde(egen, !!tog, na) : egen.filter((x) => x.slag === kilde).sort((a, b) => b.tid - a.tid)[0];
  const paaToget = !!tog && (kilde === 'tog' || kilde === 'auto');
  const kjorer = !paaToget && pos?.slag === 'bil' && (pos.fart ?? 0) > 3, hjemme = !paaToget && !!pos?.hjemme;
  const ventet = paaToget ? tog.vakt.slutt + reise * 60000 : pos?.ventetHjem;
  const sted = paaToget ? (tog.til && tog.fra ? `På vei mot ${tog.til.sted}` : tog.til ? `Begynner på ${tog.til.sted}` : tog.fra ? `På ${tog.fra.sted}` : 'På vakt') : pos ? (kjorer && !pos.ankomst ? `Kjører, ved ${stedTekst(pos, hjem)}` : stedTekst(pos, hjem)) : '';
  const merke = { slag: paaToget ? 'tog' : hjemme ? 'hjemme' : pos?.slag ?? 'person', ikon: hjemme ? 'house.fill' : undefined };
  const hode = hjemme ? 'Hjemme' : ventet ? `Hjemme ca. ${klokka(ventet)}` : aapent ? sted : 'Ute';
  const under = aapent && hode !== sted ? sted : '';
  const ting = alle.filter((x) => bryter(p, 'airtags', true) || x.slag !== 'airtag');
  const maal = (e: LayoutChangeEvent) => settStr(Math.floor(Math.min(e.nativeEvent.layout.width, e.nativeEvent.layout.height)));
  const linje = paaToget && tog.fra && tog.til && aapent ? <Strekning fra={tog.fra.sted} til={tog.til.sted} fraTid={tog.fra.tid} tilTid={tog.til.tid} andel={tog.andel} /> : null;
  const sett = !aapent ? null : paaToget ? <Tx str={15} svak>Anslag etter dagsverket</Tx> : pos ? <SistSett tid={pos.tid} na={na} str={f === 'stor' ? 18 : 15} /> : null;
  // En lapp på veggen, ikke en melding til telefonen. Tor trenger den ikke selv.
  const lapp = profil !== 'Tor' ? <Rad><Kn ikon="note.text" tekst="Lapp: Ring når du kan" trykk={() => g.kjor('Lappen til Tor henger på veggen', 'beskjeder.ny', { til: 'Tor', fra: profil, tekst: 'Ring når du kan' })} /></Rad> : null;
  const kart = <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }} onLayout={maal}>{aapent && hjem && !paaToget && str > 120 ? <Rundt ting={egen} hjem={hjem} str={str} na={na} /> : null}</View>;
  const kk = useK(), start = tog?.fra ? tog.punkter.indexOf(tog.fra) : 0;
  return (
    <Ramme p={p} farge="#2B3A8C" til="#5146A8" ikon="figure.walk" tittel="Hvor er Tor nå" g={g}>
      {!pos && !paaToget ? (
        <KobleTil p={p} ikon="figure.walk" hva={k.status === 'klar' || vakter.status === 'klar' ? 'Ikke på vakt nå' : 'Her står det når Tor er hjemme'} hvordan={k.status === 'klar' ? 'Fant ingen posisjon.' : statusTekst(k, 'Koble til vaktene, telefonen eller bilen.')} />
      ) : valgt(p, 'utseende', 'kart') === 'plakat' && !p.stor ? (
        <Plakat p={p} bilde={(b) => <Merke x={merke} str={b * 0.85} />} over={hjemme ? 'Tor er' : ventet ? 'Hjemme ca.' : 'Tor er'} stort={hjemme ? 'Hjemme' : ventet ? klokka(ventet) : hode} under={under || undefined} knapp={lapp} />
      ) : f === 'liten' ? (
        <Rad stil={{ flex: 1, gap: 12 }}>
          <Hopp ved={merke.slag}><Merke x={merke} str={58} /></Hopp>
          <View style={{ flex: 1, gap: 3 }}><Tx str={24} vekt="800">{hode}</Tx>{under ? <Tx str={17}>{under}</Tx> : null}{paaToget ? null : sett}</View>
        </Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne del={1.25} fast={!paaToget}>
            <Tx str={46} vekt="800">{hode}</Tx>
            {under ? <Tx str={24} vekt="600">{under}</Tx> : null}
            {sett}
            {linje}
            {paaToget && aapent && tog.punkter.length > 1 ? (
              <Kort>
                {tog.punkter.slice(start, start + 7).map((x) => (
                  <Rad key={x.tid} stil={{ minHeight: 32 }}><Tx str={20} vekt="800" style={{ width: 66 * kk }}>{klokka(x.tid)}</Tx><Tx str={20} vekt={x === tog.til ? '800' : '500'} style={{ flex: 1 }}>{x.sted}</Tx></Rad>
                ))}
              </Kort>
            ) : kart}
            {lapp}
          </Kolonne>
          <Kolonne tittel="Alt som spores">
            {Sporliste({ ting, na, aapent, hjem })}
            {!ting.length ? <Tx str={17} svak>Telefonen, bilen og AirTags vises her når de er koblet til.</Tx> : null}
            {!aapent ? <Tx str={16} svak>Stedene vises når veggen er låst opp.</Tx> : null}
          </Kolonne>
        </Kolonner>
      ) : p.h > 1 && !p.stor && !aapent ? (
        <Midt bilde={<Merke x={merke} str={110} />} hode={hode}>{lapp}</Midt>
      ) : f === 'midt' ? (
        <Delt venstre={<><Merke x={merke} str={76} /><Tx str={34} vekt="800">{hode}</Tx>{under ? <Tx str={20}>{under}</Tx> : null}{sett}{lapp}</>} hoyre={linje ? <View style={{ flex: 1, justifyContent: 'center', gap: 16 }}>{linje}{tog!.punkter.slice(start, start + 4).map((x) => <Rad key={x.tid}><Tx str={18} vekt="800" style={{ width: 60 }}>{klokka(x.tid)}</Tx><Tx str={18} style={{ flex: 1 }}>{x.sted}</Tx></Rad>)}</View> : kart} />
      ) : (
        <>
          <Rad stil={{ gap: 12 }}>
            <Merke x={merke} str={f === 'bred' ? 44 : 56} />
            <View style={{ flex: 1 }}><Tx str={25} vekt="800">{hode}</Tx>{under ? <Tx str={17}>{under}</Tx> : null}</View>
          </Rad>
          {linje}
          {f !== 'bred' ? <>{paaToget && aapent && p.h > 2 ? <View style={{ flex: 1, justifyContent: 'center', gap: 12 }}>{tog.punkter.slice(start, start + 5).map((x) => <Rad key={x.tid}><Tx str={18} vekt="800" style={{ width: 60 }}>{klokka(x.tid)}</Tx><Tx str={18} style={{ flex: 1 }}>{x.sted}</Tx></Rad>)}</View> : kart}{lapp}{sett}</> : linje ? null : sett}
        </>
      )}
    </Ramme>
  );
}

export const hvorertor: FlisType = {
  type: 'hvorertor', navn: 'Hvor er Tor nå', ikon: 'figure.walk', farge: '#2B3A8C', under: 'Toget, bilen eller telefonen, og når han er hjemme', kategori: 'Jobb og reise', b: 1, h: 1, populær: 78, kilder: ['posisjoner', 'vakter'],
  valg: [
    utseende(['kart', 'Strekning og sted'], ['plakat', 'Bare klokka']),
    { id: 'kilde', navn: 'Følger', slag: 'ett', standard: 'auto', mulige: [{ v: 'auto', navn: 'Automatisk' }, { v: 'tog', navn: 'Toget' }, { v: 'telefon', navn: 'Telefonen' }, { v: 'bil', navn: 'Bilen' }] },
    { id: 'reise', navn: 'Reisetid hjem (0 regner den ut)', slag: 'tall', min: 0, maks: 180, steg: 5, enhet: 'min', standard: 0 },
    { id: 'airtags', navn: 'Vis AirTags når den er stor', slag: 'bryter', standard: true },
  ],
  Flis,
};
