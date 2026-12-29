// Prøvejobb: får byggemaskinen kontakt med Lokal KI? Bare lesing, ingen modell lastes.
import fs from 'node:fs'; import { lagre } from './krypt.mjs';
const ut = { node: process.version };
const les = f => { try { return fs.readFileSync(f, 'utf8'); } catch (e) { return 'FEIL ' + e.code; } };
ut.api = les('N:\\LokalKI\\API.md');
for (const sti of ['/api/tilstand', '/api/modeller']) {
  try { const r = await fetch('http://127.0.0.1:9932' + sti, { signal: AbortSignal.timeout(15000) }); ut[sti] = { status: r.status, tekst: (await r.text()).slice(0, 60000) }; }
  catch (e) { ut[sti] = { feil: String(e.cause?.code || e.message) }; }
}
lagre('prove', ut);
console.log('ferdig');
