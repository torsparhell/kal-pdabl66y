// Gjøry-prøven: en lokal modell bygger appen i sin egen mappe. Den får bare lese og skrive i app/src og kjøre testene.
// node prove/kjor.mjs fasit | bygg <navn> <modell> | gjennomgang <navn> <modell>
import fs from 'node:fs'; import path from 'node:path'; import http from 'node:http'; import { spawnSync } from 'node:child_process';
const [,, maate, navn, modell] = process.argv; const her = path.resolve('prove'); const arb = path.join(process.env.RUNNER_TEMP, 'gjory', navn ?? 'fasit'); const MAKS = maate === 'bygg' ? 90 : 40; // minutter
const K = 'app/src/main/java/no/sparhell/prove', T = 'app/src/test/java/no/sparhell/prove', LAAST = new Set([`${K}/Modell.kt`, `${K}/Eksempel.kt`]);
const kopi = (a, b) => fs.cpSync(a, b, { recursive: true }); const les = (f) => fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
const logg = []; const si = (o) => { logg.push({ tid: new Date().toISOString(), ...o }); console.log(JSON.stringify(o).slice(0, 300)); };
const farlig = /ProcessBuilder|Runtime\.getRuntime|java\.net\.|java\.nio\.file|java\.io\.(File|FileOutput|FileInput|FileWriter|FileReader)|Class\.forName|System\.(getenv|load|exit)|URLClassLoader|DexClassLoader|HttpURL|ktor|okhttp/;
function gradle(d, mal, min = 12) { const p = spawnSync('gradle.bat', ['--no-daemon', '--console=plain', ...mal], { cwd: d, shell: true, encoding: 'utf8', timeout: min * 60000, maxBuffer: 1e8, env: { ...process.env, GITHUB_TOKEN: '', ACTIONS_RUNTIME_TOKEN: '' } });
  const u = (p.stdout || '') + (p.stderr || ''); const l = u.split(/\r?\n/).filter((x) => /^e: |error:|FAILED|Error:|Exception|expected|^\s+at no\.sparhell|What went wrong|TODO|Unresolved/.test(x) && !/^w: /.test(x)); return { ok: p.status === 0, ut: (l.join('\n') || u).slice(0, 7000) }; }
function kall(sti, kropp, ms = 1800000) { return new Promise((ok) => { const r = http.request({ host: '127.0.0.1', port: 9932, path: sti, method: 'POST', headers: { 'X-LokalKI': '1', 'Content-Type': 'application/json' } }, (s) => { let t = ''; s.setEncoding('utf8'); s.on('data', (d) => (t += d)); s.on('end', () => { try { ok({ status: s.statusCode, ...JSON.parse(t) }); } catch { ok({ status: s.statusCode, tekst: '' }); } }); });
  r.setTimeout(ms, () => r.destroy(new Error('tid'))); r.on('error', (e) => ok({ status: 0, feil: { kode: e.message } })); r.write(JSON.stringify(kropp)); r.end(); }); }
async function spor(m) { const kropp = { modell, strom: false, maksTokens: 20000, kontekst: /glimmer/.test(modell) ? 131072 : 65536, meldinger: m }; let s = await kall('/api/chat', kropp); if (s.status === 409 && (s.bytt ?? s.feil?.bytt)) s = await kall('/api/chat', { ...kropp, bytt: s.bytt ?? s.feil.bytt }); return s; }
function filer(d) { const ut = []; const g = (r) => { for (const e of fs.readdirSync(path.join(d, r), { withFileTypes: true })) { const p = `${r}/${e.name}`; if (e.isDirectory()) g(p); else if (/\.(kt|xml)$/.test(e.name) && !/Skjult/.test(e.name)) ut.push(p); } }; g('app/src'); return ut; }
function skjult(d) { for (const f of ['SkjultReglerTest', 'SkjultLagerTest', 'SkjultAppTest']) fs.copyFileSync(path.join(her, 'skjult', f + '.kt'), path.join(d, T, f + '.kt'));
  fs.rmSync(path.join(d, 'app/build/test-results'), { recursive: true, force: true }); const r = gradle(d, [':app:testDebugUnitTest', '--tests', '"no.sparhell.prove.Skjult*"', '--continue']); const res = {}; const m = path.join(d, 'app/build/test-results/testDebugUnitTest');
  if (fs.existsSync(m)) for (const f of fs.readdirSync(m).filter((x) => /Skjult.*\.xml$/.test(x))) for (const c of les(path.join(m, f)).split('<testcase ').slice(1)) res[/name="([^"]+)"/.exec(c)[1]] = !/<failure|<error/.test(c);
  for (const f of ['SkjultReglerTest', 'SkjultLagerTest', 'SkjultAppTest']) fs.rmSync(path.join(d, T, f + '.kt'), { force: true }); return { res, riktige: Object.values(res).filter(Boolean).length, av: 28, ut: Object.keys(res).length ? '' : r.ut.slice(0, 2500), feilet: r.ut.slice(0, 4000) }; }
