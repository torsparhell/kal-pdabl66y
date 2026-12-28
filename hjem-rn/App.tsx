import * as Haptics from 'expo-haptics';
import { Component, type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { type LayoutChangeEvent, PanResponder, Pressable, StyleSheet, View } from 'react-native';
import { EndreArk, LeggTilArk } from './ark';
import { alleInnhold, andreOppsett, be, type Flis, fliser, husk, innhold, type Innhold, lagreFliser, lagreInnhold, les, nyId, si, start, storValg, useTilstand, utfort } from './bro';
import { Bevegelse, type Runde, useRolig } from './bevegelse';
import { Ikon, Knapp, T } from './felles';
import { koble, useKobling } from './koble';
import { Konfetti } from './konfetti';
import { dagen, NyFlis, STANDARD, useNa } from './nyeFliser';
import { Topp } from './topp';

// Veggen i React Native (Tor 28.12.2026): nye funksjoner kan komme over nett. De ekte flisene (Gjøreliste, Almanakk osv.)
// tegnes av Swift under dette laget, der vi har satt av plass (RNBro.swift).

const TOPP = 52, STOR_TID = 15 * 60000;
const LUFT = 10, KOL = 3, RAD = 4;
/** Flisene med egen knapp øverst til høyre (listeknappen i Spotify, pluss på listene): der står Maksimer til venstre for den */
const storHoyre = (f: Flis) => ((f.type === 'spotify' && f.b * f.h > 1) || f.type === 'handle' || f.type === 'huske' ? 48 : 0);
/** Størrelsen en flis fra appen får med ett trykk i «Legg til». Mangler den her: 1 × 2. */
const APPSTR: Record<string, [number, number]> = { klokke: [1, 1], vaer: [1, 1], kalender: [1, 3], prikkalender: [2, 3], jobb: [1, 2], bilder: [1, 2], smart: [1, 2], spotify: [1, 1], formue: [1, 1] };
const erNy = (f: Flis) => !!STANDARD[f.type as Innhold['type']];
const over = (a: Flis, b: Flis) => a.x < b.x + b.b && b.x < a.x + a.b && a.y < b.y + b.h && b.y < a.y + a.h;
const klem = (v: number, a: number, b: number) => Math.min(b, Math.max(a, v));

function ledig(andre: Flis[], b: number, h: number): { x: number; y: number } | null {
  for (let y = 0; y + h <= RAD; y++) for (let x = 0; x + b <= KOL; x++) if (!andre.some((a) => over({ id: '', type: '', x, y, b, h }, a))) return { x, y };
  return null;
}

/** Setter flisa på plass. De den havner oppå, flyttes til ledig sted. Får de ikke plass, gjelder ikke flyttingen. */
function plasser(alle: Flis[], f: Flis): Flis[] | null {
  let ut = [...alle.filter((a) => a.id !== f.id && !over(a, f)), f];
  for (const t of alle.filter((a) => a.id !== f.id && over(a, f)).sort((a, b) => b.b * b.h - a.b * a.h)) {
    const p = ledig(ut, t.b, t.h);
    if (!p) return null;
    ut = [...ut, { ...t, ...p }];
  }
  return ut;
}

/** Ny flis: ønsket størrelse, eller den største som får plass */
function medNy(alle: Flis[], id: string, type: string, b: number, h: number, felt: object = {}): Flis[] | null {
  for (const [bb, hh] of [[b, h], [b, 1], [1, h], [1, 2], [1, 1]]) {
    if (bb > b || hh > h) continue;
    const p = ledig(alle, bb, hh);
    if (p) return [...alle, { ...felt, id, type, ...p, b: bb, h: hh }];
  }
  return null;
}

type Plass = { x: number; y: number; b: number; h: number };

/** De tomme rutene som størst mulige rektangler, aldri oppå hverandre. Et hull formet som en L blir flere. */
export function tomme(alle: Plass[]): Plass[] {
  const tatt = [...alle];
  const fri = (p: Plass) => !tatt.some((a) => a.x < p.x + p.b && p.x < a.x + a.b && a.y < p.y + p.h && p.y < a.y + a.h);
  const ut: Plass[] = [];
  for (;;) {
    let best: Plass | null = null;
    for (let y = 0; y < RAD; y++) for (let x = 0; x < KOL; x++) for (let h = 1; y + h <= RAD; h++) for (let b = 1; x + b <= KOL; b++) {
      const p = { x, y, b, h };
      if (fri(p) && (!best || b * h > best.b * best.h)) best = p;
    }
    if (!best) return ut;
    ut.push(best);
    tatt.push(best);
  }
}

/** Flisa i akkurat den størrelsen: ledig plass først, ellers der de som ligger i veien kan flyttes */
function medStr(alle: Flis[], f: Flis): Flis[] | null {
  const p = ledig(alle, f.b, f.h);
  if (p) return [...alle, { ...f, ...p }];
  for (let y = 0; y + f.h <= RAD; y++) for (let x = 0; x + f.b <= KOL; x++) {
    const ut = plasser(alle, { ...f, x, y });
    if (ut) return ut;
  }
  return null;
}

type Dra = { id: string; dx: number; dy: number; hjorne: boolean };
type Boble = { tekst: string; angre?: () => void };

function Vegg() {
  const t = useTilstand();
  // y: hvor veggen begynner under toppmenyen. Appen måler fra toppen av siden.
  const [mal, settMal] = useState({ b: 0, h: 0, y: 0 });
  const [dra, settDra] = useState<Dra | null>(null);
  const [endre, settEndre] = useState<string | null>(null);
  const [leggTil, settLeggTil] = useState(false);
  /** Den tomme plassen han trykket på. null: «Legg til» øverst, som finner plass selv. */
  const [hit, settHit] = useState<Plass | null>(null);
  const [boble, settBoble] = useState<Boble | null>(null);
  /** Flisa som dekker hele veggen, og når den ble det */
  const [stor, settStor] = useState<{ id: string; tid: number } | null>(null);
  const alle = fliser();
  // Åpningen spilles når veggen bytter mellom Nær og Borte, som på den vanlige veggen
  const rolig = useRolig();
  const sistNaer = useRef<boolean | null>(null), runde = useRef<Runde>({ nr: 0, tid: 0 });
  if (t.klar && sistNaer.current !== t.naer) {
    if (sistNaer.current !== null) runde.current = { nr: runde.current.nr + 1, tid: Date.now() };
    sistNaer.current = t.naer;
  }
  const cb = (mal.b - 2 * LUFT - LUFT * (KOL - 1)) / KOL, ch = (mal.h - LUFT - LUFT * (RAD - 1)) / RAD;

  useEffect(() => { if (t.leggTil) { settHit(null); settLeggTil(true); utfort('leggTil'); } }, [t.leggTil]);
  useEffect(() => {
    if (!boble) return;
    const u = setTimeout(() => settBoble(null), 6000);
    return () => clearTimeout(u);
  }, [boble]);

  const erStor = (f: Flis) => stor?.id === f.id;
  const maksimer = (id: string) => { Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); settStor({ id, tid: Date.now() }); };
  /** Trykk utenfor knapper og avkrysning: maksimerer flisa, og minimerer den når den er stor (Tor 28.12.2026) */
  const trykket = (id: string) => {
    if (!stor) { maksimer(id); return; }
    if (stor.id !== id) return;
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    settStor(null);
  };
  const ramme = (f: Flis) => {
    if (erStor(f)) return { x: LUFT, y: TOPP, b: mal.b - 2 * LUFT, h: mal.h - TOPP - LUFT };
    const r = { x: LUFT + f.x * (cb + LUFT), y: f.y * (ch + LUFT), b: f.b * cb + (f.b - 1) * LUFT, h: f.h * ch + (f.h - 1) * LUFT };
    if (dra?.id !== f.id) return r;
    return dra.hjorne ? { ...r, b: Math.max(80, r.b + dra.dx), h: Math.max(80, r.h + dra.dy) } : { ...r, x: r.x + dra.dx, y: r.y + dra.dy };
  };

  // Konfetti: én gang per dag på hver skjerm, til han trykker
  const na = useNa(60000);
  const idag = dagen(new Date(na));
  const fest = alle.map((f) => ({ id: f.id, i: f.type === 'nedtelling' ? innhold(f.id) : undefined })).find((x) => x.i?.dato === idag && t.husk['feiret.' + x.id] !== idag);
  const visFest = !!fest && !t.rediger && !endre && !leggTil;

  // Minimeres av seg selv 15 minutter etter siste berøring, når redigeringen starter, og når flisa ikke er på veggen lenger (låst, annen profil)
  const storBorte = !!stor && (t.rediger || na - Math.max(stor.tid, t.sistRort) >= STOR_TID || !alle.some(erStor));
  useEffect(() => { if (storBorte) settStor(null); }, [storBorte]);
  const valg = storValg();
  useEffect(() => {
    if (!t.trykk) return;
    const id = t.trykk.id;
    utfort('trykk');
    if (valg === 'overalt' && !t.rediger && fliser().some((a) => a.id === id)) trykket(id);
  }, [t.trykk]);
  const kanStor = !stor && !t.rediger;
  // Hold på en flis: rediger, som på den vanlige veggen
  const hold = () => { if (stor || t.rediger) return; Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium); si({ type: 'rediger', paa: true }); };
  useEffect(() => { if (t.hold) { utfort('hold'); hold(); } }, [t.hold]);

  /** Vuggingen i Rediger, i grader. Flisa han drar, står rolig. Knappene og ramma vugger ikke, så de er lette å treffe. */
  const vugg = (f: Flis) => (t.rediger && !rolig && dra?.id !== f.id ? (f.b * f.h > 2 ? 0.35 : 0.8) : 0);

  // De ekte flisene: si fra til Swift hvor de skal stå. Bobla og feilbanneret ligger foran dem.
  const ekte = mal.b ? alle.filter((f) => !erNy(f) && (!stor || erStor(f))).map((f) => { const { id, ...flis } = f, r = ramme(f); return { id, flis: { ...flis, type: f.type, ...(erStor(f) ? { x: 0, y: 0, b: KOL, h: RAD } : {}) }, ...r, y: r.y + mal.y, ...(erStor(f) ? { stor: true } : {}), ...(vugg(f) ? { vugg: vugg(f) } : {}) }; }) : [];
  const grep = (f: Flis) => { const r = ramme(f); return valg === 'knapp' ? { x: r.x + r.b - 48 - storHoyre(f), y: r.y, b: 48, h: 48 } : { x: r.x, y: r.y, b: r.b - storHoyre(f), h: 44 }; };
  const foran = [...(stor ? [{ x: 0, y: 0, b: mal.b, h: TOPP }] : []), ...(kanStor && valg !== 'overalt' && mal.b ? alle.filter((f) => !erNy(f)).map(grep) : []),
    ...(boble ? [{ x: 0, y: mal.h - 90, b: mal.b, h: 90 }] : []), ...(t.feil ? [{ x: 0, y: 0, b: mal.b, h: 70 }] : [])].map((r) => ({ ...r, y: r.y + mal.y }));
  const melding = JSON.stringify({ type: 'rammer', rammer: ekte, foran, runde: runde.current.nr });
  useEffect(() => { si(JSON.parse(melding)); }, [melding]);
  // Veggen er tegnet uten feil: appen beholder denne koden
  const oppe = t.klar && mal.b > 0;
  useEffect(() => { if (oppe) si({ type: 'oppe' }); }, [oppe]);
  useEffect(() => { si({ type: 'fang', paa: t.rediger || visFest }); }, [t.rediger, visFest]);

  const slipp = (f: Flis, d: Dra, dx: number, dy: number) => {
    settDra(null);
    const ny = d.hjorne
      ? { ...f, b: klem(Math.round(f.b + dx / (cb + LUFT)), 1, KOL - f.x), h: klem(Math.round(f.h + dy / (ch + LUFT)), 1, RAD - f.y) }
      : { ...f, x: klem(Math.round(f.x + dx / (cb + LUFT)), 0, KOL - f.b), y: klem(Math.round(f.y + dy / (ch + LUFT)), 0, RAD - f.h) };
    if (ny.x === f.x && ny.y === f.y && ny.b === f.b && ny.h === f.h) return;
    const naa = fliser(), etter = plasser(naa, ny);
    if (!etter) { settBoble({ tekst: 'Ikke plass til de andre flisene' }); return; }
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    const { naer, profil, vegg } = t;
    lagreFliser(etter);
    settBoble({ tekst: d.hjorne ? 'Størrelsen er endret' : 'Flisa er flyttet', angre: () => lagreFliser(naa, naer, profil, vegg) });
  };

  const taBort = (f: Flis) => {
    const for_ = fliser();
    lagreFliser(for_.filter((a) => a.id !== f.id));
    const navn = erNy(f) ? innhold(f.id)?.navn || STANDARD[f.type as Innhold['type']].navn : t.typer.find((x) => x.type === f.type)?.navn ?? 'Flisa';
    // Angre gjelder veggen flisa sto på, også når profilen er byttet imens
    const { naer, profil, vegg } = t;
    settBoble({ tekst: `${navn} er tatt bort`, angre: () => lagreFliser(for_, naer, profil, vegg) });
  };

  useEffect(() => {
    if (!t.taBort) return;
    const f = fliser().find((a) => a.id === t.taBort?.id);
    utfort('taBort');
    if (f) taBort(f);
  }, [t.taBort]);

  /** Livlig eller tradisjonell, som på den vanlige veggen. Bare de ekte flisene som har begge. */
  const stil = (f: Flis) => {
    const type = t.typer.find((x) => x.type === f.type);
    if (erNy(f) || !type?.stiler) return undefined;
    const livlig = f.utseende ? f.utseende === 'livlig' : !!type.livlig;
    return { livlig, bytt: () => {
      const for_ = fliser(), { naer, profil, vegg } = t;
      lagreFliser(for_.map((a) => (a.id === f.id ? { ...a, utseende: livlig ? 'tradisjonell' : 'livlig' } : a)));
      settBoble({ tekst: livlig ? 'Flisa er tradisjonell' : 'Flisa er livlig', angre: () => lagreFliser(for_, naer, profil, vegg) });
    } };
  };

  /** Er veggen full: en flis ut og en ny inn i ett. Begge ligger i den samme raden, så veggen aldri står halvveis, og Angre
   *  setter tilbake begge. Innholdet i den nye må være lagret først. */
  const byttUt = (ut: string, ny: Flis) => {
    const for_ = fliser(), { naer, profil, vegg } = t, gammel = for_.find((a) => a.id === ut);
    if (!gammel) return;
    lagreFliser([...for_.filter((a) => a.id !== ut), { ...ny, x: gammel.x, y: gammel.y, b: gammel.b, h: gammel.h }]);
    settBoble({ tekst: 'Flisa er byttet ut', angre: () => lagreFliser(for_, naer, profil, vegg) });
  };
  const ingenPlass = () => settBoble({ tekst: 'Veggen er full. Ta bort en flis først' });
  /** Rett i den tomme plassen. Er den fylt fra en annen skjerm imens, finnes plass som ellers. */
  const iPlassen = (id: string, type: string): Flis[] | null => {
    const naa = fliser();
    return hit && !naa.some((a) => over({ id: '', type: '', ...hit }, a)) ? [...naa, { id, type, ...hit }] : null;
  };
  const leggPaa = (id: string, i: Innhold): boolean => {
    const { b, h } = STANDARD[i.type];
    const etter = iPlassen(id, i.type) ?? medNy(fliser(), id, i.type, b, h);
    if (!etter) { ingenPlass(); return false; }
    lagreFliser(etter);
    // Tors andre oppsett får den også når det er plass
    const andre = andreOppsett();
    const ogsaa = andre && !andre.some((a) => a.id === id) ? medNy(andre, id, i.type, b, h) : null;
    if (ogsaa) lagreFliser(ogsaa, !les().naer);
    return true;
  };

  // Størrelsen er valgt på Swift-siden, der flisa vises før den legges til
  useEffect(() => {
    const ny = t.nyFlis;
    if (!ny) return;
    utfort('nyFlis');
    const for_ = fliser(), { naer, profil, vegg } = t;
    if (for_.some((a) => a.id === ny.type)) return;
    const etter = medStr(for_, { id: ny.type, type: ny.type, x: 0, y: 0, b: klem(ny.b, 1, KOL), h: klem(ny.h, 1, RAD) });
    if (!etter) { settBoble({ tekst: 'Ikke plass til den størrelsen. Ta bort en flis først' }); return; }
    lagreFliser(etter);
    // Måtte noen flyttes, skal det kunne angres
    if (for_.some((a) => { const b = etter.find((e) => e.id === a.id); return b?.x !== a.x || b?.y !== a.y; })) {
      settBoble({ tekst: 'Andre fliser er flyttet for å få plass', angre: () => lagreFliser(for_, naer, profil, vegg) });
    }
  }, [t.nyFlis]);

  /** Ett trykk: flisa er på veggen, i den tomme plassen, i sin vanlige størrelse eller den største som får plass */
  const leggTilApp = (type: string) => {
    const for_ = fliser(), { naer, profil, vegg } = t, [b, h] = APPSTR[type] ?? [1, 2];
    if (for_.some((a) => a.type === type)) return;
    const etter = iPlassen(type, type) ?? medNy(for_, type, type, b, h);
    if (!etter) { ingenPlass(); return; }
    lagreFliser(etter);
    settBoble({ tekst: `${t.typer.find((x) => x.type === type)?.navn ?? 'Flisa'} er lagt til`, angre: () => lagreFliser(for_, naer, profil, vegg) });
  };

  return (
    <View style={{ flex: 1 }} pointerEvents="box-none">
    {t.klar && t.egenTopp ? <Topp boble={(tekst, angre) => settBoble({ tekst, angre })} /> : null}
    <View style={{ flex: 1 }} pointerEvents="box-none" onLayout={(e: LayoutChangeEvent) => { const l = e.nativeEvent.layout; settMal({ b: l.width, h: l.height, y: l.y }); }}>
      {/* Under flisene, så draing ikke forstyrres (Tor 28.12.2026) */}
      {mal.b && t.klar && t.rediger ? tomme(alle).map((p) => {
        const r = ramme({ id: '', type: '', ...p });
        return (
          <Pressable key={`tom${p.x}${p.y}${p.b}${p.h}`} accessibilityRole="button" accessibilityLabel="Legg til flis her" onPress={() => { settHit(p); settLeggTil(true); }}
            style={({ pressed }) => [st.tom, { left: r.x, top: r.y, width: r.b, height: r.h }, pressed && { opacity: 0.6 }]}>
            <View style={st.pluss}><Ikon navn="plus" str={26} farge="#4193FF" /></View>
          </Pressable>
        );
      }) : null}

      {mal.b && t.klar ? alle.map((f) => {
        const r = ramme(f);
        // zIndex, ikke ny rekkefølge: bytter flisa plass i lista, mister den fingeren midt i draget
        return (
          <View key={f.id} pointerEvents={stor && !erStor(f) ? 'none' : 'box-none'} style={{ position: 'absolute', left: r.x, top: r.y, width: r.b, height: r.h, opacity: stor && !erStor(f) ? 0 : 1, zIndex: dra?.id === f.id ? 1 : 0 }}>
            <Bevegelse stil={t.apning ?? 'Vend'} runde={runde.current} plass={f.y * 3 + f.x} midt={{ x: mal.b / 2 - r.x - r.b / 2, y: mal.h / 2 - r.y - r.h / 2 }} vugg={erNy(f) ? vugg(f) : 0} rolig={rolig}>
              {erNy(f) ? (
                <Pressable style={{ flex: 1 }} accessible={false} pointerEvents={t.rediger ? 'none' : 'auto'} disabled={t.rediger} delayLongPress={600} onLongPress={hold} onPress={() => { if (valg === 'overalt') trykket(f.id); }}>
                  <NyFlis id={f.id} b={r.b} h={r.h} stor={erStor(f)} maksimer={() => maksimer(f.id)} />
                </Pressable>
              ) : null}
              {kanStor && valg === 'knapp' ? (
                <Pressable onPress={() => maksimer(f.id)} accessibilityRole="button" accessibilityLabel="Maksimer" style={[st.storKnapp, { right: storHoyre(f) }]}>
                  <View style={st.storMerke}><Ikon navn="arrow.up.left.and.arrow.down.right" str={13} /></View>
                </Pressable>
              ) : null}
              {kanStor && valg === 'tittel' ? <Pressable onPress={() => maksimer(f.id)} accessibilityRole="button" accessibilityLabel="Maksimer" style={[st.storTittel, { right: storHoyre(f) }]} /> : null}
            </Bevegelse>
            {t.rediger ? <Rediger f={f} settDra={settDra} slipp={slipp} taBort={() => taBort(f)} endre={erNy(f) ? () => settEndre(f.id) : t.typer.find((x) => x.type === f.type)?.innstillinger === false ? undefined : () => si({ type: 'innstillinger', flis: f })} stil={stil(f)} grunn={t.smart[f.id] ? `${t.smart[f.id].navn}: ${t.smart[f.id].grunn.toLowerCase()}` : undefined} /> : null}
          </View>
        );
      }) : null}

      {stor ? (
        <View style={st.minimer}><Knapp tekst="Minimer" ikon="arrow.down.right.and.arrow.up.left" trykk={() => settStor(null)} /></View>
      ) : null}

      {t.feil ? (
        <View style={st.feil}>
          <Ikon navn="exclamationmark.triangle.fill" str={20} farge="#FFB340" />
          <T style={{ flex: 1, fontSize: 17 }}>{`Supabase lagret ikke: ${t.feil.tekst} (${t.feil.kode})`}</T>
          <Knapp tekst="Prøv igjen" trykk={() => si({ type: 'proevIgjen' })} />
        </View>
      ) : null}

      {boble ? (
        <View style={st.boble}>
          <T style={{ fontSize: 17, flexShrink: 1 }}>{boble.tekst}</T>
          {boble.angre ? <Knapp tekst="Angre" ikon="arrow.uturn.backward" trykk={() => { boble.angre?.(); settBoble(null); }} /> : null}
        </View>
      ) : null}

      {visFest ? <Konfetti tekst={fest!.i!.hilsen || fest!.i!.navn || 'Dagen er her!'} lukk={() => husk('feiret.' + fest!.id, idag)} /> : null}

      {leggTil ? (
        <LeggTilArk paa={alle} lukk={() => settLeggTil(false)}
          ny={(i) => {
            const id = nyId();
            lagreInnhold(id, i);
            settLeggTil(false);
            // Arkene må få lukke seg før det neste åpnes
            if (leggPaa(id, i) && i.type !== 'timer') setTimeout(() => settEndre(id), 600);
          }}
          fraFor={(id) => { settLeggTil(false); leggPaa(id, innhold(id)!); }}
          app={(type) => {
            settLeggTil(false);
            leggTilApp(type);
          }} />
      ) : null}
      {endre ? <EndreArk id={endre} lukk={() => settEndre(null)} /> : null}
    </View>
    </View>
  );
}

