import type { Valg } from '../fliser/typer';
import { les } from '../bro';
import { hent, skriv } from './lager';

// Alt vi ellers ville bestemt på Tors vegne, som valg for hele veggen (Tor 28.12.2026 kl. 11.50). Standarden er dagens oppførsel.

export type VeggValg = {
  besokVegg: string; besokMusikk: boolean; besokLys: boolean; besokNett: boolean; besokAv: string;
  naerLys: boolean; naerProfil: boolean; naerHilsen: boolean; borteLys: boolean;
  holdRediger: boolean; redigerAv: number; angreTid: number; toppmeny: string;
  elisabethKan: string; gjestKan: string;
  storTid: number; sier: string; pakk: boolean; spolTid: number; hurtigrad: boolean; feirOfte: string;
  knip: string; toNed: string; dobbel: boolean; tast1: string; tast2: string; bunkeSveip: boolean;
  fastProfil: string; tilbakeProfil: number; fortsett: boolean; huskStor: boolean;
  dra: boolean; draEpost: boolean; draFlis: boolean;
};
export const VEGGSTANDARD: VeggValg = {
  besokVegg: '', besokMusikk: false, besokLys: false, besokNett: false, besokAv: 'aldri',
  naerLys: false, naerProfil: false, naerHilsen: false, borteLys: false,
  holdRediger: true, redigerAv: 0, angreTid: 6, toppmeny: 'alltid',
  elisabethKan: 'alt', gjestKan: 'alt',
  storTid: 15, sier: 'ingen', pakk: false, spolTid: 45, hurtigrad: true, feirOfte: 'dag',
  knip: 'oversikt', toNed: 'ingen', dobbel: false, tast1: '', tast2: '', bunkeSveip: true,
  fastProfil: '', tilbakeProfil: 0, fortsett: false, huskStor: false,
  dra: false, draEpost: false, draFlis: false,
};
/** Gjelder alle veggene. Resten er for hver iPad. */
const FELLES = new Set<string>(['besokVegg', 'besokMusikk', 'besokLys', 'besokNett', 'besokAv', 'angreTid', 'elisabethKan', 'gjestKan', 'dra', 'draEpost', 'draFlis']);
const rad = (k: string) => `vv.${FELLES.has(k) ? 'felles' : les().vegg ?? 'gang'}`;
export function veggvalg(): VeggValg { return { ...VEGGSTANDARD, ...hent<Partial<VeggValg>>(rad(''), {}), ...hent<Partial<VeggValg>>('vv.felles', {}) }; }
export function settVeggvalg(endring: Partial<VeggValg>) {
  for (const [k, v] of Object.entries(endring)) skriv(rad(k), { ...hent<object>(rad(k), {}), [k]: v });
}

const HANDLING = [{ v: 'ingen', navn: 'Ingenting' }, { v: 'oversikt', navn: 'Vis alle veggene' }, { v: 'laas', navn: 'Lås veggen' }, { v: 'demp', navn: 'Demp lys og lyd' }, { v: 'spol', navn: 'Spol fram' }, { v: 'stor', navn: 'Gjør flisa stor' }];
const KAN = [{ v: 'alt', navn: 'Alt' }, { v: 'kryss', navn: 'Bare krysse av' }, { v: 'ingen', navn: 'Ingenting' }];

