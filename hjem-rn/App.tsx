import { Feirlag } from './kryss';
import { Telefon } from './telefon/Telefon';
import { NyttaarTelefon } from './telefon/Nyttaar';
import { TilgangTelefon } from './telefon/Tilgangsside';
import * as Haptics from 'expo-haptics';
import { Component, type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { type LayoutChangeEvent, PanResponder, Pressable, StyleSheet, View } from 'react-native';
import { alleInnhold, be, type Flis, husk, innhold, type Innhold, lagreRad, si, slettRad, start, storValg, useTilstand, utfort } from './bro';
import './fliser/register';
import { timerFramme } from './fliser/timer';
import { Bevegelse, type Runde, useRolig } from './bevegelse';
import { Ikon, Knapp, T } from './felles';
import { koble, useKobling } from './koble';
import { kobleSwiftGjort } from './nylig';
import { Konfetti } from './konfetti';
import { DraLag, draAktiv } from './dra/dra';
import { kobleVegg } from './dra/vegg';
import { boble, bobleramme, glemGjort } from './meny/butikk';
import { Byttelag, Fullinje } from './meny/bytt';
import { Bobla } from './meny/deler';
import { Endre } from './meny/Endre';
import { Innstillinger } from './meny/Innstillinger';
import { tegnesHer } from './meny/katalog';
import { kobleLager } from './meny/lager';
import { useFastMaal, useLoft } from './meny/tastatur';
import { LeggTil } from './meny/LeggTil';
import { KOL, over, type Plass, plasser, RAD } from './meny/plass';
import { Glod, RNFlis, Trykkflate, Voks } from './meny/RNFlis';
import { useSpol, visSpol } from './meny/tid';
import { favoritt, Flisvakter, HilsenVedBytte, kanEndre, nyttB, settPaa, storTid, tommeB, trykkPaa, useVeggvakt } from './meny/vakt';
import { angreVegg, fliser, flisStil, fullB, lagreFliser, leggTil as nyFlisPaa, settValg, stedet, synlige, taBort, valgFor, visStil, variantFor } from './meny/vegg';
import { type Variant, VARIANT } from './smart/variant';
import { Hurtigrad, hurtigB, Oversikt, oversiktB, SpolLinje, Spolramme, Stripe, useFingre, useStripe } from './meny/Veggdeler';
import { veggvalg } from './meny/veggvalg';
import { dagen, useNa } from './nyeFliser';
import { Toppen, useEgenTopp } from './topp';
import { Bakgrunn } from './tema/bakgrunn';
import { Feiringslag } from './tema/feiring';
import { Plakat } from './meny/plakat';

kobleLager({ skriv: lagreRad, slett: slettRad });
kobleVegg({
  leggTil: (type, valg, plass) => { const for_ = fliser(), sted = stedet(), id = nyFlisPaa(type, valg, { hit: plass && { ...plass, b: 1, h: Math.min(2, plass.h) } }); const etter = fliser(); return id ? { ok: true, id, angre: () => { angreVegg(for_, etter, sted); } } : { ok: false, feil: 'Veggen er full' }; },
  settValg: (id, endring) => { const f = fliser().find((x) => x.id === id); return f ? { ok: true, angre: settValg(f, endring) } : { ok: false, feil: 'Flisa er borte' }; },
  taBort: (id) => { const f = fliser().find((x) => x.id === id); if (f) taBort(f); }, boble,
});

// Veggen i React Native (Tor 28.12.2026): nye funksjoner kan komme over nett. De ekte flisene (Gjøreliste, Almanakk osv.)
// tegnes av Swift under dette laget, der vi har satt av plass (RNBro.swift).

const TOPP = 52;
const LUFT = 10;
/** Flisene med egen knapp øverst til høyre (listeknappen i Spotify, pluss på listene): der står Maksimer til venstre for den */
const storHoyre = (f: Flis) => ((f.type === 'spotify' && f.b * f.h > 1) || f.type === 'handle' || f.type === 'huske' ? 48 : 0);
const erNy = (f: Flis) => tegnesHer(f.type);
const klem = (v: number, a: number, b: number) => Math.min(b, Math.max(a, v));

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

type Dra = { id: string; dx: number; dy: number; hjorne: boolean };

function Vegg() {
  const t = useTilstand();
  useEgenTopp();
  useEffect(() => (t.klar ? kobleSwiftGjort() : undefined), [t.klar]);
  // y: hvor veggen begynner under toppmenyen. Appen måler fra toppen av siden.
  const [mal, settMal, tast] = useFastMaal({ b: 0, h: 0, y: 0 });
  const [dra, settDra] = useState<Dra | null>(null);
  const [endre, settEndre] = useState<string | null>(null);
  const [leggTil, settLeggTil] = useState(false);
  /** Den tomme plassen han trykket på. null: «Legg til» øverst, som finner plass selv. */
  const [hit, settHit] = useState<Plass | null>(null);
  /** Flisa som dekker hele veggen, og når den ble det */
  const [stor, settStor] = useState<{ id: string; tid: number; fra?: { x: number; y: number; b: number; h: number } } | null>(null);
  const na = useNa(30000), stripe = useStripe(), spol = useSpol(), bobler = bobleramme.bruk(), oversikt = oversiktB.bruk(), nytt = nyttB.bruk(), fingre = useFingre(), full = fullB.bruk(), valgene = veggvalg(), utseende = visStil();
  useVeggvakt(na, t.enhet !== 'iphone');
  const alle = synlige(fliser(), na, tommeB.bruk(), t.rediger), endrer = kanEndre(), nederst = t.egenTopp && valgene.toppmeny === 'nederst', spolt = spol.til !== null;
  // Åpningen spilles når veggen bytter mellom Nær og Borte, som på den vanlige veggen
  const rolig = useRolig();
  const sistNaer = useRef<boolean | null>(null), runde = useRef<Runde>({ nr: 0, tid: 0 });
  // En flis som står likt før og etter byttet (samme slag, plass og valg), skal stå helt i ro (Tor 30.12.2026)
  const merkeFor = (f: Flis) => (f.type === 'smart' ? f.id : `${f.type}|${f.x},${f.y},${f.b},${f.h}|${JSON.stringify(valgFor(f))}`);
  const forrigeFliser = useRef(new Set<string>()), urort = useRef(new Set<string>());
  if (t.klar && sistNaer.current !== t.naer) {
    if (sistNaer.current !== null) {
      runde.current = { nr: runde.current.nr + 1, tid: Date.now() };
      urort.current = new Set(alle.filter((f) => forrigeFliser.current.has(merkeFor(f))).map((f) => f.id));
    }
    sistNaer.current = t.naer;
  }
  forrigeFliser.current = new Set(alle.map(merkeFor));
  const cb = (mal.b - 2 * LUFT - LUFT * (KOL - 1)) / KOL, ch = (mal.h - LUFT - LUFT * (RAD - 1)) / RAD;

  useEffect(() => { if (t.leggTil) { settHit(null); settLeggTil(true); utfort('leggTil'); } }, [t.leggTil]);
  useEffect(() => { if (t.spol) visSpol(); }, [t.spol]);
  const [innst, settInnst] = useState(false);
  useEffect(() => { if (t.innst) settInnst(true); }, [t.innst]);

  // Ikke plass til den han la til: arket går bort, og han peker på flisa som skal byttes ut
  useEffect(() => { if (full) { settLeggTil(false); settHit(null); settStor(null); } }, [full]);

  // Byttes profilen også fra toppmenyen, skal den neste ikke se det den forrige gjorde
  const forrige = useRef(t.profil);
  useEffect(() => { if (forrige.current !== t.profil) glemGjort(); forrige.current = t.profil; }, [t.profil]);

  // Tor 28.12.2026: «la den stå som jeg velger til jeg velger noe annet». På telefonen holder låsen til han låser selv. Settes én gang:
  // endrer han tiden siden, gjelder det. (Appen tar bare imot det mens veggen er åpen.)
  const laasTid = t.innstillinger?.find((x) => x.id === 'laasMinutter')?.verdi;
  useEffect(() => { if (t.enhet !== 'iphone' || !t.aapen || laasTid === undefined || t.husk.laasTil === 'jeg') return; husk('laasTil', 'jeg'); if (laasTid !== '0') be('sett', { nokkel: 'laasMinutter', verdi: '0' }).catch(() => {}); }, [t.enhet, t.aapen, laasTid]);

  // Skriver han i en flis, løftes veggen så feltet står over tastaturet
  const loft = useLoft(tast, !leggTil && !innst && !endre, { b: mal.b, h: mal.h + mal.y });

  const erStor = (f: Flis) => stor?.id === f.id;
  const maksimer = (id: string) => {
    const f = alle.find((x) => x.id === id);
    if (!f || spolt) return;
    settPaa(id); Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); settStor({ id, tid: Date.now(), fra: ramme(f) });
    if (valgene.huskStor) husk('stor', id);
    if (valgene.fortsett && erNy(f)) lagreRad('sist.stor', { flis: f, vegg: t.vegg ?? 'gang', navn: valgFor(f).navn || '', tid: Date.now() });
  };
  /** Fra et ark: slår av Rediger og viser flisa stor når arket er borte */
  const aapneStor = (id: string) => { si({ type: 'rediger', paa: false }); setTimeout(() => settStor({ id, tid: Date.now() }), 500); };
  const minimer = () => { settStor(null); if (valgene.huskStor) husk('stor', ''); };
  /** Trykk utenfor knapper og avkrysning: maksimerer flisa, og minimerer den når den er stor (Tor 28.12.2026) */
  const trykket = (id: string) => {
    if (draAktiv()) return;
    if (!stor) { const f = alle.find((x) => x.id === id); if (f) trykkPaa(f, 'trykk', { stor: () => maksimer(id), rediger: hold }); return; }
    if (stor.id !== id) return;
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    minimer();
  };
  const ramme = (f: Flis) => {
    if (erStor(f)) return { x: LUFT, y: TOPP, b: mal.b - 2 * LUFT, h: mal.h - TOPP - LUFT };
    const r = { x: LUFT + f.x * (cb + LUFT), y: f.y * (ch + LUFT), b: f.b * cb + (f.b - 1) * LUFT, h: f.h * ch + (f.h - 1) * LUFT };
    if (dra?.id !== f.id) return r;
    return dra.hjorne ? { ...r, b: Math.max(80, r.b + dra.dx), h: Math.max(80, r.h + dra.dy) } : { ...r, x: r.x + dra.dx, y: r.y + dra.dy };
  };

  // Konfetti: én gang per dag på hver skjerm, til han trykker
  const idag = dagen(new Date(na));
  const fest = alle.map((f) => ({ id: f.id, i: f.type === 'nedtelling' ? innhold(f.id) : undefined })).find((x) => x.i?.dato === idag && t.husk['feiret.' + x.id] !== idag);
  const endreFlis = endre ? alle.find((f) => f.id === endre) : undefined;
  const visFest = !!fest && !t.rediger && !endre && !leggTil;

  // Minimeres av seg selv etter tiden han har valgt (15 minutter), når redigeringen starter, og når flisa ikke er på veggen lenger (låst, annen profil)
  const storBorte = !!stor && (t.rediger || na - Math.max(stor.tid, t.sistRort) >= (storTid(alle.find(erStor)) ?? Infinity) || !alle.some(erStor));
  useEffect(() => { if (storBorte) minimer(); }, [storBorte]);
  // En regel, en modus eller en annen skjerm har gjort en flis stor, eller den sto stor da skjermen ble låst
  const skalStor = stripe?.stor ?? (valgene.huskStor ? t.husk.stor : '') ?? '';
  useEffect(() => { if (skalStor && t.klar && !t.rediger && alle.some((f) => f.id === skalStor)) settStor({ id: skalStor, tid: Date.now() }); else if (!skalStor && stripe === null) settStor((s) => (s?.fra ? s : null)); }, [skalStor, t.klar]);
  const valg = storValg();
  useEffect(() => {
    if (!t.trykk) return;
    const id = t.trykk.id;
    utfort('trykk');
    if (valg === 'overalt' && !t.rediger && alle.some((a) => a.id === id)) trykket(id);
  }, [t.trykk]);
  const kanStor = !stor && !t.rediger && !spolt;
  // Hold på en flis: rediger, som på den vanlige veggen
  const hold = () => { if (draAktiv() || stor || t.rediger || spolt || endrer !== 'alt' || !valgene.holdRediger) return; Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium); si({ type: 'rediger', paa: true }); };
  useEffect(() => { if (t.hold) { const f = alle.find((x) => x.id === t.hold?.id); utfort('hold'); if (f && !stor) trykkPaa(f, 'hold', { stor: () => maksimer(f.id), rediger: hold }); else hold(); } }, [t.hold]);

  /** Vuggingen i Rediger, i grader. Flisa han drar, står rolig. Knappene og ramma vugger ikke, så de er lette å treffe. */
  const vugg = (f: Flis) => (t.rediger && !rolig && dra?.id !== f.id ? (f.b * f.h > 2 ? 0.35 : 0.8) : 0);

  /** Temaets farge på flisene Swift tegner */
  const temaFor = (f: Flis) => { const c = utseende.tema === 'vanlig' ? undefined : flisStil(f.type, {}, utseende).farge; return c ? { farger: [c, c] } : null; };
  // De ekte flisene: si fra til Swift hvor de skal stå. Bobla og feilbanneret ligger foran dem.
  const ekte = mal.b ? alle.filter((f) => !erNy(f) && (!stor || erStor(f))).map((f) => { const { id, ...flis } = f; return { id, ...(erStor(f) ? { stor: true } : {}), flis: { ...flis, type: f.type, ...(erStor(f) ? { x: 0, y: 0, b: KOL, h: RAD } : {}) }, ...ramme(f), ...(vugg(f) ? { vugg: vugg(f) } : {}), ...(temaFor(f) ?? {}), ...(spolt ? { alfa: 0.3 } : {}) }; }) : [];
  const grep = (f: Flis) => { const r = ramme(f); return valg === 'knapp' ? { x: r.x + r.b - 48 - storHoyre(f), y: r.y, b: 48, h: 48 } : { x: r.x, y: r.y, b: r.b - storHoyre(f), h: 44 }; };
  const foran = [...(stor ? [{ x: 0, y: 0, b: mal.b, h: TOPP }] : []), ...(kanStor && valg !== 'overalt' && mal.b ? alle.filter((f) => !erNy(f)).map(grep) : []),
    ...bobler, ...(t.feil ? [{ x: 0, y: 0, b: mal.b, h: 70 }] : [])];
  const ned = <R extends { y: number }>(l: R[]) => l.map((r) => ({ ...r, y: r.y + mal.y - loft }));
  const melding = JSON.stringify({ type: 'rammer', rammer: ned(ekte), foran: ned(foran), runde: runde.current.nr });
  useEffect(() => { si(JSON.parse(melding)); }, [melding]);
  // Veggen er tegnet uten feil: appen beholder denne koden
  const oppe = t.klar && mal.b > 0;
  useEffect(() => { if (oppe) si({ type: 'oppe' }); }, [oppe]);
  useEffect(() => { si({ type: 'fang', paa: t.rediger || visFest || oversikt || spolt || !!full }); }, [t.rediger, visFest, oversikt, spolt, full]);

  const slipp = (f: Flis, d: Dra, dx: number, dy: number) => {
    settDra(null);
    if (valgFor(f).fast) { boble('Flisa er låst. Slå av «Lås plass og størrelse» bak blyanten'); return; }
    const ny = d.hjorne
      ? { ...f, b: klem(Math.round(f.b + dx / (cb + LUFT)), 1, KOL - f.x), h: klem(Math.round(f.h + dy / (ch + LUFT)), 1, RAD - f.y) }
      : { ...f, x: klem(Math.round(f.x + dx / (cb + LUFT)), 0, KOL - f.b), y: klem(Math.round(f.y + dy / (ch + LUFT)), 0, RAD - f.h) };
    if (ny.x === f.x && ny.y === f.y && ny.b === f.b && ny.h === f.h) return;
    const naa = fliser(), etter = plasser(naa, ny);
    if (!etter) { boble('Ikke plass til de andre flisene'); return; }
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    const sted = stedet();
    lagreFliser(etter);
    boble(d.hjorne ? 'Størrelsen er endret' : 'Flisa er flyttet', () => { angreVegg(naa, etter, sted); });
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
    return { livlig, bytt: () => { const for_ = fliser(), sted = stedet(), etter = for_.map((a) => (a.id === f.id ? { ...a, utseende: livlig ? 'tradisjonell' : 'livlig' } : a)); lagreFliser(etter); boble(livlig ? 'Flisa er tradisjonell' : 'Flisa er livlig', () => { angreVegg(for_, etter, sted); }); } };
  };

  return (
    <View style={{ flex: 1, paddingTop: nederst ? LUFT : 0 }} pointerEvents="box-none" {...fingre}>
    {/* Er veggen løftet for tastaturet, ligger flisene der menyen er */}
    {t.klar && t.egenTopp && !nederst ? <View pointerEvents={loft ? 'none' : 'box-none'} style={loft ? { opacity: 0 } : null}><Toppen boble={boble} /></View> : null}
    {/* Stripa (bare i Rediger og når en flis er stor) og «Spol fram» ligger under flisene, så de aldri dekker noe */}
    <View style={{ flex: 1, transform: [{ translateY: -loft }] }} pointerEvents="box-none" onLayout={(e: LayoutChangeEvent) => { const l = e.nativeEvent.layout; settMal({ b: l.width, h: l.height, y: l.y }); }}>
      {mal.b && (utseende.tema !== 'vanlig' || (utseende.bak && utseende.bak.slag !== 'tema')) ? <Bakgrunn temaId={utseende.tema} bak={utseende.bak} b={mal.b} h={mal.h} naa={spol.til ?? na} rolig={rolig} hull={ekte} /> : null}
      <DraLag fliser={alle.map((f) => ({ id: f.id, type: f.type, ramme: ramme(f) }))} tomme={tomme(alle).map((p) => ({ plass: p, ramme: ramme({ id: '', type: '', ...p }) }))} sperret={t.rediger || !!stor || leggTil || innst || !!endre || spolt || !!full}>
      <Flisvakter fliser={fliser()} naa={na} maksimer={maksimer} />
      {valgene.hurtigrad && !t.rediger && !stor ? <Pressable accessible={false} style={StyleSheet.absoluteFill} delayLongPress={600} onLongPress={() => { Haptics.selectionAsync(); hurtigB.sett(true); }} /> : null}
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
            <Bevegelse stil={utseende.overgang?.slag ?? t.apning ?? 'Vend'} runde={urort.current.has(f.id) ? INGEN_RUNDE : runde.current} plass={f.y * 3 + f.x} midt={{ x: mal.b / 2 - r.x - r.b / 2, y: mal.h / 2 - r.y - r.h / 2 }} vugg={erNy(f) ? vugg(f) : 0} rolig={rolig} valg={utseende.overgang}>
              {erNy(f) ? (
                <Trykkflate av={t.rediger || spolt} hold={() => { if (!stor) trykkPaa(f, 'hold', { stor: () => maksimer(f.id), rediger: hold }); }} trykk={() => { if (valg === 'overalt' || valgFor(f).trykk) trykket(f.id); else settPaa(f.id); }} dobbelt={valgene.dobbel ? () => { favoritt(f); } : undefined}>
                  <Voks key={erStor(f) ? 'stor' : 'liten'} fra={erStor(f) ? stor?.fra ?? null : null} til={r} rolig={rolig}>
                    <RNFlis f={f} b={r.b} h={r.h} stor={erStor(f)} maksimer={() => maksimer(f.id)} laas={t.rediger || endrer === 'ingen'} />
                    <Glod paa={nytt.has(f.id) && !t.rediger} rolig={rolig} hjorne={flisStil(f.type, {}, utseende).hjorne} />
                  </Voks>
                </Trykkflate>
              ) : null}
              {kanStor && valg === 'knapp' ? (
                <Pressable onPress={() => maksimer(f.id)} accessibilityRole="button" accessibilityLabel="Maksimer" style={[st.storKnapp, { right: storHoyre(f) }]}>
                  <View style={st.storMerke}><Ikon navn="arrow.up.left.and.arrow.down.right" str={13} /></View>
                </Pressable>
              ) : null}
              {kanStor && valg === 'tittel' ? <Pressable onPress={() => maksimer(f.id)} accessibilityRole="button" accessibilityLabel="Maksimer" style={[st.storTittel, { right: storHoyre(f) }]} /> : null}
            </Bevegelse>
            {t.rediger ? <Rediger f={f} settDra={settDra} slipp={slipp} taBort={() => taBort(f)} endre={erNy(f) ? () => settEndre(f.id) : t.typer.find((x) => x.type === f.type)?.innstillinger === false ? undefined : () => si({ type: 'innstillinger', flis: f })} stil={stil(f)} smart={variantFor(f)} /> : null}
          </View>
        );
      }) : null}

      {stor ? (
        <View style={st.minimer}><Knapp tekst="Minimer" ikon="arrow.down.right.and.arrow.up.left" trykk={minimer} /></View>
      ) : null}

      {t.feil ? (
        <View style={st.feil}>
          <Ikon navn="exclamationmark.triangle.fill" str={20} farge="#FFB340" />
          <T style={{ flex: 1, fontSize: 17 }}>{`Supabase lagret ikke: ${t.feil.tekst} (${t.feil.kode})`}</T>
          <Knapp tekst="Prøv igjen" trykk={() => si({ type: 'proevIgjen' })} />
        </View>
      ) : null}

      </DraLag>
      {full ? <Byttelag full={full} fliser={alle} ramme={ramme} /> : null}
      <Bobla vegg />
      <Hurtigrad rediger={hold} />
      <Spolramme />
      <HilsenVedBytte />
      <Feiringslag b={mal.b} h={mal.h} rolig={rolig} />
      <Oversikt />

      {visFest ? <Konfetti tekst={fest!.i!.hilsen || fest!.i!.navn || 'Dagen er her!'} lukk={() => husk('feiret.' + fest!.id, idag)} /> : null}

      {leggTil ? <LeggTil hit={hit} aapne={aapneStor} lukk={() => { settLeggTil(false); settHit(null); }} /> : null}
      {innst ? <Innstillinger lukk={() => settInnst(false)} /> : null}
      {endreFlis ? <Endre f={endreFlis} aapne={aapneStor} lukk={() => settEndre(null)} /> : null}
    </View>
    {full ? <Fullinje full={full} /> : spol.paa ? <SpolLinje /> : stripe && (t.rediger || stor) ? <Stripe /> : null}
    {t.klar && nederst ? <Toppen boble={boble} /> : null}
    </View>
  );
}

