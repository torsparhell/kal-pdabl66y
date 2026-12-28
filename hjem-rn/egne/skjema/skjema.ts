// Beskrivelsen av en egen flis (Tor 28.12.2026: «Lag 3, 4, 10»). En flis er data, aldri kode: bare byggeklossene her finnes.
// Fila brukes av appen OG av Edge-funksjonen hjem-flis (feltet «delt» i supabase/edge-kart.json), så den har ingen importer.

/** De samme fargene som FARGER i felles.tsx */
export const FARGENAVN: Record<string, string> = { lilla: '#5E3AA8', grønn: '#1F7A4D', gul: '#8A6A00', rust: '#A8432A', blå: '#1C4E80', rosa: '#8E2F63', turkis: '#0F6E6E', grå: '#3A3A3C' };

export const SYMBOLER: Record<string, string> = {
  dråpe: 'drop.fill', katt: 'cat.fill', hund: 'dog.fill', pote: 'pawprint.fill', blad: 'leaf.fill', tre: 'tree.fill', sol: 'sun.max.fill', måne: 'moon.fill', snø: 'snowflake', sky: 'cloud.fill',
  termometer: 'thermometer.medium', flamme: 'flame.fill', lyn: 'bolt.fill', hjerte: 'heart.fill', stjerne: 'star.fill', hake: 'checkmark.circle.fill', klokke: 'clock.fill', kalender: 'calendar', timeglass: 'hourglass',
  hus: 'house.fill', seng: 'bed.double.fill', dusj: 'shower.fill', vask: 'sparkles', kurv: 'cart.fill', kopp: 'cup.and.saucer.fill', bestikk: 'fork.knife', gave: 'gift.fill', fest: 'party.popper.fill', tog: 'tram.fill', bil: 'car.fill',
  fly: 'airplane', løper: 'figure.run', manual: 'dumbbell.fill', bok: 'book.fill', hodetelefoner: 'headphones', note: 'music.note', film: 'film.fill', spill: 'gamecontroller.fill', kamera: 'camera.fill', bilde: 'photo.fill', verktøy: 'hammer.fill',
  nøkkel: 'key.fill', konvolutt: 'envelope.fill', boble: 'message.fill', penger: 'banknote.fill', graf: 'chart.bar.fill', mål: 'target', nål: 'pin.fill', søppel: 'trash.fill', pille: 'pills.fill', to: 'person.2.fill',
};

