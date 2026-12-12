// Felles instruksjoner til alle KI-motorene (lokal, Chrome innebygd, Claude). // balanse-ok (JSON-eksempel i teksten)

export const SYSTEM = `You fix speech-recognition mistakes in YouTube auto-generated captions.

You get information about the video (title, channel, description) and a numbered list of caption lines.
Fix ONLY words that were clearly misheard by the speech recognizer, using the video information and the surrounding lines as context. Typical examples: names of people, books, series, characters, places, companies and products, technical terms, and words that make no sense where they stand.

Rules:
- Keep every line as close to the original as possible. Do not rephrase, shorten, summarize, translate or "improve" anything.
- Do not fix grammar, filler words, false starts or punctuation. Do not change capitalization except when correcting a name.
- A fix must replace misheard words with words that SOUND SIMILAR (e.g. "shock all myself" -> "shackle myself", "miss peregrine" -> "Mistborn"). Never just delete words, never add new words, never replace numbers with names.
- Only fix something when you are confident. If in doubt, leave the line alone. Most lines need no fix at all.
- Be consistent: if a term was identified earlier (see "Known terms"), use that spelling.
- Each line stands for itself: return the full corrected text of a line, never merge or split lines.

Answer with JSON only:
{"fixes":[{"i":<line number>,"text":"<the full corrected line>"}],"terms":["<names and special terms in this part, correctly spelled>"]}
Only include lines you changed. If nothing needs fixing, return {"fixes":[],"terms":[...]}.

Example. Video title: "Brandon Sanderson on writing his first published novel".
Lines:
14| so when i finally wrote miss peregrine
15| everything about the allomancy clicked
Answer: {"fixes":[{"i":14,"text":"so when i finally wrote Mistborn"}],"terms":["Mistborn","allomancy","Brandon Sanderson"]}`;

export const SCHEMA = {
  type: 'object',
  properties: {
    fixes: {
      type: 'array',
      items: {
        type: 'object',
        properties: { i: { type: 'integer' }, text: { type: 'string' } },
        required: ['i', 'text'],
        additionalProperties: false,
      },
    },
    terms: { type: 'array', items: { type: 'string' } },
  },
  required: ['fixes', 'terms'],
  additionalProperties: false,
};

export function buildUserPrompt({ meta = {}, lines = [], terms = [], lang = '' }, descLimit = 1500) {
  const desc = (meta.description || '').replace(/\s+\n/g, '\n').slice(0, descLimit);
  const parts = [
    `Video title: ${meta.title || '(unknown)'}`,
    `Channel: ${meta.author || '(unknown)'}`,
  ];
  if (meta.keywords && meta.keywords.length) parts.push(`Tags: ${meta.keywords.slice(0, 25).join(', ')}`);
  if (desc) parts.push(`Description (excerpt):\n${desc}`);
  if (terms.length) parts.push(`Known terms: ${terms.slice(0, 60).join(', ')}`);
  parts.push(`Caption lines (language: ${lang || 'unknown'}):`);
  parts.push(lines.map((l) => `${l.i}| ${l.text}`).join('\n'));
  return parts.join('\n\n');
}

// Tåler at modellen pakker svaret i ```json, legger til <think>-blokker o.l.
export function parseJson(text) {
  let t = String(text || '');
  t = t.replace(/<think>[\s\S]*?<\/think>/gi, '');
  t = t.replace(/```(?:json)?/gi, '');
  const obj = typeof text === 'object' && text ? text : firstJsonObject(t);
  const fixes = Array.isArray(obj.fixes)
    ? obj.fixes
        .filter((f) => f && Number.isFinite(Number(f.i)) && typeof f.text === 'string')
        .map((f) => ({ i: Number(f.i), text: f.text }))
    : [];
  const terms = Array.isArray(obj.terms) ? obj.terms.filter((x) => typeof x === 'string').slice(0, 40) : [];
  return { fixes, terms };
}

// Finner det første hele JSON-objektet i teksten (tåler tekst før og etter).
function firstJsonObject(t) {
  let start = t.indexOf('{');
  while (start >= 0) {
    let depth = 0;
    let inStr = false;
    let esc = false;
    for (let i = start; i < t.length; i++) {
      const c = t[i];
      if (inStr) {
        if (esc) esc = false;
        else if (c === '\\') esc = true;
        else if (c === '"') inStr = false;
      } else if (c === '"') inStr = true;
      else if (c === '{') depth++;
      else if (c === '}' && --depth === 0) {
        try {
          return JSON.parse(t.slice(start, i + 1));
        } catch {
          break;
        }
      }
    }
    start = t.indexOf('{', start + 1);
  }
  throw new Error('KI-en svarte ikke med gyldig JSON: ' + t.slice(0, 200));
}

// Språkene Chromes innebygde modell støtter.
export const NANO_LANGS = ['en', 'es', 'ja', 'de', 'fr'];

export const DEFAULTS = {
  enabled: true,
  engine: 'local', // 'local' | 'nano' | 'claude'
  localUrl: 'http://localhost:11434',
  localModel: '',
  claudeKey: '',
  claudeModel: 'claude-sonnet-5-5',
  markFixes: true,
  showOriginal: false,
  autoFallback: true,
};