function lever(d, trinn) { const u = path.resolve('ut', navn, trinn); fs.rmSync(u, { recursive: true, force: true }); fs.mkdirSync(u, { recursive: true }); kopi(path.join(d, 'app/src'), path.join(u, 'src')); const b = path.join(d, 'app/build/skjermbilder'); if (fs.existsSync(b)) kopi(b, path.join(u, 'skjermbilder')); fs.writeFileSync(path.join(u, 'logg.json'), JSON.stringify(logg, null, 1)); }
if (maate === 'fasit') { fs.rmSync(arb, { recursive: true, force: true }); kopi(path.join(her, 'skall'), arb); kopi(path.join(her, 'skjult/fasit'), path.join(arb, K)); fs.mkdirSync(path.join(arb, T), { recursive: true }); const r = skjult(arb); console.log(JSON.stringify(r, null, 1)); const f = Object.entries(r.res).filter(([k, v]) => /^[rl]\d/.test(k) && !v); if (f.length || Object.keys(r.res).length < 28) process.exit(1); process.exit(0); }
if (maate === 'bygg') { fs.rmSync(arb, { recursive: true, force: true }); kopi(path.join(her, 'skall'), arb); fs.mkdirSync(path.join(arb, T), { recursive: true }); }
if (maate === 'gjennomgang' && !fs.existsSync(arb)) { kopi(path.join(her, 'skall'), arb); fs.rmSync(path.join(arb, 'app/src'), { recursive: true, force: true }); kopi(path.resolve('ut', navn, 'bygg', 'src'), path.join(arb, 'app/src')); }
const FORMAT = `Du svarer bare med handlinger. Hver handling er på egne linjer, og du kan ha flere i ett svar:
LES: <filsti>
SKRIV: <filsti>
\`\`\`
hele filas nye innhold
\`\`\`
ENDRE: <filsti>
<<<<<<< FINN
linjer som står nøyaktig én gang i fila, ordrett
=======
nye linjer
>>>>>>> SLUTT
TEST
FERDIG
Du kan bare skrive .kt under ${K}/ og ${T}/, og .xml under app/src/main/res/. Modell.kt, Eksempel.kt og byggefilene er låst. TEST kompilerer og kjører testene i ${T}. Ingen nett, filer eller andre programmer i koden. Skriv FERDIG først når alt i bestillingen er laget og testene er grønne.`;
const best = les(path.join(her, 'BESTILLING.md')); const opp = maate === 'bygg' ? 'Bygg hele appen etter bestillingen, i små steg: først reglene og lageret med tester, så skjermene. Test ofte.' : 'En annen utvikler har bygget denne appen. Gå gjennom den punkt for punkt mot bestillingen, finn feil og mangler, og rett dem. Skriv tester som viser feilene. Ikke bygg om det som virker.';
const start = Date.now(); let sist = 'Ingen handlinger ennå.', lestNaa = maate === 'bygg' ? [`${K}/Lager.kt`, `${K}/Regler.kt`, `${K}/MainActivity.kt`] : [], sum = { ut: 0, sek: 0, gradleSek: 0, tester: 0 }, notat = '', ferdig = false, dode = 0;
for (let runde = 1; Date.now() - start < MAKS * 60000 && !ferdig; runde++) {
  const alle = filer(arb); let plass = /glimmer/.test(modell) ? 170000 : 105000; const vis = [`${K}/Modell.kt`, ...new Set([...lestNaa].reverse()), ...alle.filter((f) => f.endsWith('.kt') && !LAAST.has(f))]; const sett = new Set(); let kode = '';
  for (const f of vis) { if (sett.has(f) || !alle.includes(f)) continue; const t = `=== ${f}\n${les(path.join(arb, f))}\n`; if (t.length > plass) continue; plass -= t.length; sett.add(f); kode += t; }
  const m = [{ role: 'system', content: `Du er en erfaren Android-utvikler. ${FORMAT}` }, { role: 'user', content: `${best}\n\n# Oppgaven din\n${opp}\n\n# Filene i prosjektet\n${alle.map((f) => `${f}${sett.has(f) ? '' : ' (ikke vist under, bruk LES)'}`).join('\n')}\n\n# Innholdet slik det er nå\n${kode}\n# Det som skjedde sist\n${sist}\n${notat ? `\n# Tidligere\n${notat.slice(-2500)}\n` : ''}\nDet er gått ${Math.round((Date.now() - start) / 60000)} av ${MAKS} minutter. Hva gjør du nå?` }];
  const t0 = Date.now(); const s = await spor(m); const sek = (Date.now() - t0) / 1000; sum.sek += sek; sum.ut += s.timings?.predicted_n ?? 0; const svar = (s.tekst ?? '').replace(/\r\n/g, '\n');
  if (s.status !== 200 || !svar.trim()) { dode++; si({ runde, feil: s.feil?.kode ?? 'tomt svar', status: s.status, grunn: s.grunn, sek }); sist = 'Svaret ditt var tomt eller ble kuttet. Gjør mindre om gangen.'; if (dode > 5) break; if (s.status !== 200) await new Promise((r) => setTimeout(r, 15000)); continue; } dode = 0;
  const h = []; const re = /^LES: *(\S+)|^SKRIV: *(\S+)\s*\n```[^\n]*\n([\s\S]*?)\n```(?=\n|$)|^ENDRE: *(\S+)((?:\s*\n<{5,} FINN\n[\s\S]*?\n={5,}\n[\s\S]*?\n?>{5,} SLUTT)+)|^(TEST|FERDIG)\s*$/gm; let x, test = false, vilFerdig = false; const les2 = [];
  const lov = (f) => { const n = path.posix.normalize(f); return !n.includes('..') && !LAAST.has(n) && ((n.startsWith(K + '/') || n.startsWith(T + '/')) && n.endsWith('.kt') || n.startsWith('app/src/main/res/') && n.endsWith('.xml')) ? n : null; };
  while ((x = re.exec(svar))) {
    if (x[1]) { if (alle.includes(x[1])) { les2.push(x[1]); h.push(`LES ${x[1]}: ok`); } else h.push(`LES ${x[1]}: finnes ikke`); }
    else if (x[2]) { const f = lov(x[2]); if (!f) { h.push(`SKRIV ${x[2]}: ikke lov`); continue; } if (farlig.test(x[3])) { h.push(`SKRIV ${f}: avvist, bruker filer, nett eller programmer`); continue; } fs.mkdirSync(path.dirname(path.join(arb, f)), { recursive: true }); fs.writeFileSync(path.join(arb, f), x[3] + '\n'); les2.push(f); h.push(`SKRIV ${f}: ok`); }
    else if (x[4]) { const f = lov(x[4]); if (!f || !fs.existsSync(path.join(arb, f))) { h.push(`ENDRE ${x[4]}: ikke lov eller finnes ikke`); continue; } let t = les(path.join(arb, f)); for (const [, a, b] of x[5].matchAll(/<{5,} FINN\n([\s\S]*?)\n={5,}\n([\s\S]*?)\n?>{5,} SLUTT/g)) { const n = t.split(a).length - 1; if (n !== 1) h.push(`ENDRE ${f}: teksten under FINN står ${n} ganger, må stå nøyaktig én gang`); else if (farlig.test(b)) h.push(`ENDRE ${f}: avvist`); else { t = t.replace(a, () => b); h.push(`ENDRE ${f}: ok`); } } fs.writeFileSync(path.join(arb, f), t); les2.push(f); }
    else if (x[6] === 'TEST') test = true; else vilFerdig = true;
  }
  lestNaa = [...lestNaa, ...les2].slice(-8); if (!h.length && !test && !vilFerdig) h.push('Fant ingen gyldige handlinger i svaret. Følg formatet nøyaktig.');
  if (test || vilFerdig) { const g0 = Date.now(); const r = gradle(arb, [':app:testDebugUnitTest']); sum.gradleSek += (Date.now() - g0) / 1000; sum.tester++; h.push(r.ok ? 'TEST: alt er grønt' : `TEST: feilet\n${r.ut}`); if (vilFerdig && r.ok) ferdig = true; else if (vilFerdig) h.push('FERDIG ble ikke godtatt, testene er røde.'); }
  si({ runde, sek: Math.round(sek), ut: s.timings?.predicted_n, inn: s.timings?.prompt_n, fart: Math.round(s.timings?.predicted_per_second ?? 0), grunn: s.grunn, h: h.map((y) => y.slice(0, 160)) }); sist = h.join('\n'); notat += `Runde ${runde}: ${h.map((y) => y.split('\n')[0]).join('; ')}\n`;
}
await kall('/api/last-ut', { id: modell }); const b = gradle(arb, [':app:assembleDebug']); const r = skjult(arb); si({ resultat: true, maate, navn, modell, ferdigSelv: ferdig, minutter: Math.round((Date.now() - start) / 6000) / 10, sum, bygger: b.ok, byggfeil: b.ok ? '' : b.ut.slice(0, 1500), skjult: r }); lever(arb, maate); 
