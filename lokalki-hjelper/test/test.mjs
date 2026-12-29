import test from 'node:test'; import assert from 'node:assert'; import { spawn, execSync } from 'node:child_process'; import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { lagMachjelper, macer } from '../visning/machjelper.mjs';
const r = fs.mkdtempSync(path.join(os.tmpdir(), 'lkh ')), bin = r + '/bin';
for (const d of ['motor/llama', 'modeller', 'bin']) fs.mkdirSync(`${r}/${d}`, { recursive: true });
fs.copyFileSync('mac/hjelper.py', r + '/hjelper.py');
for (const f of ['motor/whisper-server', 'motor/llama/llama-server']) { fs.copyFileSync('test/falsk.py', `${r}/${f}`); fs.chmodSync(`${r}/${f}`, 0o755); }
for (const f of ['nb-whisper-large-q5_0.bin', 'gemma-4-E4B-it-Q4_K_M.gguf', 'gemma-4-E4B-mmproj-F16.gguf']) fs.writeFileSync(`${r}/modeller/${f}`, 'x');
const sett = (n, s) => { fs.writeFileSync(`${bin}/${n}`, '#!/bin/sh\n' + s + '\n', { mode: 0o755 }); };
const minne = gb => sett('sysctl', `echo ${16 * 2 ** 30}; echo ${Math.round(gb / 16 * 100)}`);
minne(12); sett('pgrep', 'exit 1'); sett('pmset', `echo "Now drawing from 'AC Power' 80%"`); sett('caffeinate', 'exec sleep 600');
const A = 'http://127.0.0.1:19943', H = { 'X-LokalKI': '1', 'Tailscale-User-Login': 'tor@x' };
const p = spawn('python3', [r + '/hjelper.py'], { env: { ...process.env, PATH: bin + ':' + process.env.PATH, LKH_PORT: '19943', LKH_EIER: 'tor@x' }, stdio: ['ignore', 'pipe', 'inherit'] });
let logg = ''; p.stdout.on('data', d => logg += d);
await new Promise(ok => p.stdout.once('data', ok));
test.after(() => { p.kill(); });
const medEier = (u, v) => fetch(u, { ...v, headers: { ...v.headers, 'Tailscale-User-Login': 'tor@x' } });
const ny = () => lagMachjelper({ adresser: [A], hent: medEier });
const WAV = Buffer.from('RIFF0000'), B = 'data:image/png;base64,AAAA';
test('slipper bare inn eieren', async () => {
  for (const h of [{}, { 'X-LokalKI': '1' }, { ...H, 'Tailscale-User-Login': 'y' }, { ...H, Origin: 'https://a' }, { 'Tailscale-User-Login': 'tor@x' }]) assert.equal((await fetch(A + '/helse', { headers: h })).status, 403);
  assert.equal((await fetch(A + '/helse', { headers: H })).status, 200);
});
test('tale og bilde', async () => { const m = ny(); assert.equal(await m.tale(WAV), 'Hei på deg'); assert.match(await m.bilde(B, 'hva?'), /^En katt/); assert.deepEqual(m.tilstand(), { klar: true }); });
test('bilder byttes med tekst, samme tekst hver gang', async () => {
  const m = ny(), inn = [{ role: 'system', content: 'a' }, { role: 'user', content: [{ type: 'text', text: 'hva er dette' }, { type: 'image_url', image_url: { url: B } }] }];
  const a = await m.lesBilder(inn), b = await m.lesBilder(inn); assert.deepEqual(a, b); assert.equal(typeof a[1].content, 'string'); assert.match(a[1].content, /hva er dette[\s\S]*En katt/); assert.ok(Array.isArray(inn[1].content));
});
test('ugyldig bilde og lyd', async () => { const m = ny(); assert.equal(await m.tale(Buffer.from('hei')), null); assert.equal(await m.bilde('http://ond/'), null); assert.match((await m.lesBilder([{ role: 'user', content: [{ type: 'image_url', image_url: { url: 'x' } }] }]))[0].content, /kunne ikke leses/); });
test('bygging sier nei og tar ut modellene', async () => {
  sett('pgrep', 'echo 1'); const m = ny(); assert.equal(await m.tale(WAV), null); assert.equal(m.tilstand().klar, false);
  await new Promise(o => setTimeout(o, 7000)); assert.match(logg, /tar ut NB-Whisper: MacBooken bygger/); assert.match(logg, /tar ut Gemma/); sett('pgrep', 'exit 1');
});
test('fullt minne: tale går, bilde ikke', async () => { minne(5); const m = ny(); assert.equal(await m.bilde(B, 'ny'), null); assert.equal(await m.tale(WAV), 'Hei på deg'); minne(12); });
test('lavt batteri', async () => { sett('pmset', `echo "Now drawing from 'Battery Power' 12%"`); assert.equal(await ny().tale(WAV), null); sett('pmset', 'echo 80%'); });
test('chat strømmer, og sier nei ved bygging', async () => { const m = ny(), r = await m.chat([{ role: 'user', content: 'hallo' }]); assert.match(await r.text(), /Hei[\s\S]*DONE/); assert.equal(await m.chat([{ role: 'x' }]), null); await m.sjekk(); assert.deepEqual(m.evner(), { tekst: true, tale: true, bilde: true, begge: true }); sett('pgrep', 'echo 1'); await m.sjekk(); assert.equal(await m.chat([{ role: 'user', content: 'a' }]), null); sett('pgrep', 'exit 1'); });
test('Mac borte', async () => { const m = lagMachjelper({ adresser: ['http://127.0.0.1:1'] }); assert.equal(await m.tale(WAV), null); assert.equal(await m.bilde(B), null); });
test('samtidige jobber', async () => { const m = ny(); const u = await Promise.all([m.tale(WAV), m.tale(WAV), m.bilde(B, 'q'), m.bilde(B, 'q')]); assert.ok(u.every(Boolean)); });
test('bare egne Macer på nett', () => assert.deepEqual(macer({ Self: { UserID: 1 }, Peer: { a: { Online: true, OS: 'macOS', UserID: 1, DNSName: 'Mb.t.ts.net.' }, b: { Online: true, OS: 'macOS', UserID: 2, DNSName: 'x.t.ts.net.' }, c: { Online: false, OS: 'macOS', UserID: 1, DNSName: 'y.t.ts.net.' }, d: { Online: true, OS: 'macOS', UserID: 1, DNSName: 'ond.no.' } } }), ['https://mb.t.ts.net:9943']));
test('eieren hentes fra Tailscale i bakgrunnen, og ny fil starter på nytt', async () => {
  sett('ts', `[ "$TAILSCALE_BE_CLI" = 1 ] && echo '{"Self":{"UserID":5},"User":{"5":{"LoginName":"tor@x"}}}'`);
  const env = { ...process.env, PATH: bin + ':' + process.env.PATH, LKH_PORT: '19953', LKH_TAILSCALE: bin + '/ts' }; delete env.LKH_EIER;
  const q = spawn('python3', [r + '/hjelper.py'], { env, stdio: ['ignore', 'pipe', 'inherit'] }); await new Promise(o => q.stdout.once('data', o));
  assert.equal((await fetch('http://127.0.0.1:19953/helse', { headers: H })).status, 200); assert.equal((await fetch('http://127.0.0.1:19953/helse', { headers: { ...H, 'Tailscale-User-Login': 'y' } })).status, 403);
  const t = new Date(Date.now() - 10000); fs.utimesSync(r + '/hjelper.py', t, t); await new Promise(o => q.once('exit', o));
});
test('ingen innhold i loggen', () => assert.ok(!/katt|Hei|hva/.test(logg)));
