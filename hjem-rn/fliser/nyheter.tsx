import { Image } from 'expo-image';
import qrcode from 'qrcode-generator';
import { useEffect, useMemo, useState } from 'react';
import { Platform, Pressable, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { WebView } from 'react-native-webview';
import { useNa } from '../nyeFliser';
import { useKilde, utfor } from './data';
import { bryter, FLATE, form, isoDag, Kn, Knapper, KobleTil, Kolonne, Kolonner, lengde, naar, Rad, Rader, Ramme, statusTekst, Stor, tall, Toning, Tx, useGjor, useLager, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Nyheter: det kildene selv legger ut i RSS (tittel, ingress og bilde), aldri hele artikler. Ikke blinkende, ikke rødt.
// «Ro»: tre saker om dagen, og «Du er oppdatert» når de er sett.
export type Nyhet = { id: string; tittel: string; ingress?: string; kilde: string; tid: number; lenke: string; bilde?: string; emne?: string };
const ordliste = (p: FlisProps, id: string) => valgt(p, id, '').toLowerCase().split(/[,\n]/).map((x) => x.trim()).filter(Boolean);
const sikker = (l: string) => /^https:\/\//i.test(l);

function Qr({ tekst, str }: { tekst: string; str: number }) {
  const q = useMemo(() => { const c = qrcode(0, 'M'); c.addData(encodeURI(decodeURI(tekst))); c.make(); const n = c.getModuleCount(); let d = ''; for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (c.isDark(y, x)) d += `M${x} ${y}h1v1h-1z`; return { d, n }; }, [tekst]);
  return <View style={{ backgroundColor: '#fff', padding: 8, borderRadius: 12 }} accessibilityLabel="QR-kode til saken"><Svg width={str} height={str} viewBox={`0 0 ${q.n} ${q.n}`}><Path d={q.d} fill="#000" /></Svg></View>;
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('nyheter'), l = useLager<{ sett: string[]; ro?: { dag: string; ider: string[] } }>('nyheter', { sett: [] }, g), [nr, settNr] = useState(0), [aktiv, settAktiv] = useState<string | null>(null), [leser, settLeser] = useState(false);
  const egen = valgt(p, 'egen', '').trim(), ro = bryter(p, 'ro', false), idag = isoDag(na), skjul = ordliste(p, 'skjul'), loft = ordliste(p, 'loft'), bilder = bryter(p, 'bilder', true), v = p.valg.kilder, kilder = Array.isArray(v) ? v.map(String) : typeof v === 'string' && v ? v.split(',').map((x) => x.trim()) : [];
  // Serveren henter bare adresser den har fått beskjed om
  useEffect(() => { if (sikker(egen)) utfor('nyheter.kilde', { adresse: egen }); }, [egen]);
  const treff = (n: Nyhet, ord: string[]) => { const t = `${n.tittel} ${n.ingress ?? ''} ${n.emne ?? ''} ${n.kilde}`.toLowerCase(); return ord.some((o) => t.includes(o)); };
  const passer = ((k.data ?? []) as Nyhet[]).filter((n) => (!kilder.length || kilder.includes(n.kilde) || (!!n.emne && kilder.includes(n.emne)) || kilder.includes(egen)) && !treff(n, skjul)).sort((a, b) => Number(treff(b, loft)) - Number(treff(a, loft)) || b.tid - a.tid);
  const roIder = l.v.ro?.dag === idag ? l.v.ro.ider : null;
  // «Ro» velger tre saker én gang om dagen og holder på dem
  useEffect(() => { if (ro && !roIder && passer.length && l.klar) l.gjor(null, (x) => (x.ro?.dag === idag ? x : { ...x, ro: { dag: idag, ider: passer.slice(0, 3).map((n) => n.id) } })); }, [ro, !roIder, passer.length > 0, l.klar, idag]);
  const saker = ro ? (roIder ?? []).flatMap((id) => passer.filter((n) => n.id === id)) : passer.slice(0, tall(p, 'antall', 10)), usett = saker.filter((n) => !l.v.sett.includes(n.id)), ferdig = ro && saker.length > 0 && !usett.length;
  const sett = (id: string) => { if (!l.v.sett.includes(id)) l.gjor(null, (x) => ({ ...x, sett: [...x.sett.slice(-150), id] })); };
  const sek = tall(p, 'bytt', 20) * 1000, takt = useNa(sek), synlige = ro && usett.length ? usett : saker, n = synlige[(ro ? nr : Math.floor(takt / sek) + nr) % Math.max(1, synlige.length)];
  const nar = (t: number) => (na - t < 60000 ? 'Nå nettopp' : na - t < 12 * 3600000 ? `For ${lengde(na - t)} siden` : Stor(naar(isoDag(t), na)));
  const valgtSak = saker.find((x) => x.id === aktiv) ?? saker[0], velg = (x: Nyhet) => { settAktiv(x.id); settLeser(false); sett(x.id); };
  const farge = '#2C4668', til = '#3F6A86', neste = synlige.length > 1 || ro ? <Kn ikon="chevron.right" navn="Neste sak" trykk={() => { if (ro && n) sett(n.id); else settNr(nr + 1); }} /> : null;
  // Lang tittel får mindre skrift, så den alltid står hel
  const tstr = (t: string, stor: number) => (t.length > 95 ? stor * 0.7 : t.length > 60 ? stor * 0.82 : stor);
  const overskrift = (x: Nyhet) => <Rad stil={{ gap: 12, alignItems: 'flex-start', paddingVertical: 3 }}>{bilder && x.bilde && (p.b > 1 || p.h > 2) ? <Image source={x.bilde} style={{ width: 76, height: 58, borderRadius: 12, backgroundColor: FLATE }} contentFit="cover" /> : null}<View style={{ flex: 1 }}><Tx str={17} vekt="700">{x.tittel}</Tx><Tx str={14} svak>{`${x.kilde} · ${nar(x.tid).toLowerCase()}`}</Tx></View></Rad>;
  const rolig = <View style={{ flex: 1, flexDirection: p.h === 1 && !p.stor ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: 12 }}><Svg width={64} height={64} viewBox="0 0 64 64"><Path d="M12 34 L27 48 L53 18" stroke="#B9F5C8" strokeWidth={8} fill="none" strokeLinecap="round" strokeLinejoin="round" /></Svg><View><Tx str={24} vekt="800">Du er oppdatert</Tx><Tx str={16} svak>Tre nye i morgen</Tx></View></View>;
  return (
    <Ramme p={p} farge={farge} til={til} ikon="newspaper.fill" tittel="Nyheter" g={g}>
      {!n ? <KobleTil p={p} ikon="newspaper.fill" hva={k.data ? 'Ingen saker akkurat nå' : 'Rolige nyheter, én om gangen'} hvordan={k.data ? 'Ordene du skjuler, kan ha tatt alle.' : statusTekst(k, 'Sakene hentes fra NRK og andre med RSS.')} />
        : ferdig && f !== 'stor' ? rolig
        : f === 'liten' || f === 'bred' ? (
          <Toning ved={n.id} stil={{ flex: 1, flexDirection: 'row', gap: 12, alignItems: 'center' }}>
            {bilder && n.bilde ? <Image source={n.bilde} style={{ width: f === 'bred' ? 190 : 88, alignSelf: 'stretch', borderRadius: 16, backgroundColor: FLATE }} contentFit="cover" /> : null}
            <View style={{ flex: 1, gap: 3 }}><Tx str={tstr(n.tittel, f === 'bred' ? 25 : 18)} vekt="800">{n.tittel}</Tx><Tx str={14} svak>{`${n.kilde} · ${nar(n.tid).toLowerCase()}`}</Tx></View>
            {f === 'bred' || ro ? neste : null}
          </Toning>
        ) : f === 'stor' ? (
          <Kolonner>
            <Kolonne tittel={ferdig ? 'Du er oppdatert' : ro ? 'Dagens tre' : undefined}>{saker.map((x) => <Pressable key={x.id} onPress={() => velg(x)} accessibilityRole="button" accessibilityState={{ selected: x.id === valgtSak?.id }} style={{ borderRadius: 16, padding: 10, minHeight: 56, backgroundColor: x.id === valgtSak?.id ? 'rgba(255,255,255,.26)' : FLATE }}><Tx str={18} vekt="700">{x.tittel}</Tx><Tx str={15} svak>{`${x.kilde} · ${nar(x.tid).toLowerCase()}`}</Tx></Pressable>)}</Kolonne>
            {valgtSak ? <Kolonne del={1.7} fast>
              {leser ? <><View style={{ flex: 1, borderRadius: 20, overflow: 'hidden', backgroundColor: '#fff' }}><WebView source={{ uri: valgtSak.lenke }} originWhitelist={['https://*']} setSupportMultipleWindows={false} /></View><Rad><Kn sterk ikon="xmark" tekst="Lukk saken" trykk={() => settLeser(false)} /></Rad></> : (
                <Toning ved={valgtSak.id} stil={{ flex: 1, gap: 12 }}>
                  {bilder && valgtSak.bilde ? <Image source={valgtSak.bilde} style={{ width: '100%', height: 300, borderRadius: 20, backgroundColor: FLATE }} contentFit="cover" /> : null}
                  <Tx str={tstr(valgtSak.tittel, 34)} vekt="800">{valgtSak.tittel}</Tx>{valgtSak.ingress ? <Tx str={20}>{valgtSak.ingress}</Tx> : null}<Tx str={16} svak>{`${valgtSak.kilde} · ${nar(valgtSak.tid)}`}</Tx>
                  <View style={{ flex: 1 }} />
                  <Rad stil={{ gap: 16 }}>{sikker(valgtSak.lenke) ? <><Qr tekst={valgtSak.lenke} str={74} /><Tx str={16} svak style={{ flex: 1 }}>Les den på telefonen</Tx><Knapper>{Platform.OS !== 'web' ? <Kn sterk ikon="book.fill" tekst="Les hele" trykk={() => { sett(valgtSak.id); settLeser(true); }} /> : <Kn sterk ikon="book.fill" tekst="Les hele" trykk={() => sett(valgtSak.id)} />}</Knapper></> : null}</Rad>
                </Toning>
              )}
            </Kolonne> : null}
          </Kolonner>
        ) : valgt(p, 'utseende', 'liste') === 'stort' && n ? (
          <Toning ved={n.id} stil={{ flex: 1, gap: 8 }}>{bilder && n.bilde ? <Image source={n.bilde} style={{ width: '100%', flex: 1, borderRadius: 18, backgroundColor: FLATE }} contentFit="cover" /> : <View style={{ flex: 1 }} />}<Tx str={tstr(n.tittel, 24)} vekt="800">{n.tittel}</Tx><Rad><Tx str={15} svak style={{ flex: 1 }}>{`${n.kilde} · ${nar(n.tid).toLowerCase()}`}</Tx>{neste}</Rad></Toning>
        ) : <Rader p={p} luft={8} rader={(ro ? usett : saker).map((x) => ({ id: x.id, rad: overskrift(x) }))} />}
    </Ramme>
  );
}

export const nyheter: FlisType = {
  type: 'nyheter', navn: 'Nyheter', ikon: 'newspaper.fill', farge: '#2C4668', under: 'Rolige overskrifter, eller bare tre om dagen', kategori: 'Tid og vær', b: 1, h: 2, populær: 74, kilder: ['nyheter'],
  valg: [
    { id: 'ro', navn: 'Ro: bare tre saker om dagen', slag: 'bryter', standard: false },
    { id: 'kilder', navn: 'Kilder', slag: 'fra', kilde: 'nyhetskilder', flere: true },
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'liste', mulige: [{ v: 'liste', navn: 'Overskrifter' }, { v: 'stort', navn: 'Én sak med stort bilde' }] },
    { id: 'skjul', navn: 'Skjul saker med ordene', slag: 'tekst', hint: 'sport, kjendis' }, { id: 'loft', navn: 'Vis først saker med ordene', slag: 'tekst', hint: 'jernbane, tog' },
    { id: 'bilder', navn: 'Bilder', slag: 'bryter', standard: true }, { id: 'antall', navn: 'Antall saker', slag: 'tall', min: 3, maks: 30, standard: 10 },
    { id: 'bytt', navn: 'Bytter sak hvert', slag: 'tall', min: 10, maks: 300, steg: 5, enhet: 'sekund', standard: 20 }, { id: 'egen', navn: 'Egen RSS-adresse', slag: 'tekst', hint: 'https://' },
  ],
  Flis,
};
