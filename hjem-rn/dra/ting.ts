import { type Bilde, type Gjoremal, type Hendelse, type Laat, type Post, type Punkt, utfor } from '../fliser/data';
import type { DraValg } from './innstilling';
import { type Plass, type Resultat, veggen } from './vegg';

// Det som kan flyttes fra én flis til en annen, og hva flisene tar imot.
export type TingSlag = 'epost' | 'gjoremal' | 'bilde' | 'sang' | 'vare' | 'avtale';
export type Ting = { slag: TingSlag; id: string; tekst: string; /** Vises over teksten mens han drar */ under?: string; konto?: string; start?: number; adresse?: string };
export const IKON: Record<TingSlag, string> = { epost: 'envelope.fill', gjoremal: 'checkmark.circle.fill', bilde: 'photo.fill', sang: 'music.note', vare: 'cart.fill', avtale: 'calendar' };

export const fraPost = (p: Post): Ting => ({ slag: 'epost', id: p.id, konto: p.konto, tekst: p.emne || 'Uten emne', under: p.fra });
export const fraGjoremal = (g: Gjoremal): Ting => ({ slag: 'gjoremal', id: g.id, tekst: g.tekst });
export const fraVare = (p: Pick<Punkt, 'id' | 'tekst'>): Ting => ({ slag: 'vare', id: p.id, tekst: p.tekst });
export const fraHendelse = (h: Hendelse): Ting => ({ slag: 'avtale', id: h.id, tekst: h.tittel, start: h.start });
export const fraBilde = (b: Bilde): Ting => ({ slag: 'bilde', id: b.id, tekst: b.sted ?? 'Bildet', adresse: b.adresse });
export const fraLaat = (l: Laat & { id?: string }): Ting => ({ slag: 'sang', id: l.id ?? l.navn, tekst: l.navn, under: l.artist });

// ---- Feste en e-post ----

export type NaarLaast = 'skjul' | 'litt' | 'alltid';
/** Festes med ett trykk og skjult når veggen er låst. Valget om synlighet kommer i boblen etterpå (FestetBoble), og kan overses. */
export type Festet = { id: string; angre?: () => void };
let festet: Festet | null = null;
const lyttere = new Set<() => void>();
export const lesFestet = () => festet;
export const lyttFestet = (l: () => void) => { lyttere.add(l); return () => { lyttere.delete(l); }; };
export function settFestet(f: Festet | null) { festet = f; lyttere.forEach((l) => l()); }
/** Bare id og konto lagres, aldri avsender, emne eller tekst */
export const festValg = (t: Ting) => ({ post: { id: t.id, konto: t.konto ?? '' }, naarLaast: 'skjul' as NaarLaast });
export function festEpost(t: Ting, plass?: Plass) {
  const s = veggen()?.leggTil('epost', festValg(t), plass);
  if (s?.ok && s.id) settFestet({ id: s.id, angre: s.angre }); else veggen()?.boble(s?.ok ? 'E-posten er festet på veggen' : s?.feil ?? 'Det gikk ikke', s?.angre);
}

// ---- Hva flisene tar imot ----

type Mottak = { tekst: string; ikon: string; gjor: (t: Ting, flis: string, plass?: Plass) => Promise<(Resultat & { sagt?: string }) | void> };
const mottak = new Map<string, Mottak>();
/** En flistype kan selv si hva den tar imot: taImot('nedtelling', 'avtale', { … }). `tom` er en ledig plass på veggen. */
export function taImot(flistype: string, slag: TingSlag, m: Mottak) { mottak.set(`${flistype}.${slag}`, m); }

const dagen = (ms: number) => { const d = new Date(ms); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; };
/** Bare emnet (eller hans egen tittel) og e-postens id går til Gjøreliste. Teksten i e-posten blir der den er. */
export const lagGjoremal = (t: Ting) => utfor('gjoremal.ny', { tekst: t.tekst, ...(t.slag === 'epost' ? { epost: { id: t.id, konto: t.konto } } : {}), ...(t.start ? { frist: dagen(t.start) } : {}) });
const endre = (id: string, e: Record<string, unknown>): Resultat => veggen()?.settValg(id, e) ?? { ok: false, feil: 'Ikke koblet til' };

const nyttGjoremal: Mottak = { tekst: 'Lag gjøremål', ikon: 'plus.circle.fill', gjor: async (t) => ({ ...(await lagGjoremal(t)), sagt: `«${t.tekst}» ligger i Gjøreliste` }) };
taImot('gjoremal', 'epost', nyttGjoremal);
taImot('gjoremal', 'avtale', nyttGjoremal);
taImot('tom', 'epost', { tekst: 'Fest e-posten her', ikon: 'pin.fill', gjor: async (t, _, plass) => festEpost(t, plass) });
taImot('handle', 'vare', { tekst: 'Legg på handlelista', ikon: 'cart.badge.plus', gjor: async (t) => ({ ...(await utfor('handleliste.ny', { tekst: t.tekst })), sagt: `${t.tekst} er lagt på handlelista` }) });
taImot('nedtelling', 'avtale', { tekst: 'Tell ned til avtalen', ikon: 'hourglass', gjor: async (t, id) => (t.start ? { ...endre(id, { navn: t.tekst, dato: dagen(t.start) }), sagt: `Teller ned til ${t.tekst}` } : { ok: false, feil: 'Avtalen har ingen dato' }) });
taImot('nedtelling', 'bilde', { tekst: 'Bruk som bakgrunn', ikon: 'photo.fill', gjor: async (t, id) => ({ ...endre(id, { bilde: t.adresse }), sagt: 'Bildet er bakgrunn i nedtellingen' }) });
taImot('spotify', 'sang', { tekst: 'Spill sangen', ikon: 'play.fill', gjor: async (t) => ({ ...(await utfor('musikk.spill', { id: t.id })), sagt: `Spiller ${t.tekst}` }) });

/** Mottaket for en ting i en flis, når bryterne tillater det */
export function mottaket(flistype: string, slag: TingSlag, v: DraValg): Mottak | undefined {
  if (!v.paa || (slag === 'epost' && !(flistype === 'tom' ? v.epostTilFlis : v.epostTilGjoreliste))) return undefined;
  return mottak.get(`${flistype}.${slag}`);
}
/** Kan tingen dras i det hele tatt nå? Er svaret nei, får raden ingen lyttere. */
export const kanDras = (slag: TingSlag, v: DraValg) => v.paa && (slag !== 'epost' || v.epostTilFlis || v.epostTilGjoreliste) && [...mottak.keys()].some((k) => k.endsWith('.' + slag));

export async function taImotTing(m: Mottak, t: Ting, flis: string, plass?: Plass) {
  const s = await m.gjor(t, flis, plass);
  if (s) veggen()?.boble(s.ok ? s.sagt ?? 'Gjort' : s.feil ?? 'Det gikk ikke', s.ok ? s.angre : undefined);
}
