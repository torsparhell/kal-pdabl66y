// Oppdiktet server til prøven i emulatoren: svarer som Supabase på det Hjemme for Android bruker, og spiller iPaden i gangen, som
// kvitterer når flisene i «venter» faktisk ligger i raden. Alt er oppdiktet og ligger bare i minnet. node server.mjs <port> <mappe med kode>
import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const PORT = Number(process.argv[2] ?? 8787), KODE = process.argv[3] ?? '.';
const rader = new Map(), sokler = new Set(), logg = [];
let n = 0, ipadPaa = true;
const naa = () => new Date(Date.now() + ++n).toISOString().replace('Z', '+00:00');
const legg = (id, v) => { rader.set(id, { id, data: { v }, updated_at: naa() }); si('UPDATE', id); };
const fl = (id, type, x, y, b, h) => ({ id, type, x, y, b, h });
legg('hjem.vegger.gang', { navn: 'Gang', laget: '2026-01-01T00:00:00Z', enhet: 'prøve-1' });
legg('hjem.vegger.gang.skjerm', { b: 1112, h: 794 }); legg('hjem.vegger.gang.valg', 'rn');
legg('hjem.vegger.kjokken', { navn: 'Kjøkken', laget: '2026-01-02T00:00:00Z', enhet: 'prøve-2' });
legg('hjem.vegger.kjokken.skjerm', { b: 1032, h: 752 }); legg('hjem.vegger.kjokken.valg', 'rn');
for (const p of ['Tor', 'Elisabeth']) {
  legg(`hjem.prove.rn.vegg.gang.${p}.borte`, [fl('klokke', 'klokke', 0, 0, 1, 1), fl('vaer', 'vaer', 1, 0, 1, 2), fl('n1', 'notat', 0, 1, 1, 1), fl('handle', 'handle', 2, 0, 1, 2)]);
  // Full vegg
  legg(`hjem.prove.rn.vegg.kjokken.${p}.borte`, [fl('klokke', 'klokke', 0, 0, 1, 2), fl('vaer', 'vaer', 1, 0, 2, 2), fl('handle', 'handle', 0, 2, 1, 2), fl('n2', 'notat', 1, 2, 2, 2)]);
}
legg('hjem.prove.rn.innhold.n1', { type: 'notat', tekst: 'Oppdiktet lapp' }); legg('hjem.prove.rn.innhold.n2', { type: 'notat', tekst: 'Enda en oppdiktet lapp' });
rader.set('sted', { id: 'sted', data: { lat: 60, lon: 11, navn: 'Eksempelby' }, updated_at: naa() });
const idag = new Date().toISOString().slice(0, 10);
const LISTE = ['Melk', 'Brød', 'Epler', 'Kaffe'].map((tekst, i) => ({ id: `h${i}`, liste: 'handle', tekst, done: false, created_at: naa(), laget_av: 'Tor' })).concat(['Vanne plantene', 'Bytte lyspære'].map((tekst, i) => ({ id: `s${i}`, liste: 'huske', tekst, done: false, frist: idag, created_at: naa(), laget_av: 'Tor' })));
const BESKJED = [{ id: 'b1', fra: 'Tor', til: 'Alle', tekst: 'Oppdiktet beskjed', tegning: null, sett_at: null, arkivert: false, created_at: naa() }];
const HUS = [['light.stue', 'Stua', 'lys', 'on', 'Stue'], ['light.gang', 'Gangen', 'lys', 'off', 'Gang'], ['climate.stue', 'Varmepumpa', 'varme', 'heat', 'Stue']].map(([id, navn, slag, state, rom]) => ({ id, navn, slag, state, rom, attr: slag === 'varme' ? { current_temperature: 21, temperature: 22 } : { brightness: 180 }, kan: ['turn_on', 'turn_off'] }));

