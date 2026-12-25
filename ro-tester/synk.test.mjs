// Prøver av synken mellom Safari-utvidelsen og appen (etter-ro-04 og 05, 25.12.2026): node --test ro-tester/*.mjs
// Appen er etterlignet her. Den ekte flettingen er RoInnstillinger.flett i Swift; her sjekkes det utvidelsen sender og tar imot.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const les = (f) => fs.readFileSync(new URL('../ro-ios/Utvidelse/' + f, import.meta.url), 'utf8');
const vent = () => new Promise((r) => setTimeout(r, 10));

async function oppsett(app) {
  const lager = {};
  let mottar = null;
  const g = { console, URL, Promise, setTimeout, clearTimeout,
    fetch: async () => ({ json: async () => ({}) }),
    TV_AC: { extensionDefaultConfig: (x) => x, snippets: {}, filterCompactRules: () => [] },
    browser: {
      runtime: { sendMessage: async () => ({}), getURL: (p) => p, onMessage: { addListener: (f) => { mottar = f; } },
        sendNativeMessage: async (_, m) => app.svar(structuredClone(m)) },
      storage: { onChanged: { addListener() {} }, local: {
        get: async (n) => (n in lager ? { [n]: structuredClone(lager[n]) } : {}),
        set: async (o) => { Object.assign(lager, structuredClone(o)); } } },
      declarativeNetRequest: { updateEnabledRulesets: async () => {}, updateDynamicRules: async () => {} } } };
  g.globalThis = g;
  vm.createContext(g);
  vm.runInContext(les('felles.js'), g);
  vm.runInContext(les('bakgrunn.js'), g);
  await vent();
  return { lager, send: (m) => new Promise((r) => mottar(m, {}, r)) };
}
const sider = (i) => i.blokkert.map((b) => b.side).sort().join();
/** Fletter bare blokkeringslista, som RoInnstillinger.flett. */
const nyApp = () => ({
  innst: { endret: 1, blokkert: [], sider: {} }, nede: false, nokkelring: null,
  svar(m) {
    if (this.nede) throw new Error('ingen kontakt');
    if (m.type === 'lagre') {
      if (this.nokkelring) return { ok: false, feil: this.nokkelring, innst: this.innst };
      const f = (i) => new Set(i.blokkert.map((b) => b.side));
      const g = f(m.grunnlag), mine = f(m.innst), deres = f(this.innst);
      const alle = [...m.innst.blokkert, ...this.innst.blokkert.filter((b) => !mine.has(b.side))];
      this.innst = { ...this.innst, endret: Date.now() / 1000,
        blokkert: alle.filter((b) => (mine.has(b.side) !== g.has(b.side) ? mine.has(b.side) : deres.has(b.side))) };
    }
    return { ok: true, innst: structuredClone(this.innst) };
  },
});

test('blokkering fra Safari uten kontakt med appen, og en endring i appen etterpå: begge blir stående', async () => {
  const app = nyApp();
  const { lager, send } = await oppsett(app);
  app.nede = true;
  assert.equal((await send({ ro: 'blokker', side: 'fra-safari.example' })).venter, 'fikk ikke kontakt med appen');
  assert.equal(lager.ro.usendt, true);
  app.innst = { ...app.innst, endret: Date.now() / 1000 + 5, blokkert: [{ side: 'fra-appen.example', modus: 'alltid' }] };
  app.nede = false;
  await send({ ro: 'synk', tving: true });
  assert.equal(sider(app.innst), 'fra-appen.example,fra-safari.example');
  assert.equal(sider(lager.ro), 'fra-appen.example,fra-safari.example');
  assert.equal(lager.ro.usendt, undefined);
});
test('sier nøkkelringen nei, får siden vite hvorfor, og endringen sendes senere', async () => {
  const app = nyApp();
  const { lager, send } = await oppsett(app);
  app.nokkelring = 'lagring feilet (-34018)';
  assert.equal((await send({ ro: 'blokker', side: 'eksempel.example' })).venter, 'lagring feilet (-34018)');
  assert.equal(sider(app.innst), '');
  app.nokkelring = null;
  await send({ ro: 'synk', tving: true });
  assert.equal(sider(app.innst), 'eksempel.example');
  assert.equal(lager.ro.usendt, undefined);
});
