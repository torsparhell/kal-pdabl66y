import { useEffect, useRef, useState } from 'react';
import { Modal, Pressable, ScrollView, StyleSheet, Text, TextInput, useColorScheme, View } from 'react-native';
import { alleInnhold, type Flis, type Innhold, iBruk, innhold, lagreInnhold, les, slettInnhold, velgDato } from './bro';
import { FARGER, Ikon } from './felles';
import { fraDag, dagen, STANDARD } from './nyeFliser';

// Arkene er Apples: grupperte lister, systemskrift og systemets egen arkvisning.

// Samme farger som flisene har på veggen (VeggFarge i HjemView.swift), så lista ser lik ut for nye og gamle (Tor 28.12.2026)
const APP: Record<string, [ikon: string, farge: string]> = {
  klokke: ['clock.fill', '#383D7A'], vaer: ['cloud.sun.fill', '#2F7FC1'], gjoremal: ['checkmark.circle.fill', '#2E8B57'], husarbeid: ['sparkles', '#1F9D8A'],
  kalender: ['calendar', '#C2410C'], prikkalender: ['calendar.day.timeline.left', '#D32F2F'], brev: ['envelope.fill', '#1F87D1'], handle: ['cart.fill', '#339954'],
  beskjed: ['message.fill', '#DB4D87'], bilder: ['photo.on.rectangle.angled', '#A03BB0'], jobb: ['tram.fill', '#8A4AAD'], sparemal: ['target', '#E85454'],
  formue: ['chart.line.uptrend.xyaxis', '#0A8278'], budsjett: ['creditcard.fill', '#7554CC'], smarthus: ['lightbulb.fill', '#CC8014'],
  huske: ['pin.fill', '#40708C'], spotify: ['music.note', '#AE3D57'],
};

function useFarger() {
  const m = useColorScheme() === 'dark';
  return m ? { bak: '#1C1C1E', rad: '#2C2C2E', tekst: '#fff', svak: '#98989F', strek: '#3D3D41', bla: '#4193FF' }
    : { bak: '#F2F2F7', rad: '#fff', tekst: '#000', svak: '#6C6C70', strek: '#D8D8DC', bla: '#0066D6' };
}

function Ark({ tittel, lukk, children }: { tittel: string; lukk: () => void; children: React.ReactNode }) {
  const f = useFarger();
  return (
    <Modal visible animationType="slide" presentationStyle="pageSheet" onRequestClose={lukk} supportedOrientations={['portrait', 'landscape']}>
      <View style={{ flex: 1, backgroundColor: f.bak }}>
        <View style={st.topp}>
          <View style={{ width: 90 }} />
          <Text style={[st.tittel, { color: f.tekst }]}>{tittel}</Text>
          <Pressable onPress={lukk} accessibilityRole="button" style={{ width: 90, minHeight: 44, alignItems: 'flex-end', justifyContent: 'center' }}>
            <Text style={{ color: f.bla, fontSize: 17, fontWeight: '600' }}>Ferdig</Text>
          </Pressable>
        </View>
        <ScrollView contentContainerStyle={{ padding: 16, paddingBottom: 60, gap: 24 }} keyboardShouldPersistTaps="handled" automaticallyAdjustKeyboardInsets>{children}</ScrollView>
      </View>
    </Modal>
  );
}

function Gruppe({ navn, children }: { navn?: string; children: React.ReactNode }) {
  const f = useFarger();
  const barn = (Array.isArray(children) ? children.flat() : [children]).filter(Boolean);
  if (!barn.length) return null;
  return (
    <View style={{ gap: 7 }}>
      {navn ? <Text style={{ color: f.svak, fontSize: 15, fontWeight: '600', paddingHorizontal: 16 }}>{navn}</Text> : null}
      <View style={{ backgroundColor: f.rad, borderRadius: 24, borderCurve: 'continuous', overflow: 'hidden' }}>
        {barn.map((b, i) => <View key={i} style={i ? { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: f.strek } : null}>{b}</View>)}
      </View>
    </View>
  );
}

function Rad({ ikon, farge, navn, under, trykk, hoyre }: { ikon: string; farge?: string; navn: string; under?: string; trykk: () => void; hoyre?: React.ReactNode }) {
  const f = useFarger();
  return (
    <View style={st.rad}>
      <Pressable onPress={trykk} accessibilityRole="button" style={({ pressed }) => [st.rad, { flex: 1, paddingHorizontal: 0 }, pressed && { opacity: 0.5 }]}>
        <View style={{ width: 32, height: 32, borderRadius: 9, backgroundColor: farge ?? '#636366', alignItems: 'center', justifyContent: 'center' }}><Ikon navn={ikon} str={18} /></View>
        <View style={{ flex: 1, paddingVertical: 8 }}>
          <Text style={{ color: f.tekst, fontSize: 17 }}>{navn}</Text>
          {under ? <Text style={{ color: f.svak, fontSize: 15 }}>{under}</Text> : null}
        </View>
      </Pressable>
      {hoyre}
    </View>
  );
}