function treff(id, r, q) {
  const like = (m) => new RegExp('^' + m.replace(/[.]/g, '\\.').replace(/\*/g, '.*') + '$').test(id);
  if (q.has('id')) { const v = q.get('id'); if (v.startsWith('eq.') && id !== v.slice(3)) return false; if (v.startsWith('in.') && !v.includes(`"${id}"`)) return false; }
  if (q.has('or') && !q.get('or').slice(1, -1).split(',').some((x) => (x.startsWith('id.like.') ? like(x.slice(8)) : x.startsWith('id.eq.') && id === x.slice(6)))) return false;
  if (q.has('updated_at') && Date.parse(q.get('updated_at').slice(3)) !== Date.parse(r.updated_at)) return false;
  return true;
}
/** iPaden: svarer når det som ventes på, ligger der */
function ipad() {
  if (!ipadPaa) return;
  for (const [id, r] of [...rader]) if (id.startsWith('hjem.rn.valg.sendt.')) {
    const s = r.data.v, m = 'hjem.rn.valg.mottatt.' + id.slice(19), har = (rad) => new Set((rader.get(rad)?.data.v ?? []).map((f) => f.id));
    if (rader.get(m)?.data.v.id === s.id) continue;
    if (Object.entries(s.venter ?? {}).every(([rad, l]) => l.every((x) => har(rad).has(x))) && Object.entries(s.borte ?? {}).every(([rad, l]) => l.every((x) => !har(rad).has(x)))) setTimeout(() => legg(m, { id: s.id, tid: Date.now() }), 700);
  }
}
const ramme = (t) => { const b = Buffer.from(t), h = b.length < 126 ? Buffer.from([0x81, b.length]) : b.length < 65536 ? Buffer.from([0x81, 126, b.length >> 8, b.length & 255]) : (() => { const x = Buffer.alloc(10); x[0] = 0x81; x[1] = 127; x.writeBigUInt64BE(BigInt(b.length), 2); return x; })(); return Buffer.concat([h, b]); };
function si(type, id) { for (const s of sokler) if (s.emne) s.write(ramme(JSON.stringify({ topic: s.emne, event: 'postgres_changes', payload: { data: type === 'DELETE' ? { type, old_record: { id } } : { type, record: rader.get(id) } } }))); }

const VAER = () => { const t0 = Math.floor(Date.now() / 3600000) * 3600000, S = ['clearsky_day', 'partlycloudy_day', 'rain', 'cloudy', 'snow', 'fair_night']; return { properties: { timeseries: Array.from({ length: 60 }, (_, i) => ({ time: new Date(t0 + i * 3600000).toISOString().replace('.000', ''), data: { instant: { details: { air_temperature: Math.round(Math.sin(i / 4) * 60) / 10, wind_speed: 3 } }, next_1_hours: { summary: { symbol_code: S[Math.floor(i / 5) % 6] }, details: { precipitation_amount: i % 5 === 2 ? 1.2 : 0 } } } })) } }; };

