// Bakgrunnsskriptet til Tors verktøy. Gjør det innholdsskriptene ikke får lov til selv.
// Meldinger har alltid feltet «tv» med navnet på jobben. Andre meldinger (Dark Readers egne) overses.

const MAKS_BYTES = 6 * 1024 * 1024;

async function hent(url) {
  const u = new URL(url);
  if (u.protocol !== 'https:' && u.protocol !== 'http:') throw new Error('bare http og https');
  const svar = await fetch(u.href, { credentials: 'omit', cache: 'force-cache' });
  if (!svar.ok) throw new Error('HTTP ' + svar.status);
  const buf = new Uint8Array(await svar.arrayBuffer());
  if (buf.length > MAKS_BYTES) throw new Error('for stor fil');
  let bin = '';
  for (let i = 0; i < buf.length; i += 0x8000) bin += String.fromCharCode.apply(null, buf.subarray(i, i + 0x8000));
  return { b64: btoa(bin), type: svar.headers.get('content-type') || '' };
}

chrome.runtime.onMessage.addListener((melding, avsender, svar) => {
  if (!melding || !melding.tv) return false;
  if (melding.tv === 'hent') {
    // Bare våre egne innholdsskript (i en fane) får be om henting.
    if (!avsender.tab || avsender.id !== chrome.runtime.id) { svar({ feil: 'ikke tillatt' }); return false; }
    hent(melding.url).then(svar, (e) => svar({ feil: String(e && e.message || e) }));
    return true;
  }
  return false;
});