type Slag = 'tekst' | 'tall' | 'tid' | 'janei';
/** `naer`: post, penger og møter. Vises bare når veggen er åpen, til han velger noe annet for flisa. */
export type Kildekort = { navn: string; naer?: boolean; fra: string; tittel: string; felt: Record<string, { navn: string; slag: Slag }> };
const t = (navn: string, slag: Slag = 'tekst') => ({ navn, slag });
export const KATALOG: Record<string, Kildekort> = {
  vakter: { navn: 'Vaktene', fra: 'vakter', tittel: 'tittel', felt: { tittel: t('navn'), slag: t('tidlig, dag, sen, natt, reserve eller annet'), start: t('starter', 'tid'), slutt: t('slutter', 'tid') } },
  kalender: { navn: 'Kalender', fra: 'kalender', tittel: 'tittel', felt: { tittel: t('navn'), start: t('starter', 'tid'), slutt: t('slutter', 'tid'), heldag: t('hele dagen', 'janei'), kalender: t('kalenderen'), sted: t('sted') } },
  gjoremal: { navn: 'Gjøreliste', fra: 'gjoremal', tittel: 'tekst', felt: { tekst: t('navn'), poeng: t('poeng', 'tall'), rom: t('rom'), prosjekt: t('prosjekt'), frist: t('frist', 'tid'), minutter: t('minutter', 'tall'), husarbeid: t('er husarbeid', 'janei'), gjort: t('er gjort', 'janei'), gjortTid: t('når det ble gjort', 'tid'), av: t('gjort av') } },
  handleliste: { navn: 'Handleliste', fra: 'handleliste', tittel: 'tekst', felt: { tekst: t('vare'), ferdig: t('er kjøpt', 'janei'), kategori: t('kategori'), av: t('lagt til av') } },
  huskeliste: { navn: 'Huskeliste', fra: 'huskeliste', tittel: 'tekst', felt: { tekst: t('navn'), ferdig: t('er gjort', 'janei'), frist: t('frist', 'tid') } },
  vaer: { navn: 'Været time for time', fra: 'vaer', tittel: 'tid', felt: { tid: t('time', 'tid'), temp: t('grader', 'tall'), nedbor: t('millimeter regn', 'tall'), vind: t('meter i sekundet', 'tall') } },
  vaerdager: { navn: 'Været dag for dag', fra: 'vaer', tittel: 'dato', felt: { dato: t('dag', 'tid'), min: t('kaldest', 'tall'), maks: t('varmest', 'tall'), nedbor: t('millimeter regn', 'tall') } },
  beskjeder: { navn: 'Beskjeder', fra: 'beskjeder', tittel: 'tekst', felt: { fra: t('fra'), tekst: t('beskjeden'), tid: t('når', 'tid'), sett: t('er sett', 'janei') } },
  hus: { navn: 'Huset', fra: 'hus', tittel: 'navn', felt: { navn: t('navn'), slag: t('lys, varme, stovsuger, musikk, bil, printer'), rom: t('rom'), tilstand: t('tilstand, for eksempel on og off'), batteri: t('batteri i prosent', 'tall') } },
  musikk: { navn: 'Musikken', fra: 'musikk', tittel: 'navn', felt: { navn: t('sang'), artist: t('artist'), spiller: t('spilles nå', 'janei') } },
  moter: { navn: 'Møter', naer: true, fra: 'moter', tittel: 'navn', felt: { navn: t('navn'), start: t('starter', 'tid'), sted: t('sted'), saker: t('antall saker', 'tall') } },
  penger: { navn: 'Sparing og budsjett', naer: true, fra: 'penger', tittel: 'navn', felt: { navn: t('navn'), slag: t('sparemal, formue eller budsjett'), naa: t('kroner nå', 'tall'), mal: t('kroner i mål', 'tall'), prosent: t('prosent av målet', 'tall') } },
  post: { navn: 'E-post', naer: true, fra: 'post', tittel: 'emne', felt: { fra: t('avsender'), emne: t('emne'), tid: t('når', 'tid') } },
};

export const APPER = ['gjoreliste', 'almanakk', 'brev', 'jobb', 'budsjett', 'moter', 'regnskap', 'loft'] as const;

export type Sil = { felt: string; er: 'lik' | 'ikke' | 'over' | 'under' | 'inneholder' | 'idag' | 'imorgen' | 'denneuka' | 'fremover'; verdi?: string | number | boolean };
export type Verdi =
  | { slag: 'fast'; tall: number }
  | { slag: 'teller'; teller: string; hva: 'antall' | 'dagerSiden'; periode?: 'idag' | 'uke' | 'maaned' | 'aar' | 'alt' }
  | { slag: 'dato'; dato: string; hva: 'til' | 'siden' }
  | { slag: 'kilde'; kilde: string; hva: 'antall' | 'sum' | 'snitt' | 'minst' | 'storst' | 'forste'; felt?: string; hvor?: Sil[] };
export type Handling =
  | { gjor: 'tell'; teller: string; antall: number }
  | { gjor: 'gjoremal' | 'vare' | 'huske'; tekst: string }
  | { gjor: 'aapne'; app: (typeof APPER)[number] }
  | { gjor: 'musikk'; hva: 'spillpause' | 'neste' };
