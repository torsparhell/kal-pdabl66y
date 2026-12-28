import { type ReactNode, useEffect, useState } from 'react';
import { Pressable, View } from 'react-native';
import { WebView } from 'react-native-webview';
import { useNa } from '../nyeFliser';
import { bryter, DAG, dagerMellom, dagnavn, Data, ett, FELLESVALG, FYLL, farger, FLISFARGE, kl, langDato, merInnhold, midnatt, nar, om, type Props, type Rad, Rader, Ramme, Ring, Stor, Stolpe, Sym, TIME, Tx, UKEDAG, useTema, v, VAKTFARGE, VAKTNAVN, varighet } from './deler-kjente1';
import { useKilde, type Vakt } from './data';
import type { FlisType } from './typer';

type Oppgave = NonNullable<Vakt['oppgaver']>[number];
/** Samme regler som i Swift: ikke «Dagsverk N», ikke linja som gjentar vakttiden, ikke «Varighet», ingen klokkeslett i lista */
export function dagslinje(s: string) {
  let l = s.replace(/^[•\s]+/, '').trim();
  if (/^dagsverk\s+\S+$/i.test(l) || /^varighet\b/i.test(l) || /^\d{1,2}:\d{2}(\s+[A-ZÆØÅ]+)?\s*[–-]\s*\d{1,2}:\d{2}(\s+[A-ZÆØÅ]+)?$/.test(l)) return null;
  l = l.replace(/\(?(\bkl\.?\s*)?\b\d{1,2}:\d{2}(\s*[–-]\s*\d{1,2}:\d{2})?\b\)?/gi, '').replace(/\s{2,}/g, ' ').replace(/^[\s,·:–-]+|[\s,·:–-]+$/g, '');
  return l || null;
}
const erTog = (s: string) => /^(tog\s+)?\d{3,5}[a-z]?$/i.test(s);
const punkter = (w: Vakt): Oppgave[] => (w.oppgaver ?? []).flatMap((o) => { const t = dagslinje(o.tekst || o.sted || ''); return t ? [{ ...o, tekst: t }] : []; });

function Topp({ w, na, sluttid, str }: { w: Vakt; na: number; sluttid: string; str: number }) {
  const tid = sluttid === 'linje' ? `${kl(w.start)} – ${kl(w.slutt)}` : kl(w.start), dag = nar(w.start, na);
  // På én linje når det får plass, ellers dagen over klokkeslettet
  return `${dag} ${tid}`.length <= 16 ? <Tx s={str} w="800" fast numberOfLines={1} adjustsFontSizeToFit style={{ fontVariant: ['tabular-nums'] }}>{`${dag} ${tid}`}</Tx>
    : <View><Tx s={str * 0.8} w="800" fast>{dag}</Tx><Tx s={str * 1.1} w="800" fast numberOfLines={1} adjustsFontSizeToFit style={{ fontVariant: ['tabular-nums'] }}>{tid}</Tx></View>;
}

/** Oppgavene som perler på en linje. Tog står i fet skrift. */
function Perler({ w, na, str = 16, maks = 99, tider }: { w: Vakt; na: number; str?: number; maks?: number; tider?: boolean }) {
  const t = useTema(), alle = punkter(w).slice(0, maks);
  const rader: Rad[] = alle.map((o, i) => {
    const ferdig = !!alle[i + 1]?.tid && alle[i + 1].tid! <= na, naa = !!o.tid && o.tid <= na && !ferdig && w.slutt > na;
    return { id: String(i), rad: (
      <View style={{ flexDirection: 'row', gap: 10, opacity: ferdig ? 0.55 : 1 }}>
        {tider ? <Tx s={str} w="700" style={{ width: str * 3.2, fontVariant: ['tabular-nums'] }}>{o.tid ? kl(o.tid) : ''}</Tx> : null}
        <View style={{ alignItems: 'center', width: 14 }}>
          {i ? <View style={{ position: 'absolute', top: -str * 0.4, height: str * 0.6, width: 2, backgroundColor: t.svak, opacity: 0.6 }} /> : null}
          <View style={{ width: naa ? 14 : 10, height: naa ? 14 : 10, borderRadius: 7, marginTop: str * 0.36, backgroundColor: naa ? '#FFC24B' : t.tekst }} />
          {i < alle.length - 1 ? <View style={{ position: 'absolute', top: str * 0.36 + 13, bottom: 0, width: 2, backgroundColor: t.svak, opacity: 0.6 }} /> : null}
        </View>
        <View style={{ flex: 1 }}><Tx s={str} w={erTog(o.tekst) ? '800' : '600'}>{erTog(o.tekst) && !/^tog/i.test(o.tekst) ? `Tog ${o.tekst}` : o.tekst}</Tx>{o.sted && o.sted !== o.tekst ? <Tx s={str - 2} svak>{o.sted}</Tx> : null}</View>
      </View>
    ) };
  });
  return <Rader rader={rader} mellom={str * 0.4} />;
}

