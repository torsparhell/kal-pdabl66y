// Snakker med Lokal KI. Alt som er ulikt mellom modellene, står i profiler.json.
import fs from 'node:fs'; import http from 'node:http'; import path from 'node:path'; import { fileURLToPath } from 'node:url';
const HER = path.dirname(fileURLToPath(import.meta.url)); const P = JSON.parse(fs.readFileSync(path.join(HER, 'profiler.json'), 'utf8'));
const PORT = Number(process.env.LOKALKI_PORT || 9932);
export const profil = (id) => ({ ...P.standard, ...(P.modeller.find((m) => id.includes(m.treff)) ?? {}) });
export const bruk = { kall: 0, ut: 0, inn: 0, sek: 0, tomme: 0 };
function kall(sti, kropp, ms = 1800000) { return new Promise((ok) => { const r = http.request({ host: '127.0.0.1', port: PORT, path: sti, method: 'POST', headers: { 'X-LokalKI': '1', 'Content-Type': 'application/json' } }, (s) => { let t = ''; s.setEncoding('utf8'); s.on('data', (d) => (t += d)); s.on('end', () => { try { ok({ status: s.statusCode, ...JSON.parse(t) }); } catch { ok({ status: s.statusCode, tekst: '' }); } }); });
  r.setTimeout(ms, () => r.destroy(new Error('tid'))); r.on('error', (e) => ok({ status: 0, feil: { kode: e.message } })); r.write(JSON.stringify(kropp)); r.end(); }); }
export const lastUt = (id) => kall('/api/last-ut', { id }, 60000);
export async function spor(modell, system, bruker, { bilder = [], maksTokens } = {}) {
  const p = profil(modell); const innhold = bilder.length ? [{ type: 'text', text: bruker }, ...bilder.map((b) => ({ type: 'image_url', image_url: { url: `data:image/png;base64,${fs.readFileSync(b).toString('base64')}` } }))] : bruker;
  const kropp = { modell, strom: false, verktoy: false, nett: false, maksTokens: maksTokens ?? p.maksTokens, kontekst: p.kontekst, meldinger: [{ role: 'system', content: system }, { role: 'user', content: innhold }] };
  const t0 = Date.now(); let s;
  for (let i = 0; i < 4; i++) { s = await kall('/api/chat', kropp); const b = s.bytt ?? s.feil?.bytt; if (s.status === 409 && b) s = await kall('/api/chat', { ...kropp, bytt: b }); if (s.status === 200) break; await new Promise((r) => setTimeout(r, Number(process.env.LOKALKI_VENT ?? 15000))); }
  const sek = (Date.now() - t0) / 1000; bruk.kall++; bruk.sek += sek; bruk.ut += s.timings?.predicted_n ?? 0; bruk.inn += s.timings?.prompt_n ?? 0;
  const tekst = (s.tekst ?? '').replace(/\r\n/g, '\n').replace(/<think>[\s\S]*?<\/think>/g, ''); if (!tekst.trim()) bruk.tomme++;
  return { tekst, ok: s.status === 200 && !!tekst.trim(), grunn: s.grunn, feil: s.feil?.kode, sek };
}
export function plukkJson(t) { const k = [...t.matchAll(/```(?:json)?\s*\n([\s\S]*?)```/g)].map((m) => m[1]).reverse(); const a = t.search(/[[{]/), b = Math.max(t.lastIndexOf(']'), t.lastIndexOf('}')); if (a >= 0 && b > a) k.push(t.slice(a, b + 1)); for (const x of k) { try { return JSON.parse(x); } catch { try { return JSON.parse(x.replace(/,\s*([\]}])/g, '$1')); } catch {} } } return null; }
/** Ber om JSON og prøver på nytt når svaret ikke har riktig form. gyldig gir en feiltekst, eller null når alt er riktig. */
export async function sporJson(modell, system, bruker, gyldig, valg = {}) { let feil = ''; for (let i = 0; i < 3; i++) { const s = await spor(modell, system, bruker + (feil ? `\n\nForrige svar kunne ikke brukes: ${feil}. Svar bare med gyldig JSON.` : ''), valg); const j = s.ok ? plukkJson(s.tekst) : null; feil = !s.ok ? 'svaret var tomt eller ble kuttet, svar kortere' : j === null ? 'fant ikke gyldig JSON' : gyldig(j); if (!feil) return j; } return null; }
