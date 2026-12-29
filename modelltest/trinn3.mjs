// Trinn 3: finne og rette ekte feil i Brev. Modellen leser selv (SØK/LES), med og uten notatene i Supabase.
// Ingenting modellen skriver blir kjørt eller sendt ut av PC-en. Alle svar krypteres.
import fs from 'node:fs'; import http from 'node:http'; import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { lagre } from './krypt.mjs';
const git = (...a) => spawnSync('git', a, { encoding: 'utf8', maxBuffer: 3e7 });
const res = { start: new Date().toISOString(), retro: [], sveip: [], dom: [], logg: [] };
const lever = (hva) => {
  lagre('trinn3', res);
  const g = (...a) => git('-c', 'user.name=modelltest', '-c', 'user.email=modelltest@users.noreply.github.com', ...a);
  g('add', 'modelltest/ut'); g('commit', '-m', `modelltest: t3 ${hva} [skip ci]`); g('pull', '--rebase', 'origin', 'modelltest'); g('push', 'origin', 'HEAD:modelltest');
};
function kall(sti, kropp, ms = 1200000) {
  return new Promise((ok) => {
    const r = http.request({ host: '127.0.0.1', port: 9932, path: sti, method: 'POST', headers: { 'X-LokalKI': '1', 'Content-Type': 'application/json' } }, (s) => {
      let t = ''; s.setEncoding('utf8'); s.on('data', (d) => (t += d));
      s.on('end', () => { try { ok({ status: s.statusCode, ...JSON.parse(t) }); } catch { ok({ status: s.statusCode, tekst: t }); } });
    });
    r.setTimeout(ms, () => r.destroy(new Error('tidsgrense')));
    r.on('error', (e) => ok({ status: 0, feil: { kode: e.message } }));
    r.write(JSON.stringify(kropp)); r.end();
  });
}
async function spor(modell, meldinger, kontekst) {
  const t = Date.now();
  const kropp = { modell, strom: false, meldinger, maksTokens: Math.max(4000, Math.min(24000, kontekst - Math.ceil(meldinger.reduce((a, x) => a + x.content.length, 0) / 2.8) - 600)), temperatur: 0.2, kontekst };
  let s = await kall('/api/chat', kropp);
  if (s.status === 409 && (s.bytt ?? s.feil?.bytt)) s = await kall('/api/chat', { ...kropp, bytt: s.bytt ?? s.feil.bytt });
  if (s.status !== 200) res.logg.push({ modell, status: s.status, feil: s.feil ?? s.tekst });
  return { ok: s.status === 200, tekst: s.status === 200 ? s.tekst ?? '' : '', sek: (Date.now() - t) / 1000, grunn: s.grunn, inn: s.timings?.prompt_n ?? 0, ut: s.timings?.predicted_n ?? 0 };
}
// ---- Supabase, bare lesing med en nøkkel som lages her og bare finnes i minnet ----
const nokkel = crypto.randomBytes(32).toString('hex');
const pub = git('grep', '-ohE', 'sb_publishable_[A-Za-z0-9_-]+', 'HEAD', '--', 'felles/Sources/Felles/Supabase.swift').stdout.match(/sb_publishable_[A-Za-z0-9_-]+/)?.[0];
let rader = null;
async function hentRader() {
  if (rader) return rader;
  try {
    const s = await fetch('https://oqdjxiokzjepznvhbvkn.supabase.co/rest/v1/rpc/lokal_ki_les', { method: 'POST', headers: { apikey: pub, 'Content-Type': 'application/json' }, body: JSON.stringify({ p_nokkel: nokkel, p_hva: 'alt' }) });
    if (s.ok) rader = await s.json(); else res.sbStatus = s.status;
  } catch (e) { res.sbStatus = e.message; }
  return rader;
}
// ---- filer ----
const erKode = (f) => /^(brev-ios|brev-mac|brev-windows)\/.*\.(swift|cs)$/.test(f) && !/Tests?\//.test(f);
function les(sha) {
  const filer = new Map();
  for (const f of git('ls-tree', '-r', '--name-only', sha, '--', 'brev-ios', 'brev-mac', 'brev-windows').stdout.split('\n').filter(erKode))
    filer.set(f, git('show', `${sha}:${f}`).stdout.replace(/\r/g, '').split('\n'));
  return filer;
}
const nummerer = (l, fra, til) => l.slice(fra - 1, til).map((x, i) => `${fra + i}: ${x}`).join('\n');
async function utfor(filer, linje, notater) {
  let m;
  if (/^FILER\b/.test(linje)) return [...filer].map(([f, l]) => `${f} (${l.length})`).join('\n');
  if ((m = linje.match(/^SØK:\s*(.+)$/))) {
    let re; try { re = new RegExp(m[1].trim(), 'i'); } catch { re = new RegExp(m[1].trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i'); }
    const treff = [];
    for (const [f, l] of filer) l.forEach((x, i) => { if (re.test(x)) treff.push(`${f}:${i + 1}: ${x.trim().slice(0, 160)}`); });
    return treff.length ? `${treff.length} treff\n` + treff.slice(0, 40).join('\n') : 'Ingen treff.';
  }
  if ((m = linje.match(/^LES:\s*(\S+)\s+(\d+)\s*-\s*(\d+)/))) {
    const f = [...filer.keys()].find((k) => k === m[1] || k.endsWith('/' + m[1]));
    if (!f) return 'Fila finnes ikke.';
    const fra = Math.max(1, +m[2]), til = Math.min(+m[3], fra + 199);
    return `${f}\n${nummerer(filer.get(f), fra, til)}`.slice(0, 12000);
  }
  if (notater && /^NOTATER\b/.test(linje)) return (await hentRader())?.map((r) => `${r.kilde}/${r.id}: ${(r.om ?? '').slice(0, 100)}`).join('\n') ?? 'Får ikke lest.';
  if (notater && (m = linje.match(/^NOTAT:\s*(\S+)/))) return (await hentRader())?.find((r) => `${r.kilde}/${r.id}` === m[1])?.tekst.slice(0, 10000) ?? 'Finnes ikke.';
  return null;
}
const SAKER = [
  { id: 'regler-tar-igjen', sha: 'f39b67c26ab3f7a4c5a7ef2a12b31b5741857f2d', klage: 'Jeg flyttet en e-post tilbake til innboksen, men så tar reglene den ut igjen ved neste oppdatering.' },
  { id: 'angre-kjor-regel', sha: 'e1791d10bcb5d04aa3b6fbabf0df6570d3fe6c2d', klage: 'Jeg trykket «Kjør regelen nå» og så Angre. E-postene kom tilbake, men forsvant igjen ved neste oppdatering.' },
  { id: 'kladd-mister-ord', sha: '8255d0aa97236c9f8957be3648197ba8d09565f0', klage: 'Jeg skrev på en e-post og byttet til en annen app (eller trykket ⌘Q). Da jeg kom tilbake, manglet de siste ordene i kladden.' },
];
async function retro(modell, kontekst, sak, filer, notater) {
  const start = `Du feilsøker e-postappen Brev (Swift: brev-ios og brev-mac deler Services; C#: brev-windows). Tor melder (iPhone/Mac): «${sak.klage}»
Finn årsaken i koden. Du styrer lesingen selv. Svar med ÉN kommando om gangen, alene på en linje:
SØK: regulært uttrykk
LES: filnavn 100-250   (høyst 200 linjer)
FILER${notater ? '\nNOTATER   (liste over Tors prosjektnotater)\nNOTAT: ctx/p-brev' : ''}
Når du vet årsaken, svar:
SVAR:
FIL: ...
LINJE: ...
ÅRSAK: ...
RETTING: kort kode
Du har høyst 18 kommandoer. Koden er stor, så søk først.`;
  const m = [{ role: 'user', content: start }];
  const r = { modell, id: sak.id, notater, steg: [], sek: 0, inn: 0, ut: 0, svar: null };
  for (let n = 1; n <= 20 && r.svar === null; n++) {
    const s = await spor(modell, m, kontekst); r.sek += s.sek; r.inn += s.inn; r.ut += s.ut;
    if (!s.ok) { r.avbrutt = true; break; }
    const i = s.tekst.search(/^\s*\**SVAR:/m);
    const linje = s.tekst.split('\n').map((x) => x.replace(/^[\s`*>-]+|[`*\s]+$/g, '')).find((x) => /^(SØK:|LES:|FILER|NOTATER|NOTAT:)/.test(x));
    if (i >= 0 && !linje) { r.svar = s.tekst.slice(i, i + 3000); break; }
    const ut = linje ? await utfor(filer, linje, notater) : null;
    if (s.grunn === 'length') r.kuttet = (r.kuttet ?? 0) + 1;
    r.steg.push(linje ?? '(uten kommando) ' + s.tekst.slice(0, 200));
    m.push({ role: 'assistant', content: (linje ?? s.tekst.slice(0, 500)) || '(tomt)' });
    m.push({ role: 'user', content: (ut ?? 'Ukjent kommando.') + (n >= 17 ? '\n\nNå må du svare med SVAR: ut fra det du har sett.' : `\n\n(${18 - n} kommandoer igjen)`) });
    // Gamle utskrifter fjernes så samtalen får plass.
    let lengde = m.reduce((a, x) => a + x.content.length, 0);
    for (let k = 2; lengde > 60000 && k < m.length - 2; k += 2) if (m[k].content.length > 300) { lengde -= m[k].content.length - 40; m[k].content = '(gammel utskrift fjernet)'; }
  }
  res.retro.push(r); console.log('retro', modell, sak.id, notater, r.steg.length, r.svar !== null);
}
function biter(filer, bare) {
  const ut = [];
  for (const [f, l] of filer) {
    if (bare && !bare.test(f)) continue;
    for (let fra = 1; fra <= l.length; fra += 420) { const til = Math.min(l.length, fra + 459); ut.push({ f, fra, til }); if (til === l.length) break; }
  }
  return ut;
}
async function sveip(modell, kontekst, filer, liste, frist) {
  let n = 0;
  for (const b of liste) {
    if (Date.now() > frist) { res.logg.push({ modell, stoppet: 'tidsfrist', tatt: n, av: liste.length }); break; }
    const s = await spor(modell, [{ role: 'user', content: `Du går gjennom kode i e-postappen Brev for å finne ekte feil som brukeren merker: tapte data, e-post sendt to ganger eller ikke i det hele tatt, handling på feil e-post, knapper som ikke gjør noe, ting som ikke overlever uten nett. Ikke stil, ikke forslag, ikke «kan teoretisk».
Svar med høyst 3 funn, ett per linje, slik:
FUNN | linje | høy/middels/lav | hva brukeren opplever, og hvorfor
Finner du ingen sikre feil, svar bare INGEN.

${b.f}\n${nummerer(filer.get(b.f), b.fra, b.til)}` }], kontekst);
    const funn = [...s.tekst.matchAll(/^\W*FUNN\s*\|\s*(\d+)[^|]*\|\s*(\S+)\s*\|\s*(.+)$/gm)].slice(0, 3).map((x) => ({ linje: +x[1], alvor: x[2].toLowerCase(), hva: x[3].slice(0, 500) }));
    res.sveip.push({ modell, ...b, funn, grunn: s.grunn, sek: s.sek, inn: s.inn, ut: s.ut, ok: s.ok });
    if (++n % 25 === 0) lever(`sveip ${modell} ${n}/${liste.length}`);
  }
}
// En annen (større) modell prøver å motbevise hvert funn.
async function dom(modell, kontekst, filer, frist) {
  const alle = res.sveip.filter((x) => x.modell !== modell).flatMap((x) => x.funn.map((y) => ({ f: x.f, ...y }))).filter((y) => !/^lav/.test(y.alvor))
    .sort((a, b) => /^h/.test(b.alvor) - /^h/.test(a.alvor));
  res.domAv = alle.length;
  for (const y of alle) {
    if (Date.now() > frist) break;
    const l = filer.get(y.f);
    const s = await spor(modell, [{ role: 'user', content: `En kollega påstår dette om koden under (linje ${y.linje}): «${y.hva}»\nPrøv å motbevise det. Se etter vern andre steder i utdraget. Svar på første linje EKTE, FALSK eller USIKKER, og så høyst to setninger.\n\n${y.f}\n${nummerer(l, Math.max(1, y.linje - 120), Math.min(l.length, y.linje + 120))}` }], kontekst);
    res.dom.push({ ...y, dom: s.tekst.slice(0, 600), sek: s.sek });
    if (res.dom.length % 15 === 0) lever(`dom ${res.dom.length}/${alle.length}`);
  }
}
try {
  res.nokkelSha = crypto.createHash('sha256').update(nokkel).digest('hex');
  res.pubFunnet = !!pub;
  for (const s of SAKER) git('fetch', '--depth=1', 'origin', s.sha);
  const snap = SAKER.map((s) => les(s.sha)); const naa = les('HEAD');
  res.filer = snap.map((x) => x.size).concat(naa.size);
  lever('start');
  const MOD = [['gemma-4-12b', 32768], ['qwen4-35b', 65536]];
  for (const notater of [false, true]) {
    if (notater) { for (let i = 0; i < 40 && !(await hentRader()); i++) await new Promise((r) => setTimeout(r, 30000)); res.rader = rader?.length ?? 0; lever('notater'); if (!rader) break; }
    for (const [modell, ktx] of MOD) {
      for (let i = 0; i < SAKER.length; i++) { await retro(modell, ktx, SAKER[i], snap[i], notater); lever(`retro ${modell} ${SAKER[i].id} ${notater ? 'med' : 'uten'}`); }
    }
  }
  // Blindsveip av dagens kode.
  await sveip('gemma-4-12b', 32768, naa, biter(naa), Date.now() + 100 * 60000); lever('sveip gemma ferdig');
  const kjernen = /MailStore\.swift|MacOutboxView\.swift|HovedSide(\.Samtaler)?(\.xaml)?\.cs/;
  await sveip('qwen4-35b', 65536, naa, biter(naa, kjernen), Date.now() + 80 * 60000); lever('sveip qwen4 ferdig');
  await dom('qwen4-35b', 65536, naa, Date.now() + 60 * 60000);
} finally {
  await kall('/api/last-ut', {});
  res.slutt = new Date().toISOString(); lever('slutt');
}