/** Fra vekking til vakta er ferdig */
function Stripe({ w, na, vekk, gaa, b, liten }: { w: Vakt; na: number; vekk?: number; gaa?: number; b: number; liten?: boolean }) {
  const t = useTema(), fra = Math.min(vekk ?? w.start, gaa ?? w.start, w.start) - TIME / 2, til = w.slutt + TIME / 2, x = (ms: number) => ((Math.min(til, Math.max(fra, ms)) - fra) / (til - fra)) * b;
  const merker = [vekk && { ms: vekk, navn: 'Vekking' }, gaa && { ms: gaa, navn: 'Gå' }, { ms: w.start, navn: 'Oppmøte' }, { ms: w.slutt, navn: 'Ferdig' }].filter((q): q is { ms: number; navn: string } => !!q);
  const bred = liten ? 62 : 74, siste = merker.length - 1;
  // Merker tett på hverandre skyves fra hverandre, så de aldri dekker hverandre
  const plass = merker.map((m) => Math.min(b - bred, Math.max(0, x(m.ms) - bred / 2)));
  for (let i = 1; i <= siste; i++) plass[i] = Math.max(plass[i], plass[i - 1] + bred);
  for (let i = siste, tak = b - bred; i >= 0; i--, tak -= bred) plass[i] = Math.min(plass[i], tak);
  return (
    <View style={{ width: b, height: liten ? 62 : 74 }}>
      <View style={{ position: 'absolute', left: 0, right: 0, top: 6, height: 14, borderRadius: 7, backgroundColor: t.strek }} />
      <View style={{ position: 'absolute', left: x(w.start), width: x(w.slutt) - x(w.start), top: 6, height: 14, borderRadius: 7, backgroundColor: t.tekst }} />
      {na > fra && na < til ? <View style={{ position: 'absolute', left: x(na) - 3, top: 0, width: 6, height: 26, borderRadius: 3, backgroundColor: '#FFC24B' }} /> : null}
      {merker.map((m, i) => <View key={m.navn} style={{ position: 'absolute', left: plass[i], width: bred, top: 26, alignItems: plass[i] < 4 ? 'flex-start' : plass[i] > b - bred - 4 ? 'flex-end' : 'center' }}><Tx s={liten ? 15 : 17} w="700" fast>{kl(m.ms)}</Tx><Tx s={13} svak fast>{m.navn}</Tx></View>)}
    </View>
  );
}

