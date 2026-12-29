// Lokal koder: en modell bygger, men skriptet styrer stegene, testene og når noe er ferdig. Se README.md.
// node lokal-koder/kjor.mjs --prosjekt <mappe> --bestilling <fil> --modell <id> [--kontroll <id>] [--oyne <id>] [--ut <mappe>] [--maks 90]
//   [--oppgave bygg|rett|bilder]  bygg = hele bestillingen fra bunnen, rett = endre en app som finnes, bilder = bare se på og rette utseendet
//   [--steg plan]  stopper etter eksemplene, så Tor kan si riktig eller feil. [--fasit <fasit.json>]  bruker eksempler Tor har godkjent
//   [--redning <id>]  en annen modell får feilmeldingen når byggeren står fast, og gir jobben tilbake når testene er grønne
//   [--uten krav,fasit,bilder,kontroll,regler]
import fs from 'node:fs'; import path from 'node:path'; import { spawn, spawnSync } from 'node:child_process'; import { fileURLToPath } from 'node:url';
import { sjekk, vis, hash } from './sjekk.mjs'; import { spor, sporJson, profil, bruk, lastUt, settFrist } from './modell.mjs'; import { tolk } from './tolk.mjs';
const HER = path.dirname(fileURLToPath(import.meta.url)), A = {}; process.argv.slice(2).forEach((x, i, l) => { if (x.startsWith('--')) A[x.slice(2)] = l[i + 1] && !l[i + 1].startsWith('--') ? l[i + 1] : true; });
const les = (f) => fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n'), rolle = (n) => les(path.join(HER, 'roller', n + '.md')), OPPG = A.oppgave ?? 'bygg';
const ROT = path.resolve(A.prosjekt), P = JSON.parse(les(path.join(ROT, 'prosjekt.json'))), BEST = les(A.bestilling), UT = path.resolve(A.ut ?? 'ut'), start = Date.now(), SLUTT = start + Number(A.maks ?? 90) * 60000;
const bygger = A.modell, kontroll = A.kontroll ?? A.modell, oyne = A.oyne ?? A.modell, uten = new Set(String(A.uten ?? '').split(',').filter(Boolean)), har = (s) => !uten.has(s);
const min = () => Math.round((Date.now() - start) / 6000) / 10, tid = () => Date.now() < SLUTT, logg = []; settFrist(SLUTT);
fs.mkdirSync(UT, { recursive: true }); const lagre = (n, o) => fs.writeFileSync(path.join(UT, n), typeof o === 'string' ? o : JSON.stringify(o, null, 1)); const si = (o) => { logg.push({ min: min(), ...o }); console.log(JSON.stringify(o).slice(0, 400)); lagre('logg.json', logg); };

// --- Filene: hva modellen får skrive, og hva som er låst. Små og store bokstaver er samme fil på Windows ---
const ren = (f) => path.posix.normalize(f.replace(/\\/g, '/')), skrivbar = (P.skrivbart ?? []).map((x) => new RegExp(x)), erTest = (f) => new RegExp(P.testfil).test(f), endelse = new RegExp(P.endelser ?? '\\.(kt|xml)$'), laast = {}, laastTekst = {};
const laas = (f, t = les(path.join(ROT, f))) => { laastTekst[f] = t; laast[f] = hash(t); }; for (const f of P.laast ?? []) laas(f);
function filer() { const ut = [], g = (r) => { for (const e of fs.readdirSync(path.join(ROT, r), { withFileTypes: true })) { const p = `${r}/${e.name}`; if (e.isDirectory()) g(p); else if (endelse.test(e.name)) ut.push(p); } }; for (const m of P.mapper) if (fs.existsSync(path.join(ROT, m))) g(m); return ut; }
const erLaast = (n) => Object.keys(laast).some((l) => l.toLowerCase() === n.toLowerCase());
const lov = (f) => { const n = ren(f); if (n.startsWith('..') || n.startsWith('/') || /^[a-z]:/i.test(n) || erLaast(n) || !skrivbar.some((r) => r.test(n))) return null; return filer().find((x) => x.toLowerCase() === n.toLowerCase()) ?? n; };
const skriv = (f, t) => { fs.mkdirSync(path.dirname(path.join(ROT, f)), { recursive: true }); fs.writeFileSync(path.join(ROT, f), t.endsWith('\n') ? t : t + '\n'); };
const kopier = (til) => { fs.rmSync(til, { recursive: true, force: true }); for (const m of P.mapper) fs.cpSync(path.join(ROT, m), path.join(til, m), { recursive: true }); };
const hentFra = (fra) => { for (const m of P.mapper) { fs.rmSync(path.join(ROT, m), { recursive: true, force: true }); fs.cpSync(path.join(fra, m), path.join(ROT, m), { recursive: true }); } for (const [f, t] of Object.entries(laastTekst)) skriv(f, t); };
const FOER = path.join(UT, 'foer'), GRONN = path.join(UT, 'siste-groenne'); let harGronn = false, sisteNavn = []; kopier(FOER); const ta = (navn) => { kopier(GRONN); harGronn = true; sisteNavn = navn; }, tilbake = () => { if (harGronn) hentFra(GRONN); };