/** Kjøkkentimerne ringer uansett hvilken vegg og profil som vises: appen varsler når den ikke er framme, og spiller lyden når
 *  timeren ikke står på veggen (ellers ringer flisa selv). */
function Timere() {
  const t = useTilstand(), na = useNa(1000), kjent = useRef<Record<string, number>>({}), ringt = useRef(new Set<string>());
  const timere = alleInnhold().filter(([, i]) => i.type === 'timer' && typeof i.slutt === 'number' && i.slutt > 0) as [string, Innhold & { slutt: number }][];
  const nokkel = timere.map(([id, i]) => `${id}:${i.slutt}`).join();
  useEffect(() => {
    if (!t.klar) return;
    const naa = Object.fromEntries(timere.map(([id, i]) => [id, i.slutt]));
    for (const id of Object.keys(kjent.current)) if (naa[id] === undefined) be('avlys', { id: 'timer.' + id }).catch(() => {});
    for (const [id, i] of timere) if (kjent.current[id] !== i.slutt && i.slutt > Date.now()) be('varsle', { id: 'timer.' + id, tid: i.slutt, tittel: i.navn || 'Kjøkkentimer', tekst: 'Tiden er ute' }, 0).catch(() => {});
    kjent.current = naa;
  }, [nokkel, t.klar]);
  useEffect(() => {
    for (const [id, i] of timere) {
      const n = `${id}:${i.slutt}`;
      if (i.slutt > na || na - i.slutt > 60000 || ringt.current.has(n) || fliser().some((f) => f.id === id)) continue;
      ringt.current.add(n);
      be('lyd', { navn: 'ring', ganger: 5 }).catch(() => {});
    }
  }, [na]);
  return null;
}
function Kobling() { useKobling(); return null; }