/** Minus oppe til venstre, blyant oppe til høyre (bare når flisa har noe å stille inn), stil nede til venstre og dra-hjørne nede til høyre, som på den vanlige veggen */
function Rediger({ f, settDra, slipp, taBort, endre, stil, smart }: { /** Smartflisa: låst eller åpen */ smart?: Variant | null; f: Flis; settDra: (d: Dra | null) => void; slipp: (f: Flis, d: Dra, dx: number, dy: number) => void; taBort: () => void; endre?: () => void; stil?: { livlig: boolean; bytt: () => void } }) {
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
      <View {...flytt.panHandlers} style={[st.kant, smart && { borderColor: VARIANT[smart].lys }]} accessibilityLabel="Dra for å flytte" />
      {smart ? <View pointerEvents="none" style={[st.smart, { backgroundColor: VARIANT[smart].farge }]}><Ikon navn={VARIANT[smart].ikon} str={15} /><T maxFontSizeMultiplier={1} style={{ fontSize: 17, fontWeight: '700', color: '#fff' }}>{VARIANT[smart].navn}</T></View> : null}
      <Pressable onPress={taBort} accessibilityRole="button" accessibilityLabel="Ta bort" style={[st.merke, { left: 6, top: 6 }]}><Ikon navn="minus" /></Pressable>
      {endre ? <Pressable onPress={endre} accessibilityRole="button" accessibilityLabel="Endre" style={[st.merke, { right: 6, top: 6 }]}><Ikon navn="pencil" /></Pressable> : null}
      {stil ? (
        <Pressable onPress={stil.bytt} accessibilityRole="button" accessibilityLabel={stil.livlig ? 'Bytt til tradisjonell' : 'Bytt til livlig'} style={[st.merke, { left: 6, bottom: 6 }]}>
          <Ikon navn={stil.livlig ? 'paintpalette.fill' : 'paintpalette'} />
        </Pressable>
      ) : null}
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

/** Kjøkkentimerne ringer uansett hvilken vegg og profil som vises: appen varsler når den ikke er framme, og spiller lyden når
 *  timerflisa ikke er tegnet nå (ellers ringer den selv). */
function Timere() {
  const t = useTilstand(), na = useNa(1000), kjent = useRef<Record<string, number>>({}), ringt = useRef(new Set<string>());
  // Alle timerne i alle timerflisene, også de ekstra. Én id for hver.
  const timere = alleInnhold().flatMap(([rad, i]) => (i.type !== 'timer' ? [] : [{ id: rad, slutt: i.slutt, navn: i.navn }, ...((i as { flere?: { id: string; navn?: string; slutt?: number | null }[] }).flere ?? []).map((x) => ({ id: `${rad}.${x.id}`, slutt: x.slutt, navn: x.navn }))]
    .flatMap((x) => (typeof x.slutt === 'number' && x.slutt > 0 ? [[x.id, { slutt: x.slutt, navn: x.navn, rad, lyd: (i as { lyd?: string }).lyd || 'ring' }] as const] : []))));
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
      if (i.slutt > na || na - i.slutt > 60000 || ringt.current.has(n) || timerFramme(i.rad)) continue;
      ringt.current.add(n);
      if (i.lyd !== 'stille') be('lyd', { navn: i.lyd, ganger: 5 }).catch(() => {});
    }
  }, [na]);
  return null;
}
function Kobling() { useKobling(); return null; }

