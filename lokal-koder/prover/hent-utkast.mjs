// Henter hjelpemodellen (DFlash-2) til Muse, så den gjetter flere ord om gangen. Størrelse og sha256 sjekkes mot Hugging Face. Kjøres på PC-en.
import fs from 'node:fs'; import path from 'node:path'; import { createHash } from 'node:crypto'; import { Readable } from 'node:stream'; import { pipeline } from 'node:stream/promises';
const NAVN = 'dflash-Muse-Glimmer-1.5-30B-Q4_K.gguf', MAPPE = process.env.LOKALKI_MODELL ?? 'N:/LokalKI/modell', mal = path.join(MAPPE, NAVN);
const sha = async (f) => { const h = createHash('sha256'); for await (const d of fs.createReadStream(f)) h.update(d); return h.digest('hex'); };
if (!fs.existsSync(MAPPE)) { console.log('::error::Fant ikke modellmappa'); process.exit(1); }
for (const repo of ['ISTA-DASLab/Muse-Glimmer-1.5-30B-GSQ-RCO-GGUF', 'meta-models/Muse-Glimmer-1.5-30B-GGUF']) {
  const l = await (await fetch(`https://huggingface.co/api/models/${repo}/tree/main`)).json().catch(() => []); if (!Array.isArray(l)) continue; const kand = l.filter((x) => /^dflash.*Q4_K\.gguf$/i.test(x.path)); console.log(repo, l.filter((x) => /dflash/i.test(x.path)).map((x) => `${x.path} ${x.size}`).join(' | ')); const f = kand[0]; if (!f?.lfs?.oid) continue;
  if (fs.existsSync(mal) && fs.statSync(mal).size === f.size && await sha(mal) === f.lfs.oid) { console.log('Finnes fra før'); process.exit(0); }
  const r = await fetch(`https://huggingface.co/${repo}/resolve/main/${f.path}`); if (!r.ok) continue; await pipeline(Readable.fromWeb(r.body), fs.createWriteStream(mal + '.del')); if (await sha(mal + '.del') !== f.lfs.oid) { fs.rmSync(mal + '.del'); console.log('::error::Feil sha256'); continue; } fs.renameSync(mal + '.del', mal); console.log('Hentet', NAVN, f.size); process.exit(0);
} process.exit(1);