export type Kloss =
  | { kloss: 'tall'; verdi: Verdi; enhet?: string; under?: string }
  | { kloss: 'tekst'; tekst?: string; verdi?: Verdi; str?: 'liten' | 'vanlig' | 'stor' }
  | { kloss: 'symbol'; symbol: string }
  | { kloss: 'liste'; kilde: string; hvor?: Sil[]; under?: string; maks?: number }
  | { kloss: 'avkryssing'; punkter: { id: string; tekst: string }[]; nullstill: 'aldri' | 'dag' | 'uke' }
  | { kloss: 'ring'; verdi: Verdi; mal: number; enhet?: string }
  | { kloss: 'framdrift'; verdi: Verdi; mal: number; enhet?: string }
  | { kloss: 'graf'; teller?: string; per?: 'dag' | 'uke' | 'maaned'; kilde?: string; felt?: string; hvor?: Sil[]; antall?: number }
  | { kloss: 'bilde'; hvilket: 'dagens' | 'siste' }
  | { kloss: 'knapp'; tekst: string; symbol?: string; handling: Handling }
  | { kloss: 'historikk'; teller: string };
export type Vilkaar =
  | { verdi: Verdi; er: 'over' | 'under' | 'minst' | 'hoyst' | 'lik'; tall: number }
  | { klokka: { fra: string; til: string } }
  | { dager: number[] };
export type Regel = { naar: Vilkaar[]; farge?: string; symbol?: string; tekst?: string };
export type Beskrivelse = {
  v: 1; navn: string; symbol: string; farge: string;
  tellere: { id: string; navn: string }[];
  liten: Kloss[]; stor: Kloss[]; regler: Regel[]; vis: Vilkaar[];
};
export type Lest = { ok: true; b: Beskrivelse } | { ok: false; feil: string; hvor: string };

/** Hva en widget (iPhone, Mac, menylinja) viser for hver kloss. Reglene står i SKJEMA.md. */
export const WIDGET: Record<Kloss['kloss'], 'vis' | 'knapp' | 'framdrift' | 'tall' | 'tekst' | 'hopp over'> = {
  tall: 'vis', tekst: 'vis', symbol: 'vis', ring: 'vis', framdrift: 'vis', liste: 'vis', knapp: 'knapp', avkryssing: 'framdrift', graf: 'tall', historikk: 'tekst', bilde: 'hopp over',
};

export const TAK = { liten: 4, stor: 8, tellere: 4, regler: 5, vis: 3, sil: 3, punkter: 12, tegn: 9000 };

class Ugyldig extends Error { constructor(public hvor: string, hva: string) { super(hva); } }
const nei = (hvor: string, hva: string): never => { throw new Ugyldig(hvor, hva); };
type O = Record<string, unknown>;
const har = (o: object, k: string) => Object.prototype.hasOwnProperty.call(o, k);
/** Bare feltene som finnes. Et ukjent felt er en feil, så ingenting slipper gjennom uten å bli vist. */
function obj(v: unknown, hvor: string, felt: string[]): O {
  if (!v || typeof v !== 'object' || Array.isArray(v)) return nei(hvor, 'skal ha felter');
  for (const k of Object.keys(v)) if (!felt.includes(k)) nei(`${hvor}.${k}`, 'finnes ikke');
  return v as O;
}
function streng(v: unknown, hvor: string, maks: number, min = 1): string {
  if (typeof v !== 'string') return nei(hvor, 'skal være tekst');
  const s = v.trim();
  if (s.length < min) nei(hvor, 'er tom');
  if (s.length > maks) nei(hvor, `er lengre enn ${maks} tegn`);
  return s;
}
function tallet(v: unknown, hvor: string, min: number, maks: number, helt = false): number {
  if (typeof v !== 'number' || !Number.isFinite(v)) return nei(hvor, 'skal være et tall');
  if (v < min || v > maks) nei(hvor, `skal være mellom ${min} og ${maks}`);
  if (helt && !Number.isInteger(v)) nei(hvor, 'skal være et helt tall');
  return v;
}
function enAv<X extends string>(v: unknown, hvor: string, mulige: readonly X[]): X {
  return mulige.includes(v as X) ? (v as X) : nei(hvor, `kjenner ikke «${String(v).slice(0, 30)}»`);
}
function nokkel(v: unknown, hvor: string, i: object): string { return typeof v === 'string' && har(i, v) ? v : nei(hvor, `kjenner ikke «${String(v).slice(0, 30)}»`); }
function rekke<X>(v: unknown, hvor: string, maks: number, les: (x: unknown, hvor: string) => X, min = 0): X[] {
  if (!Array.isArray(v)) return nei(hvor, 'skal være en liste');
  if (v.length < min) nei(hvor, 'er tom');
  if (v.length > maks) nei(hvor, `har flere enn ${maks}`);
  return v.map((x, i) => les(x, `${hvor}[${i}]`));
}
const valgfri = <X,>(o: O, k: string, les: (v: unknown) => X): { [n: string]: X } => (o[k] === undefined || o[k] === null ? {} : { [k]: les(o[k]) });
export function ekteDato(s: string): boolean {
  const m = /^(\d{4})-(\d\d)-(\d\d)$/.exec(s);
  if (!m) return false;
  const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3]));
  return +m[1] >= 1900 && +m[1] <= 2200 && d.getUTCMonth() === +m[2] - 1 && d.getUTCDate() === +m[3];
}
const klokkeslett = (v: unknown, hvor: string) => (typeof v === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(v) ? v : nei(hvor, 'skal være et klokkeslett'));