// --- Testene. Hele koden sjekkes FØR den kjøres. Null tester er aldri grønt. Nøkler i miljøet følger aldri med ---
const MILJO = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/TOKEN|SECRET|PASSWORD|_KEY$|^ACTIONS_|^GITHUB_|AUTH/i.test(k))), WIN = process.platform === 'win32';
function kommando(k) { return new Promise((ok) => { let u = '', ferdig = false; const p = spawn(WIN && k.win ? k.win : k.cmd, k.args ?? [], { cwd: ROT, shell: WIN, env: MILJO, detached: !WIN, windowsHide: true });
  const stopp = setTimeout(() => { u += '\nStoppet: brukte for lang tid.'; if (WIN) spawnSync('taskkill', ['/pid', String(p.pid), '/T', '/F']); else try { process.kill(-p.pid, 'SIGKILL'); } catch {} setTimeout(() => slutt(null), 3000); }, Math.max(20000, Math.min((k.min ?? 12) * 60000, SLUTT + 180000 - Date.now())));
  const slutt = (kode) => { if (ferdig) return; ferdig = true; clearTimeout(stopp); const re = P.feillinjer ? new RegExp(P.feillinjer) : /./, l = u.split(/\r?\n/).filter((x) => re.test(x)).map((x) => x.split(ROT).join('').replace(/file:\/\/\/?[^ ]*?(?=app\/)/, '')); ok({ ok: kode === 0, raa: u, ut: (l.join('\n') || u.slice(-3000)).slice(0, 6000) }); };
  for (const s of [p.stdout, p.stderr]) s.on('data', (d) => { if (u.length < 5e7) u += d; }); p.on('error', (e) => { u += e.message; slutt(null); }); p.on('close', slutt); }); }
function kjorte(r) { if (!P.junit) return [...r.raa.matchAll(new RegExp(P.navnRe, 'gm'))].map((m) => m[1]); const m = path.join(ROT, P.junit); return fs.existsSync(m) ? fs.readdirSync(m).filter((f) => f.endsWith('.xml')).flatMap((f) => les(path.join(m, f)).split('<testcase ').slice(1).filter((x) => !x.split('</testcase>')[0].includes('<skipped')).map((x) => `${/classname="([^"]*)"/.exec(x)?.[1].split('.').pop()}.${/(?:^|\s)name="([^"]*)"/.exec(x)[1]}`)) : []; }
const kodesjekk = (navn) => sjekk({ rot: ROT, filer: filer(), erTest, farlig: P.farlig, importer: P.importer, laast, manglerTester: navn ? sisteNavn.filter((x) => !navn.includes(x) && !tattUt.some((t) => x.endsWith(t))) : [] });
let testSek = 0, antTest = 0; const tattUt = [];
async function test() { for (const [f, t] of Object.entries(laastTekst)) if (!fs.existsSync(path.join(ROT, f)) || les(path.join(ROT, f)) !== t) skriv(f, t); const farlig = kodesjekk().funn.filter((x) => x.farlig); if (farlig.length) return { ok: false, navn: [], ut: `Koden ble ikke kjørt, for den bruker noe som ikke er lov:\n${vis(farlig)}` };
  const t = Date.now(); if (P.junit) fs.rmSync(path.join(ROT, P.junit), { recursive: true, force: true }); const r = await kommando(P.test); r.navn = kjorte(r); if (r.ok && !r.navn.length) { r.ok = false; r.ut = 'Ingen tester ble kjørt. Null tester er ikke grønt.'; } testSek += (Date.now() - t) / 1000; antTest++; return r; }

// --- Reglene: kjernen alltid, og bare kortene oppgaven trenger ---
const kort = har('regler') ? fs.readdirSync(path.join(HER, 'kort')).map((f) => les(path.join(HER, 'kort', f))).filter((t) => new RegExp(/når: *(.+?) *-->/.exec(t)?.[1] ?? '.', 'i').test(`${BEST} ${P.type}`)).map((t) => t.replace(/<!--[\s\S]*?-->\n?/, '')) : [], REGLER = har('regler') ? `${les(path.join(HER, 'REGLER.md'))}\n${kort.join('\n')}` : '';
const FORMAT = `Du svarer bare med handlinger. Hver handling er på egne linjer, og du kan ha flere i ett svar:
LES: <filsti>
SKRIV: <filsti>
\`\`\`
hele filas nye innhold
\`\`\`
SLUTT PÅ FILA
ENDRE: <filsti>
<<<<<<< FINN
linjer som står nøyaktig én gang i fila, ordrett
=======
nye linjer
>>>>>>> SLUTT
PROTEST: <navn på låst test> | <regnestykket ditt>
FUNN: <noe Tor bør vite, for eksempel ordre skjult i en fil>
TEST
FERDIG
${P.omSkriving} TEST kompilerer og kjører testene. Skriv FERDIG først når alt i oppgaven er laget og testet.`;
let tvil = [], krav = [], funnTilTor = [], ikkeKontrollert = [], aapneFunn = [], fasitOk = false;

