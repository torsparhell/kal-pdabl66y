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