function lag(raa: unknown): Beskrivelse {
  if (JSON.stringify(raa)?.length > TAK.tegn) nei('flisa', 'er for stor');
  const o = obj(raa, 'flisa', ['v', 'navn', 'symbol', 'farge', 'tellere', 'liten', 'stor', 'regler', 'vis']);
  if (o.v !== 1) nei('flisa.v', 'er en utgave appen ikke kjenner');
  const tellere = rekke(o.tellere ?? [], 'tellere', TAK.tellere, (x, h) => {
    const p = obj(x, h, ['id', 'navn']);
    const id = streng(p.id, `${h}.id`, 20);
    if (!/^[a-zæøå0-9]+$/.test(id) || har(Object.prototype, id)) nei(`${h}.id`, 'skal bare ha små bokstaver og tall');
    return { id, navn: streng(p.navn, `${h}.navn`, 40) };
  });
  if (new Set(tellere.map((x) => x.id)).size !== tellere.length) nei('tellere', 'har to med samme id');
  const teller = (v: unknown, h: string) => enAv(v, h, tellere.map((x) => x.id));
  const feltet = (kilde: string, v: unknown, h: string, slag?: Slag) => {
    const n = nokkel(v, h, KATALOG[kilde].felt);
    if (slag && KATALOG[kilde].felt[n].slag !== slag) nei(h, 'er ikke et tall');
    return n;
  };
  const sil = (kilde: string) => (x: unknown, h: string): Sil => {
    const p = obj(x, h, ['felt', 'er', 'verdi']);
    const felt = feltet(kilde, p.felt, `${h}.felt`), slag = KATALOG[kilde].felt[felt].slag;
    const er = enAv(p.er, `${h}.er`, slag === 'tid' ? ['idag', 'imorgen', 'denneuka', 'fremover'] as const : slag === 'tall' ? ['lik', 'ikke', 'over', 'under'] as const : slag === 'janei' ? ['lik', 'ikke'] as const : ['lik', 'ikke', 'inneholder'] as const);
    if (slag === 'tid') return p.verdi === undefined ? { felt, er } : nei(`${h}.verdi`, 'brukes ikke for tid');
    if (slag === 'janei') return typeof p.verdi === 'boolean' ? { felt, er, verdi: p.verdi } : nei(`${h}.verdi`, 'skal være ja eller nei');
    return { felt, er, verdi: slag === 'tall' ? tallet(p.verdi, `${h}.verdi`, -1e9, 1e9) : streng(p.verdi, `${h}.verdi`, 60) };
  };
  const hvor = (q: O, kilde: string, h: string) => valgfri(q, 'hvor', (v) => rekke(v, `${h}.hvor`, TAK.sil, sil(kilde)));
  const verdi = (x: unknown, h: string): Verdi => {
    const slag = enAv((x as O)?.slag, `${h}.slag`, ['fast', 'teller', 'dato', 'kilde'] as const);
    if (slag === 'fast') return { slag, tall: tallet(obj(x, h, ['slag', 'tall']).tall, `${h}.tall`, -1e9, 1e9) };
    if (slag === 'dato') {
      const p = obj(x, h, ['slag', 'dato', 'hva']);
      if (typeof p.dato !== 'string' || !ekteDato(p.dato)) nei(`${h}.dato`, 'er ikke en dato');
      return { slag, dato: p.dato as string, hva: enAv(p.hva, `${h}.hva`, ['til', 'siden'] as const) };
    }
    if (slag === 'teller') {
      const p = obj(x, h, ['slag', 'teller', 'hva', 'periode']);
      return { slag, teller: teller(p.teller, `${h}.teller`), hva: enAv(p.hva, `${h}.hva`, ['antall', 'dagerSiden'] as const), ...valgfri(p, 'periode', (v) => enAv(v, `${h}.periode`, ['idag', 'uke', 'maaned', 'aar', 'alt'] as const)) };
    }
    const p = obj(x, h, ['slag', 'kilde', 'hva', 'felt', 'hvor']);
    const kilde = nokkel(p.kilde, `${h}.kilde`, KATALOG), hva = enAv(p.hva, `${h}.hva`, ['antall', 'sum', 'snitt', 'minst', 'storst', 'forste'] as const);
    if (hva === 'antall') return { slag, kilde, hva, ...hvor(p, kilde, h) };
    return { slag, kilde, hva, felt: feltet(kilde, p.felt, `${h}.felt`, hva === 'forste' ? undefined : 'tall'), ...hvor(p, kilde, h) };
  };
  /** Ringen og reglene regner, så de trenger et tall */
  const regnes = (x: unknown, h: string): Verdi => {
    const v = verdi(x, h);
    return v.slag === 'kilde' && v.hva === 'forste' && KATALOG[v.kilde].felt[v.felt!].slag !== 'tall' ? nei(h, 'er ikke et tall') : v;
  };
  const symbol = (v: unknown, h: string) => nokkel(v, h, SYMBOLER);
  const handling = (x: unknown, h: string): Handling => {
    const gjor = enAv((x as O)?.gjor, `${h}.gjor`, ['tell', 'gjoremal', 'vare', 'huske', 'aapne', 'musikk'] as const);
    if (gjor === 'tell') { const p = obj(x, h, ['gjor', 'teller', 'antall']); return { gjor, teller: teller(p.teller, `${h}.teller`), antall: p.antall === undefined ? 1 : tallet(p.antall, `${h}.antall`, 1, 1000, true) }; }
    if (gjor === 'aapne') return { gjor, app: enAv(obj(x, h, ['gjor', 'app']).app, `${h}.app`, APPER) };
    if (gjor === 'musikk') return { gjor, hva: enAv(obj(x, h, ['gjor', 'hva']).hva, `${h}.hva`, ['spillpause', 'neste'] as const) };
    return { gjor, tekst: streng(obj(x, h, ['gjor', 'tekst']).tekst, `${h}.tekst`, 80) };
  };
  const kloss = (x: unknown, h: string): Kloss => {
    const slag = enAv((x as O)?.kloss, `${h}.kloss`, ['tall', 'tekst', 'symbol', 'liste', 'avkryssing', 'ring', 'framdrift', 'graf', 'bilde', 'knapp', 'historikk'] as const);
    switch (slag) {
      case 'tall': { const p = obj(x, h, ['kloss', 'verdi', 'enhet', 'under']); return { kloss: slag, verdi: verdi(p.verdi, `${h}.verdi`), ...valgfri(p, 'enhet', (v) => streng(v, `${h}.enhet`, 16)), ...valgfri(p, 'under', (v) => streng(v, `${h}.under`, 40)) }; }
      case 'tekst': {
        const p = obj(x, h, ['kloss', 'tekst', 'verdi', 'str']);
        if (p.tekst == null && p.verdi == null) nei(h, 'har verken tekst eller verdi');
        return { kloss: slag, ...valgfri(p, 'tekst', (v) => streng(v, `${h}.tekst`, 160)), ...valgfri(p, 'verdi', (v) => verdi(v, `${h}.verdi`)), ...valgfri(p, 'str', (v) => enAv(v, `${h}.str`, ['liten', 'vanlig', 'stor'] as const)) };
      }
      case 'symbol': return { kloss: slag, symbol: symbol(obj(x, h, ['kloss', 'symbol']).symbol, `${h}.symbol`) };
      case 'liste': { const p = obj(x, h, ['kloss', 'kilde', 'hvor', 'under', 'maks']); const kilde = nokkel(p.kilde, `${h}.kilde`, KATALOG); return { kloss: slag, kilde, ...hvor(p, kilde, h), ...valgfri(p, 'under', (v) => feltet(kilde, v, `${h}.under`)), ...valgfri(p, 'maks', (v) => tallet(v, `${h}.maks`, 1, 50, true)) }; }
      case 'avkryssing': {
        const p = obj(x, h, ['kloss', 'punkter', 'nullstill']);
        const punkter = rekke(p.punkter, `${h}.punkter`, TAK.punkter, (y, g) => { const q = obj(y, g, ['id', 'tekst']); const id = streng(q.id, `${g}.id`, 20); return /^[a-zæøå0-9]+$/.test(id) && !har(Object.prototype, id) ? { id, tekst: streng(q.tekst, `${g}.tekst`, 60) } : nei(`${g}.id`, 'skal bare ha små bokstaver og tall'); }, 1);
        if (new Set(punkter.map((q) => q.id)).size !== punkter.length) nei(`${h}.punkter`, 'har to med samme id');
        return { kloss: slag, punkter, nullstill: enAv(p.nullstill ?? 'aldri', `${h}.nullstill`, ['aldri', 'dag', 'uke'] as const) };
      }
      case 'ring': case 'framdrift': { const p = obj(x, h, ['kloss', 'verdi', 'mal', 'enhet']); return { kloss: slag, verdi: regnes(p.verdi, `${h}.verdi`), mal: tallet(p.mal, `${h}.mal`, 0.01, 1e9), ...valgfri(p, 'enhet', (v) => streng(v, `${h}.enhet`, 16)) }; }
      case 'graf': {
        const p = obj(x, h, ['kloss', 'teller', 'per', 'kilde', 'felt', 'hvor', 'antall']);
        const antall = valgfri(p, 'antall', (v) => tallet(v, `${h}.antall`, 3, 31, true));
        if ((p.teller == null) === (p.kilde == null)) nei(h, 'skal ha enten teller eller kilde');
        if (p.teller != null) { if (p.felt != null || p.hvor != null) nei(h, 'har felter som bare brukes med en kilde'); return { kloss: slag, teller: teller(p.teller, `${h}.teller`), per: enAv(p.per ?? 'dag', `${h}.per`, ['dag', 'uke', 'maaned'] as const), ...antall }; }
        if (p.per != null) nei(`${h}.per`, 'brukes bare med en teller');
        const kilde = nokkel(p.kilde, `${h}.kilde`, KATALOG);
        return { kloss: slag, kilde, felt: feltet(kilde, p.felt, `${h}.felt`, 'tall'), ...hvor(p, kilde, h), ...antall };
      }
      case 'bilde': return { kloss: slag, hvilket: enAv(obj(x, h, ['kloss', 'hvilket']).hvilket, `${h}.hvilket`, ['dagens', 'siste'] as const) };
      case 'knapp': { const p = obj(x, h, ['kloss', 'tekst', 'symbol', 'handling']); return { kloss: slag, tekst: streng(p.tekst, `${h}.tekst`, 16), ...valgfri(p, 'symbol', (v) => symbol(v, `${h}.symbol`)), handling: handling(p.handling, `${h}.handling`) }; }
      case 'historikk': return { kloss: slag, teller: teller(obj(x, h, ['kloss', 'teller']).teller, `${h}.teller`) };
    }
  };
  const vilkaar = (x: unknown, h: string): Vilkaar => {
    if (x && typeof x === 'object' && har(x, 'klokka')) { const k = obj(obj(x, h, ['klokka']).klokka, `${h}.klokka`, ['fra', 'til']); return { klokka: { fra: klokkeslett(k.fra, `${h}.klokka.fra`), til: klokkeslett(k.til, `${h}.klokka.til`) } }; }
    if (x && typeof x === 'object' && har(x, 'dager')) return { dager: rekke(obj(x, h, ['dager']).dager, `${h}.dager`, 7, (v, g) => tallet(v, g, 1, 7, true), 1) };
    const p = obj(x, h, ['verdi', 'er', 'tall']);
    return { verdi: regnes(p.verdi, `${h}.verdi`), er: enAv(p.er, `${h}.er`, ['over', 'under', 'minst', 'hoyst', 'lik'] as const), tall: tallet(p.tall, `${h}.tall`, -1e9, 1e9) };
  };
  return {
    v: 1, navn: streng(o.navn, 'navn', 40), symbol: symbol(o.symbol, 'symbol'), farge: nokkel(o.farge, 'farge', FARGENAVN), tellere,
    liten: rekke(o.liten, 'liten', TAK.liten, kloss, 1), stor: rekke(o.stor, 'stor', TAK.stor, kloss, 1),
    regler: rekke(o.regler ?? [], 'regler', TAK.regler, (x, h) => {
      const p = obj(x, h, ['naar', 'farge', 'symbol', 'tekst']);
      if (p.farge == null && p.symbol == null && p.tekst == null) nei(h, 'endrer ingenting');
      return { naar: rekke(p.naar, `${h}.naar`, 3, vilkaar, 1), ...valgfri(p, 'farge', (v) => nokkel(v, `${h}.farge`, FARGENAVN)), ...valgfri(p, 'symbol', (v) => symbol(v, `${h}.symbol`)), ...valgfri(p, 'tekst', (v) => streng(v, `${h}.tekst`, 60)) };
    }),
    vis: rekke(o.vis ?? [], 'vis', TAK.vis, vilkaar),
  } as Beskrivelse;
}

