// Alt som kommer fra broen, går gjennom her én gang (settKilde i data.ts), så en flis aldri viser «undefined», «NaN» eller «null»,
// og aldri stopper fordi en gammel app eller en halv rad mangler et felt.
// Regelen: mangler det som gir mening (navnet på en vare, tida for en vakt), er raden borte. Mangler det som er pynt, er bare det borte.
// Aldri et oppdiktet tall: et tall blir 0 bare der null og ingenting er det samme, som «gjort i dag».
// Kilder som ikke står her, får bare fjernet null og ugyldige tall. Ny kilde: legg den i SKJEMA.

const BORT = Symbol('bort');
type R = (v: any, i?: number) => any;
const objekt = (v: any) => v !== null && typeof v === 'object' && !Array.isArray(v);

const t: R = (v) => (typeof v === 'string' && v.trim() ? v : typeof v === 'number' && Number.isFinite(v) ? String(v) : BORT);
const n: R = (v) => (typeof v === 'number' && Number.isFinite(v) ? v : typeof v === 'string' && v.trim() && Number.isFinite(Number(v)) ? Number(v) : BORT);
const dato: R = (v) => (typeof v === 'string' && /^\d{4}-\d\d-\d\d/.test(v) && !Number.isNaN(Date.parse(v.slice(0, 10))) ? v : BORT);
const farge: R = (v) => (typeof v === 'string' && /^#[0-9a-f]{6}/i.test(v) ? v : BORT);
const id: R = (v, i = 0) => { const x = t(v); return x === BORT ? `uten-id-${i}` : x; };
const b: R = (v) => v === true || v === 1;
/** Mangler den, gjelder `x` */
const ellers = (r: R, x: any): R => (v, i) => { const y = r(v, i); return y === BORT ? (typeof x === 'function' ? x() : x) : y; };
const nul = (r: R): R => ellers(r, null);
/** Kan mangle */
const kan = (r: R): R => ellers(r, undefined);
const en = (...m: string[]): R => (v) => (m.includes(v) ? v : BORT);
const obj = (s: Record<string, R>): R => (v, i) => {
  if (!objekt(v)) return BORT;
  const ut: any = { ...v };
  for (const k in s) { const x = s[k](v[k], i); if (x === BORT) return BORT; if (x === undefined) delete ut[k]; else ut[k] = x; }
  return ut;
};
const rader = (r: R): R => (v) => (Array.isArray(v) ? v.map((x, i) => r(x, i)).filter((x) => x !== BORT) : BORT);
const liste = (r: R): R => ellers(rader(r), () => []);
const oppslag = (r: R): R => (v) => (objekt(v) ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, r(x)]).filter(([, x]) => x !== BORT)) : {});
const par: R = (v) => (Array.isArray(v) && v.length === 2 && v.every((x) => n(x) !== BORT) ? v : BORT);
/** Bruker en annen verdi fra samme rad når feltet mangler */
const med = (r: R, f: (v: any) => any): R => (v, i) => r(objekt(v) ? f(v) : v, i);

/** «10:00» eller tid i ms. Slutten kan aldri være før starten. */
const tidsrom = (v: any) => ({ ...v, slutt: n(v.slutt) === BORT || v.slutt < v.start ? v.start : v.slutt });
const slagAv = (v: any) => { const k = new Date(v.start).getHours(); return { ...v, slag: v.slag ?? (Number.isNaN(k) ? 'annet' : k < 4 || k >= 20 ? 'natt' : k < 9 ? 'tidlig' : k < 13 ? 'dag' : 'sen') }; };