const tjener = http.createServer((q, s) => {
  const u = new URL(q.url, 'http://x'), sti = u.pathname; let kropp = '';
  q.on('data', (d) => (kropp += d)); q.on('end', () => {
    const svar = (o, kode = 200) => { const t = typeof o === 'string' || Buffer.isBuffer(o) ? o : JSON.stringify(o); s.writeHead(kode, { 'Content-Type': 'application/json' }); s.end(t); }, b = kropp ? JSON.parse(kropp) : null;
    logg.push(`${q.method} ${sti}${sti.includes('app_feil') || sti.includes('krasj') ? ' ' + kropp.slice(0, 6000) : ''}`);
    if (sti === '/_/logg') return svar(logg.join('\n'));
    if (sti === '/_/rader') return svar(Object.fromEntries([...rader].map(([k, r]) => [k, r.data.v])));
    if (sti === '/_/sett') { for (const [id, v] of Object.entries(b)) { if (v === null) { rader.delete(id); si('DELETE', id); } else legg(id, v); } ipad(); return svar('{}'); }
    if (sti === '/_/ipad') { ipadPaa = b.paa; ipad(); return svar('{}'); }
    if (sti.startsWith('/kode/')) { const f = path.join(KODE, path.basename(sti)); return fs.existsSync(f) ? svar(fs.readFileSync(f)) : svar('{}', 404); }
    if (sti === '/auth/v1/token') return svar({ access_token: 'oppdiktet-tilgang', refresh_token: 'oppdiktet-fornying', expires_in: 360000 });
    if (sti.startsWith('/weatherapi')) return svar(VAER());
    if (sti === '/functions/v1/hjem/ha-status') return svar({ entiteter: HUS });
    if (sti === '/rest/v1/hjem_liste') { const l = u.searchParams.get('liste') ?? ''; return svar(q.method === 'GET' ? LISTE.filter((x) => (l.startsWith('eq.') ? x.liste === l.slice(3) : l.startsWith('neq.') ? x.liste !== l.slice(4) : true)) : '[]'); }
    if (sti === '/rest/v1/hjem_beskjed') return svar(q.method === 'GET' ? BESKJED : '[]');
    if (sti === '/rest/v1/rpc/hjem_sparing') return svar({ kontoer: [{ id: '1', navn: 'Oppdiktet', saldo: 1000 }], historikk: [] });
    if (sti !== '/rest/v1/hjem_innstillinger') return svar('[]');
    const p = u.searchParams, prefer = q.headers.prefer ?? '', alle = [...rader].filter(([id, r]) => treff(id, r, p));
    if (q.method === 'GET') return svar(alle.map(([, r]) => r));
    if (q.method === 'DELETE') { for (const [id] of alle) { rader.delete(id); si('DELETE', id); } return svar('[]'); }
    if (q.method === 'PATCH') { for (const [id, r] of alle) { rader.set(id, { ...r, ...b }); si('UPDATE', id); } ipad(); return svar(alle.map(([id]) => ({ id }))); }
    if (rader.has(b.id) && prefer.includes('ignore-duplicates')) return svar('[]');
    rader.set(b.id, { ...rader.get(b.id), ...b }); si('INSERT', b.id); ipad(); return svar([{ id: b.id }], 201);
  });
});
// Sanntid: bare det som trengs for å bli med på en kanal og få endringer
tjener.on('upgrade', (q, s) => {
  s.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ' + crypto.createHash('sha1').update(q.headers['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64') + '\r\n\r\n');
  let buf = Buffer.alloc(0); s.on('error', () => {}); s.on('close', () => sokler.delete(s));
  s.on('data', (d) => {
    buf = Buffer.concat([buf, d]);
    for (;;) {
      if (buf.length < 2) return; let l = buf[1] & 127, o = 2; if (l === 126) { if (buf.length < 4) return; l = buf.readUInt16BE(2); o = 4; } else if (l === 127) { if (buf.length < 10) return; l = Number(buf.readBigUInt64BE(2)); o = 10; }
      if (buf.length < o + 4 + l) return; const m = buf.subarray(o, o + 4), t = Buffer.from(buf.subarray(o + 4, o + 4 + l)).map((x, i) => x ^ m[i % 4]), op = buf[0] & 15; buf = buf.subarray(o + 4 + l);
      if (op === 8) { s.end(); return; } if (op !== 1) continue;
      const x = JSON.parse(t.toString()); if (x.event === 'phx_join') { if (x.topic === 'realtime:hjem-rn') { s.emne = x.topic; sokler.add(s); } s.write(ramme(JSON.stringify({ topic: x.topic, event: 'phx_reply', ref: x.ref, payload: { status: 'ok', response: {} } }))); }
    }
  });
});
// Emulatoren bruker denne serveren som mellomledd til alt. Den slipper ingenting videre, så appen kan ikke nå noe ekte.
tjener.on('connect', (q, s) => { s.on('error', () => {}); s.end('HTTP/1.1 403 Stengt\r\n\r\n'); });
tjener.listen(PORT, '0.0.0.0', () => console.log('Prøveserveren går på ' + PORT));
