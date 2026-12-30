// Stopper farlig kode før den kjøres. node sjekk-mappe.mjs <mappe> [abo-ios|gjory]
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url'; import { sjekk, vis } from '../sjekk.mjs';
const HER = path.dirname(fileURLToPath(import.meta.url)), rot = path.resolve(process.argv[2]), app = process.argv[3] ?? 'abo-ios', ios = app.endsWith('-ios'), skall = path.join(HER, app, 'skall'), P = JSON.parse(fs.readFileSync(path.join(HER, ios ? 'prosjekt-ios.json' : 'prosjekt-android.json'), 'utf8')), laast = new Set(P.laast);
const stopp = (t) => { console.log('error: ' + t); process.exit(1); }, les = (f) => fs.readFileSync(f), gaa = (rot, d) => fs.readdirSync(path.join(rot, d), { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? gaa(rot, `${d}/${e.name}`) : [`${d}/${e.name}`]));
if (!ios) for (const f of gaa(skall, '.').map((x) => x.slice(2)).filter((x) => !x.startsWith('app/src/'))) if (!fs.existsSync(path.join(rot, f)) || !les(path.join(rot, f)).equals(les(path.join(skall, f)))) stopp(`${f} er låst og er endret`); // byggefilene
for (const f of P.laast) if (fs.existsSync(path.join(rot, f)) && !les(path.join(rot, f)).equals(les(path.join(skall, f)))) stopp(`${f} er låst og er endret`);
const alle = [...P.mapper, ...(ios ? ['AboUITester'] : [])].filter((m) => fs.existsSync(path.join(rot, m))).flatMap((m) => gaa(rot, m));
if (!ios) for (const f of alle) if (!P.skrivbart.some((r) => new RegExp(r).test(f)) && !(fs.existsSync(path.join(skall, f)) && les(path.join(rot, f)).equals(les(path.join(skall, f))))) stopp(`${f} kan ikke lages eller endres`);
const { funn } = sjekk({ rot, filer: alle.filter((f) => new RegExp(P.endelser).test(f) && !laast.has(f)), erTest: (f) => new RegExp(P.testfil).test(f) || f.startsWith('AboUITester/'), farlig: P.farlig, importer: P.importer }), farlig = funn.filter((x) => x.farlig);
if (farlig.length) stopp(`Koden ble ikke kjørt, for den bruker noe som ikke er lov:\n${vis(farlig)}`);