/** `side`: «fliser» og «tilgang» på telefonen. `lag` «bak»: laget bak flisene Swift tegner. Navnene er like på alle plattformer. */
const INGEN_RUNDE: Runde = { nr: 0, tid: 0 };
export default function App({ side, lag }: { side?: string; lag?: string }) {
  // Flisene får dataene sine herfra, også på telefonsidene
  useEffect(() => koble(), []);
  const lukk = () => si({ type: 'lukkSide' });
  if (lag === 'bak') return null;
  if (side === 'nyttaar') return <Vern><Kobling /><Oppe><NyttaarTelefon lukk={lukk} /></Oppe><Feirlag /></Vern>;
  if (side === 'fliser' || side === 'tilgang') return <Vern><Kobling /><Oppe>{side === 'fliser' ? <Telefon lukk={lukk} /> : <TilgangTelefon lukk={lukk} />}</Oppe><Feirlag /></Vern>;
  return <Veggside />;
}
/** Telefonsiden er tegnet uten feil: appen beholder denne koden. Uten dette telte den som en mislykket start. */
function Oppe({ children }: { children: ReactNode }) {
  const { klar } = useTilstand(), [tegnet, sett] = useState(false);
  useEffect(() => { if (klar && tegnet) si({ type: 'oppe' }); }, [klar, tegnet]);
  return <View style={{ flex: 1 }} onLayout={() => sett(true)}>{children}</View>;
}
function Veggside() {
  useEffect(() => {
    const eu = (globalThis as any).ErrorUtils;
    eu?.setGlobalHandler((e: Error) => si({ type: 'feil', tekst: `${e?.message}\n${e?.stack ?? ''}` }));
    return start();
  }, []);
  return <Vern><Kobling /><Timere /><Vegg /><Plakat /><Feirlag /></Vern>;
}

