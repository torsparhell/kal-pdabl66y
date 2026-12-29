// Ser hva Lokal KI kan styre ved tenking. Leser bare kildekode. Svaret krypteres.
import fs from 'node:fs'; import path from 'node:path';
import { lagre } from './krypt.mjs';
const rot = 'N:\\LokalKI', ut = [];
function gaa(d, dyp) {
  if (dyp > 3) return;
  for (const e of fs.readdirSync(d, { withFileTypes: true })) {
    if (/^(node_modules|\.git|modeller|models|data|R|logg|logs|llama|bin)/i.test(e.name)) continue;
    const p = path.join(d, e.name);
    if (e.isDirectory()) gaa(p, dyp + 1);
    else if (/\.(mjs|js|ts|py|cs)$/i.test(e.name) && fs.statSync(p).size < 600000) {
      const l = fs.readFileSync(p, 'utf8').split('\n');
      l.forEach((x, i) => { if (/enable_thinking|chat_template_kwargs|reasoning|tenk|maksTokens|max_tokens|temperature|temperatur|repeat_pen|n_predict/i.test(x)) ut.push(`${p.slice(rot.length)}:${i + 1}: ${x.trim().slice(0, 220)}`); });
    }
  }
}
try { gaa(rot, 0); } catch (e) { ut.push('feil ' + e.message); }
lagre('probe2', { linjer: ut.slice(0, 200) });
