import test from 'node:test'; import assert from 'node:assert'; import { velg } from '../visning/velger.mjs';
const n = 'nedlastet';
const modeller = [
  { id: 'g12', navn: 'Gemma 4 12B', gb: 8.7, bilder: true, status: n, type: 'tekst' }, { id: 'q35', navn: 'Qwen 4 35B', gb: 19.1, status: n, type: 'tekst' },
  { id: 'q4', navn: 'Qwen 3.5 4B', gb: 5.6, status: n, type: 'tekst' }, { id: 'nb', navn: 'NB-Whisper', gb: 1.8, status: n, type: 'tale' },
  { id: 'gpt', navn: 'gpt-oss', gb: 13.5, status: 'ikke-lastet-ned', type: 'tekst' }, { id: 'u', navn: 'U', gb: 9, status: n, type: 'tekst', kategori: 'usensurert' }];
const L = (id, gpuGb, x = {}) => ({ id, gpuGb, status: 'klar', type: id === 'nb' ? 'tale' : 'tekst', ...x });
const mac = { tekst: true, tale: true, bilde: true, begge: false }, v = o => velg({ modeller, ...o });
test('Qwen 4 35B fra 13 GB ledig, ellers Gemma', () => {
  assert.deepEqual(v({ gpuLedig: 13, mac }).last, ['q35']); assert.equal(v({ gpuLedig: 12.9, mac }).tekst.id, 'g12');
  const o = { gpuLedig: 5, lastet: [L('g12', 8.7)], mac }; assert.equal(v(o).tekst.id, 'g12', 'samtale i gang'); assert.equal(v({ ...o, nySamtale: true }).tekst.id, 'q35');
  assert.equal(v({ gpuLedig: 14, behov: { tale: true } }).tekst.id, 'g12', 'tale trenger også plass'); assert.equal(v({ gpuLedig: 14, behov: { tale: true }, mac }).tekst.id, 'q35');
  assert.equal(v({ gpuLedig: 14, behov: { bilde: true } }).tekst.id, 'g12', 'ser ikke bilder'); });
test('tomt kort uten plass til Qwen: beste som får plass helt, aldri usensurert', () => { const r = v({ gpuLedig: 12, mac }); assert.deepEqual(r.tekst, { hvor: 'visning', id: 'g12' }); assert.deepEqual(r.last, ['g12']); });
test('som på bildet, 5,2 ledig og NB-Whisper inne: bytter til Qwen 3.5 4B', () => assert.equal(v({ gpuLedig: 5.2, lastet: [L('nb', 1.8)], mac: { ...mac, tekst: true } }).tekst.id, 'q4'));
test('spill på kortet: MacBooken chatter', () => { const r = v({ gpuLedig: 1, mac }); assert.equal(r.tekst.hvor, 'mac'); assert.deepEqual(r.last, []); });
test('tale under samtale: Mac først, modellen beholdes', () => { const r = v({ behov: { tale: true }, gpuLedig: 5, lastet: [L('g12', 8.7)], mac }); assert.equal(r.tekst.id, 'g12'); assert.equal(r.tale.hvor, 'mac'); assert.deepEqual([r.last, r.ut], [[], []]); });
test('tale uten Mac: legges ved siden av', () => { const r = v({ behov: { tale: true }, gpuLedig: 2, lastet: [L('g12', 8.7)] }); assert.deepEqual(r.last, ['nb']); assert.deepEqual(r.ut, []); });
test('tale uten Mac og uten plass: mindre tekstmodell', () => { const r = v({ behov: { tale: true }, gpuLedig: 0.5, lastet: [L('g12', 8.7)] }); assert.equal(r.tekst.id, 'q4'); assert.deepEqual(r.ut, ['g12']); assert.deepEqual(r.last, ['q4', 'nb']); });
test('Tors eget valg tas aldri ut', () => { const r = v({ behov: { tale: true }, gpuLedig: 0.5, lastet: [L('g12', 8.7, { valgtAvTor: true })] }); assert.equal(r.mangler, 1.3); });
test('bilde: ser selv, ellers Mac, ellers bytte', () => {
  assert.deepEqual(v({ behov: { bilde: true }, gpuLedig: 5, lastet: [L('g12', 8.7)], mac }).bilde, { hvor: 'visning', id: 'g12' });
  const r = v({ behov: { bilde: true }, gpuLedig: 9, lastet: [L('q4', 5.6)], mac }); assert.equal(r.tekst.id, 'q4'); assert.equal(r.bilde.hvor, 'mac');
  assert.equal(v({ behov: { bilde: true }, gpuLedig: 9, lastet: [L('q4', 5.6)] }).tekst.id, 'g12'); });
test('ny samtale kan bytte opp, samtale i gang gjør det ikke', () => { const o = { gpuLedig: 5, lastet: [L('q4', 5.6)], mac }; assert.equal(v(o).tekst.id, 'q4'); assert.equal(v({ ...o, nySamtale: true }).tekst.id, 'g12'); });
test('Mac med plass til én', () => { const r = v({ behov: { tale: true }, gpuLedig: 2, mac }); assert.equal(r.tekst.hvor, 'mac'); assert.equal(r.tale.hvor, 'visning'); });
test('ingenting får plass', () => assert.deepEqual(v({ gpuLedig: 5.2 }), { mangler: 0.4, id: 'q4' }));
