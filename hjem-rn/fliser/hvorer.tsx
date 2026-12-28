import { useState } from 'react';
import { type LayoutChangeEvent, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { Delt, form, Kn, KobleTil, Kolonne, Kolonner, Rad, Rader, Ramme, statusTekst, Tx, useAapent, valgt } from './nye-felles';
import { avstand, avstandTekst, hjemTekst, Merke, Rundt, SistSett, sistSett, Sporliste, Sporrad, stedTekst, usePosisjoner } from './sporing';
import type { FlisProps, FlisType } from './typer';

// «Hvor er …»: han velger bak blyanten hva flisa følger. Flere slike kan stå på veggen, hver med eget navn og symbol.

function valgte(p: FlisProps): string[] {
  const v = p.valg.ting;
  return Array.isArray(v) ? v.map(String) : typeof v === 'string' && v ? v.split(',').map((x) => x.trim()) : [];
}

function Flis(p: FlisProps) {
  const na = useNa(60000), { alle, hjem, ...k } = usePosisjoner(), aapent = useAapent(p, 'litt'), f = form(p);
  const [str, settStr] = useState(0), [nr, settNr] = useState(0);
  const ider = valgte(p), ting = ider.length ? alle.filter((x) => ider.includes(x.id)) : alle;
  const forst = ting[nr % Math.max(1, ting.length)];
  const maal = (e: LayoutChangeEvent) => settStr(Math.floor(Math.min(e.nativeEvent.layout.width, e.nativeEvent.layout.height)));
  const rundt = aapent && !!hjem && ting.some((x) => x.hjemme || x.lat != null);
  const kart = (del = 1) => <View style={{ flex: del, alignItems: 'center', justifyContent: 'center' }} onLayout={maal}>{str ? <Rundt ting={ting} hjem={hjem} str={str} na={na} /> : null}</View>;
  const neste = ting.length > 1 ? <Kn ikon="chevron.right" navn="Neste ting" trykk={() => settNr(nr + 1)} /> : null;
  const a = forst && !forst.hjemme ? avstand(hjem, forst) : null;
  return (
    <Ramme p={p} farge="#24507A" til="#2F7A86" ikon="location.fill" tittel={ting.length === 1 ? `Hvor er ${ting[0].navn}` : 'Hvor er …'}>
      {!forst ? (
        <KobleTil p={p} ikon="location.magnifyingglass" hva={k.status === 'klar' ? 'Velg hva flisa skal følge' : 'Her ser du hvor ting er'} hvordan={k.status === 'klar' ? 'Trykk Rediger og blyanten.' : statusTekst(k, 'Koble til posisjoner: telefon, bil, nøkler, sekk eller noe annet.')} />
      ) : f === 'liten' ? (
        <Rad stil={{ flex: 1, gap: 12 }}>
          <Merke x={forst} str={56} />
          <View style={{ flex: 1, gap: 2 }}>
            {ting.length > 1 ? <Tx str={16} vekt="700" svak>{forst.navn}</Tx> : null}
            <Tx str={22} vekt="800">{aapent ? stedTekst(forst, hjem) : hjemTekst(forst)}</Tx>
            {aapent ? <SistSett tid={forst.tid} na={na} /> : null}
          </View>
          {neste}
        </Rad>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 14 }}>{ting.slice(0, 3).map((x) => <View key={x.id} style={{ flex: 1, flexDirection: 'row', gap: 10, alignItems: 'center' }}><Merke x={x} str={44} /><View style={{ flex: 1 }}><Tx str={16} vekt="700" svak>{x.navn}</Tx><Tx str={19} vekt="800">{aapent ? stedTekst(x, hjem) : hjemTekst(x)}</Tx>{aapent ? <SistSett tid={x.tid} na={na} str={14} /> : null}</View></View>)}{ting.length > 3 ? <Kn tekst={`og ${ting.length - 3} til`} trykk={p.maksimer} /> : null}</Rad>
      ) : f === 'midt' && rundt ? (
        <Delt venstre={kart()} hoyre={<Rader p={p} rader={ting.map((x) => ({ id: x.id, rad: <Sporrad x={x} na={na} aapent={aapent} hjem={hjem} /> }))} />} />
      ) : f === 'stor' ? (
        <Kolonner>
          {rundt ? kart(1.1) : null}
          <Kolonne><Sporliste ting={ting} na={na} aapent={aapent} hjem={hjem} />{!aapent ? <Tx str={16} svak>Stedene vises når veggen er låst opp.</Tx> : null}</Kolonne>
        </Kolonner>
      ) : valgt(p, 'utseende', 'liste') === 'rundt' && rundt ? (
        <>
          {kart()}
          <Rad stil={{ minHeight: 44 }}>
            <Merke x={forst} str={36} />
            <View style={{ flex: 1 }}><Tx str={17} vekt="700">{`${forst.navn}: ${stedTekst(forst, hjem)}`}</Tx><Tx str={14} svak>{[a ? avstandTekst(a.m) : '', sistSett(forst.tid, na)].filter(Boolean).join(' · ')}</Tx></View>
            {neste}
          </Rad>
        </>
      ) : <Rader p={p} rader={ting.map((x) => ({ id: x.id, rad: <Sporrad x={x} na={na} aapent={aapent} hjem={hjem} /> }))} />}
    </Ramme>
  );
}

export const hvorer: FlisType = {
  type: 'hvorer', navn: 'Hvor er …', ikon: 'location.fill', farge: '#24507A', under: 'Nøkler, sekk, bil eller noe annet du velger', kategori: 'Hjemme', b: 1, h: 2, populær: 52, kilder: ['posisjoner'],
  valg: [
    { id: 'navn', navn: 'Navn', slag: 'tekst', hint: 'Hvor er nøklene' },
    { id: 'ting', navn: 'Følger', slag: 'fra', kilde: 'posisjoner', flere: true },
    { id: 'ikon', navn: 'Symbol', slag: 'ett', standard: 'location.fill', mulige: [{ v: 'location.fill', navn: 'Pil' }, { v: 'key.fill', navn: 'Nøkkel' }, { v: 'backpack.fill', navn: 'Sekk' }, { v: 'car.fill', navn: 'Bil' }, { v: 'bicycle', navn: 'Sykkel' }, { v: 'pawprint.fill', navn: 'Pote' }, { v: 'shippingbox.fill', navn: 'Pakke' }, { v: 'suitcase.fill', navn: 'Koffert' }] },
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'liste', mulige: [{ v: 'liste', navn: 'Liste' }, { v: 'rundt', navn: 'Rundt hjemmet' }] },
  ],
  Flis,
};
