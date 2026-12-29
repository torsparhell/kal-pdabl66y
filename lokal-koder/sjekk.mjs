// Harde sjekker som ikke koster modelltid. stopp = må rettes. raad = vises for modellen og i rapporten.
import fs from 'node:fs'; import path from 'node:path'; import { createHash } from 'node:crypto';
const les = (f) => fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
export const hash = (t) => createHash('sha256').update(t.replace(/\r\n/g, '\n')).digest('hex');
const KODE = [
  [/\bTODO\s*\(|\bFIXME\b|kommer snart/i, 'stopp', 'Uferdig kode (TODO/FIXME/«kommer snart»)'],
  [/catch\s*\([^)]*\)\s*\{\s*(\/\/[^\n]*\s*)?\}/, 'stopp', 'Tom catch: feilen forsvinner uten at noen ser den'],
  [/\b(runBlocking|Thread\.sleep)\b/, 'stopp', 'Stopper tråden (runBlocking/Thread.sleep)'],
  [/\bGlobalScope\b/, 'stopp', 'GlobalScope lever for lenge'],
  [/TextOverflow\.Ellipsis|text-overflow:\s*ellipsis|truncationMode/, 'stopp', 'Tekst kuttes med prikker'],
  [/\bColor\.Red\b|Color\(0x[Ff]{4}0{4}\)/, 'stopp', 'Rødt er ikke lov, bruk oransje'],
  [/(sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{30,}|sb_secret_\w+|-----BEGIN [A-Z ]*PRIVATE KEY|eyJ[A-Za-z0-9_-]{20,}\.eyJ)/, 'stopp', 'Ser ut som en nøkkel'],
  [/[\w.+-]+@(?!example\.)[\w-]+\.(no|com|net|org)\b/, 'stopp', 'E-postadresse i koden'],
  [/"http:\/\/(?!localhost|127\.|schemas\.)/, 'stopp', 'Ukryptert nettadresse'],
  [/Text\(\s*(text\s*=\s*)?"(OK|Ja|Fortsett|Mer)"/, 'stopp', 'Knappen sier ikke hva som skjer'],
  [/background\(\s*Color\.(White|Black)|containerColor\s*=\s*Color\.(White|Black)/, 'raad', 'Fast hvit/svart flate blir feil i mørkt tema'],
];
const TESTKODE = [[/@Ignore\b|@Disabled\b|\bassumeTrue\(\s*false/, 'Testen er slått av'], [/assertTrue\(\s*true\s*\)|assertEquals\(\s*(\w+)\s*,\s*\1\s*\)/, 'Testen sjekker ingenting']];
export function sjekk({ rot, filer, erTest, farlig, laast = {}, forrigeTester = 0 }) {
  const funn = []; let tester = 0; const legg = (fil, linje, alvor, hva) => funn.push({ fil, linje, alvor, hva });
  for (const f of filer) {
    const t = les(path.join(rot, f)); const linje = (i) => t.slice(0, i).split('\n').length;
    if (farlig) { const m = farlig.exec(t); if (m) legg(f, linje(m.index), 'stopp', `Ikke lov: ${m[0]}`); }
    if (erTest(f)) {
      const antall = (t.match(/@Test\b|\btest\(/g) ?? []).length; tester += antall;
      if (antall && !/\bassert|\bexpect\(|\.assert[A-Z]|captureRoboImage/.test(t)) legg(f, 1, 'stopp', 'Testfil uten en eneste sjekk');
      for (const [re, hva] of TESTKODE) { const m = re.exec(t); if (m) legg(f, linje(m.index), 'stopp', hva); }
    } else {
      for (const [re, alvor, hva] of KODE) { const m = re.exec(t); if (m) legg(f, linje(m.index), alvor, hva); }
      const n = t.split('\n').length; if (n > 600) legg(f, n, 'raad', `${n} linjer. Del fila, ellers får ikke modellen plass til den`);
    }
  }
  for (const [f, h] of Object.entries(laast)) { const p = path.join(rot, f); if (!fs.existsSync(p) || hash(les(p)) !== h) legg(f, 1, 'stopp', 'Låst fil er endret eller borte'); }
  if (tester < forrigeTester) legg('testene', 0, 'stopp', `Det er færre tester enn før (${forrigeTester} → ${tester})`);
  return { funn, tester, stopp: funn.filter((x) => x.alvor === 'stopp') };
}
export const vis = (l) => l.map((x) => `- ${x.fil}:${x.linje} ${x.hva}`).join('\n');
