// Prøver av blokkeringen i Ro uten Safari og nett: node --test ro-tester/*.mjs
// Ligger utenfor ro-ios/, så de ikke pakkes med i appen. Nettstedene er oppdiktede. 22.12.2026.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const les = (f) => fs.readFileSync(new URL('../ro-ios/Utvidelse/' + f, import.meta.url), 'utf8');

/** En fane som åpner `adresse` med det som ligger i lageret. Gir adressen den ble sendt til, eller null. */
async function aapne(adresse, lager, klikk = false) {
  let sendtTil = null, trykk = null; const takter = [];
  const lag = () => ({ textContent: '', hidden: true, disabled: true, appendChild() {}, append() {}, remove() {}, addEventListener(t, f) { trykk = f; } });
  const deler = {};
  const g = { console, URL, URLSearchParams, Promise, setTimeout: () => 0, clearTimeout() {}, clearInterval() {}, setInterval: (f) => takter.push(f), history: { length: 1 },
    location: Object.assign(new URL(adresse), { replace: (u) => { sendtTil = u; } }),
    document: { head: lag(), documentElement: lag(), createElement: lag, getElementById: (id) => (deler[id] ??= lag()) },
    browser: { runtime: { sendMessage: () => Promise.resolve({}), getURL: (p) => 'https://utvidelsen.invalid/' + p },
      storage: { onChanged: { addListener() {} }, local: {
        get: async (n) => (n in lager ? { [n]: structuredClone(lager[n]) } : {}), set: async (o) => { Object.assign(lager, structuredClone(o)); }, remove: async () => {} } } } };
  g.window = g; g.top = g; g.globalThis = g;
  vm.createContext(g);
  vm.runInContext(les('felles.js'), g);
  vm.runInContext(les(klikk ? 'blokkert/blokkert.js' : 'moduler/blokk.js'), g);
  const vent = () => new Promise((r) => setTimeout(r, 5));
  await vent();
  if (klikk) {
    if (deler.likevel?.hidden !== false) return 'ingen knapp';
    for (let i = 0; i < 10; i++) takter[0]();
    await trykk(); await vent();
  }
  return sendtTil;
}
const stoppetAv = (u) => (u ? new URL(u).searchParams.get('s') : null);
const lager = (...blokkert) => ({ ro: { blokkert } });
const alltid = (side, pusterom) => ({ side, modus: 'alltid', pusterom });

test('to blokkeringer som dekker samme nettsted: ett pusterom er nok', async () => {
  const l = lager(alltid('eksempel.no', true), alltid('nyheter.eksempel.no', true));
  const u = await aapne('https://nyheter.eksempel.no/sak', l);
  assert.ok(stoppetAv(u));
  assert.equal(await aapne(u, l, true), 'https://nyheter.eksempel.no/sak');
  assert.equal(await aapne('https://nyheter.eksempel.no/sak', l), null, 'åpen uten å vente en gang til');
  assert.equal(await aapne('https://www.nyheter.eksempel.no/', l), null);
});
test('pusterom på det ene nettstedet åpner ikke resten', async () => {
  const l = lager(alltid('nyheter.eksempel.no', true), alltid('eksempel.no', true));
  const u = await aapne('https://nyheter.eksempel.no/', l);
  assert.equal(stoppetAv(u), 'nyheter.eksempel.no');
  await aapne(u, l, true);
  assert.equal(stoppetAv(await aapne('https://epost.eksempel.no/', l)), 'eksempel.no');
});
test('en blokkering uten pusterom stopper alltid, og vises før han har ventet', async () => {
  const l = lager(alltid('eksempel.no', true), alltid('nyheter.eksempel.no', false));
  const u = await aapne('https://nyheter.eksempel.no/', l);
  assert.equal(stoppetAv(u), 'nyheter.eksempel.no');
  assert.equal(await aapne(u, l, true), 'ingen knapp');
  assert.equal(stoppetAv(await aapne(await aapne('https://eksempel.no/', l), l, true).then(() => aapne('https://nyheter.eksempel.no/', l))), 'nyheter.eksempel.no');
});
test('etter ti minutter er det stengt igjen, og én blokkering virker som før', async () => {
  const l = lager(alltid('eksempel.no', true));
  await aapne(await aapne('https://m.eksempel.no/', l), l, true);
  assert.equal(await aapne('https://eksempel.no/', l), null);
  for (const n in l.roTillatt) l.roTillatt[n] -= 11 * 60 * 1000;
  assert.equal(stoppetAv(await aapne('https://eksempel.no/', l)), 'eksempel.no');
  assert.equal(await aapne('https://annet.no/', l), null);
});

// Skjermbilderunden 25.12.2026 (ingen-dager): tider som aldri slo inn
function ro() {
  const g = { browser: { runtime: { sendMessage: () => Promise.resolve({}) } } };
  g.globalThis = g;
  vm.createContext(g);
  vm.runInContext(les('felles.js'), g);
  return g.RO;
}
test('samme klokkeslett på Fra og Til gjelder hele døgnet, de valgte dagene', () => {
  const R = ro(), b = { side: 'eksempel.no', modus: 'tider', dager: [5], fra: 480, til: 480 };
  for (const t of [0, 8, 23]) assert.equal(R.aktiv(b, new Date(2026, 11, 25, t, 0)), true); // fredag
  assert.equal(R.aktiv(b, new Date(2026, 11, 26, 8, 0)), false);
  assert.equal(R.beskriv(b), 'fre hele døgnet');
});
test('en gammel regel uten dager sier at ingen er valgt', () => {
  assert.equal(ro().beskriv({ side: 'eksempel.no', modus: 'tider', dager: [] }), 'Ingen dager valgt');
});

// Etterkontrollen 25.12.2026 (etter-ro-06): æ, ø og å
test('et nettsted med æ, ø eller å blokkeres, også når Safari gir adressen kodet', async () => {
  const l = lager(alltid('blåbær.example', true));
  assert.equal(new URL('https://blåbær.example/').hostname, 'xn--blbr-roah.example');
  assert.equal(stoppetAv(await aapne('https://www.blåbær.example/sak', l)), 'blåbær.example');
  assert.equal(await aapne('https://annet.example/', l), null);
});
