// E-postprøven: 12 oppdiktede e-poster, 20 spørsmål, skriptet retter. node lokal-koder/prover/epost.mjs <modell> [--ut fil] [--runder 2] [--maks minutter]
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url'; import { spor, bruk, lastUt, settFrist } from '../modell.mjs';
const { inn, sak } = JSON.parse(fs.readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), 'epost.json'), 'utf8'));
const re = (p) => new RegExp(p.replace('(?s)', '').replace(/\\w/g, '[\\p{L}\\p{N}_]'), p.startsWith('(?s)') ? 'ius' : 'iu');
export function rett(s, svar) { const t = (svar ?? '').replace(/[*_`]/g, '').trim(); return !!t && s.ma.every((p) => re(p).test(t)) && !s.ikke.some((p) => re(p).test(t)); }
export { sak };
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [modell, ...r] = process.argv.slice(2), v = (n) => (r.includes('--' + n) ? r[r.indexOf('--' + n) + 1] : null), ut = [], slutt = Date.now() + Number(v('maks') ?? 20) * 60000, runder = Number(v('runder') ?? 2); settFrist(slutt);
  const legg = (o) => { ut.push(o); console.log('EPOST ' + JSON.stringify(o)); if (v('ut')) { fs.mkdirSync(path.dirname(v('ut')), { recursive: true }); fs.writeFileSync(v('ut'), JSON.stringify(ut, null, 1)); } };
  await spor(modell, 'Svar kort.', 'Si hei.', { maksTokens: 2000 }); const start = Date.now(); // innlastingen skal ikke telle i tida
  for (let i = 1; i <= runder; i++) for (const s of sak) { if (Date.now() > slutt - 2000) { legg({ runde: i, sak: s.id, hoppet: true }); continue; } const a = await spor(modell, inn, s.spm, { maksTokens: 6000 }); legg({ runde: i, sak: s.id, ok: rett(s, a.tekst), sek: Math.round(a.sek * 10) / 10, ut: a.ut, grunn: a.grunn, feil: a.feil, svar: a.tekst.trim().slice(0, 1500) }); }
  const sum = {}; for (let i = 1; i <= runder; i++) sum[`runde${i}`] = `${ut.filter((x) => x.runde === i && x.ok).length}/${sak.length}`;
  legg({ sum, modell, sek: Math.round((Date.now() - start) / 1000), bom: ut.filter((x) => x.sak && !x.ok).map((x) => `${x.sak}-${x.runde}`), hoppet: ut.filter((x) => x.hoppet).length, bruk }); await lastUt(modell);
}
