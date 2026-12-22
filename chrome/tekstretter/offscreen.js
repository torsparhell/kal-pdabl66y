// Kjører Chromes innebygde språkmodell (Gemini Nano) på vegne av bakgrunnsskriptet.
import { SYSTEM, SCHEMA, buildUserPrompt, parseJson } from './prompt.js';

const sessions = new Map(); // språk -> grunnsesjon

async function baseSession(lang) {
  if (sessions.has(lang)) return sessions.get(lang);
  if (!('LanguageModel' in self)) {
    throw new Error('Chromes innebygde KI finnes ikke i denne Chrome-versjonen (krever Chrome 138 eller nyere på Mac/Windows).');
  }
  const opts = {
    expectedInputs: [{ type: 'text', languages: [lang] }],
    expectedOutputs: [{ type: 'text', languages: [lang] }],
  };
  const avail = await LanguageModel.availability(opts);
  if (avail === 'unavailable') throw new Error('Chromes innebygde KI kan ikke kjøre på denne maskinen eller dette språket.');
  if (avail !== 'available') {
    throw new Error('Chrome-modellen er ikke lastet ned ennå. Åpne Tekstretter og trykk «Last ned Chrome-modellen».');
  }
  const s = await LanguageModel.create({ ...opts, initialPrompts: [{ role: 'system', content: SYSTEM }] });
  sessions.set(lang, s);
  return s;
}

chrome.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (!msg || msg.target !== 'offscreen' || msg.type !== 'nano') return false;
  (async () => {
    const p = msg.payload;
    const base = await baseSession(p.lang);
    const s = await base.clone(); // ny samtale for hver bit, så teksten ikke hoper seg opp
    try {
      const out = await s.prompt(buildUserPrompt(p), { responseConstraint: SCHEMA });
      return parseJson(out);
    } finally {
      s.destroy();
    }
  })()
    .then(sendResponse)
    .catch((e) => sendResponse({ error: e?.message || String(e) }));
  return true;
});

// ---------- Oppsummering av artikler for Reddit-modulen (Tor 19.12.2026) ----------
// Henter siden lenken peker på (utvidelsen har vertstillatelse), finner beskrivelse og brødtekst, og lager
// hovedpunkter med Chromes innebygde Summarizer (gratis, på maskinen). Uten den: bare beskrivelsen og første avsnitt.
let oppsummerer = null;
async function lagOppsummerer() {
  if (oppsummerer) return oppsummerer;
  if (!('Summarizer' in self)) return null;
  const opts = { type: 'key-points', format: 'plain-text', length: 'short', outputLanguage: 'en' };
  if ((await Summarizer.availability(opts)) !== 'available') return null;
  oppsummerer = await Summarizer.create(opts);
  return oppsummerer;
}
const meta = (dok, ...navn) => {
  for (const n of navn) {
    const m = dok.querySelector('meta[property="' + n + '"], meta[name="' + n + '"]');
    if (m && m.content) return m.content.trim();
  }
  return '';
};
chrome.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (!msg || msg.target !== 'offscreen' || msg.type !== 'sammendrag') return false;
  (async () => {
    const r = await fetch(msg.url, { credentials: 'omit', signal: AbortSignal.timeout(15000) });
    if (!r.ok) return { feil: 'HTTP ' + r.status };
    const dok = new DOMParser().parseFromString(await r.text(), 'text/html');
    const beskrivelse = meta(dok, 'og:description', 'twitter:description', 'description');
    dok.querySelectorAll('script, style, nav, header, footer, aside, form, noscript').forEach((e) => e.remove());
    const rot = dok.querySelector('article') || dok.querySelector('main') || dok.body;
    const avsnitt = [...(rot ? rot.querySelectorAll('p') : [])].map((p) => p.textContent.replace(/\s+/g, ' ').trim())
      .filter((t) => t.length > 60);
    const tekst = avsnitt.join('\n').slice(0, 8000);
    let punkter = [];
    if (tekst.length > 400) {
      try {
        const o = await lagOppsummerer();
        if (o) punkter = (await o.summarize(tekst)).split('\n').map((l) => l.replace(/^[\s*\-•]+/, '').trim()).filter(Boolean).slice(0, 5);
      } catch (e) { /* uten modell: beskrivelsen holder */ }
    }
    return { beskrivelse: beskrivelse.slice(0, 400), punkter, utdrag: punkter.length ? '' : (avsnitt[0] || '').slice(0, 400) };
  })()
    .then(sendResponse)
    .catch((e) => sendResponse({ feil: e?.message || String(e) }));
  return true;
});