/** Leser en beskrivelse. Kaster aldri: er noe ukjent eller ugyldig, sier svaret hva og hvor. */
export function lesBeskrivelse(raa: unknown): Lest {
  try { return { ok: true, b: lag(raa) }; } catch (e) {
    return e instanceof Ugyldig ? { ok: false, hvor: e.hvor, feil: `«${e.hvor}» ${e.message}` } : { ok: false, hvor: 'flisa', feil: 'Flisa kunne ikke leses' };
  }
}

const verdier = (b: Beskrivelse): Verdi[] => [
  ...[...b.liten, ...b.stor].flatMap((k) => ('verdi' in k && k.verdi ? [k.verdi] : [])),
  ...[...b.vis, ...b.regler.flatMap((r) => r.naar)].flatMap((v) => ('verdi' in v ? [v.verdi] : [])),
];
/** Det store tallet skal være det samme, med samme enhet, i alle størrelser. Svarer hva som er galt, ellers null. */
export function ulikeTall(b: Beskrivelse): string | null {
  const forste = (k: Kloss[]) => k.find((x): x is Extract<Kloss, { kloss: 'tall' | 'ring' | 'framdrift' }> => x.kloss === 'tall' || x.kloss === 'ring' || x.kloss === 'framdrift');
  const l = forste(b.liten), s = forste(b.stor);
  if (!l || !s) return null;
  const dager = l.verdi.slag === 'dato' || (l.verdi.slag === 'teller' && l.verdi.hva === 'dagerSiden');
  return JSON.stringify(l.verdi) === JSON.stringify(s.verdi) && (dager || (l.enhet ?? '') === (s.enhet ?? '')) ? null : `«${b.navn}» viser ett tall i «liten» og et annet i «stor». Det første tallet skal ha samme verdi og enhet begge steder`;
}
/** Navnene i KATALOG som flisa bruker */
export function kortene(b: Beskrivelse): string[] {
  return [...new Set([...[...b.liten, ...b.stor].flatMap((k) => ('kilde' in k && k.kilde ? [k.kilde] : [])), ...verdier(b).flatMap((v) => (v.slag === 'kilde' ? [v.kilde] : []))])];
}
/** Kildene i data.ts */
export function kildene(b: Beskrivelse): string[] {
  return [...new Set([...kortene(b).map((k) => KATALOG[k].fra), ...([...b.liten, ...b.stor].some((k) => k.kloss === 'bilde') ? ['bilder'] : [])])].sort();
}
export const erNaer = (b: Beskrivelse) => kortene(b).some((k) => KATALOG[k].naer);

