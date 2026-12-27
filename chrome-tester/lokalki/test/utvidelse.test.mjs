// node --test utvidelse.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { lagUtvidelse, finnIder } from '../utvidelse.mjs';

const ID = 'a'.repeat(32), FREMMED = 'b'.repeat(32), PORT = 19944;
const rot = fs.mkdtempSync(path.join(os.tmpdir(), 'utv-'));
function legg(id, navn, update_url) {
  const d = path.join(rot, 'chrome', 'Default', 'Extensions', id, '1_0'); fs.mkdirSync(d, { recursive: true });
  fs.writeFileSync(path.join(d, 'manifest.json'), JSON.stringify({ name: navn, update_url }));
}
legg(ID, 'Tors verktøy', 'https://clients2.google.com/service/update2/crx');
legg(FREMMED, 'Noe annet', 'https://clients2.google.com/service/update2/crx');
legg('c'.repeat(32), 'Tors verktøy', 'https://ond.example/crx');

class Feil extends Error { constructor(status, kode, tekst) { super(tekst); this.status = status; this.kode = kode; this.ekstra = {}; } }
const M = { id: 'liten', navn: 'Liten', type: 'tekst', filer: [{ bytes: 1e9 }], kontekstvalg: [{ id: 'kort', tokens: 8192 }] };
const lastet = new Map(), ut = [], vent = [];
const modeller = [M, { ...M, id: 'usensurert', kategori: 'usensurert' }];
let treg = false, klokke = 1;
const u = lagUtvidelse({ port: PORT, rot, brukerdata: path.join(rot, 'chrome'), Feil,
  somFeil: e => ({ status: e.status || 500, json: { kode: e.kode || 'FEIL' }, ekstra: {} }), oppstart: Promise.resolve(),
  lesKropp: async req => { const d = []; for await (const c of req) d.push(c); return JSON.parse(Buffer.concat(d).toString() || '{}'); },
  json: (res, o, s = 200) => { res.writeHead(s); res.end(JSON.stringify(o)); },
  modeller: () => modeller, erNedlastet: () => true, bareInkognito: m => m.kategori === 'usensurert', lastet,
  medModell: async (id, o, jobb) => {
    let l = lastet.get(id); if (!l) { l = { id, status: 'klar', kontekst: o.kontekst, _aktive: new Set(), _brukt: 0 }; lastet.set(id, l); }
    try { if (treg) await new Promise(ok => vent.push(ok)); return await jobb(l, o.signal); } finally { l._brukt = klokke++; }
  },
  strom: () => null, samle: async () => ({ tekst: 'x' }), lastUt: async id => { ut.push(id); lastet.delete(id); }, loggFeil: () => {} });
const tjener = http.createServer(async (req, res) => { if (!await u(req, res)) { res.writeHead(418); res.end(); } });

const kall = (sti, { metode = 'POST', hoder = {}, kropp = {} } = {}) => new Promise((ok, nei) => {
  const h = { origin: `chrome-extension://${ID}`, 'x-lokalki': '1', ...hoder };
  for (const k of Object.keys(h)) if (h[k] === undefined) delete h[k];
  const r = http.request({ host: '127.0.0.1', port: PORT, path: sti, method: metode, headers: h }, res => { let b = ''; res.on('data', c => b += c); res.on('end', () => ok({ s: res.statusCode, j: b ? JSON.parse(b) : null })); });
  r.on('error', nei); r.end(metode === 'POST' ? JSON.stringify(kropp) : undefined);
});
const retting = () => kall('/api/utvidelse/retting', { kropp: { system: 's', bruker: 'b', skjema: { type: 'object' } } });
const slipp = () => kall('/api/utvidelse/slipp');

test.before(() => new Promise(ok => tjener.listen(PORT, '127.0.0.1', ok)));
test.after(() => { tjener.close(); fs.rmSync(rot, { recursive: true, force: true }); });

test('bare butikkutgaven av Tors verktøy regnes', () => assert.deepEqual([...finnIder(path.join(rot, 'chrome'))], [ID]));

test('avviser alt annet enn utvidelsen', async () => {
  const nei = [
    { hoder: { origin: undefined } }, { hoder: { origin: 'null' } }, { hoder: { origin: 'http://localhost:19944' } },
    { hoder: { origin: 'https://www.youtube.com' } }, { hoder: { origin: `chrome-extension://${FREMMED}` } },
    { hoder: { origin: `chrome-extension://${ID}.ond.example` } }, { hoder: { 'x-lokalki': undefined } },
    { hoder: { host: 'ond.example:19944' } }, { hoder: { 'x-forwarded-for': '100.64.0.1' } }, { hoder: { 'tailscale-user-login': 'a@b' } },
    { metode: 'GET', hoder: { origin: undefined, 'x-utvidelse': ID, 'sec-fetch-site': 'none' } }, { metode: 'OPTIONS' },
  ];
  for (const n of nei) assert.equal((await kall('/api/utvidelse/modeller', n)).s, 403, JSON.stringify(n));
});

test('resten av API-et går ikke gjennom døra', async () => {
  assert.equal((await kall('/api/chat')).s, 418);
  assert.equal((await kall('/api/utvidelse/../chat')).s, 418);
  assert.equal((await kall('/api/utvidelse/samtaler')).s, 404);
});

test('usensurerte modeller vises og brukes ikke', async () => {
  assert.deepEqual((await kall('/api/utvidelse/modeller')).j.modeller.map(m => m.id), ['liten']);
  assert.equal((await kall('/api/utvidelse/retting', { kropp: { modell: 'usensurert', system: 's', bruker: 'b', skjema: {} } })).j.modell, 'liten');
  lastet.clear(); ut.length = 0;
});

test('for lang tekst avvises', async () => assert.equal((await kall('/api/utvidelse/retting', { kropp: { system: 's', bruker: 'x'.repeat(40001), skjema: {} } })).s, 400));

test('slipper egen modell, også etter flere biter', async () => {
  lastet.clear(); ut.length = 0; await retting(); await retting(); await slipp(); assert.deepEqual(ut, ['liten']);
});

test('lar modellen ligge når Tor har brukt den etterpå', async () => {
  lastet.clear(); ut.length = 0; await retting(); lastet.get('liten')._brukt = klokke++; await slipp(); assert.deepEqual(ut, []);
  await retting(); await slipp(); assert.deepEqual(ut, []); // den er ikke vår lenger
});

test('lar modeller Tor lastet, ligge', async () => {
  lastet.clear(); ut.length = 0; lastet.set('liten', { id: 'liten', status: 'klar', kontekst: 8192, _aktive: new Set(), _brukt: 0 });
  await retting(); await slipp(); assert.deepEqual(ut, []);
});

test('høyst tre rettinger samtidig', async () => {
  lastet.clear(); treg = true;
  const p = [retting(), retting(), retting()];
  while (vent.length < 3) await new Promise(ok => setTimeout(ok, 5));
  assert.equal((await retting()).s, 409);
  treg = false; vent.splice(0).forEach(ok => ok()); await Promise.all(p);
});

test('en egen liten modellfil velges ikke av seg selv foran katalogens', async () => {
  lastet.clear(); const m = { ...M, id: 'egen-bitteliten', egen: true, filer: [{ bytes: 1e8 }] };
  modeller.push(m);
  assert.equal((await retting()).j.modell, 'liten');
  modeller.pop();
});