const st = StyleSheet.create({
  smart: { position: 'absolute', left: 54, top: 9, flexDirection: 'row', alignItems: 'center', gap: 6, height: 34, paddingHorizontal: 12, borderRadius: 17 },
  kant: { ...StyleSheet.absoluteFill, borderRadius: 28, borderWidth: 3, borderColor: 'rgba(255,255,255,.55)' },
  merke: { position: 'absolute', width: 44, height: 44, borderRadius: 22, backgroundColor: 'rgba(60,60,64,.95)', alignItems: 'center', justifyContent: 'center' },
  storKnapp: { position: 'absolute', right: 0, top: 0, width: 48, height: 48, alignItems: 'center', justifyContent: 'center' },
  storMerke: { width: 28, height: 28, borderRadius: 14, backgroundColor: 'rgba(60,60,64,.75)', alignItems: 'center', justifyContent: 'center' },
  storTittel: { position: 'absolute', left: 0, right: 0, top: 0, height: 44 },
  minimer: { position: 'absolute', right: LUFT, top: 5, borderRadius: 20, backgroundColor: 'rgba(60,60,64,.95)' },
  tom: { position: 'absolute', borderRadius: 28, borderCurve: 'continuous', borderWidth: 2, borderStyle: 'dashed', borderColor: 'rgba(140,140,150,.7)', backgroundColor: 'rgba(44,44,46,.55)', alignItems: 'center', justifyContent: 'center' },
  pluss: { width: 60, height: 60, borderRadius: 30, backgroundColor: 'rgba(65,147,255,.2)', alignItems: 'center', justifyContent: 'center' },
  feil: { position: 'absolute', top: 0, left: LUFT, right: LUFT, minHeight: 60, flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 16, paddingVertical: 8, borderRadius: 24, backgroundColor: 'rgba(44,44,46,.97)' },
});