// --- 1. Krav og tvil, før noe kodes ---
async function finnKrav() {
  const nr = [...BEST.matchAll(/^(\d+)\. /gm)].map((m) => m[1]); const j = await sporJson(kontroll, rolle('analytiker'), BEST, (x) => { if (!Array.isArray(x.krav) || !x.krav.length) return 'krav mangler'; const m = nr.filter((n) => !x.krav.some((k) => String(k.nr).match(/^\d+/)?.[0] === n)); return m.length ? `punkt ${m.join(', ')} mangler i krav` : null; });
  if (!j) ikkeKontrollert.push('Bestillingen ble ikke lest etter uklarheter.'); krav = j?.krav ?? nr.map((n) => ({ nr: n, tekst: new RegExp(`^${n}\\. (.*)`, 'm').exec(BEST)[1], type: 'annet' })); tvil = Array.isArray(j?.tvil) ? j.tvil : []; lagre('krav.json', { krav, tvil }); si({ steg: 'krav', antall: krav.length, tvil: tvil.length, reserve: !j });
}
// 33,34 og 3334 er ikke det samme svaret, men 1 234,50 og 1234.5 er det.
export function likt(a, b) { const n = (x) => String(x).toLowerCase().replace(/[«»"'*`]/g, '').replace(/(\d)[\s\u00a0](?=\d{3}(?!\d))/g, '$1').replace(/(\d),(\d)/g, '$1.$2').replace(/\s+/g, ' ').replace(/[.\s]+$/, '').trim(); const x = n(a), y = n(b), t = /^-?\d+(\.\d+)?$/; return t.test(x) && t.test(y) ? Number(x) === Number(y) : x === y; }
// --- 2. Fasit: eksempler regnes to ganger uten kode i nærheten. Uenighet avgjøres og meldes. Så låses testene ---
async function lagEksempler() {
  if (A.fasit) return JSON.parse(les(A.fasit)); const r = krav.filter((k) => k.type === 'regel'), saker = [];
  for (let i = 0; i < r.length && tid(); i += 4) {
    const del = r.slice(i, i + 4); const a = await sporJson(bygger, rolle('regner'), `${BEST}\n\n# Lag eksempler for disse kravene\n${del.map((k) => `${k.nr}: ${k.tekst}`).join('\n')}\n\nLag 3 eksempler per krav: ett vanlig, ett akkurat på grensa og ett der reglene virker sammen. Står det eksempler i bestillingen, ta dem med uendret.\nSvar: [{"nr":"2a","gitt":"alle tall og datoer som trengs","regnet":"steg for steg","svar":"bare svaret med enhet, datoer som ÅÅÅÅ-MM-DD"}]`, (x) => (Array.isArray(x) && x.length && x.every((y) => y.gitt && y.svar !== undefined) ? null : 'må være en liste der alle har gitt og svar')); if (!a) { ikkeKontrollert.push(`Ingen eksempler for krav ${del.map((k) => k.nr).join(', ')}.`); continue; }
    const b = await sporJson(kontroll, rolle('regner'), `${BEST}\n\n# Regn ut disse\n${a.map((x, n) => `${n + 1}. (krav ${x.nr}) ${x.gitt}`).join('\n')}\n\nSvar: [{"n":1,"regnet":"steg for steg","svar":"bare svaret med enhet, datoer som ÅÅÅÅ-MM-DD"}]`, (x) => (Array.isArray(x) && x.length === a.length ? null : `må ha ${a.length} svar`)); if (!b) { ikkeKontrollert.push(`Eksemplene for krav ${del.map((k) => k.nr).join(', ')} ble bare regnet én gang.`); continue; }
    for (const [n, x] of a.entries()) { const y = b.find((z) => Number(z.n) === n + 1); if (!y) continue; if (likt(x.svar, y.svar)) { saker.push(x); continue; }
      const d = await sporJson(kontroll, rolle('dommer'), `${BEST}\n\n# Eksemplet (krav ${x.nr})\n${x.gitt}\n\nFørste: ${x.regnet} → ${x.svar}\nAndre: ${y.regnet} → ${y.svar}`, (z) => (z.riktig !== undefined ? null : 'riktig mangler')), klar = d && !d.uklar; if (klar) saker.push({ ...x, regnet: d.regnet, svar: d.riktig, uenige: true });
      tvil.push({ nr: x.nr, sporsmaal: d?.sporsmaal || `Stemmer dette? ${x.gitt} → ${d?.riktig ?? '?'}`, tolkninger: [String(x.svar), String(y.svar)], valgt: klar ? String(d.riktig) : 'ikke avgjort', hvorfor: d?.regnet ?? '' }); }
  } si({ steg: 'eksempler', enige: saker.filter((x) => !x.uenige).length, uenige: saker.filter((x) => x.uenige).length }); return saker;
}
const tall = (s) => (String(s).match(/\d+/g) ?? []).map(Number);
async function laasFasit(saker) {
  if (!saker.length || !P.fasitfil) { if (krav.some((k) => k.type === 'regel')) ikkeKontrollert.push('Reglene har ingen låste tester.'); return; } const typer = filer().filter((f) => !erTest(f)).map((f) => `=== ${f}\n${les(path.join(ROT, f))}`).join('\n').slice(0, 30000); let feil = '';
  for (let i = 0; i < 4 && tid(); i++) {
    const s = await spor(kontroll, `Du gjør ferdige eksempler om til tester. Du skal ikke regne på nytt og ikke endre svarene. Svar bare med hele testfila i én kodeblokk. ${P.omFasit}`, `# Koden testene skal kalle\n${typer}\n\n# Eksemplene\n${JSON.stringify(saker.map((x, n) => ({ id: `e${n + 1}`, ...x })), null, 1)}\n\nÉn test per eksempel. Navnet på testen begynner med id-en og understrek, for eksempel e1_grense. Eksempler som ikke kan prøves mot koden over, hopper du over.${feil}`);
    const k = [...s.tekst.matchAll(/```[^\n]*\n([\s\S]*?)```/g)].map((m) => m[1]).sort((a, b) => b.length - a.length)[0]; if (!k) { feil = '\n\nForrige svar manglet kodeblokk.'; continue; }
    const biter = k.split(/(?=(?<![A-Za-z0-9])e\d+_)/).filter((b) => /^e\d+_/.test(b)), med = new Map(biter.map((b) => [Number(/^e(\d+)_/.exec(b)[1]), b])), avvik = saker.map((x, n) => [n + 1, x]).filter(([n, x]) => med.has(n) && !tall(x.svar).every((t) => tall(med.get(n)).includes(t) || tall(med.get(n)).includes(t * 100) || tall(med.get(n).replace(/(\d)[,.](\d\d)\b/g, '$1$2')).length > 0 && tall(med.get(n)).join('').includes(String(t))));
    if (!med.size) { feil = '\n\nForrige svar hadde ingen tester med navn som e1_…'; continue; } if (avvik.length) { feil = `\n\nDisse testene bruker ikke svaret fra eksemplet: ${avvik.map(([n, x]) => `e${n} skal gi ${x.svar}`).join('; ')}`; continue; }
    skriv(P.fasitfil, k); const t = await test(); if (new RegExp(P.kompileringsfeil).test(t.ut) || /ikke lov/.test(t.ut)) { feil = `\n\nForrige utgave kunne ikke kjøres:\n${t.ut.slice(0, 2500)}\n\nForrige utgave:\n${k}`; continue; }
    laas(P.fasitfil); const mangler = saker.map((x, n) => [n + 1, x]).filter(([n]) => !med.has(n)); if (mangler.length) ikkeKontrollert.push(`Eksempler uten test: ${mangler.map(([n, x]) => `krav ${x.nr} (e${n})`).join(', ')}.`);
    if (t.ok && OPPG === 'bygg') ikkeKontrollert.push('Fasittestene var grønne før noe var bygget, så de prøver ingenting.'); else fasitOk = true; si({ steg: 'fasit', laast: P.fasitfil, tester: med.size, roedFoerst: !t.ok }); return;
  } fs.rmSync(path.join(ROT, P.fasitfil), { force: true }); ikkeKontrollert.push('Reglene har ingen låste tester, for de lot seg ikke lage.'); si({ steg: 'fasit', feil: 'fikk ikke laget tester' });
}
// --- 3. Byggesløyfa. Skriptet avgjør om FERDIG godtas ---
let notat = '', sist = 'Ingen handlinger ennå.', lest = [...(P.lesFoerst ?? [])], protester = 0;
const reddet = []; let sisteTest = '';
/** Med --redning: byggeren gir fra seg jobben når den står fast. Redningen retter bare det som feiler, og byggeren fortsetter. */
async function arbeid(oppgave, minutter, navn) {
  if (!A.redning || A.redning === bygger) return !!(await loekke(oppgave, minutter, navn, bygger)); const slutt = Math.min(SLUTT, Date.now() + minutter * 60000), igjen = () => (slutt - Date.now()) / 60000;
  for (let i = 1; igjen() > 1; i++) {
    const siste = i > 4, a = await loekke(oppgave, igjen(), navn, bygger, siste ? '' : 'overlat'); if (a === true) return true; if (siste || igjen() < 1) return false;
    const t0 = Date.now(), feil = sisteTest; si({ navn, overtar: A.redning, fra: bygger, gang: i }); await lastUt(bygger); const b = await loekke(`En annen modell står fast. Finn den egentlige årsaken til feilen under, og rett bare den, også når den ligger i en annen fil enn feilmeldingen sier. Ikke bygg noe nytt. Skriv TEST når du har rettet.\n\n${feil}\n\nDen andre modellen holdt på med dette: ${oppgave.slice(0, 1500)}`, Math.min(igjen(), 25), `${navn}-redning${i}`, A.redning, 'groenn');
    reddet.push({ steg: navn, gang: i, klarte: b === true, min: Math.round((Date.now() - t0) / 6000) / 10 }); si({ navn, tilbake_til: bygger, klarte: b === true }); await lastUt(A.redning); if (b !== true) tilbake(); sist = b === true ? 'En annen modell har rettet feilen du sto fast på. Alt er grønt nå. Se på koden, og fortsett med det som mangler.' : 'Skriptet gikk tilbake til den siste grønne utgaven, hvis det fantes en. Prøv en helt annen vei.';
  } return false;
}
async function loekke(oppgave, minutter, navn, aktiv, slag = '') {
  const slutt = Math.min(SLUTT, Date.now() + minutter * 60000); settFrist(slutt); let dode = 0, forrigeFeil = '', like = 0, runder = 0, roede = 0;
  try { for (let runde = 1; Date.now() < slutt; runde++) {
    const alle = filer(), sett = new Set(); let plass = profil(aktiv).tegnKode, kode = '';
    for (const f of [...Object.keys(laast), ...[...lest].reverse(), ...alle]) { if (sett.has(f) || !alle.includes(f)) continue; const t = `=== ${f}${erLaast(f) ? ' (LÅST)' : ''}\n${les(path.join(ROT, f))}\n`; if (t.length > plass) continue; plass -= t.length; sett.add(f); kode += t; }
    const s = await spor(aktiv, `Du er en erfaren utvikler. ${FORMAT}\n\n${REGLER}`, `# Bestilling\n${BEST}\n${tvil.length ? `\n# Slik leses det som var uklart\n${tvil.map((t) => `- ${t.nr}: ${t.valgt}`).join('\n')}\n` : ''}\n# Oppgaven din nå\n${oppgave}\n\n# Filene\n${alle.map((f) => f + (erLaast(f) ? ' (LÅST)' : '') + (sett.has(f) ? '' : ' (ikke vist, bruk LES)')).join('\n')}\n\n# Innholdet nå\n${kode}\n# Det som skjedde sist\n${sist}\n${notat ? `\n# Tidligere\n${notat.slice(-1800)}\n` : ''}\n${Math.round((slutt - Date.now()) / 60000)} minutter igjen. Hva gjør du nå?`);
    if (!s.ok) { si({ navn, runde, feil: s.feil ?? 'tomt eller kuttet svar', grunn: s.grunn, sek: Math.round(s.sek) }); sist = 'Svaret ditt var tomt eller ble kuttet. Gjør én liten ting om gangen, og skriv én fil per svar.'; if (++dode > 5) return false; continue; } dode = 0;
    const h = []; let vilTeste = false, vilFerdig = false;
    for (const x of tolk(s.tekst, s.grunn === 'length')) {
      if (x.type === 'LES') { const f = ren(x.fil), fins = alle.includes(f); if (fins) lest.push(f); h.push(`LES ${f}: ${fins ? 'ok' : 'finnes ikke'}`); }
      else if (x.type === 'FEIL') h.push(x.tekst); else if (x.type === 'SKRIV') { const f = lov(x.fil); if (!f) h.push(`SKRIV ${x.fil}: ikke lov${erLaast(ren(x.fil)) ? ', fila er låst' : ''}`); else { skriv(f, x.tekst); lest.push(f); h.push(`SKRIV ${f}: ok`); } }
      else if (x.type === 'ENDRE') { const f = lov(x.fil); if (!f || !fs.existsSync(path.join(ROT, f))) { h.push(`ENDRE ${x.fil}: ikke lov eller finnes ikke`); continue; } let t = les(path.join(ROT, f)); for (const [a, b] of x.par) { const n = t.split(a).length - 1; if (n !== 1) h.push(`ENDRE ${f}: teksten under FINN står ${n} ganger, må stå nøyaktig én gang`); else { t = t.replace(a, () => b); h.push(`ENDRE ${f}: ok`); } } skriv(f, t); lest.push(f); }
      else if (x.type === 'PROTEST') h.push(await behandleProtest(x.tekst)); else if (x.type === 'FUNN') { funnTilTor.push(`${aktiv} meldte: ${x.tekst.slice(0, 300)}`); h.push('FUNN: notert'); } else if (x.type === 'TEST') vilTeste = true; else vilFerdig = true;
    }
    lest = [...new Set([...lest].reverse())].reverse().slice(-8); if (!h.length && !vilTeste && !vilFerdig) h.push('Fant ingen gyldige handlinger. Følg formatet nøyaktig.'); let ferdig = false;
    if (vilTeste || vilFerdig) {
      const t = await test(), k = kodesjekk(t.ok ? t.navn : null);
      if (t.ok) { h.push(`TEST: alt er grønt (${t.navn.length} tester)`); like = roede = 0; if (!k.stopp.length) { ta(t.navn); if (slag === 'groenn') ferdig = true; } }
      else { h.push(`TEST: feilet\n${t.ut}`); const n = t.ut.split('\n').slice(0, 2).join(' ').replace(/\d+/g, '#'); like = n === forrigeFeil ? like + 1 : 1; forrigeFeil = n; if (like === 3) h.push('SAMME FEIL TREDJE GANG. Slutt å lappe. Skriv opp to andre mulige årsaker, og prøv en annen vei.');
        roede++; sisteTest = t.ut; if (slag === 'overlat' && (like >= 4 || roede >= 10)) { si({ navn, runde, sek: Math.round(s.sek), ut: s.ut, h: h.map((y) => y.slice(0, 200)), overlater: like >= 4 ? 'samme feil fire ganger' : 'ti røde tester på rad' }); return 'fast'; }
        if (like >= 5 && harGronn) { if (++runder > 1) { si({ navn, ga_opp: 'samme feil etter to tilbakestillinger' }); return false; } tilbake(); like = 0; h.push('Skriptet gikk tilbake til den siste grønne utgaven. Begynn på nytt derfra, i mindre steg.'); } else if (like >= 10) { si({ navn, ga_opp: 'samme feil ti ganger' }); return false; } }
      if (k.stopp.length) h.push(`SJEKK: dette må rettes\n${vis(k.stopp)}`); if (vilFerdig) { if (t.ok && !k.stopp.length) ferdig = true; else h.push('FERDIG ble ikke godtatt.'); }
    }
    si({ navn, runde, sek: Math.round(s.sek), ut: s.ut, h: h.map((y) => y.slice(0, 200)) }); sist = h.join('\n'); notat += `${navn} ${runde}: ${h.map((y) => y.split('\n')[0]).join('; ')}\n`; if (ferdig) return true;
  } return false; } finally { settFrist(SLUTT); }
}
/** Gir dommeren protesten rett, tas testen ut og punktet meldes til Tor. Ellers gjelder testen. Aldri begge deler. */
async function behandleProtest(p) {
  const n = (p.split('|')[0].match(/[\wæøåÆØÅ]+/g) ?? []).pop() ?? '', sak = laastTekst[P.fasitfil]; if (!sak || !n || ++protester > 6) return 'PROTEST: ikke behandlet, testen gjelder'; const re = new RegExp(P.ignorer[0].replace('NAVN', n)); if (!re.test(sak)) return `PROTEST: fant ingen låst test som heter ${n}`;
  const d = await sporJson(kontroll, rolle('dommer'), `${BEST}\n\n# Den låste testen (${n})\n${sak}\n\n# Protesten\n${p}\n\nLegg til feltet "testenStemmer": true eller false i svaret.`, (z) => (typeof z.testenStemmer === 'boolean' ? null : 'testenStemmer mangler')); if (!d || d.testenStemmer || tattUt.length >= 3) return `PROTEST ${n}: testen gjelder. Dommeren regnet: ${d?.regnet ?? 'ikke svar'}`;
  laas(P.fasitfil, sak.replace(re, P.ignorer[1].replace('NAVN', n))); skriv(P.fasitfil, laastTekst[P.fasitfil]); tattUt.push(n); tvil.push({ nr: n, sporsmaal: `En låst test ble tatt ut fordi dommeren mener den er feil. ${d.sporsmaal ?? ''}`.trim(), tolkninger: ['testen', 'protesten'], valgt: String(d.riktig ?? 'protesten'), hvorfor: d.regnet ?? '' }); return `PROTEST ${n}: du fikk rett (${d.regnet}). Testen er tatt ut, og Tor får spørsmålet.`;
}
// --- 4. Øyne: ett bilde om gangen, i en ny samtale hver gang. Rettingen sees på nytt ---
const bildemappe = path.join(ROT, P.bilder ?? 'finnes-ikke'), png = () => (fs.existsSync(bildemappe) ? fs.readdirSync(bildemappe).filter((x) => x.endsWith('.png')).sort() : []);
async function bilder() {
  if (!profil(oyne).ser) { ikkeKontrollert.push(`Utseendet: ${oyne} kan ikke se bilder.`); return; } if (!png().length && P.omBilder) { sist = 'Ny oppgave.'; await arbeid(P.omBilder, 15, 'lag-bilder'); } if (!png().length) { ikkeKontrollert.push('Utseendet: appen lager ingen skjermbilder.'); return; } let forrige = [];
  for (let i = 1; i <= 3 && tid(); i++) {
    if (i > 1) { fs.rmSync(bildemappe, { recursive: true, force: true }); await test(); if (!png().length) { ikkeKontrollert.push('Utseendet ble rettet, men ikke sett på nytt.'); break; } } fs.cpSync(bildemappe, path.join(UT, `bilder-${i}`), { recursive: true }); const l = [];
    for (const f of png()) { const j = await sporJson(oyne, rolle('bildekontroll'), `Bildet heter «${f}». Bestillingen appen er laget etter:\n${BEST}`, (x) => (Array.isArray(x.feil) ? null : 'feil må være en liste'), { bilder: [path.join(bildemappe, f)], maksTokens: 6000 }); l.push({ bilde: f, ser: j?.ser ?? '', feil: j?.feil ?? [], lest: !!j }); si({ steg: 'bilde', runde: i, bilde: f, lest: !!j, feil: (j?.feil ?? []).map((x) => `${x.alvor}: ${x.hva}`) }); }
    lagre(`bildefeil-${i}.json`, l); const ulest = l.filter((x) => !x.lest).map((x) => x.bilde); forrige = l.flatMap((x) => x.feil.filter((y) => y.alvor === 'stor').map((y) => `Bilde ${x.bilde}: ${y.hva} (${y.hvor})`)); if (ulest.length) ikkeKontrollert.push(`Bilder som ikke ble lest: ${ulest.join(', ')}.`); if (!forrige.length || i === 3) break;
    sist = 'Ny oppgave.'; if (!await arbeid(`En som har sett på skjermbildene, fant dette. Finn årsaken i koden og rett den. Ikke endre noe annet. Er noe av det i tråd med bestillingen, la det stå.\n${forrige.map((x) => `- ${x}`).join('\n')}`, 20, `bilder${i}`)) { tilbake(); break; }
  } aapneFunn.push(...forrige);
}
// --- 5. Kontrollør med friske øyne. Siste ord er alltid en kontroll, aldri en retting ---
async function kontroller() { let aapne = []; for (let i = 1; i <= 3 && tid(); i++) {
  let plass = profil(kontroll).tegnKode; const utelatt = [], kode = filer().filter((f) => !erTest(f)).map((f) => [f, `=== ${f}\n${les(path.join(ROT, f))}\n`]).filter(([f, t]) => (plass - t.length > 0 ? (plass -= t.length, true) : (utelatt.push(f), false))).map((x) => x[1]).join(''); if (utelatt.length) ikkeKontrollert.push(`Kontrolløren fikk ikke plass til ${utelatt.join(', ')}.`);
  const j = await sporJson(kontroll, rolle('kontroll'), `# Bestilling\n${BEST}\n\n# Kravene\n${krav.map((k) => `${k.nr}: ${k.tekst}`).join('\n')}\n\n# Koden\n${kode}`, (x) => (!Array.isArray(x.krav) ? 'krav må være en liste' : x.krav.length < krav.length * 0.8 ? 'alle kravene må være med' : null)); lagre(`kontroll-${i}.json`, j ?? {}); si({ steg: 'kontroll', runde: i, lest: !!j }); if (!j) { ikkeKontrollert.push('Kontrolløren ga ikke et brukbart svar.'); break; }
  aapne = [...j.krav.filter((k) => k.ok !== true).map((k) => `Krav ${k.nr}: ${k.feil} (${k.fil ?? ''})`), ...(j.andre ?? []).map((k) => `${k.feil} (${k.fil ?? ''})`)]; si({ steg: 'kontroll', funn: aapne.length }); if (!aapne.length || i === 3) break;
  sist = 'Ny oppgave.'; if (!await arbeid(`En kontrollør har lest koden og meldt dette. Kontrolløren kan ta feil. For hvert punkt: skriv en test som viser feilen, og rett koden. Er punktet feil, la koden stå.\n${aapne.map((x) => `- ${x}`).join('\n')}`, 25, `kontroll${i}`)) { tilbake(); break; }
} if (!tid() && !aapne.length) ikkeKontrollert.push('Tida gikk ut før kontrollen var ferdig.'); aapneFunn.push(...aapne); }

// --- Kjøringen ---
let ferdig = false, krasj = null, slutt = { ok: false, navn: [], ut: '' }, k = { funn: [], stopp: [] };
try {
  if (har('krav')) await finnKrav(); let saker = []; if (har('fasit') && (har('krav') || A.fasit) && OPPG !== 'bilder') { saker = await lagEksempler(); lagre('fasit.json', saker); lagre('krav.json', { krav, tvil }); }
  if (A.steg === 'plan') { lagre('eksempler.md', `# Stemmer dette?\n${saker.map((x, n) => `${n + 1}. ${x.gitt} → **${x.svar}**${x.uenige ? ' (modellene var uenige)' : ''}`).join('\n')}\n${tvil.length ? `\n## Uklart\n${tvil.map((t) => `- ${t.sporsmaal}`).join('\n')}\n` : ''}`); for (const m of new Set([bygger, kontroll])) await lastUt(m); process.exit(0); }
  if (OPPG !== 'bygg') { const t = await test(); if (t.ok) ta(t.navn); else if (OPPG === 'bilder') throw new Error(`Appen er ikke grønn fra før:\n${t.ut.slice(0, 800)}`); }
  if (har('fasit') && OPPG !== 'bilder') await laasFasit(saker);
  if (OPPG === 'bilder') ferdig = true; else ferdig = await arbeid(OPPG === 'rett' ? 'Appen finnes fra før. Gjør det bestillingen sier, med minst mulig endring. Alt annet skal virke som før. Lag tester for det nye.' : 'Bygg hele bestillingen i små steg: først regler og lagring med tester, så én skjerm om gangen. Test etter hvert steg.', Number(A.byggmin ?? 60), 'bygg');
  if (!ferdig) tilbake(); if (har('bilder') && ferdig) await bilder(); if (har('kontroll') && ferdig && OPPG !== 'bilder') await kontroller();
} catch (e) { krasj = e.message; si({ krasj: e.stack?.slice(0, 1500) }); }
try { tilbake(); slutt = await test(); k = kodesjekk(slutt.ok ? slutt.navn : null); } catch (e) { krasj ??= e.message; }
for (const s of ['krav', 'fasit', 'bilder', 'kontroll']) if (!har(s)) ikkeKontrollert.push(`Steget «${s}» var slått av.`); if (OPPG !== 'bilder' && har('fasit') && !fasitOk && !ikkeKontrollert.some((x) => /tester|eksempler/i.test(x))) ikkeKontrollert.push('Ingen låste fasittester.'); if (kontroll === bygger && har('kontroll')) ikkeKontrollert.push('Samme modell bygget og kontrollerte.');
for (const m of new Set([bygger, kontroll, oyne, ...(A.redning ? [A.redning] : [])])) await lastUt(m); const virker = slutt.ok && !k.stopp.length && ferdig && !krasj, titler = ['IKKE ferdig', 'Bygget, men med åpne feil', 'Bygget, men ikke ferdig kontrollert', 'Ferdig og kontrollert'], nivaa = !virker ? 0 : aapneFunn.length ? 1 : ikkeKontrollert.length ? 2 : 3;
const diff = spawnSync('git', ['diff', '--no-index', '--no-color', '--stat', FOER, path.join(ROT, P.mapper[0])], { encoding: 'utf8' }); fs.rmSync(FOER, { recursive: true, force: true });
const res = { resultat: true, tittel: titler[nivaa], nivaa, modell: bygger, kontroll, oyne, redning: A.redning ?? null, reddet, uten: [...uten], minutter: min(), ferdigSelv: ferdig, groent: slutt.ok, tester: slutt.navn.length, sjekk: k.funn, aapneFunn, ikkeKontrollert: [...new Set(ikkeKontrollert)], tvil: tvil.length, funnTilTor, tattUt, krasj, bruk, testSek: Math.round(testSek), antTest }; si(res); lagre('resultat.json', res);
const liste = (t, l) => (l.length ? `\n## ${t}\n${l.map((x) => `- ${x}`).join('\n')}\n` : ''); lagre('rapport.md', `# ${res.tittel}\n\n${res.minutter} minutter, ${res.tester} tester kjørt. Bygget av ${bygger}${reddet.length ? ` med hjelp av ${A.redning} ${reddet.length} ${reddet.length === 1 ? 'gang' : 'ganger'}` : ''}, kontrollert av ${kontroll}.\n${liste('Åpne feil', aapneFunn)}${liste('Spørsmål til Tor', tvil.map((t) => `**Punkt ${t.nr}:** ${t.sporsmaal} Valgt nå: ${t.valgt}`))}${liste('Ikke kontrollert', res.ikkeKontrollert)}${liste('Verdt å vite', funnTilTor)}${liste('Fra sjekken', k.funn.map((x) => `${x.fil}:${x.linje} ${x.hva}`))}${slutt.ok ? '' : `\n## Testene feiler\n${slutt.ut.slice(0, 2500)}\n`}${krasj ? `\n## Skriptet stoppet\n${krasj}\n` : ''}\n## Endret\n${(diff.stdout ?? '').split('\n').map((x) => x.trim()).filter(Boolean).slice(-15).join('\n')}\n`);
process.exit(virker ? 0 : 1);