/** De neste sju dagene */
function Uke({ vakter, na, liten, hoyde }: { vakter: Vakt[]; na: number; liten?: boolean; hoyde?: number }) {
  const t = useTema(), dager = Array.from({ length: 7 }, (_, i) => { const d = midnatt(na, i); return { d, w: vakter.find((x) => midnatt(x.start) === d) }; });
  if (liten) return (
    <View style={{ flexDirection: 'row', gap: 5, height: hoyde }}>{dager.map(({ d, w }) => (
      <View key={d} accessibilityLabel={`${dagnavn(d, na)}: ${w ? VAKTNAVN[w.slag] + ' ' + kl(w.start) : 'ingen vakt'}`} style={{ flex: 1, borderRadius: 12, alignItems: 'center', justifyContent: 'center', gap: 2, backgroundColor: w ? VAKTFARGE[w.slag][1] : t.flate, borderWidth: w ? 1 : 0, borderColor: 'rgba(255,255,255,.45)' }}>
        <Tx s={14} fast w="600" farge={w ? '#fff' : t.svak}>{UKEDAG[new Date(d).getDay()].slice(0, 2)}</Tx><Tx s={19} fast w="800" farge={w ? '#fff' : t.svak}>{new Date(d).getDate()}</Tx>{w ? <Tx s={12} fast w="600" farge="#fff">{kl(w.start)}</Tx> : null}
      </View>
    ))}</View>
  );
  return <Rader mellom={6} rader={dager.map(({ d, w }) => ({ id: String(d), rad: (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 40 }}>
      <View style={{ width: 8, height: 34, borderRadius: 4, backgroundColor: w ? VAKTFARGE[w.slag][1] : t.strek, borderWidth: w ? 1 : 0, borderColor: 'rgba(255,255,255,.5)' }} />
      <Tx s={18} w="600" style={{ width: 96 }}>{dagerMellom(na, d) < 2 ? dagnavn(d, na) : Stor(UKEDAG[new Date(d).getDay()])}</Tx>
      <Tx s={18} w={w ? '700' : '400'} svak={!w} style={{ flex: 1, fontVariant: ['tabular-nums'] }}>{w ? `${kl(w.start)}–${kl(w.slutt)}` : 'Ingen vakt'}</Tx>
    </View>
  ) }))} />;
}

/** Hele Dagsverk-skjermen fra Jobb. Ingen skript kjøres og ingen lenker åpnes. */
function DagsverkHtml({ html }: { html: string }) {
  const side = `<!doctype html><html lang="nb"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><style>a,button{pointer-events:none}</style></head><body style="margin:0">${html}</body></html>`;
  return <WebView source={{ html: side }} originWhitelist={['about:*']} javaScriptEnabled={false} incognito dataDetectorTypes="none" onShouldStartLoadWithRequest={(r) => r.url.startsWith('about:')} style={{ flex: 1, backgroundColor: 'transparent' }} />;
}

function Jobb(p: Props) {
  const na = useNa(60000), k = useKilde('vakter'), html = useKilde('dagsverk'), alle = (k.data ?? []).filter((w) => w.slutt > na).sort((a, b) => a.start - b.start), w = alle[0];
  const dato = (ms: number) => { const d = new Date(ms); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; };
  const skjerm = (x?: Vakt) => (x && html.data ? (html.data as Record<string, string>)[dato(x.start)] : undefined);
  // Store fliser med Dagsverk-skjermen får lys bunn, som i dag
  const lys = v(p, 'stil', 'standard') === 'standard' && !p.stor && p.b >= 2 && p.h >= 3 && !!skjerm(w);
  return (
    <Ramme p={p} tittel="Jobb" ikon="tram.fill" farger={v(p, 'vaktfarge', false) && w ? VAKTFARGE[w.slag] : FLISFARGE.jobb} bunn={lys ? 'system' : undefined} standard="livlig">
      <Data k={k} navn="vakter" p={p} ikon="tram.fill" viser="Neste vakt" koble="Åpne Jobb på telefonen, så kommer vaktene hit.">{() => (w ? <Innhold p={p} na={na} alle={alle} w={w} skjerm={skjerm} /> : <Tx s={20} w="600">Ingen vakter i kalenderen framover</Tx>)}</Data>
    </Ramme>
  );
}