/** Minus oppe til venstre, blyant oppe til høyre (bare når flisa har noe å stille inn), stil nede til venstre og dra-hjørne nede til høyre, som på den vanlige veggen */
function Rediger({ f, settDra, slipp, taBort, endre, stil, grunn }: { grunn?: string; f: Flis; settDra: (d: Dra | null) => void; slipp: (f: Flis, d: Dra, dx: number, dy: number) => void; taBort: () => void; endre?: () => void; stil?: { livlig: boolean; bytt: () => void } }) {
  const naa = useRef({ f, slipp, endre });
  naa.current = { f, slipp, endre };
  const lag = (hjorne: boolean) => PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onPanResponderTerminationRequest: () => false,
    onPanResponderMove: (_, g) => settDra({ id: naa.current.f.id, dx: g.dx, dy: g.dy, hjorne }),
    onPanResponderRelease: (_, g) => {
      if (Math.abs(g.dx) + Math.abs(g.dy) < 8) { settDra(null); if (!hjorne) naa.current.endre?.(); return; }
      naa.current.slipp(naa.current.f, { id: naa.current.f.id, dx: g.dx, dy: g.dy, hjorne }, g.dx, g.dy);
    },
    onPanResponderTerminate: () => settDra(null),
  });
  const flytt = useMemo(() => lag(false), []), str = useMemo(() => lag(true), []);
  return (
    <View style={StyleSheet.absoluteFill} pointerEvents="box-none">
      <View {...flytt.panHandlers} style={st.kant} accessibilityLabel="Dra for å flytte" />
      <Pressable onPress={taBort} accessibilityRole="button" accessibilityLabel="Ta bort" style={[st.merke, { left: 6, top: 6 }]}><Ikon navn="minus" /></Pressable>
      {endre ? <Pressable onPress={endre} accessibilityRole="button" accessibilityLabel="Endre" style={[st.merke, { right: 6, top: 6 }]}><Ikon navn="pencil" /></Pressable> : null}
      {stil ? (
        <Pressable onPress={stil.bytt} accessibilityRole="button" accessibilityLabel={stil.livlig ? 'Bytt til tradisjonell' : 'Bytt til livlig'} style={[st.merke, { left: 6, bottom: 6 }]}>
          <Ikon navn={stil.livlig ? 'paintpalette.fill' : 'paintpalette'} />
        </Pressable>
      ) : null}
      {/* En Smartflis sier hvorfor den viser det den viser */}
      {grunn ? <View pointerEvents="none" style={st.grunn}><T maxFontSizeMultiplier={1} style={{ fontSize: 14, textAlign: 'center' }}>{grunn}</T></View> : null}
      <View {...str.panHandlers} accessibilityLabel="Dra for å endre størrelse" style={[st.merke, { right: 6, bottom: 6 }]}><Ikon navn="arrow.up.left.and.arrow.down.right" str={16} /></View>
    </View>
  );
}

