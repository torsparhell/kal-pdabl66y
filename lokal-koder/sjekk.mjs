// Harde sjekker som ikke koster modelltid. stopp = må rettes. raad = vises for modellen og i rapporten.
import fs from 'node:fs'; import path from 'node:path'; import { createHash } from 'node:crypto';
const les = (f) => fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
export const hash = (t) => createHash('sha256').update(t.replace(/\r\n/g, '\n')).digest('hex');
const KODE = [
  [/\bTODO\s*\(|\bFIXME\b|fatalError\("TODO|kommer snart/i, 'stopp', 'Uferdig kode (TODO/FIXME/«kommer snart»)'],
  [/catch\s*\([^)]*\)\s*\{\s*(\/\/[^\n]*\s*)?\}/, 'stopp', 'Tom catch: feilen forsvinner uten at noen ser den'],
  [/\b(runBlocking|Thread\.sleep)\b/, 'stopp', 'Stopper tråden (runBlocking/Thread.sleep)'],
  [/\bGlobalScope\b/, 'stopp', 'GlobalScope lever for lenge'],
  [/TextOverflow\.Ellipsis|text-overflow:\s*ellipsis|truncationMode|lineLimit\(1\)/, 'stopp', 'Tekst kuttes med prikker'],
  [/\bColor\.Red\b|\bColor\.red\b|foregroundStyle\(\.red\)|tint\(\.red\)|role:\s*\.destructive|Color\(0x[Ff]{4}0{4}\)|colorScheme\.(error|onError|errorContainer)\b/, 'stopp', 'Rødt er ikke lov, bruk oransje'],
  [/try!|\bas!\s/, 'raad', 'Krasjer når noe mangler (try!/as!)'],
  [/(sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,}|sb_secret_\w+|-----BEGIN [A-Z ]*PRIVATE KEY|eyJ[A-Za-z0-9_-]{20,}\.eyJ)/, 'stopp', 'Ser ut som en nøkkel'],
  [/[\w.+-]+@(?!example\.)[\w-]+\.(no|com|net|org)\b/, 'stopp', 'E-postadresse i koden'],
  [/"http:\/\/(?!localhost|127\.|schemas\.)/, 'stopp', 'Ukryptert nettadresse'],
  [/(Text|Button)\(\s*(text\s*=\s*)?"(OK|Ja|Fortsett|Mer)"/, 'stopp', 'Knappen sier ikke hva som skjer'],
  [/background\(\s*Color\.(White|Black)|containerColor\s*=\s*Color\.(White|Black)/, 'raad', 'Fast hvit/svart flate blir feil i mørkt tema'],
];
const TESTKODE = [[/@Ignore\b|@Disabled\b|\bassumeTrue\(\s*false/, 'Testen er slått av'], [/assertTrue\(\s*true\s*\)|assertEquals\(\s*(\w+)\s*,\s*\1\s*\)/, 'Testen sjekker ingenting']];
/** Farlig kode: forbudte ord, og bare importer som står på lista. Kommentarer og `hermetegn` rundt navn skjuler ingenting. */
function farligI(t, farlig, importer) { const r = t.replace(/`/g, '').replace(/\/\*[\s\S]*?\*\//g, ' '); if (farlig) { const m = new RegExp(farlig).exec(r); if (m) return m[0]; } if (importer) { const ok = new RegExp(importer); for (const m of r.matchAll(/^\s*(?:@testable\s+)?import\s+(?:struct\s+|class\s+|func\s+|enum\s+)?([^\s;]+)/gm)) if (!ok.test(m[1])) return `import ${m[1]}`; } return null; }
export function sjekk({ rot, filer, erTest, farlig, importer, laast = {}, manglerTester = [] }) {
  const funn = [], legg = (fil, linje, alvor, hva, x = {}) => funn.push({ fil, linje, alvor, hva, ...x });
  for (const f of filer) {
    const t = les(path.join(rot, f)), linje = (i) => t.slice(0, i).split('\n').length, d = f in laast || f.endsWith('.xml') ? null : farligI(t, farlig, importer); if (d) legg(f, linje(Math.max(0, t.indexOf(d))), 'stopp', `Ikke lov: ${d}`, { farlig: true });
    if (erTest(f)) { if (f in laast) continue; const u = t.replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, ''); if (/@Test\b|\btest\(|func test/.test(u) && !/\bassert|\bexpect\(|\.assert[A-Z]|XCTAssert|\bbilde\(|captureRoboImage/.test(u)) legg(f, 1, 'stopp', 'Testfil uten en eneste sjekk'); for (const [re, hva] of TESTKODE) { const m = re.exec(u); if (m) legg(f, linje(t.indexOf(m[0])), 'stopp', hva); } }
    else { for (const [re, alvor, hva] of KODE) { const m = re.exec(t); if (m) legg(f, linje(m.index), alvor, hva); } const n = t.split('\n').length; if (n > 600) legg(f, n, 'raad', `${n} linjer. Del fila, ellers får ikke modellen plass til den`); }
  }
  for (const [f, h] of Object.entries(laast)) { const p = path.join(rot, f); if (!fs.existsSync(p) || hash(les(p)) !== h) legg(f, 1, 'stopp', 'Låst fil er endret eller borte'); }
  if (manglerTester.length) legg('testene', 0, 'stopp', `Tester som fantes, kjøres ikke lenger: ${manglerTester.slice(0, 8).join(', ')}`);
  return { funn, stopp: funn.filter((x) => x.alvor === 'stopp') };
}
export const vis = (l) => l.map((x) => `- ${x.fil}:${x.linje} ${x.hva}`).join('\n');