const punkt = obj({ id, tekst: t, ferdig: b, frist: kan(dato), gjentas: kan(t), av: kan(t), kategori: kan(t) });
const laat = { navn: t, artist: ellers(t, ''), omslag: kan(t), posisjon: ellers(n, 0), lengde: ellers(n, 0), spiller: b, farger: kan(rader(farge)) };
const bilde = obj({ id, adresse: t, dato: kan(dato), sted: kan(t), midt: kan(obj({ x: n, y: n })), hvem: kan(rader(t)), maal: kan(obj({ b: n, h: n })), motiv: kan(obj({ ruter: liste((v) => (Array.isArray(v) && v.length === 4 && v.every((x) => typeof x === 'number' && Number.isFinite(x)) ? v : BORT)), ansikter: b, viktig: b })) });
const hendelse = med(obj({ id, tittel: ellers(t, 'Uten tittel'), start: n, slutt: n, heldag: b, kalender: ellers(t, ''), kalenderId: ellers(t, ''), farge: ellers(farge, '#8E8E93'), sted: kan(t) }), tidsrom);
const vakt = med(obj({ id, start: n, slutt: n, tittel: ellers(t, 'Vakt'), slag: ellers(en('tidlig', 'dag', 'sen', 'natt', 'reserve', 'annet'), 'annet'), oppgaver: kan(rader(obj({ tekst: t, tid: kan(n), sted: kan(t) }))) }), (v) => slagAv(tidsrom(v)));
const vaertid = obj({ tid: n, temp: n, nedbor: ellers(n, 0), vind: kan(n), symbol: ellers(t, 'cloudy') });
const vaerdag = obj({ dato, min: n, maks: n, nedbor: ellers(n, 0), symbol: ellers(t, 'cloudy') });
/** Uten været nå brukes den første timen. Finnes ingen av dem, er stedet borte. */
const vaersted = med(obj({ sted: ellers(t, 'Hjemme'), naa: vaertid, timer: liste(vaertid), dager: liste(vaerdag), opp: kan(n), ned: kan(n) }), (v) => ({ ...v, naa: vaertid(v.naa) !== BORT ? v.naa : (Array.isArray(v.timer) ? v.timer : []).find((x: any) => vaertid(x) !== BORT) }));
const penger = obj({ id, navn: t, naa: n, mal: kan(n), slag: ellers(en('sparemal', 'formue', 'budsjett'), 'budsjett'), dato: kan(dato), perManed: kan(n), andel: kan(n) });
const plass = obj({ id, navn: t, slag: ellers(t, 'annet'), lat: kan(n), lon: kan(n), sted: kan(t), tid: n, fart: kan(n), ventetHjem: kan(n), maal: kan(t), ankomst: kan(n), ikon: kan(t), farge: kan(farge), batteri: kan(n) });
const navnRad = obj({ id, navn: t });
const loftSett = obj({ kg: n, reps: n }), gang = obj({ dato: n, e1rm: n, tyngst: ellers(n, 0), volum: ellers(n, 0), kg: n, reps: n, rekord: b });
const ovelse = obj({ navn: t, muskler: liste(t), ganger: liste(gang), beste: gang, sist: obj({ dato: n, sett: liste(loftSett) }), endring: nul(n), rekord: nul(loftSett), neste: obj({ kg: ellers(n, 0), reps: n, hvorfor: ellers(t, '') }), stille: nul(obj({ ganger: n, siden: n })) });
const tegning = obj({ w: n, h: n, strokes: liste(obj({ p: liste(par), w: ellers(n, 3), c: ellers(t, '#2B2620') })) });
const monstret = en('mat', 'vann', 'sand', 'tablett', 'kos');

// Elisabeths egne apper. Bare formen: ingenting leses, vises eller lagres her.
const vaner = obj({ dato, vaner: liste(obj({ id, navn: t, ikon: kan(t), tid: ellers(en('MORGEN', 'DAG', 'KVELD', 'NAAR'), 'NAAR'), type: ellers(en('KRYSS', 'TELL'), 'KRYSS'), maal: ellers(n, 1), verdi: ellers(n, 0), enhet: kan(t), rekke: kan(n) })), uke: liste(obj({ dato, andel: nul(n) })), dagpoeng: kan(n), langpoeng: kan(n) });
const vann = obj({ dato, ml: n, maalMl: n, glassMl: ellers(n, 250), uke: liste(obj({ dato, ml: ellers(n, 0) })) });
const hard75 = obj({ dato, start: nul(dato), dager: ellers(n, 75), dagNr: nul(n), status: liste(en('FULLFORT', 'I_DAG', 'KOMMENDE', 'GLIPPET')),
  regler: ellers(obj({ kosthold: b, alkohol: b, okter: ellers(n, 0), minutter: ellers(n, 45), vannMl: ellers(n, 0), glassMl: ellers(n, 250), sider: ellers(n, 0), bilde: b }), { kosthold: false, alkohol: false, okter: 0, minutter: 45, vannMl: 0, glassMl: 250, sider: 0, bilde: false }),
  dag: ellers(obj({ kosthold: b, ingenAlkohol: b, okter: liste(b), vannMl: ellers(n, 0), sider: ellers(n, 0), bilde: b }), { kosthold: false, ingenAlkohol: false, okter: [], vannMl: 0, sider: 0, bilde: false }) });