const NYE: { navn: string; under?: string; i: Innhold }[] = [
  { navn: 'Nedtelling', under: 'Konfetti når dagen kommer', i: { type: 'nedtelling', navn: '', hilsen: '' } },
  { navn: 'Husarbeid', under: 'Egen liste, ikke koblet til Gjøreliste', i: { type: 'liste', navn: 'Husarbeid', rader: ['Støvsuge', 'Vaske badet', 'Rydde kjøkkenet', 'Ta ut søppel'].map((tekst, n) => ({ id: 'h' + n, tekst, ferdig: false })) } },
  { navn: 'Handle', under: 'Egen liste, ikke koblet til handlelista', i: { type: 'liste', navn: 'Handle', rader: [] } },
  { navn: 'Tom liste', i: { type: 'liste', navn: '', rader: [] } },
  { navn: 'Notat', i: { type: 'notat', tekst: '' } },
  { navn: 'Kjøkkentimer', i: { type: 'timer', lengde: 12 * 60000 } },
  { navn: 'Gjestenett', under: 'QR-kode til wifi', i: { type: 'gjestenett' } },
];

export function LeggTilArk({ paa, lukk, ny, fraFor, app }: { paa: Flis[]; lukk: () => void; ny: (i: Innhold) => void; fraFor: (id: string) => void; app: (type: string) => void }) {
  const t = les();
  const f = useFarger();
  const brukt = new Set(paa.map((p) => p.id));
  const [, tegn] = useState(0);
  return (
    <Ark tittel="Legg til" lukk={lukk}>
      <Gruppe navn="Nytt">{NYE.map((n) => <Rad key={n.navn} ikon={STANDARD[n.i.type].ikon} farge={STANDARD[n.i.type].farge} navn={n.navn} under={n.under} trykk={() => ny(n.i)} />)}</Gruppe>
      <Gruppe navn="Tatt bort før">
        {alleInnhold().filter(([id, i]) => !brukt.has(id) && STANDARD[i.type]).map(([id, i]) => (
          <Rad key={id} ikon={STANDARD[i.type].ikon} farge={i.farge ?? STANDARD[i.type].farge} navn={i.navn || i.tekst || STANDARD[i.type].navn} trykk={() => fraFor(id)}
            hoyre={iBruk(id) ? undefined : <Pressable accessibilityRole="button" accessibilityLabel="Slett for godt" hitSlop={10} onPress={() => { slettInnhold(id); tegn((x) => x + 1); }}><Ikon navn="trash" str={20} farge={f.svak} /></Pressable>} />
        ))}
      </Gruppe>
      <Gruppe navn="Fra appene">
        {t.typer.filter((x) => !brukt.has(x.type) && (t.profil === 'Tor' || !x.kunTor) && (!x.kunNaer || t.naer)).map((x) => <Rad key={x.type} ikon={APP[x.type]?.[0] ?? 'square.grid.2x2'} farge={APP[x.type]?.[1]} navn={x.navn} trykk={() => app(x.type)} />)}
      </Gruppe>
    </Ark>
  );
}