/** Reglene slik Claude får dem. Bare navn på kilder og felter, aldri noe innhold. */
export function forklaring(): string {
  return `FLISA (JSON): {"v":1,"navn":≤40 tegn,"symbol":SYMBOL,"farge":FARGE,"tellere":[{"id":små bokstaver,"navn"}] (0–4),"liten":[KLOSS] (1–4),"stor":[KLOSS] (1–8),"regler":[REGEL] (0–5),"vis":[VILKÅR] (0–3, alle må stemme for at flisa skal vises; tom = alltid)}
KLOSS, én av:
{"kloss":"tall","verdi":VERDI,"enhet"?:≤16 tegn,"under"?:≤40 tegn} – dager får enheten av seg selv
{"kloss":"tekst","tekst"?:≤160 tegn,"verdi"?:VERDI,"str"?:"liten"|"vanlig"|"stor"} – minst én av tekst og verdi
{"kloss":"symbol","symbol":SYMBOL}
{"kloss":"liste","kilde":KILDE,"hvor"?:[SIL],"under"?:felt,"maks"?:1–50}
{"kloss":"avkryssing","punkter":[{"id":små bokstaver,"tekst":≤60 tegn}] (1–12),"nullstill":"aldri"|"dag"|"uke"}
{"kloss":"ring"|"framdrift","verdi":VERDI som er et tall,"mal":tall over 0,"enhet"?} – framdrift er en stolpe
{"kloss":"graf","teller":id,"per":"dag"|"uke"|"maaned","antall"?:3–31} eller {"kloss":"graf","kilde":KILDE,"felt":tallfelt,"hvor"?,"antall"?}
{"kloss":"bilde","hvilket":"dagens"|"siste"}
{"kloss":"knapp","tekst":≤16 tegn,"symbol"?:SYMBOL,"handling":HANDLING}
{"kloss":"historikk","teller":id}
VERDI: {"slag":"fast","tall"} | {"slag":"teller","teller":id,"hva":"antall"|"dagerSiden","periode"?:"idag"|"uke"|"maaned"|"aar"|"alt"} | {"slag":"dato","dato":"ÅÅÅÅ-MM-DD","hva":"til"|"siden"} | {"slag":"kilde","kilde":KILDE,"hva":"antall"|"sum"|"snitt"|"minst"|"storst"|"forste","felt"? (ikke ved antall),"hvor"?:[SIL]}
SIL (høyst 3): {"felt","er","verdi"?}. Tekst: lik, ikke, inneholder. Tall: lik, ikke, over, under. Ja/nei: lik, ikke med true/false. Tid: idag, imorgen, denneuka, fremover, uten verdi.
HANDLING: {"gjor":"tell","teller":id,"antall":1} | {"gjor":"gjoremal"|"vare"|"huske","tekst"} | {"gjor":"aapne","app":${APPER.join('|')}} | {"gjor":"musikk","hva":"spillpause"|"neste"}
REGEL: {"naar":[VILKÅR] (1–3, alle må stemme),"farge"?,"symbol"?,"tekst"?}. Den siste som stemmer, vinner.
VILKÅR: {"verdi":VERDI,"er":"over"|"under"|"minst"|"hoyst"|"lik","tall"} | {"klokka":{"fra":"22:00","til":"06:00"}} | {"dager":[1–7, 1 er mandag]}
SYMBOL: ${Object.keys(SYMBOLER).join(', ')}
FARGE: ${Object.keys(FARGENAVN).join(', ')}
KILDE og felter:
${Object.entries(KATALOG).map(([k, v]) => `${k} (${v.navn}): ${Object.entries(v.felt).map(([f, x]) => `${f} [${x.slag}] ${x.navn}`).join('; ')}`).join('\n')}`;
}