const eLoft = obj({ dato, ukesmaal: ellers(n, 0), okterUke: ellers(n, 0), ukerekke: ellers(n, 0), nivaa: kan(obj({ n, xp: n, krav: n })), okter: liste(obj({ id, navn: ellers(t, 'Økt'), dato, minutter: kan(n), kg: ellers(n, 0), ovelser: liste(obj({ navn: t, sett: liste(t) })) })), tonn: liste(obj({ mandag: dato, kg: ellers(n, 0) })), rekorder: liste(obj({ id, ovelse: t, tekst: t, slag: ellers(t, ''), dato })), fremgang: liste(obj({ id, ovelse: t, enhet: ellers(t, ''), punkter: liste(obj({ dato, v: n })) })), merker: kan(rader(obj({ navn: t, oppnaadd: b }))), maaned: kan(t) });
const mat = obj({ dato, maaltider: liste(obj({ id, tid: n, tittel: t })), ofte: liste(obj({ id, tittel: t })), naering: liste(obj({ navn: t, sum: n, enhet: ellers(t, ''), maal: kan(n), retning: kan(en('MINST', 'UNDER', 'RUNDT')) })) });

const SKJEMA: Record<string, R> = {
  vakter: rader(vakt), kalender: rader(hendelse), kalendere: rader(obj({ id, navn: t, farge: kan(farge) })),
  gjoremal: rader(obj({ id, tekst: t, poeng: kan(n), rom: kan(t), prosjekt: kan(t), frist: kan(dato), minutter: kan(n), husarbeid: b, gjort: kan(n), av: kan(t) })),
  handleliste: rader(punkt), huskeliste: rader(punkt), 'handleliste.pleier': rader(obj({ tekst: t, ganger: ellers(n, 1) })),
  vaer: rader(vaersted), 'vaer.ferie': vaersted, nedbor90: rader(obj({ tid: n, mm: ellers(n, 0) })),
  beskjeder: rader(obj({ id, fra: ellers(t, 'Uten navn'), til: kan(t), tekst: kan(t), tid: n, sett: b, tegning: kan(tegning), lyd: kan(t), bilde: kan(t) })),
  hus: rader(med(obj({ id: t, navn: t, slag: t, tilstand: ellers(t, 'unknown'), attr: ellers((v) => (objekt(v) ? obj({ media_title: kan(t), media_artist: kan(t), source: kan(t), kapittel: kan(t) })(v) : BORT), () => ({})), kan: liste(t), rom: kan(t) }), (v) => ({ ...v, navn: t(v.navn) === BORT && typeof v.id === 'string' ? v.id.slice(v.id.indexOf('.') + 1).replace(/_/g, ' ') : v.navn }))),
  'hus.tidsplan': rader(obj({ id, navn: t, tid: t, dager: kan(t), paa: b })),
  'hus.strom': rader(obj({ id, navn: t, idag: ellers(n, 0), vanlig: kan(n), naa: kan(n), timer: kan(rader(n)), vanligeTimer: kan(rader(n)), dager: kan(rader(obj({ dag: t, kwh: n }))) })),
  musikk: obj(laat), 'musikk.ko': rader(obj({ id, ...laat })), 'musikk.hoyttalere': rader(obj({ id, navn: t, valgt: b, volum: kan(n) })), spillelister: rader(obj({ id, navn: t, bilde: kan(t) })),
  bilder: rader(bilde), dennedagen: rader(bilde), 'gjestebok.bilder': rader(bilde),
  post: rader(obj({ id, fra: ellers(t, 'Ukjent avsender'), emne: ellers(t, 'Uten emne'), utdrag: kan(t), tid: n, konto: ellers(t, '') })),
  penger: rader(penger), pengeframdrift: rader(penger), formuehistorikk: rader(obj({ maned: dato, sum: n })), formueretning: rader(obj({ maned: dato, sum: n })), postantall: obj({ antall: n }),
  moter: rader(obj({ id, navn: ellers(t, 'Møte'), start: n, sted: kan(t), saker: liste(obj({ nr: kan(t), tittel: t, minutter: kan(n) })) })),
  poeng: obj({ idag: ellers(n, 0), gjort: ellers(n, 0), maal: kan(obj({ verdi: n, maal: n, enhet: ellers(en('oppgaver', 'poeng'), 'poeng'), tekst: ellers(t, '') })), hjemmePoeng: kan(n), hjemmeGjort: kan(n), hjemmeMaal: kan(n), ajour: kan(obj({ tekst: t, trend: kan(n), linje: kan(t) })), andre: kan(n), sidenSist: kan(obj({ tekst: t, pluss: n, ny: b })), ukasBeste: kan(n), personer: kan(rader(obj({ navn: t, idag: ellers(n, 0), uka: ellers(n, 0), siste: kan(t) }))), lagmaal: kan(n), premie: kan(t) }),
  kjeder: rader(obj({ id, navn: t, symbol: ellers(t, 'link'), venter: kan(n), steg: liste(obj({ id, navn: t, symbol: ellers(t, 'circle'), poeng: kan(n), gjort: b, merke: kan(t) })), bonus: kan(rader(obj({ tekst: t, tatt: b }))) })),
  plakat: obj({ tittel: t, symbol: ellers(t, 'sun.max.fill'), oppgaver: liste(obj({ id, tittel: t })) }),
  posisjoner: rader(plass), hjemsted: obj({ lat: n, lon: n }), jobbsted: obj({ lat: n, lon: n, minutter: kan(n) }), posisjon: obj({ lat: n, lon: n }),
  loft: obj({ ovelser: liste(ovelse), okter: ellers(n, 0), styrkescore: ellers(n, 0), scoreUker: liste(n), klarhet: oppslag(n), muskelsett: oppslag(n), sistTrent: oppslag(n), forslag: ellers(obj({ navn: t, muskler: liste(t), hvorfor: ellers(t, '') }), { navn: '', muskler: [], hvorfor: '' }), neste: nul(obj({ navn: t, sist: nul(n), grunn: ellers(t, ''), ovelser: liste(obj({ navn: t, sett: n, kg: ellers(n, 0), reps: n })) })), ukerPaaRad: ellers(n, 0), totaltKg: ellers(n, 0), sisteRekord: nul(obj({ navn: t, kg: n, reps: n, dato: n })) }),
  helse: obj({ tilstand: ellers(en('av', 'paa', 'finnesIkke'), 'paa'), dag: oppslag(oppslag(n)), vekt: kan(rader(par)), sovn: kan(rader(obj({ fra: n, til: n, fase: ellers(en('dyp', 'kjerne', 'rem', 'ukjent', 'vaaken'), 'ukjent'), kilde: ellers(t, '') }))), ringer: kan(oppslag(obj({ energi: ellers(n, 0), energiMaal: n, trening: ellers(n, 0), treningMaal: n, staa: ellers(n, 0), staaMaal: n }))), vektMaal: kan(n) }),
  nyheter: rader(obj({ id, tittel: t, ingress: kan(t), kilde: ellers(t, 'Nyheter'), tid: n, lenke: ellers(t, ''), bilde: kan(t), emne: kan(t) })), nyhetskilder: rader(navnRad),
  okter: rader(obj({ id, navn: ellers(t, 'Økt'), start: n, slutt: kan(n), slag: kan(en('styrke', 'lop', 'tur', 'annet')), km: kan(n), sett: kan(n) })),
  bilag: rader(obj({ id, navn: t, fra: kan(t), hvorfor: kan(t), belop: kan(n), dato })), frikjop: rader(obj({ dato, slag: en('fri', 'sokt', 'org') })), avfall: rader(obj({ id, slag: t, dato })), pakker: rader(obj({ id, navn: t, sted: kan(t), frist: kan(dato) })),
  avvik: rader(obj({ id, bane: t, strekning: kan(t), tekst: t, slag: ellers(en('sakte', 'stans', 'forsinket', 'buss', 'arbeid', 'annet'), 'annet'), fra: kan(n), til: kan(n), oppdatert: kan(n) })),
  elisabethLedig: rader(obj({ fra: n, til: n })), album: rader(navnRad), rom: rader(navnRad), lys: rader(navnRad), biler: rader(navnRad), profiler: rader(obj({ id, navn: t, ikon: kan(t), bunn: kan(farge), tekst: kan(farge) })),
  printer: obj({ navn: ellers(t, 'Utskrift'), tilstand: ellers(en('skriver', 'pause', 'ferdig', 'ledig'), 'ledig'), prosent: kan(n), ferdig: kan(n), lag: kan(n), lagAv: kan(n), dyse: kan(n), plate: kan(n), filament: kan(rader(obj({ spor: n, navn: ellers(t, 'Filament'), farge: ellers(farge, '#8E8E93'), igjen: kan(n), iBruk: b }))), bilde: kan(t) }),
  nordlys: obj({ sjanse: n, kp: kan(n), fra: kan(n), til: kan(n) }), romstasjon: rader(obj({ start: n, slutt: n, fra: kan(t), til: kan(t), hoyde: kan(n) })),
  seogse: rader(obj({ id, navn: t, slag: kan(t), minutter: kan(n), bilde: kan(t), fortsett: kan(t) })),
  lydbok: obj({ id, tittel: t, forfatter: kan(t), omslag: kan(t), spiller: b, posisjon: ellers(n, 0), lengde: ellers(n, 0), kapitler: kan(rader(obj({ navn: t, start: n, lengde: n }))), hoyttalere: kan(rader(navnRad)), hoyttaler: kan(t), sovetil: kan(n) }),
  toppliste: rader(obj({ id, navn: t, spill: ellers(t, ''), poeng: n, dato })), gjestenett: obj({ nett: t, passord: kan(t) }), lyd: obj({ niva: ellers(n, 0), band: liste(n) }),
  gjory: obj({ personer: liste(obj({ id: t, navn: t, figur: ellers(t, ''), farge: ellers(farge, '#96477A'), rekkefolge: ellers(n, 0) })), rom: liste(obj({ id: t, navn: t, type: ellers(t, ''), rekkefolge: ellers(n, 0) })), oppgaver: liste(obj({ id: t, rom_id: t, navn: t, type: ellers(en('fast', 'nar_som_helst', 'faste_maneder'), 'nar_som_helst'), hver: ellers(n, 1), enhet: ellers(en('dager', 'uker', 'maneder'), 'uker'), innsats: ellers(n, 0), maneder: kan(rader(n)), hvem: kan(rader(t)), tur: kan(t), forfall: kan(dato), forfall_satt: kan(dato), pause_siden: kan(t) })), historikk: liste(obj({ id, oppgave_id: t, person: t, tid: dato, innsats: ellers(n, 0) })), oppsett: kan(obj({ innsats_pa: b, noyaktighet: ellers(t, 'vanlig'), ferie_fra: kan(dato), ferie_til: kan(dato), ferier: kan(rader(obj({ fra: dato, til: dato }))) })) }),
  'elisabeth.vaner': vaner, 'elisabeth.vann': vann, 'elisabeth.hard75': hard75, 'elisabeth.loft': eLoft, 'elisabeth.mat': mat,
  'elisabeth.dagen': obj({ vaner: kan(vaner), vann: kan(vann), hard75: kan(hard75), loft: kan(eLoft), mat: kan(mat) }),
  // Det flisene lagrer selv. Her er en liste som mangler, en tom liste.
  'lager.ferien': obj({ sted: ellers(t, ''), fra: ellers(dato, ''), til: ellers(dato, ''), pakk: kan(rader(punkt)), plan: kan(rader(punkt)), onsker: liste(obj({ id, tekst: t, stemmer: liste(t) })) }),
  'lager.folk': obj({ folk: liste(obj({ id, navn: t, hva: ellers(t, ''), sist: kan(dato), ting: liste(t) })) }), 'lager.frikjop': obj({ dager: oppslag(t) }),
  'lager.gjester': obj({ gjester: liste(med(obj({ id, navn: t, fra: dato, til: dato, rom: kan(t), klart: liste(t) }), (v) => ({ ...v, til: dato(v.til) === BORT ? v.fra : v.til }))) }),
  'lager.hentes': obj({ runder: liste(obj({ id, slag: t, dato, uker: ellers(n, 2) })), pakker: liste(obj({ id, navn: t, sted: kan(t), frist: kan(dato) })), ute: liste(t) }),
  'lager.middag': obj({ dager: oppslag(obj({ rett: t, hvem: kan(t) })), retter: liste(obj({ id, navn: t, ikon: ellers(t, 'fork.knife'), min: ellers(n, 0), varer: liste(t), steg: liste((v) => v ?? BORT) })) }),
  'lager.monster': obj({ hendelser: liste(obj({ id, slag: monstret, tid: n, av: ellers(t, '') })) }),
  'lager.oss': obj({ ledig: oppslag(t), avsatt: liste(obj({ id, iso: dato, tekst: t })), ideer: liste(obj({ id, tekst: t, av: kan(t), timer: kan(n) })), sist: nul(dato) }),
  'lager.platting': obj({ steg: kan(rader(punkt)), varer: liste(punkt), bilder: liste(bilde) }), 'lager.printer': obj({ ko: liste(obj({ id, tekst: t })), hentet: kan(t) }),
  'lager.ukaslag': obj({ premier: liste(obj({ id, tekst: t })), trukket: kan(obj({ uke: t, tekst: t })) }),
  'lager.utdora': obj({ lister: oppslag(rader(obj({ id, tekst: t, ikon: ellers(t, 'circle') }))), tatt: ellers(obj({ nokkel: t, ider: liste(t) }), { nokkel: '', ider: [] }) }),
  'lager.vaktdogn': obj({ flytt: oppslag(n) }), 'lager.sover': obj({ fra: kan(n), til: kan(n), hvem: kan(t) }), 'lager.nyheter': obj({ sett: liste(t) }), 'lager.moteforberedt': obj({ gjort: oppslag(liste(t)) }),
};
/** Navn med noe variabelt i: album, delte fliser, én e-post */
const ENS: [RegExp, R][] = [[/^bilder\./, rader(bilde)], [/^epost:/, obj({ id, fra: ellers(t, 'Ukjent avsender'), emne: ellers(t, 'Uten emne'), tid: n, tekst: kan(t), utdrag: kan(t), konto: ellers(t, '') })]];