function Innhold({ p, na, alle, w, skjerm }: { p: Props; na: number; alle: Vakt[]; w: Vakt; skjerm: (w?: Vakt) => string | undefined }) {
  const t = useTema(), stil = v(p, 'stil', 'standard'), sluttid = v(p, 'sluttid', 'nederst'), lav = p.h === 1 && !p.stor, W = p.bredde - 32, H = p.hoyde - 32 - (p.visTittel ? 28 : 0);
  const [valgt, sett] = useState(w.id);
  useEffect(() => { if (!p.stor || !alle.some((x) => x.id === valgt)) sett(w.id); }, [p.stor, w.id]);
  const vm = v(p, 'vekking', 0), gm = v(p, 'gaa', 0), tider = (x: Vakt) => ({ vekk: vm ? x.start - vm * 60000 : undefined, gaa: gm ? x.start - gm * 60000 : undefined }), tw = tider(w);
  const paa = w.start <= na, igjen = paa ? w.slutt - na : w.start - na;
  const morgen = [tw.vekk && tw.vekk > na && `Vekking ${kl(tw.vekk)}`, tw.gaa && tw.gaa > na && `gå ${kl(tw.gaa)}`].filter(Boolean).join(', ');
  const til = sluttid === 'nederst' ? <Tx s={14} svak style={{ fontVariant: ['tabular-nums'] }}>{`til ${kl(w.slutt)}`}</Tx> : null;
  const endret = (w as Vakt & { endret?: boolean }).endret ? <View style={{ flexDirection: 'row', alignItems: 'center', gap: 7 }}><Sym navn="exclamationmark.triangle.fill" str={17} farge="#FFB340" /><Tx s={17} w="700" farge="#FFB340">Endret i TPO</Tx></View> : null;
  // Første hele dag uten vakt, også når en nattevakt slutter den dagen. Bare så langt vaktene er lagt ut.
  const ledig = (i: number) => !alle.some((x) => x.start < midnatt(na, i + 1) && x.slutt > midnatt(na, i)), sisteKjent = Math.max(...alle.map((x) => x.slutt));
  let fri = 0;
  while (fri < 60 && !ledig(fri)) fri++;
  let friSlutt = fri;
  while (friSlutt < fri + 30 && ledig(friSlutt) && midnatt(na, friSlutt) < sisteKjent) friSlutt++;
  const friKjent = midnatt(na, fri) < sisteKjent;

  if (p.stor) {
    const x = alle.find((q) => q.id === valgt) ?? w, tx = tider(x), h = skjerm(x);
    return (
      <View style={{ flex: 1, flexDirection: 'row', gap: 24 }}>
        <View style={{ flex: 1, gap: 14 }}>
          {h ? <View style={{ flex: 1, borderRadius: 20, overflow: 'hidden', backgroundColor: '#fff' }}><DagsverkHtml html={h} /></View> : (
            <>
              <View style={{ flexDirection: 'row', alignItems: 'flex-end', gap: 18 }}>
                <Tx s={76} w="800" fast style={{ fontVariant: ['tabular-nums'], lineHeight: 80 }}>{kl(x.start)}</Tx>
                <View style={{ flex: 1, paddingBottom: 8 }}><Tx s={22} w="700">{`Oppmøte ${dagnavn(x.start, na).toLowerCase()}`}</Tx><Tx s={18} svak>{`Ferdig ${kl(x.slutt)} · ${varighet(x.slutt - x.start)}`}</Tx></View>
              </View>
              {x.id === w.id ? endret : null}<Stripe w={x} na={na} {...tx} b={W * 0.64} />
              {punkter(x).length ? <Perler w={x} na={na} str={21} tider={punkter(x).some((o) => o.tid)} /> : <Tx s={18} svak>Oppgavene kommer når dagsverket er lagt ut.</Tx>}
            </>
          )}
        </View>
        <View style={{ width: W * 0.32, gap: 10 }}>
          <Tx s={19} w="700">{paa ? `Ferdig om ${varighet(igjen)}` : `${varighet(w.start - na)} til neste vakt`}</Tx>
          {friKjent ? <Tx s={16} svak>{fri === 0 ? 'Fri i dag' : `Neste fridag: ${dagnavn(midnatt(na, fri), na).toLowerCase()}`}</Tx> : null}
          <Rader mellom={8} rader={alle.slice(0, 10).map((q) => ({ id: q.id, rad: (
            <Pressable onPress={() => sett(q.id)} accessibilityRole="button" accessibilityState={{ selected: q.id === x.id }} accessibilityLabel={`${langDato(q.start)} ${kl(q.start)}`} style={({ pressed }) => [{ minHeight: 58, borderRadius: 16, paddingHorizontal: 14, paddingVertical: 8, flexDirection: 'row', alignItems: 'center', gap: 12, backgroundColor: q.id === x.id ? 'rgba(255,255,255,.92)' : t.flate }, pressed && { opacity: 0.6 }]}>
              <View style={{ width: 10, height: 38, borderRadius: 5, backgroundColor: VAKTFARGE[q.slag][1], borderWidth: 1, borderColor: 'rgba(255,255,255,.5)' }} />
              <View style={{ flex: 1 }}><Tx s={18} w="700" farge={q.id === x.id ? '#1D1B4A' : undefined}>{dagnavn(q.start, na)}</Tx><Tx s={16} farge={q.id === x.id ? '#4A487A' : t.svak} style={{ fontVariant: ['tabular-nums'] }}>{`${VAKTNAVN[q.slag]} ${kl(q.start)}–${kl(q.slutt)}`}</Tx></View>
            </Pressable>
          ) }))} />
        </View>
      </View>
    );
  }
  // På brede fliser står uka til høyre for det valgte utseendet
  const medUken = (n: ReactNode) => (p.b > 1 ? <View style={{ flex: 1, flexDirection: 'row', gap: 26 }}><View style={{ flex: 1 }}>{n}</View><View style={{ width: W * 0.48, justifyContent: 'center' }}><Uke vakter={alle} na={na} liten={lav} hoyde={lav ? H : undefined} /></View></View> : n), B = p.b > 1 ? W * 0.52 - 26 : W;
  if (stil === 'nedtelling') {
    const mest = paa ? w.slutt - w.start : DAG, str = lav ? H : Math.min(B, H * 0.55, 240);
    const ring = <Ring str={str} andel={1 - Math.min(1, igjen / mest)} tykk={str / 11}><Tx s={str * 0.19} w="800" fast style={{ textAlign: 'center' }}>{varighet(igjen).replace(/ (?=\d+ min)/, '\n')}</Tx></Ring>;
    const tekst = <View style={{ flex: lav ? 1 : undefined, gap: 3 }}><Tx s={lav ? 20 : 25} w="800">{paa ? 'til du er ferdig' : 'til oppmøte'}</Tx><Tx s={lav ? 16 : 18} svak>{`${dagnavn(w.start, na)} ${kl(w.start)}–${kl(w.slutt)}`}</Tx>{morgen ? <Tx s={lav ? 15 : 17} svak>{Stor(morgen)}</Tx> : null}</View>;
    return medUken(lav ? <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 18 }}>{ring}{tekst}</View> : <View style={{ flex: 1, justifyContent: 'center', gap: 16 }}><View style={{ alignItems: 'center' }}>{ring}</View>{tekst}</View>);
  }
  if (stil === 'tidslinje') return medUken(<View style={{ flex: 1, gap: lav ? 6 : 14, justifyContent: lav ? 'center' : 'flex-start' }}><Topp w={w} na={na} sluttid="skjul" str={lav ? 26 : 32} /><Stripe w={w} na={na} {...tw} b={B} liten />{lav ? null : <Perler w={w} na={na} />}</View>);
  if (stil === 'strekning') return medUken(<View style={{ flex: 1, gap: 8 }}><Topp w={w} na={na} sluttid="skjul" str={lav ? 23 : 28} /><Perler w={w} na={na} str={lav ? 15 : 18} tider={!lav && punkter(w).some((o) => o.tid)} /></View>);
  if (stil === 'uke') return lav ? <Uke vakter={alle} na={na} liten hoyde={H} /> : <View style={{ flex: 1, gap: 10 }}>{p.h > 2 ? <Topp w={w} na={na} sluttid="skjul" str={28} /> : null}<Uke vakter={alle} na={na} liten={p.h === 2 && p.b > 1} hoyde={p.h === 2 ? H - 10 : undefined} /></View>;
  if (stil === 'fri') return (
    <View style={{ flex: 1, justifyContent: lav ? 'center' : 'flex-start', gap: 4 }}>
      {friKjent ? <><Tx s={lav ? 34 : 48} w="800" fast numberOfLines={1} adjustsFontSizeToFit>{fri === 0 ? 'Fri i dag' : fri === 1 ? 'Fri i morgen' : `Fri om ${fri} dager`}</Tx><Tx s={lav ? 17 : 20} svak>{`${langDato(midnatt(na, fri))}${friSlutt - fri > 1 ? `, ${friSlutt - fri} dager på rad` : ''}`}</Tx></> : <Tx s={22} w="700">Ingen fridag i vaktene som er lagt ut</Tx>}
      {lav ? <Tx s={16} svak>{`Neste vakt: ${nar(w.start, na).toLowerCase()} ${kl(w.start)}`}</Tx> : <View style={{ flex: 1, marginTop: 14 }}><Uke vakter={alle} na={na} liten={p.h === 2} hoyde={p.h === 2 ? Math.min(120, H - 110) : undefined} /></View>}
    </View>
  );
  const h = skjerm(w);
  if (h && p.b >= 2 && p.h >= 3) return <><Topp w={w} na={na} sluttid={sluttid} str={30} /><View style={{ flex: 1 }}><DagsverkHtml html={h} /></View>{til}</>;
  // Brede fliser får uka ved siden av, og høye får den nederst
  const mer = merInnhold(p), liste = punkter(w).length ? <Perler w={w} na={na} str={lav ? 14 : 17} maks={mer && p.h > 2 ? 9 : 5} /> : null;
  if (mer && p.b > 1) return medUken(<View style={{ flex: 1, gap: 6 }}><Topp w={w} na={na} sluttid={sluttid} str={32} />{endret}{morgen ? <Tx s={15} w="600" svak>{Stor(morgen)}</Tx> : null}<View style={{ flex: 1 }}>{liste}</View>{til}</View>);
  return (
    <>
      <Topp w={w} na={na} sluttid={sluttid} str={p.b > 1 ? 36 : 29} />{endret}
      {morgen ? <Tx s={15} w="600" svak>{Stor(morgen)}</Tx> : null}
      {liste ? <View style={{ flex: 1, paddingTop: 2 }}>{liste}</View> : <View style={{ flex: 1, justifyContent: 'center', gap: 7 }}><Tx s={18} w="600">{paa ? `Ferdig om ${varighet(igjen)}` : om(w.start, na)}</Tx><Stolpe andel={1 - Math.min(1, igjen / (paa ? w.slutt - w.start : DAG))} /></View>}
      {mer && p.h > 2 ? <Uke vakter={alle} na={na} liten hoyde={84} /> : null}
      {til}
    </>
  );
}