/** En feil i koden skal vises og logges, aldri ta med seg resten av Hjemme */
class Vern extends Component<{ children: ReactNode }, { feil: boolean }> {
  state = { feil: false };
  static getDerivedStateFromError() { return { feil: true }; }
  componentDidCatch(e: Error) { si({ type: 'feil', tekst: `${e.message}\n${e.stack ?? ''}` }); si({ type: 'rammer', rammer: [], foran: [] }); }
  render() {
    if (!this.state.feil) return this.props.children;
    return (
      <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 16, backgroundColor: '#3A3A3C', borderRadius: 28, margin: LUFT }}>
        <T>Prøveveggen stoppet på en feil</T>
        <Knapp tekst="Prøv igjen" ikon="arrow.clockwise" trykk={() => this.setState({ feil: false })} />
      </View>
    );
  }
}

/** Siden har flere startsteder: veggen, laget bak flisene, og vanlige sider på telefonen (`side`). Navnene er like på alle plattformer. */
const SIDER: Record<string, () => ReactNode> = {};
export function settSide(navn: string, tegn: () => ReactNode) { SIDER[navn] = tegn; }

let brukere = 0, slipp: (() => void)[] = [];
export default function App({ lag, side }: { lag?: string; side?: string }) {
  useEffect(() => {
    const eu = (globalThis as any).ErrorUtils;
    eu?.setGlobalHandler((e: Error) => si({ type: 'feil', tekst: `${e?.message}\n${e?.stack ?? ''}` }));
    // Veggen, laget bak og en side på telefonen kan være framme samtidig. De deler den samme koblingen.
    if (brukere++ === 0) slipp = [koble(), start()];
    return () => { if (--brukere === 0) { slipp.forEach((f) => f()); slipp = []; } };
  }, []);
  if (lag === 'bak') return null;
  if (side && side !== 'vegg') return <Vern><Kobling />{SIDER[side]?.() ?? null}</Vern>;
  return <Vern><Kobling /><Timere /><Vegg /></Vern>;
}