/** `krever`: vises først når appen sier at den kan det (kilden «broen», se KOBLE.md), så ingen valg er uten virkning */
export type VeggGruppe = { id: string; navn: string; ikon: string; farge: string; fot?: string; valg: (Valg & { krever?: string; naar?: (v: VeggValg) => boolean })[] };
export const VEGGGRUPPER: VeggGruppe[] = [
  { id: 'besok', navn: 'Besøk', ikon: 'person.2.fill', farge: '#B06A00', fot: 'Bryteren holder alltid veggen låst. Her velger du hva den gjør i tillegg.', valg: [
    { id: 'besokVegg', navn: 'Bytt til', slag: 'ett', standard: '', mulige: [{ v: '', navn: 'Samme vegg' }, { v: 'gjester', navn: 'Gjestevegg' }] },
    { id: 'besokNett', navn: 'Vis gjestenettet stort', slag: 'bryter', standard: false },
    { id: 'besokMusikk', navn: 'Start gjestemusikk', slag: 'bryter', standard: false },
    { id: 'besokLys', navn: 'Tenn lysene for besøk', slag: 'bryter', standard: false },
    { id: 'besokAv', navn: 'Slår seg av', slag: 'ett', standard: 'aldri', mulige: [{ v: 'aldri', navn: 'Aldri selv' }, { v: 'kveld', navn: 'Ved midnatt' }, { v: 'morgen', navn: 'Neste morgen' }] },
  ] },
  { id: 'naer', navn: 'Når noen kommer og går', ikon: 'figure.walk', farge: '#1F7A4D', fot: 'Gjelder bare denne skjermen.', valg: [
    { id: 'naerLys', navn: 'Lys opp skjermen', slag: 'bryter', standard: false },
    { id: 'naerProfil', navn: 'Bytt til profilen til den som kommer', slag: 'bryter', standard: false, krever: 'naerProfil' },
    { id: 'naerHilsen', navn: 'Si hei', slag: 'bryter', standard: false },
    { id: 'borteLys', navn: 'Demp skjermen når ingen er der', slag: 'bryter', standard: false },
  ] },
  { id: 'rediger', navn: 'Redigering og angre', ikon: 'square.grid.2x2.fill', farge: '#1C4E80', valg: [
    { id: 'holdRediger', navn: 'Hold på en flis for å redigere', slag: 'bryter', standard: true },
    { id: 'redigerAv', navn: 'Rediger slår seg av etter', slag: 'ett', standard: '0', mulige: [{ v: '0', navn: 'Aldri' }, { v: '2', navn: '2 min' }, { v: '5', navn: '5 min' }] },
    { id: 'angreTid', navn: 'Angre står i', slag: 'ett', standard: '6', mulige: [{ v: '6', navn: '6 s' }, { v: '15', navn: '15 s' }, { v: '30', navn: '30 s' }] },
    { id: 'pakk', navn: 'Fyll hullet når en flis er skjult', slag: 'bryter', standard: false },
  ] },
  { id: 'stor', navn: 'Store fliser', ikon: 'arrow.up.left.and.arrow.down.right', farge: '#5E3AA8', fot: 'Hver flis kan ha sitt eget valg bak blyanten.', valg: [
    { id: 'storTid', navn: 'En stor flis blir liten etter', slag: 'ett', standard: '15', mulige: [{ v: '5', navn: '5 min' }, { v: '15', navn: '15 min' }, { v: '60', navn: '1 time' }, { v: '0', navn: 'Aldri' }] },
    { id: 'huskStor', navn: 'Husk den store flisa når skjermen låses', slag: 'bryter', standard: false },
    { id: 'fortsett', navn: 'Fortsett på en annen vegg', slag: 'bryter', standard: false },
  ] },
  { id: 'fingre', navn: 'Bevegelser', ikon: 'hand.draw.fill', farge: '#0F6E6E', fot: 'Alt her har også en knapp på veggen.', valg: [
    { id: 'knip', navn: 'Knip sammen', slag: 'ett', standard: 'oversikt', mulige: HANDLING },
    { id: 'toNed', navn: 'To fingre ned', slag: 'ett', standard: 'ingen', mulige: HANDLING.filter((h) => h.v !== 'stor') },
    { id: 'dobbel', navn: 'Dobbelttrykk gjør flisas favoritt', slag: 'bryter', standard: false },
    { id: 'bunkeSveip', navn: 'Sveip for neste flis i en bunke', slag: 'bryter', standard: true },
    { id: 'hurtigrad', navn: 'Hold på bakgrunnen for det som passer nå', slag: 'bryter', standard: true },
    { id: 'tast1', navn: 'Tast 1 på tastaturet åpner', slag: 'fra', kilde: '§fliser', krever: 'tastatur' },
    { id: 'tast2', navn: 'Tast 2 på tastaturet åpner', slag: 'fra', kilde: '§fliser', krever: 'tastatur' },
  ] },
  { id: 'topp', navn: 'Toppmenyen', ikon: 'menubar.rectangle', farge: '#40708C', valg: [
    { id: 'toppmeny', navn: 'Toppmenyen', slag: 'ett', standard: 'alltid', krever: 'toppmeny', mulige: [{ v: 'alltid', navn: 'Alltid' }, { v: 'rorer', navn: 'Når noen rører skjermen' }, { v: 'nederst', navn: 'Nederst' }, { v: 'skjult', navn: 'Skjult' }] },
  ] },
  { id: 'hvem', navn: 'Hvem kan endre', ikon: 'person.crop.circle.badge.checkmark', farge: '#8E2F63', fot: 'Et vern mot uhell.', valg: [
    { id: 'elisabethKan', navn: 'Elisabeth', slag: 'ett', standard: 'alt', mulige: KAN },
    { id: 'gjestKan', navn: 'Gjester', slag: 'ett', standard: 'alt', mulige: KAN },
  ] },
  { id: 'varsle', navn: 'Når noe er nytt', ikon: 'sparkle', farge: '#8A6A00', fot: 'Hver flis kan ha sitt eget valg bak blyanten.', valg: [
    { id: 'sier', navn: 'Flisene sier fra med', slag: 'ett', standard: 'ingen', mulige: [{ v: 'ingen', navn: 'Ingenting' }, { v: 'glod', navn: 'Svak glød' }, { v: 'lyd', navn: 'Glød og lyd' }, { v: 'stor', navn: 'Blir stor' }] },
  ] },
  { id: 'spol', navn: 'Spol fram', ikon: 'clock.arrow.circlepath', farge: '#B06A00', valg: [
    { id: 'spolTid', navn: 'Tilbake til nå etter', slag: 'ett', standard: '45', mulige: [{ v: '45', navn: '45 s' }, { v: '120', navn: '2 min' }, { v: '0', navn: 'Når jeg lukker' }] },
  ] },
  { id: 'dra', navn: 'Dra mellom fliser', ikon: 'arrow.up.and.down.and.arrow.left.and.right', farge: '#A8432A', valg: [
    { id: 'dra', navn: 'Dra mellom fliser', slag: 'bryter', standard: false },
    { id: 'draEpost', navn: 'E-post til Gjøreliste', slag: 'bryter', standard: false, naar: (v) => v.dra },
    { id: 'draFlis', navn: 'Lag flis av e-post', slag: 'bryter', standard: false, naar: (v) => v.dra },
  ] },
];
/** Tallvalgene ligger som tekst i lista over muligheter */
export const TALLVALG = new Set(['redigerAv', 'angreTid', 'storTid', 'spolTid', 'tilbakeProfil']);
