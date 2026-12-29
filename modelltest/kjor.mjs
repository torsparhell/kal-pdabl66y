// Tester lokale modeller på feilretting. Kjøres på Tors PC. Alle svar krypteres.
import fs from 'node:fs'; import path from 'node:path'; import os from 'node:os'; import http from 'node:http';
import { spawnSync } from 'node:child_process';
import { lagre } from './krypt.mjs'; import { smaa, brev } from './oppgaver.mjs';
const BARE = { 'proeve-5': ['mappe-arkiv'] }; // testen kuttet bort riktig fil for Qwen 4, kjøres om
const MODELLER = ['proeve-5', 'bit-glimmer-3', 'glimmer-liten']; // Qwen 4 ferdig: 10/10 og 5/6
const rot = fs.mkdtempSync(path.join(os.tmpdir(), 'mt-'));
const res = { start: new Date().toISOString(), smaa: [], brev: [], logg: [] };

function kall(sti, kropp, ms = 3600000) {
  return new Promise((ok) => {
    const data = JSON.stringify(kropp ?? {});
    const r = http.request({ host: '127.0.0.1', port: 9932, path: sti, method: kropp === null ? 'GET' : 'POST',
      headers: { 'X-LokalKI': '1', 'Content-Type': 'application/json' } }, (s) => {
      let t = ''; s.setEncoding('utf8'); s.on('data', (d) => (t += d));
      s.on('end', () => { try { ok({ status: s.statusCode, ...JSON.parse(t) }); } catch { ok({ status: s.statusCode, tekst: t }); } });
    });
    r.setTimeout(ms, () => r.destroy(new Error('tidsgrense')));
    r.on('error', (e) => ok({ status: 0, feil: { kode: e.message } }));
    if (kropp !== null) r.write(data); r.end();
  });
}
async function spor(modell, meldinger) {
  const t = Date.now();
  const k = /^(qwen4|proeve|bit-qwen4)/.test(modell) ? 65536 : 131072;
  const kropp = { modell, strom: false, meldinger, maksTokens: 12000, kontekst: k };
  let s = await kall('/api/chat', kropp);
  if (s.status === 409 && (s.bytt ?? s.feil?.bytt)) s = await kall('/api/chat', { ...kropp, bytt: s.bytt ?? s.feil.bytt });
  const sek = (Date.now() - t) / 1000;
  if (s.status !== 200) res.logg.push({ modell, status: s.status, feil: s.feil ?? s.tekst });
  return { tekst: s.status === 200 ? s.tekst ?? '' : '', sek, ut: s.timings?.predicted_n ?? 0, grunn: s.grunn, tanke: (s.tanke ?? '').length, hale: (s.tanke ?? '').slice(-700), fart: s.timings?.predicted_per_second ?? 0 };
}
const kjor = (cmd, args, cwd, ms = 180000) => {
  const p = spawnSync(cmd, args, { cwd, encoding: 'utf8', timeout: ms });
  return { ok: p.status === 0, ut: ((p.stdout || '') + (p.stderr || '') + (p.error?.message || '')).slice(-2500) };
};
// Modellskrevet kode kjøres på PC-en: stopp alt som rører filer, nett og programmer.
const farlig = /child_process|node:fs|from 'fs'|require\(|process\.|fetch\(|\bimport\(|System\.IO|System\.Net|System\.Diagnostics|Process\.|File\.|Directory\.|HttpClient|Socket|Registry|DllImport|Environment\./;

function testSmaa(o, kode) {
  const d = fs.mkdtempSync(path.join(rot, 's-'));
  if (farlig.test(kode)) return { ok: false, ut: 'Avvist: koden bruker filer, nett eller programmer.' };
  if (o.sprak === 'js') {
    fs.writeFileSync(path.join(d, 'k.mjs'), kode); fs.writeFileSync(path.join(d, 't.mjs'), o.test);
    return kjor(process.execPath, ['t.mjs'], d, 20000);
  }
  fs.writeFileSync(path.join(d, 'K.cs'), kode);
  fs.writeFileSync(path.join(d, 'Program.cs'), `void Sjekk(bool b, [System.Runtime.CompilerServices.CallerArgumentExpression("b")] string u = "") { if (!b) throw new System.Exception("Feilet: " + u); }\n${o.test}\n`);
  fs.writeFileSync(path.join(d, 't.csproj'), '<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><OutputType>Exe</OutputType><TargetFramework>net8.0</TargetFramework><ImplicitUsings>enable</ImplicitUsings></PropertyGroup></Project>');
  return kjor('dotnet', ['run', '-c', 'Release'], d);
}
async function trinn1(modell) {
  for (const o of smaa) {
    const m = [{ role: 'user', content: `Du retter en feil. Tor melder: ${o.klage}\nSvar med HELE den rettede fila i én kodeblokk, ingenting mer. Behold navn og signaturer.\n\n\`\`\`\n${o.kode}\n\`\`\`` }];
    const r = { modell, id: o.id, ok: false, forsok: 0, sek: 0, ut: 0 };
    for (let n = 1; n <= 2 && !r.ok; n++) {
      const s = await spor(modell, m); r.forsok = n; r.sek += s.sek; r.ut += s.ut; r.fart = s.fart;
      const kode = [...s.tekst.matchAll(/```[^\n]*\n([\s\S]*?)```/g)].pop()?.[1] ?? s.tekst;
      (r.svar ??= []).push(s.tekst.slice(0, 1500)); (r.grunn ??= []).push(s.grunn);
      const t = testSmaa(o, kode); r.ok = t.ok; r.kode = kode; r.feilut = t.ok ? '' : t.ut;
      m.push({ role: 'assistant', content: s.tekst || '(tomt)' }, { role: 'user', content: `Testen feiler fortsatt:\n${t.ut.slice(-1200)}\nSvar med hele fila på nytt.` });
    }
    res.smaa.push(r); console.log('trinn1', modell, o.id, r.ok, r.forsok); lever(`sak ${modell} ${o.id}`);
  }
}
// --- trinn 2 ---
const kilde = path.resolve('brev-windows');
const norm = (s) => s.replace(/\r\n/g, '\n').replace(/^\uFEFF/, '');
function nyKopi(o) {
  const d = path.join(rot, 'b-' + Math.random().toString(36).slice(2));
  for (const n of ['Brev.Core', 'Brev.Core.Tests']) fs.cpSync(path.join(kilde, n), path.join(d, n), { recursive: true });
  for (const n of fs.readdirSync(kilde)) if (/^Directory\./.test(n)) fs.copyFileSync(path.join(kilde, n), path.join(d, n));
  const f = path.join(d, 'Brev.Core', o.fil), t = norm(fs.readFileSync(f, 'utf8'));
  if (!t.includes(o.fra)) return { d, feil: 'fant ikke stedet' };
  fs.writeFileSync(f, t.replace(o.fra, () => o.til));
  return { d };
}
const test = (d) => kjor('dotnet', ['test', 'Brev.Core.Tests/Brev.Core.Tests.csproj', '-c', 'Release'], d, 400000);
function bruk(d, svar) {
  const blokker = [...norm(svar).matchAll(/FIL:\s*([\w.]+\.cs)\s*\n(?:```\w*\n)?<<<<<<< FINN\n([\s\S]*?)\n=======\n([\s\S]*?)\n?>>>>>>> SLUTT/g)];
  if (!blokker.length) return 'Fant ingen blokk i riktig format.';
  for (const [, fil, fra, til] of blokker) {
    const f = path.join(d, 'Brev.Core', path.basename(fil));
    if (!fs.existsSync(f)) return `Fila ${fil} finnes ikke.`;
    const t = norm(fs.readFileSync(f, 'utf8'));
    if (t.split(fra).length !== 2) return `Teksten under FINN må stå nøyaktig én gang i ${fil}.`;
    if (farlig.test(til) && !farlig.test(fra)) return 'Avvist: endringen bruker filer, nett eller programmer.';
    fs.writeFileSync(f, t.replace(fra, () => til));
  }
  return null;
}
async function trinn2(modell) {
  for (const o of brev) {
    if (!o.gyldig || (BARE[modell] && !BARE[modell].includes(o.id))) continue;
    const { d } = nyKopi(o);
    const core = path.join(d, 'Brev.Core');
    const liste = fs.readdirSync(core).filter((f) => f.endsWith('.cs')).map((f) => {
      const t = fs.readFileSync(path.join(core, f), 'utf8');
      const om = (t.match(/<summary>\s*([\s\S]*?)<\/summary>/)?.[1] ?? '').replace(/\/\/\/|<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 140);
      return `${f} (${t.split('\n').length} linjer): ${om}`;
    }).join('\n');
    const r = { modell, id: o.id, ok: false, riktigFil: false, forsok: 0, sek: 0, ut: 0 };
    const v = await spor(modell, [{ role: 'user', content: `E-postappen Brev (C#). Tor melder: «${o.klage}»\nFilene i kjernen:\n${liste}\n\nHvilke filer (høyst 2) må du lese? Svar bare med filnavnene, ett per linje, mest sannsynlig først.` }]);
    r.sek += v.sek; r.ut += v.ut;
    const valg = [...new Set(v.tekst.match(/[\w]+\.cs/g) ?? [])].filter((f) => fs.existsSync(path.join(core, f))).slice(0, 2);
    r.valg = valg; r.riktigFil = valg.includes(o.fil);
    // Fant den ikke fila, får den den likevel, så rettingen kan måles for seg.
    const filer = r.riktigFil ? valg : [o.fil];
    const tekst = filer.map((f) => `=== ${f} ===\n${norm(fs.readFileSync(path.join(core, f), 'utf8'))}`).sort((a, b) => a.length - b.length).join('\n\n').slice(0, 70000); // minste først, så riktig fil aldri kuttes bort
    const m = [{ role: 'user', content: `E-postappen Brev (C#). Tor melder: «${o.klage}»\nFinn årsaken og rett den med en så liten endring som mulig. Svar kort med årsaken, og så endringen nøyaktig slik:\nFIL: Navn.cs\n<<<<<<< FINN\nlinjene slik de står nå, ordrett\n=======\nnye linjer\n>>>>>>> SLUTT\n\n${tekst}` }];
    for (let n = 1; n <= 2 && !r.ok; n++) {
      const s = await spor(modell, m); r.forsok = n; r.sek += s.sek; r.ut += s.ut; r.fart = s.fart; r.svar = s.tekst.slice(0, 4000); (r.grunn ??= []).push(s.grunn); (r.tanke ??= []).push(s.tanke); (r.hale ??= []).push(s.hale);
      const k = nyKopi(o);
      const feil = bruk(k.d, s.tekst);
      const t = feil ? { ok: false, ut: feil } : test(k.d);
      r.ok = t.ok; r.feilut = t.ok ? '' : t.ut.slice(-800);
      m.push({ role: 'assistant', content: s.tekst || '(tomt)' }, { role: 'user', content: `Ikke løst ennå (endringen din er forkastet, fila er som før):\n${t.ut.slice(-1200)}\nPrøv igjen i samme format.` });
    }
    res.brev.push(r); console.log('trinn2', modell, o.id, r.ok, r.riktigFil, r.forsok); lever(`sak ${modell} ${o.id}`);
  }
}

// Fart for Muse 4-bit uten Chrome og Claude på PC-en (Tor 29.12.2026). Venter til de er lukket, høyst 25 min.
const vent = (ms) => new Promise((r) => setTimeout(r, ms));
async function fartUtenApper() {
  const T = () => kall('/api/tilstand', null, 15000);
  const aapne = (t) => (t.gpu?.deler ?? []).filter((d) => /chrome|claude/i.test(d.navn)).map((d) => [d.navn, d.gb]);
  let t = await T(); const slutt = Date.now() + 25 * 60000;
  while ((!t.gpu || aapne(t).length) && Date.now() < slutt) { await vent(5000); t = await T(); }
  res.fart = { aapneVedStart: aapne(t), runder: [] };
  for (const kontekst of [32768, 8192]) {
    await kall('/api/last-ut', { id: 'glimmer-stor' }); await vent(6000); t = await T();
    const u = { kontekst, ledig: t.gpu?.ledig, deler: (t.gpu?.deler ?? []).map((d) => [d.navn, d.gb]) };
    const l = await kall('/api/last', { id: 'glimmer-stor', kontekst }); u.status = l.status;
    for (let i = 0; i < 150; i++) { await vent(2000); t = await T(); const m = t.lastet?.find((x) => x.id === 'glimmer-stor'); if (m?.status === 'klar') { u.prosent = m.prosentPaaKort; u.gpuGb = m.gpuGb; u.kontekstEkte = m.kontekst; u.ledigEtter = t.gpu.ledig; break; } }
    u.s = [];
    for (const q of ['Skriv en grundig tekst på norsk om hvordan et damplokomotiv virker.', 'Skriv en Python-funksjon med tester som leser en CSV-fil og summerer beløp per måned.', 'Forklar på norsk forskjellen på varmepumpe og panelovn.']) {
      const s = await kall('/api/chat', { modell: 'glimmer-stor', strom: false, maksTokens: 400, kontekst, meldinger: [{ role: 'user', content: q }] }, 120000);
      u.s.push([+(s.timings?.predicted_per_second ?? 0).toFixed(1), s.timings?.predicted_n, Math.round(s.timings?.prompt_ms ?? 0), s.feil?.kode]);
    }
    res.fart.runder.push(u);
  }
  await kall('/api/last-ut', { id: 'glimmer-stor' });
}
function lever(tekst) {
  lagre('trinn12f', res);
  const g = (a) => spawnSync('git', ['-c', 'user.name=modelltest', '-c', 'user.email=modelltest@users.noreply.github.com', ...a], { encoding: 'utf8' });
  g(['add', 'modelltest/ut']); g(['commit', '-m', `modelltest: ${tekst} [skip ci]`]); g(['pull', '--rebase', 'origin', 'modelltest']); g(['push', 'origin', 'HEAD:modelltest']);
}
try {

  // Kontroll: testene skal være grønne før, og røde med hver planta feil.
  const ren = nyKopi({ fil: 'Emne.cs', fra: '', til: '' });
  res.grunnlinje = test(ren.d);
  for (const o of brev) { const k = nyKopi(o); o.gyldig = !k.feil && res.grunnlinje.ok && !test(k.d).ok; res.logg.push({ plantet: o.id, gyldig: o.gyldig, feil: k.feil }); }
  res.smaaKontroll = smaa.map((o) => ({ id: o.id, rodFoer: !testSmaa(o, o.kode).ok }));
  lever('kontroll b');
  await kall('/api/last-ut', {});
  for (const modell of MODELLER) {
    for (let i = 0; i < 240; i++) { const t = await kall('/api/tilstand', null, 15000); if (t.modeller?.find((m) => m.id === modell)?.status === 'nedlastet') break; await vent(10000); }
    if (!BARE[modell]) { await trinn1(modell); lever(`trinn 1 ${modell}`); }
    await trinn2(modell); lever(`trinn 2 ${modell}`);
    await kall('/api/last-ut', { id: modell });
  }
} finally {
  await kall('/api/last-ut', {});
  res.slutt = new Date().toISOString(); lagre('trinn12f', res);
}
