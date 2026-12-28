import type { Flis } from '../../bro';
import { medSkjulte, utenKrasj } from '../skjulte';
import { bobleramme, meldBobleramme } from '../../meny/bobleramme';
import { angreLegg, type Kladd, legg, storsteHer } from '../tilvegg';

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
const B = (...ids: string[]) => ({ bytt: { 'g.borte': ids } }), ks = K(B('a')), rs = legg(full, ks, 'g', 'borte')!; ok('bytter ut flisa han trykket på, på samme plass', !krasj(rs.fliser) && rs.fliser.length === 4 && !rs.fliser.some((f) => f.id === 'a') && rs.fliser.at(-1)!.x === 0 && rs.fliser.at(-1)!.y === 0);
ok('angre legger den gamle på nøyaktig samme sted', lik(angreLegg(rs.fliser, full, ks, 'g', 'borte', 'ny'), full)); const imens = [...rs.fliser.filter((f) => f.id !== 'c'), F('z', 0, 2, 1, 1)]; ok('angre beholder det som er gjort imens', lik(angreLegg(imens, full, ks, 'g', 'borte', 'ny'), [...full.filter((f) => f.id !== 'c'), F('z', 0, 2, 1, 1)]));
const kstor = K({ b: 2, h: 2, ...B('a') }); ok('for liten gir ingenting', legg(full, kstor, 'g', 'borte') === null); const sh = storsteHer(full, kstor, 'g', 'borte'); ok('mindre utgave som passer', sh?.b === 1 && sh.h === 2);
const kto = K({ b: 2, h: 2, ...B('a', 'b') }), rt = legg(full, kto, 'g', 'borte')!; ok('en flis til gir plass', !krasj(rt.fliser) && rt.fliser.length === 3); ok('angre to', lik(angreLegg(rt.fliser, full, kto, 'g', 'borte', 'ny'), full));
const kh = K({ b: 1, h: 1, fra: { vegg: 'g', id: 'b' } }), rh = legg(full, kh, 'g', 'borte')!; ok('hentet flis har samme id og plass', lik(rh.fliser, full.map((f) => (f.id === 'b' ? { ...f, b: 1, h: 1 } : f)))); ok('angre hentet', lik(angreLegg(rh.fliser, full, kh, 'g', 'borte', 'b'), full));
ok('hentet, men tatt bort imens', legg(vegg.filter((f) => f.id !== 'b'), kh, 'g', 'borte')!.fliser.length === 3);

// Slått av for en profil
const vises = (f: Flis) => f.id !== 'c', synlig = full.filter(vises), etter = medSkjulte(full, [...synlig, F('n', 0, 2, 1, 1)], vises); ok('skjult flis blir liggende i raden', etter.some((f) => f.id === 'c')); ok('kommer tilbake på samme sted', lik(utenKrasj(medSkjulte(full, synlig, vises)), full));
const plass = medSkjulte(vegg, [...vegg.filter(vises), F('n', 0, 2, 1, 2)], vises); ok('er plassen tatt, får den en ledig', !krasj(utenKrasj(plass)) && utenKrasj(plass).length === 4); ok('tatt bort av henne er borte', medSkjulte(full, synlig.filter((f) => f.id !== 'a'), vises).every((f) => f.id !== 'a'));
// Arket har sin egen boble. Når det lukkes, skal plassen til den på veggen stå.
meldBobleramme(true, [{ x: 1, y: 2, b: 3, h: 4 }]); meldBobleramme(false, [{ x: 9, y: 9, b: 9, h: 9 }]); meldBobleramme(false, []);
ok('boblen i et ark rører ikke plassen til den på veggen', JSON.stringify(bobleramme.les()) === '[{"x":1,"y":2,"b":3,"h":4}]'); meldBobleramme(true, []); ok('boblen på veggen tar bort sin egen', bobleramme.les().length === 0);
console.log(feil ? `${feil} feil` : 'Alt stemmer'); if (feil) throw new Error('feil');