/** null og ugyldige tall ut. Lister beholder plassene sine når de er rene. */
function rydd(v: any): any {
  if (v === null || (typeof v === 'number' && !Number.isFinite(v))) return undefined;
  if (Array.isArray(v)) return v.map(rydd);
  if (!objekt(v) || Object.getPrototypeOf(v) !== Object.prototype) return v;
  const ut: any = {};
  for (const k in v) { const x = rydd(v[k]); if (x !== undefined) ut[k] = x; }
  return ut;
}

/** Dataene slik flisene skal ha dem. `undefined` når de ikke kan brukes. */
export function vask(navn: string, data: unknown): unknown {
  if (data === undefined || data === null) return undefined;
  const r = SKJEMA[navn] ?? ENS.find(([x]) => x.test(navn))?.[1], ren = rydd(data);
  if (!r) return ren;
  const ut = r(ren);
  return ut === BORT ? undefined : ut;
}
/** Kan ikke dataene brukes, er kilden som om den manglet: da sier flisa «Koble til …» eller «ingenting her», ikke noe rart */
export function vaskKilde<K extends { status: string; data?: unknown }>(navn: string, k: K): K {
  if (!('data' in k) || k.data === undefined) return k;
  const data = vask(navn, k.data);
  if (data !== undefined) return { ...k, data };
  const { data: _, ...uten } = k;
  return { ...uten, status: k.status === 'klar' && k.data !== null ? 'mangler' : k.status } as unknown as K;
}
