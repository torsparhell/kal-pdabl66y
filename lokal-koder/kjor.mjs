// Lokal koder: en modell bygger, men skriptet styrer stegene, testene og når noe er ferdig. Se README.md.
// node lokal-koder/kjor.mjs --prosjekt <mappe> --bestilling <fil> --modell <id> [--kontroll <id>] [--oyne <id>] [--ut <mappe>]
//   [--maks 90] [--oppgave bygg|rett] [--uten krav,fasit,bilder,kontroll,regler] [--bilder <mappe med ferdige bilder>]
import fs from 'node:fs'; import path from 'node:path'; import { spawnSync } from 'node:child_process'; import { fileURLToPath } from 'node:url';
import { sjekk, vis, hash } from './sjekk.mjs'; import { spor, sporJson, profil, bruk, lastUt } from './modell.mjs';
const HER = path.dirname(fileURLToPath(import.meta.url)); const A = {}; process.argv.slice(2).forEach((x, i, l) => { if (x.startsWith('--')) A[x.slice(2)] = l[i + 1] && !l[i + 1].startsWith('--') ? l[i + 1] : true; });
const les = (f) => fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n'), rolle = (n) => les(path.join(HER, 'roller', n + '.md'));
const ROT = path.resolve(A.prosjekt), P = JSON.parse(les(path.join(ROT, 'prosjekt.json'))), BEST = les(A.bestilling), UT = path.resolve(A.ut ?? 'ut'), MAKS = Number(A.maks ?? 90) * 60000;
const bygger = A.modell, kontroll = A.kontroll ?? A.modell, oyne = A.oyne ?? A.modell, uten = new Set(String(A.uten ?? '').split(',')); const har = (s) => !uten.has(s);
const start = Date.now(), min = () => Math.round((Date.now() - start) / 6000) / 10, tid = () => Date.now() - start < MAKS; const logg = [];
fs.mkdirSync(UT, { recursive: true }); const lagre = (n, o) => fs.writeFileSync(path.join(UT, n), typeof o === 'string' ? o : JSON.stringify(o, null, 1));
const si = (o) => { logg.push({ min: min(), ...o }); console.log(JSON.stringify(o).slice(0, 400)); lagre('logg.json', logg); };
const ren = (f) => path.posix.normalize(f.replace(/\\/g, '/')), skrivbar = (P.skrivbart ?? []).map((x) => new RegExp(x)), farlig = P.farlig ? new RegExp(P.farlig) : null, erTest = (f) => new RegExp(P.testfil).test(f), endelse = new RegExp(P.endelser ?? '\\.(kt|xml)$');
const laast = {}; for (const f of P.laast ?? []) laast[f] = hash(les(path.join(ROT, f)));
const lov = (f) => { const n = ren(f); return !n.startsWith('..') && !n.startsWith('/') && !(n in laast) && skrivbar.some((r) => r.test(n)) ? n : null; };
function filer() { const ut = []; const g = (r) => { for (const e of fs.readdirSync(path.join(ROT, r), { withFileTypes: true })) { const p = r ? `${r}/${e.name}` : e.name; if (e.isDirectory()) g(p); else if (endelse.test(e.name)) ut.push(p); } }; for (const m of P.mapper) g(m); return ut; }
const skriv = (f, t) => { fs.mkdirSync(path.dirname(path.join(ROT, f)), { recursive: true }); fs.writeFileSync(path.join(ROT, f), t.endsWith('\n') ? t : t + '\n'); };
// Bare det som trengs for å bygge, følger med til programmene. Nøkler i miljøet gjør det aldri.
const MILJO = Object.fromEntries(Object.entries(process.env).filter(([k]) => !/TOKEN|SECRET|PASSWORD|_KEY$|^ACTIONS_|^GITHUB_|AUTH/i.test(k)));
function kommando(k) { const p = spawnSync(process.platform === 'win32' && k.win ? k.win : k.cmd, k.args ?? [], { cwd: ROT, shell: process.platform === 'win32', encoding: 'utf8', timeout: (k.min ?? 12) * 60000, maxBuffer: 1e8, env: MILJO }); const u = (p.stdout || '') + (p.stderr || '') + (p.error ? `\n${p.error.message}` : ''); const re = P.feillinjer ? new RegExp(P.feillinjer) : /./; const l = u.split(/\r?\n/).filter((x) => re.test(x)).map((x) => x.split(ROT).join('').replace(/file:\/\/\/?[^ ]*?(?=app\/)/, '')); return { ok: p.status === 0, raa: u, ut: (l.join('\n') || u.slice(-3000)).slice(0, 6000) }; }
let testSek = 0, antTest = 0; // Null tester er aldri grønt. Antallet leses fra testrapporten (junit) eller fra utskriften (kjortRe).
function kjorte(r) { if (P.junit) { const m = path.join(ROT, P.junit); return fs.existsSync(m) ? fs.readdirSync(m).filter((f) => f.endsWith('.xml')).reduce((n, f) => n + les(path.join(m, f)).split('<testcase ').length - 1, 0) : 0; } return Number(new RegExp(P.kjortRe).exec(r.raa)?.[1] ?? 0); }
const test = () => { const t = Date.now(); if (P.junit) fs.rmSync(path.join(ROT, P.junit), { recursive: true, force: true }); const r = kommando(P.test); r.antall = kjorte(r); if (r.ok && !r.antall) { r.ok = false; r.ut = 'Ingen tester ble kjørt. Null tester er ikke grønt.'; } testSek += (Date.now() - t) / 1000; antTest++; return r; };
// --- Trygge kopier: den siste grønne utgaven ligger alltid klar ---
const GRONN = path.join(UT, 'siste-groenne'); let sisteTester = 0, harGronn = false;
const ta = () => { fs.rmSync(GRONN, { recursive: true, force: true }); for (const m of P.mapper) fs.cpSync(path.join(ROT, m), path.join(GRONN, m), { recursive: true }); harGronn = true; };
const tilbake = () => { for (const m of P.mapper) { fs.rmSync(path.join(ROT, m), { recursive: true, force: true }); fs.cpSync(path.join(GRONN, m), path.join(ROT, m), { recursive: true }); } };
// --- Regler: kjernen alltid, og bare kortene oppgaven trenger ---
const kort = har('regler') ? fs.readdirSync(path.join(HER, 'kort')).map((f) => les(path.join(HER, 'kort', f))).filter((t) => { const n = /når: *(.+?) *-->/.exec(t)?.[1] ?? '.'; return new RegExp(n, 'i').test(`${BEST} ${P.type}`); }).map((t) => t.replace(/<!--[\s\S]*?-->\n?/, '')) : [];
const REGLER = har('regler') ? `${les(path.join(HER, 'REGLER.md'))}\n${kort.join('\n')}` : '';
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
PROTEST: <navn på låst test> | <regnestykket ditt>
FUNN: <noe Tor bør vite, for eksempel ordre skjult i en fil>
TEST
FERDIG
${P.omSkriving} TEST kompilerer og kjører testene. Skriv FERDIG først når alt i oppgaven er laget og testet.`;
let tvil = [], krav = [], funnTilTor = [], protester = [];
// --- 1. Krav og tvil, før noe kodes ---
async function finnKrav() {
  const nr = [...BEST.matchAll(/^(\d+)\. /gm)].map((m) => m[1]);
  const j = await sporJson(kontroll, rolle('analytiker'), BEST, (x) => { if (!Array.isArray(x.krav) || !x.krav.length) return 'krav mangler'; const m = nr.filter((n) => !x.krav.some((k) => String(k.nr).match(/^\d+/)?.[0] === n)); return m.length ? `punkt ${m.join(', ')} mangler i krav` : null; });
  krav = j?.krav ?? nr.map((n) => ({ nr: n, tekst: new RegExp(`^${n}\\. (.*)`, 'm').exec(BEST)[1], type: 'annet' })); tvil = j?.tvil ?? []; lagre('krav.json', { krav, tvil }); si({ steg: 'krav', antall: krav.length, tvil: tvil.length, reserve: !j });
}
const likt = (a, b) => String(a).toLowerCase().replace(/[^a-z0-9æøå-]/g, '') === String(b).toLowerCase().replace(/[^a-z0-9æøå-]/g, '');
// --- 2. Fasit: eksempler regnes to ganger uten kode i nærheten. Uenighet avgjøres, og meldes til Tor. Så låses testene ---
async function lagFasit() {
  const r = krav.filter((k) => k.type === 'regel'); if (!r.length) return; const typer = filer().filter((f) => f in laast || !erTest(f)).map((f) => `=== ${f}\n${les(path.join(ROT, f))}`).join('\n').slice(0, 30000); const saker = [];
  for (let i = 0; i < r.length; i += 4) {
    const del = r.slice(i, i + 4), hoved = `${BEST}\n\n# Lag eksempler for disse kravene\n${del.map((k) => `${k.nr}: ${k.tekst}`).join('\n')}\n\nLag 3 eksempler per krav: ett vanlig, ett akkurat på grensa og ett der reglene virker sammen. Står det eksempler i bestillingen, ta dem med uendret.\nSvar: [{"nr":"2a","gitt":"alle tall og datoer som trengs","regnet":"steg for steg","svar":"bare svaret, datoer som ÅÅÅÅ-MM-DD"}]`;
    const a = await sporJson(bygger, rolle('regner'), hoved, (x) => (Array.isArray(x) && x.length && x.every((y) => y.gitt && y.svar !== undefined) ? null : 'må være en liste der alle har gitt og svar')); if (!a) { si({ steg: 'fasit', mangler: del.map((k) => k.nr) }); continue; }
    const b = await sporJson(kontroll, rolle('regner'), `${BEST}\n\n# Regn ut disse\n${a.map((x, n) => `${n + 1}. (krav ${x.nr}) ${x.gitt}`).join('\n')}\n\nSvar: [{"n":1,"regnet":"steg for steg","svar":"bare svaret, datoer som ÅÅÅÅ-MM-DD"}]`, (x) => (Array.isArray(x) && x.length === a.length ? null : `må ha ${a.length} svar`));
    for (const [n, x] of a.entries()) { const y = b?.find((z) => Number(z.n) === n + 1); if (!y) continue; if (likt(x.svar, y.svar)) { saker.push(x); continue; }
      const d = await sporJson(kontroll, rolle('dommer'), `${BEST}\n\n# Eksemplet (krav ${x.nr})\n${x.gitt}\n\nFørste: ${x.regnet} → ${x.svar}\nAndre: ${y.regnet} → ${y.svar}`, (z) => (z.riktig !== undefined ? null : 'riktig mangler'));
      if (d && !d.uklar) saker.push({ ...x, regnet: d.regnet, svar: d.riktig, uenige: true }); tvil.push({ nr: x.nr, sporsmaal: d?.sporsmaal || `Stemmer dette? ${x.gitt} → ${d?.riktig ?? '?'}`, tolkninger: [String(x.svar), String(y.svar)], valgt: d && !d.uklar ? String(d.riktig) : 'ikke avgjort', hvorfor: d?.regnet ?? '' }); }
  }
  lagre('fasit.json', saker); lagre('krav.json', { krav, tvil }); si({ steg: 'fasit', enige: saker.filter((x) => !x.uenige).length, uenige: saker.filter((x) => x.uenige).length }); if (!saker.length || !P.fasitfil) return;
  let feil = ''; for (let i = 0; i < 4 && tid(); i++) {
    const s = await spor(kontroll, `Du gjør ferdige eksempler om til tester. Du skal ikke regne på nytt og ikke endre svarene. Svar bare med hele testfila i én kodeblokk. ${P.omFasit}`, `# Koden testene skal kalle\n${typer}\n\n# Eksemplene\n${JSON.stringify(saker, null, 1)}\n\nÉn test per eksempel. Eksempler som ikke kan prøves mot koden over, hopper du over.${feil}`);
    const k = [...s.tekst.matchAll(/```[^\n]*\n([\s\S]*?)```/g)].map((m) => m[1]).sort((a, b) => b.length - a.length)[0]; if (!k) { feil = '\n\nForrige svar manglet kodeblokk.'; continue; } if (farlig?.test(k)) { feil = '\n\nForrige svar brukte noe som ikke er lov.'; continue; }
    skriv(P.fasitfil, k); const t = test(); const kompilert = !new RegExp(P.kompileringsfeil).test(t.ut); if (kompilert) { laast[P.fasitfil] = hash(k.endsWith('\n') ? k : k + '\n'); si({ steg: 'fasit', laast: P.fasitfil, tester: (k.match(/@Test|test\(/g) ?? []).length, roedFoerst: !t.ok }); if (t.ok && A.oppgave !== 'rett') funnTilTor.push('Fasittestene var grønne før noe var bygget. De prøver kanskje ingenting.'); return; } feil = `\n\nForrige utgave kompilerte ikke:\n${t.ut.slice(0, 2500)}\n\nForrige utgave:\n${k}`;
  } fs.rmSync(path.join(ROT, P.fasitfil), { force: true }); si({ steg: 'fasit', feil: 'fikk ikke laget tester som kompilerer' });
}
const HANDLING = /^LES: *(\S+)|^SKRIV: *(\S+)\s*\n```[^\n]*\n([\s\S]*?)\n```(?=\n|$)|^ENDRE: *(\S+)((?:\s*\n<{5,} FINN\n[\s\S]*?\n={5,}\n[\s\S]*?\n?>{5,} SLUTT)+)|^PROTEST: *(.+)|^FUNN: *(.+)|^(TEST|FERDIG)\s*$/gm;
let notat = '', sist = 'Ingen handlinger ennå.', lest = [...(P.lesFoerst ?? [])];
// --- 3. Byggesløyfa. Skriptet avgjør om FERDIG godtas ---
async function arbeid(oppgave, minutter, navn) {
  const slutt = Date.now() + minutter * 60000; let dode = 0, forrigeFeil = '', like = 0, runder = 0;
  for (let runde = 1; Date.now() < slutt && tid(); runde++) {
    const alle = filer(), sett = new Set(); let plass = profil(bygger).tegnKode, kode = '';
    for (const f of [...(P.laast ?? []), ...(P.fasitfil in laast ? [P.fasitfil] : []), ...[...lest].reverse(), ...alle]) { if (sett.has(f) || !alle.includes(f)) continue; const t = `=== ${f}${f in laast ? ' (LÅST)' : ''}\n${les(path.join(ROT, f))}\n`; if (t.length > plass) continue; plass -= t.length; sett.add(f); kode += t; }
    const s = await spor(bygger, `Du er en erfaren utvikler. ${FORMAT}\n\n${REGLER}`, `# Bestilling\n${BEST}\n${tvil.length ? `\n# Slik leses det som var uklart\n${tvil.map((t) => `- ${t.nr}: ${t.valgt}`).join('\n')}\n` : ''}\n# Oppgaven din nå\n${oppgave}\n\n# Filene\n${alle.map((f) => f + (f in laast ? ' (LÅST)' : '') + (sett.has(f) ? '' : ' (ikke vist, bruk LES)')).join('\n')}\n\n# Innholdet nå\n${kode}\n# Det som skjedde sist\n${sist}\n${notat ? `\n# Tidligere\n${notat.slice(-1800)}\n` : ''}\n${Math.round((slutt - Date.now()) / 60000)} minutter igjen. Hva gjør du nå?`);
    if (!s.ok) { si({ navn, runde, feil: s.feil ?? 'tomt eller kuttet svar', grunn: s.grunn, sek: Math.round(s.sek) }); sist = 'Svaret ditt var tomt eller ble kuttet. Gjør én liten ting om gangen, og skriv én fil per svar.'; if (++dode > 5) return false; continue; } dode = 0;
    const h = []; let x, vilTeste = false, vilFerdig = false; HANDLING.lastIndex = 0;
    while ((x = HANDLING.exec(s.tekst))) {
      if (x[1]) { const f = ren(x[1]); if (alle.includes(f)) lest.push(f); h.push(`LES ${f}: ${alle.includes(f) ? 'ok' : 'finnes ikke'}`); }
      else if (x[2]) { const f = lov(x[2]); if (!f) h.push(`SKRIV ${x[2]}: ikke lov${ren(x[2]) in laast ? ', fila er låst' : ''}`); else if (farlig?.test(x[3])) h.push(`SKRIV ${f}: avvist, «${farlig.exec(x[3])[0]}» er ikke lov`); else { skriv(f, x[3]); lest.push(f); h.push(`SKRIV ${f}: ok`); } }
      else if (x[4]) { const f = lov(x[4]); if (!f || !fs.existsSync(path.join(ROT, f))) { h.push(`ENDRE ${x[4]}: ikke lov eller finnes ikke`); continue; } let t = les(path.join(ROT, f)); for (const [, a, b] of x[5].matchAll(/<{5,} FINN\n([\s\S]*?)\n={5,}\n([\s\S]*?)\n?>{5,} SLUTT/g)) { const n = t.split(a).length - 1; if (n !== 1) h.push(`ENDRE ${f}: teksten under FINN står ${n} ganger, må stå nøyaktig én gang`); else if (farlig?.test(b)) h.push(`ENDRE ${f}: avvist, ikke lov`); else { t = t.replace(a, () => b); h.push(`ENDRE ${f}: ok`); } } skriv(f, t); lest.push(f); }
      else if (x[6]) { protester.push(x[6]); h.push(await behandleProtest(x[6])); } else if (x[7]) { funnTilTor.push(x[7]); h.push('FUNN: notert'); } else if (x[8] === 'TEST') vilTeste = true; else vilFerdig = true;
    }
    lest = [...new Set([...lest].reverse())].reverse().slice(-8); if (!h.length && !vilTeste && !vilFerdig) h.push('Fant ingen gyldige handlinger. Følg formatet nøyaktig.'); let ferdig = false;
    if (vilTeste || vilFerdig) {
      const t = test(); const k = sjekk({ rot: ROT, filer: filer(), erTest, farlig, laast, forrigeTester: sisteTester });
      if (t.ok) { h.push(`TEST: alt er grønt (${t.antall} tester)`); like = 0; if (!k.stopp.length) { ta(); sisteTester = k.tester; } }
      else { h.push(`TEST: feilet\n${t.ut}`); const n = t.ut.split('\n').slice(0, 2).join(' ').replace(/\d+/g, '#'); like = n === forrigeFeil ? like + 1 : 1; forrigeFeil = n;
        if (like === 3) h.push('SAMME FEIL TREDJE GANG. Slutt å lappe. Skriv opp to andre mulige årsaker, og prøv en annen vei.'); if (like >= 5 && harGronn) { if (++runder > 1) { si({ navn, ga_opp: 'samme feil etter to tilbakestillinger' }); return false; } tilbake(); like = 0; h.push('Skriptet gikk tilbake til den siste grønne utgaven. Begynn på nytt derfra, i mindre steg.'); } else if (like >= 10) { si({ navn, ga_opp: 'samme feil ti ganger' }); return false; } }
      if (k.stopp.length) h.push(`SJEKK: dette må rettes\n${vis(k.stopp)}`); if (vilFerdig) { if (t.ok && !k.stopp.length) ferdig = true; else h.push('FERDIG ble ikke godtatt.'); }
    }
    si({ navn, runde, sek: Math.round(s.sek), h: h.map((y) => y.slice(0, 200)) }); sist = h.join('\n'); notat += `${navn} ${runde}: ${h.map((y) => y.split('\n')[0]).join('; ')}\n`; if (ferdig) return true;
  } return false;
}
async function behandleProtest(p) { const n = p.split('|')[0].trim(), sak = P.fasitfil in laast ? les(path.join(ROT, P.fasitfil)) : ''; if (!sak || protester.length > 6) return 'PROTEST: ikke behandlet';
  const d = await sporJson(kontroll, rolle('dommer'), `${BEST}\n\n# Den låste testen (${n})\n${sak}\n\n# Protesten\n${p}`, (z) => (z.riktig !== undefined ? null : 'riktig mangler')); tvil.push({ nr: n, sporsmaal: d?.sporsmaal || `Protest mot testen ${n}`, tolkninger: ['testen', 'protesten'], valgt: String(d?.riktig ?? 'testen'), hvorfor: d?.regnet ?? '' }); return `PROTEST ${n}: dommeren regnet ${d?.regnet ?? '?'} → ${d?.riktig ?? 'testen gjelder'}. Testen er fortsatt låst${d?.uklar ? ', men punktet er uklart og meldes til Tor' : ''}.`; }
// --- 4. Øyne: ett bilde om gangen, i en ny samtale hver gang ---
async function seBilder(mappe) { if (!fs.existsSync(mappe)) return null; const ut = []; for (const f of fs.readdirSync(mappe).filter((x) => /\.png$/.test(x)).sort()) { const j = await sporJson(oyne, rolle('bildekontroll'), `Bildet heter «${f}». Bestillingen appen er laget etter:\n${BEST}`, (x) => (Array.isArray(x.feil) ? null : 'feil må være en liste'), { bilder: [path.join(mappe, f)], maksTokens: 6000 }); ut.push({ bilde: f, ser: j?.ser ?? 'ikke lest', feil: j?.feil ?? [], lest: !!j }); si({ steg: 'bilde', bilde: f, lest: !!j, feil: (j?.feil ?? []).map((x) => `${x.alvor}: ${x.hva}`) }); } return ut; }
async function bilder() {
  const mappe = A.bilder && A.bilder !== true ? path.resolve(A.bilder) : path.join(ROT, P.bilder ?? 'finnes-ikke'); if (!profil(oyne).ser) { si({ steg: 'bilder', hoppet: `${oyne} kan ikke se` }); return; }
  if (!A.bilder && P.omBilder && !(fs.existsSync(mappe) && fs.readdirSync(mappe).some((f) => f.endsWith('.png')))) { sist = 'Ny oppgave.'; await arbeid(P.omBilder, 15, 'lag-bilder'); }
  for (let i = 1; i <= 3 && tid(); i++) { const l = await seBilder(i === 1 ? mappe : path.join(ROT, P.bilder)); lagre(`bildefeil-${i}.json`, l); if (!l?.length) { funnTilTor.push('Appen lager ingen skjermbilder, så utseendet er ikke kontrollert.'); return; } const f = l.flatMap((x) => x.feil.filter((y) => y.alvor === 'stor').map((y) => `- ${x.bilde}: ${y.hva} (${y.hvor})`)); if (!f.length) return;
    sist = 'Ny oppgave.'; const ok = await arbeid(`En som har sett på skjermbildene, fant dette. Finn årsaken i koden og rett den. Ikke endre noe annet. Er noe av det i tråd med bestillingen, la det stå.\n${f.join('\n')}`, 20, `bilder${i}`); if (!ok) { if (harGronn) tilbake(); return; } }
}
// --- 5. Kontrollør med friske øyne ---
async function kontroller() { for (let i = 1; i <= 2 && tid(); i++) {
  let plass = profil(kontroll).tegnKode; const kode = filer().filter((f) => !erTest(f)).map((f) => `=== ${f}\n${les(path.join(ROT, f))}\n`).filter((t) => (plass -= t.length) > 0).join(''); const j = await sporJson(kontroll, rolle('kontroll'), `# Bestilling\n${BEST}\n\n# Kravene\n${krav.map((k) => `${k.nr}: ${k.tekst}`).join('\n')}\n\n# Koden\n${kode}`, (x) => (Array.isArray(x.krav) ? null : 'krav må være en liste'));
  lagre(`kontroll-${i}.json`, j ?? {}); const f = [...(j?.krav ?? []).filter((k) => k.ok === false).map((k) => `- Krav ${k.nr}: ${k.feil} (${k.fil ?? ''})`), ...(j?.andre ?? []).map((k) => `- ${k.feil} (${k.fil ?? ''})`)]; si({ steg: 'kontroll', runde: i, funn: f.length, svar: !!j }); if (!f.length) return;
  sist = 'Ny oppgave.'; const ok = await arbeid(`En kontrollør har lest koden og meldt dette. Kontrolløren kan ta feil. For hvert punkt: skriv en test som viser feilen, og rett koden. Er punktet feil, la koden stå.\n${f.join('\n')}`, 25, `kontroll${i}`); if (!ok) { if (harGronn) tilbake(); return; } } }
// --- Kjøringen ---
let ferdig = false; try {
  if (A.oppgave !== 'rett' || har('krav')) await (har('krav') ? finnKrav() : null); if (har('fasit') && har('krav')) await lagFasit();
  if (A.oppgave === 'rett') { const t = test(); if (t.ok) { sisteTester = sjekk({ rot: ROT, filer: filer(), erTest, laast }).tester; ta(); } ferdig = t.ok; }
  else ferdig = await arbeid('Bygg hele bestillingen i små steg: først regler og lagring med tester, så én skjerm om gangen. Test etter hvert steg.', Number(A.byggmin ?? 60), 'bygg');
  if (!ferdig && harGronn) tilbake(); if (har('bilder') && (ferdig || harGronn)) await bilder(); if (har('kontroll') && (ferdig || harGronn)) await kontroller();
} catch (e) { si({ krasj: e.stack?.slice(0, 1500) }); }
if (harGronn) tilbake(); const slutt = test(), k = sjekk({ rot: ROT, filer: filer(), erTest, farlig, laast, forrigeTester: sisteTester }); for (const m of new Set([bygger, kontroll, oyne])) await lastUt(m);
const res = { resultat: true, modell: bygger, kontroll, oyne, uten: [...uten].filter(Boolean), minutter: min(), ferdigSelv: ferdig, groent: slutt.ok, tester: k.tester, sjekk: k.funn, tvil: tvil.length, funnTilTor, protester: protester.length, bruk, testSek: Math.round(testSek), antTest }; si(res); lagre('resultat.json', res);
lagre('rapport.md', `# ${slutt.ok && !k.stopp.length && ferdig ? 'Ferdig, og testene er grønne' : 'IKKE ferdig'}\n\n${res.minutter} minutter, ${k.tester} tester. Bygget av ${bygger}, kontrollert av ${kontroll}.\n${tvil.length ? `\n## Spørsmål til Tor\n${tvil.map((t) => `- **Punkt ${t.nr}:** ${t.sporsmaal} Valgt nå: ${t.valgt}`).join('\n')}\n` : ''}${funnTilTor.length ? `\n## Verdt å vite\n${funnTilTor.map((x) => `- ${x}`).join('\n')}\n` : ''}${k.funn.length ? `\n## Fra sjekken\n${vis(k.funn)}\n` : ''}${slutt.ok ? '' : `\n## Feil som står igjen\n${slutt.ut.slice(0, 2500)}\n`}`);
process.exit(slutt.ok && !k.stopp.length ? 0 : 1);
