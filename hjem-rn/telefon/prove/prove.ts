import type { Flis } from '../../bro';
import { medSkjulte, utenKrasj } from '../skjulte';
import { angreLegg, forslag, type Kladd, legg } from '../tilvegg';

// Regnestykkene for sending og skjulte fliser. Kjør: bash telefon/prove/kjor.sh
let feil = 0;
const ok = (n: string, v: boolean) => { if (!v) feil++; console.log(v ? 'ok  ' : 'FEIL', n); };
const F = (id: string, x: number, y: number, b: number, h: number): Flis => ({ id, type: id, x, y, b, h }), K = (e: Partial<Kladd> = {}): Kladd => ({ id: 'ny', type: 't', b: 1, h: 2, tid: 0, av: 'Tor', ...e });
const krasj = (l: Flis[]) => l.some((f, i) => l.some((g, j) => j < i && f.x < g.x + g.b && g.x < f.x + f.b && f.y < g.y + g.h && g.y < f.y + f.h) || f.x + f.b > 3 || f.y + f.h > 4);
const lik = (a: Flis[], b: Flis[]) => JSON.stringify([...a].sort((x, y) => x.id.localeCompare(y.id)).map((f) => [f.id, f.x, f.y, f.b, f.h])) === JSON.stringify([...b].sort((x, y) => x.id.localeCompare(y.id)).map((f) => [f.id, f.x, f.y, f.b, f.h]));
const vegg = [F('a', 0, 0, 1, 2), F('b', 1, 0, 2, 2), F('c', 0, 2, 1, 2)], full = [...vegg, F('d', 1, 2, 2, 2)];

const l = legg(vegg, K(), 'g', 'borte')!; ok('legges på ledig plass', l.fliser.length === 4 && !krasj(l.fliser));
ok('de andre står i ro', lik(l.fliser.filter((f) => f.id !== 'ny'), vegg)); ok('egen plass brukes', legg(vegg, K({ plass: { 'g.borte': { x: 2, y: 2 } } }), 'g', 'borte')!.fliser.at(-1)!.x === 2);
ok('tatt plass gir ny plass', !krasj(legg([...vegg, F('e', 2, 2, 1, 2)], K({ plass: { 'g.borte': { x: 2, y: 2 } } }), 'g', 'borte')!.fliser)); ok('fullt gir ingenting', legg(full, K(), 'g', 'borte') === null);
const fo = forslag(full, K(), 'g', () => false); ok('to forslag når det er fullt', fo.map((x) => x.slag).join() === 'mindre,bunke'); ok('låste fliser røres ikke', !forslag(full, K(), 'g', () => true).length);
const m = fo[0] as { slag: 'mindre'; f: Flis; b: number; h: number }, km = K({ grep: { 'g.borte': { slag: 'mindre', id: m.f.id, b: m.b, h: m.h, fra: { b: m.f.b, h: m.f.h } } } }), rm = legg(full, km, 'g', 'borte')!; ok('gjort mindre gir plass', !krasj(rm.fliser) && rm.fliser.length === 5);
ok('angre er som før', lik(angreLegg(rm.fliser, full, km, 'g', 'borte', rm.min), full)); const imens = [...rm.fliser.filter((f) => f.id !== 'a'), F('z', 0, 0, 1, 1)]; ok('angre beholder det som er gjort imens', lik(angreLegg(imens, full, km, 'g', 'borte', rm.min), [...full.filter((f) => f.id !== 'a'), F('z', 0, 0, 1, 1)]));
const kb = K({ grep: { 'g.borte': { slag: 'bunke', id: 'a', bunke: 'bu' } } }), rb = legg(full, kb, 'g', 'borte')!; ok('bunke tar plassen', rb.min === 'bu' && !krasj(rb.fliser) && rb.fliser.length === 4); ok('angre bunke', lik(angreLegg(rb.fliser, full, kb, 'g', 'borte', 'bu'), full));
const kh = K({ b: 1, h: 1, fra: { vegg: 'g', id: 'b' } }), rh = legg(full, kh, 'g', 'borte')!; ok('hentet flis har samme id og plass', lik(rh.fliser, full.map((f) => (f.id === 'b' ? { ...f, b: 1, h: 1 } : f)))); ok('angre hentet', lik(angreLegg(rh.fliser, full, kh, 'g', 'borte', 'b'), full));
ok('hentet, men tatt bort imens', legg(vegg.filter((f) => f.id !== 'b'), kh, 'g', 'borte')!.fliser.length === 3);

// Slått av for en profil
const vises = (f: Flis) => f.id !== 'c', synlig = full.filter(vises), etter = medSkjulte(full, [...synlig, F('n', 0, 2, 1, 1)], vises); ok('skjult flis blir liggende i raden', etter.some((f) => f.id === 'c')); ok('kommer tilbake på samme sted', lik(utenKrasj(medSkjulte(full, synlig, vises)), full));
const plass = medSkjulte(vegg, [...vegg.filter(vises), F('n', 0, 2, 1, 2)], vises); ok('er plassen tatt, får den en ledig', !krasj(utenKrasj(plass)) && utenKrasj(plass).length === 4); ok('tatt bort av henne er borte', medSkjulte(full, synlig.filter((f) => f.id !== 'a'), vises).every((f) => f.id !== 'a'));
console.log(feil ? `${feil} feil` : 'Alt stemmer'); if (feil) throw new Error('feil');