const flis: FlisType = {
  type: 'jobb', navn: 'Jobb', ikon: 'tram.fill', farge: '#8A4AAD', under: 'Neste vakt og hele dagsverket', kategori: 'Jobb og reise', b: 1, h: 2, populær: 49, kunTor: true, kilder: ['vakter'],
  valg: [
    ett('stil', 'Utseende', 'standard', [['standard', 'Vanlig'], ['nedtelling', 'Nedtelling'], ['tidslinje', 'Tidslinje'], ['strekning', 'Togruta'], ['uke', 'Neste sju dager'], ['fri', 'Neste fridag']]),
    { id: 'vekking', navn: 'Vekking før oppmøte', slag: 'tall', min: 0, maks: 240, steg: 5, enhet: 'min', standard: 0 }, { id: 'gaa', navn: 'Gå hjemmefra før oppmøte', slag: 'tall', min: 0, maks: 180, steg: 5, enhet: 'min', standard: 0 },
    bryter('vaktfarge', 'Farge etter tidlig, sen eller natt'), farger('livlig'), FYLL, ett('sluttid', 'Sluttid', 'nederst', [['nederst', 'Nederst'], ['skjul', 'Skjul'], ['linje', 'På samme linje']]), ...FELLESVALG,
  ],
  Flis: Jobb,
};
export default flis;