const st = StyleSheet.create({
  kant: { ...StyleSheet.absoluteFill, borderRadius: 28, borderWidth: 3, borderColor: 'rgba(255,255,255,.55)' },
  merke: { position: 'absolute', width: 44, height: 44, borderRadius: 22, backgroundColor: 'rgba(60,60,64,.95)', alignItems: 'center', justifyContent: 'center' },
  grunn: { position: 'absolute', left: 56, right: 56, bottom: 8, borderRadius: 14, paddingVertical: 6, paddingHorizontal: 10, backgroundColor: 'rgba(60,60,64,.95)' },
  storKnapp: { position: 'absolute', right: 0, top: 0, width: 48, height: 48, alignItems: 'center', justifyContent: 'center' },
  storMerke: { width: 28, height: 28, borderRadius: 14, backgroundColor: 'rgba(60,60,64,.75)', alignItems: 'center', justifyContent: 'center' },
  storTittel: { position: 'absolute', left: 0, right: 0, top: 0, height: 44 },
  minimer: { position: 'absolute', right: LUFT, top: 5, borderRadius: 20, backgroundColor: 'rgba(60,60,64,.95)' },
  tom: { position: 'absolute', borderRadius: 28, borderCurve: 'continuous', borderWidth: 2, borderStyle: 'dashed', borderColor: 'rgba(140,140,150,.7)', backgroundColor: 'rgba(44,44,46,.55)', alignItems: 'center', justifyContent: 'center' },
  pluss: { width: 60, height: 60, borderRadius: 30, backgroundColor: 'rgba(65,147,255,.2)', alignItems: 'center', justifyContent: 'center' },
  boble: { position: 'absolute', bottom: 22, alignSelf: 'center', maxWidth: '80%', flexDirection: 'row', alignItems: 'center', gap: 14, paddingLeft: 20, paddingRight: 10, minHeight: 56, borderRadius: 28, backgroundColor: 'rgba(44,44,46,.97)' },
  feil: { position: 'absolute', top: 0, left: LUFT, right: LUFT, minHeight: 60, flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 16, paddingVertical: 8, borderRadius: 24, backgroundColor: 'rgba(44,44,46,.97)' },
});