export function EndreArk({ id, lukk }: { id: string; lukk: () => void }) {
  const f = useFarger();
  const i = innhold(id);
  if (!i) return null;
  const S = STANDARD[i.type];
  return (
    <Ark tittel={S.navn} lukk={lukk}>
      <Gruppe>
        <Felt id={id} felt="navn" navn="Navn" hint={S.navn} />
        {i.type === 'nedtelling' ? (
          <Pressable accessibilityRole="button" style={st.rad} onPress={async () => {
            const v = await velgDato(i.dato ? fraDag(i.dato).getTime() : Date.now());
            lagreInnhold(id, { dato: dagen(new Date(v)) });
          }}>
            <Text style={[st.navn, { color: f.tekst }]}>Dato</Text>
            <Text style={{ color: f.bla, fontSize: 17, flex: 1 }}>{i.dato ? fraDag(i.dato).toLocaleDateString('nb-NO', { day: 'numeric', month: 'long', year: 'numeric' }) : 'Velg dato'}</Text>
          </Pressable>
        ) : null}
        {i.type === 'nedtelling' ? <Felt id={id} felt="hilsen" navn="På dagen" hint="Gratulerer!" /> : null}
        {i.type === 'notat' ? <Felt id={id} felt="tekst" navn="Tekst" hint="Skriv her" flere /> : null}
        {i.type === 'gjestenett' ? <Felt id={id} felt="nett" navn="Nett" hint="Navnet på wifi" fast /> : null}
        {i.type === 'gjestenett' ? <Felt id={id} felt="passord" navn="Passord" hint="Tomt hvis nettet er åpent" fast /> : null}
      </Gruppe>
      {i.type === 'liste' && i.rader?.length ? (
        <Gruppe navn="Punkter">
          {i.rader.map((r) => (
            <View key={r.id} style={st.rad}>
              <TextInput defaultValue={r.tekst} style={{ flex: 1, minHeight: 44, fontSize: 17, color: f.tekst }} accessibilityLabel="Punkt"
                onChangeText={(tekst) => lagreInnhold(id, { rader: innhold(id)!.rader!.map((x) => (x.id === r.id ? { ...x, tekst } : x)) })} />
              <Pressable accessibilityRole="button" accessibilityLabel={`Slett ${r.tekst}`} hitSlop={10} onPress={() => lagreInnhold(id, { rader: innhold(id)!.rader!.filter((x) => x.id !== r.id) })}>
                <Ikon navn="minus.circle" str={22} farge={f.svak} />
              </Pressable>
            </View>
          ))}
          {i.rader.some((r) => r.ferdig) ? (
            <Pressable style={st.rad} accessibilityRole="button" onPress={() => lagreInnhold(id, { rader: innhold(id)!.rader!.map((x) => ({ ...x, ferdig: false })) })}>
              <Text style={{ color: f.bla, fontSize: 17 }}>Fjern alle avkryssinger</Text>
            </Pressable>
          ) : null}
        </Gruppe>
      ) : null}
      <Gruppe navn="Farge">
        <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 14, padding: 16 }}>
          {FARGER.map((c, n) => (
            <Pressable key={c} accessibilityRole="button" accessibilityLabel={`Farge ${n + 1}`} accessibilityState={{ selected: (i.farge ?? S.farge) === c }} onPress={() => lagreInnhold(id, { farge: c })}
              style={{ width: 44, height: 44, borderRadius: 22, backgroundColor: c, alignItems: 'center', justifyContent: 'center' }}>
              {(i.farge ?? S.farge) === c ? <Ikon navn="checkmark" str={20} /> : null}
            </Pressable>
          ))}
        </View>
      </Gruppe>
    </Ark>
  );
}

/** Lagres mens han skriver, og med en gang arket lukkes */
function Felt({ id, felt, navn, hint, flere, fast }: { id: string; felt: 'navn' | 'hilsen' | 'tekst' | 'nett' | 'passord'; navn: string; hint: string; flere?: boolean; fast?: boolean }) {
  const f = useFarger();
  const venter = useRef<string | null>(null);
  const ur = useRef<ReturnType<typeof setTimeout>>(undefined);
  const skyll = () => { clearTimeout(ur.current); if (venter.current !== null) { lagreInnhold(id, { [felt]: venter.current }); venter.current = null; } };
  useEffect(() => skyll, []);
  return (
    <View style={[st.rad, flere && { alignItems: 'flex-start' }]}>
      <Text style={[st.navn, { color: f.tekst }, flere && { paddingTop: 12 }]}>{navn}</Text>
      <TextInput defaultValue={innhold(id)?.[felt] ?? ''} placeholder={hint} placeholderTextColor={f.svak} multiline={flere}
        autoCapitalize={fast ? 'none' : 'sentences'} autoCorrect={!fast} onBlur={skyll}
        onChangeText={(v) => { venter.current = v; clearTimeout(ur.current); ur.current = setTimeout(skyll, 500); }}
        style={[{ flex: 1, minHeight: 44, fontSize: 17, color: f.tekst }, flere && { minHeight: 130, paddingTop: 12 }]} accessibilityLabel={navn} />
    </View>
  );
}

const st = StyleSheet.create({
  topp: { flexDirection: 'row', alignItems: 'center', paddingHorizontal: 16, paddingTop: 10 },
  tittel: { flex: 1, textAlign: 'center', fontSize: 17, fontWeight: '600' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 12, minHeight: 52, paddingHorizontal: 16 },
  navn: { fontSize: 17, width: 90 },
});
