// Tekstretter 1.0.7 (Tors egen kode), lagt inn i Tors verktøy 12.12.2026. Lastes av ../bakgrunn.js.
import { SYSTEM, SCHEMA, buildUserPrompt, parseJson, DEFAULTS, NANO_LANGS } from './prompt.js';

// Ollama var standard før Lokal KI (27.12.2026): den gamle standardadressen og Ollama-modellnavnet byttes ut.
const GAMMEL_URL = 'http://localhost:11434';

async function getSettings() {
  const s = await chrome.storage.local.get(Object.keys(DEFAULTS));
  if (s.localUrl === GAMMEL_URL) {
    Object.assign(s, { localUrl: DEFAULTS.localUrl, localModel: '' });
    await chrome.storage.local.set({ localUrl: s.localUrl, localModel: '' });
  }
  return { ...DEFAULTS, ...s };
}

// Feilene går også til app_feil (Tors verktøy, bakgrunn.js), så Claude finner dem uten at Tor må kopiere loggen
// (kodegjennomgang 21.12.2026). Den lokale loggen under Feillogg i Tekstretter står som før.
async function logError(where, message, extra = {}) {
  try { globalThis.TV_LOGG_FEIL && globalThis.TV_LOGG_FEIL({ sted: 'tekstretter.' + where, melding: String(message), stack: extra.raa || '' }); } catch {}
  delete extra.raa;
  try {
    const { errorLog = [] } = await chrome.storage.local.get('errorLog');
    errorLog.unshift({ time: new Date().toISOString(), where, message: String(message), ...extra });
    await chrome.storage.local.set({ errorLog: errorLog.slice(0, 50) });
  } catch {}
}

// Hvor lenge den lokale KI-en får jobbe med én bit før vi regner den som for treg.
const LOCAL_TIMEOUT_MS = 90000;
const CLAUDE_TIMEOUT_MS = 120000;
const warmed = new Set(); // modeller som allerede er lastet inn

class LocalError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code; // 'slow' | 'down'
  }
}

// Svar med feilkode: Tor får bare tjenesten og koden (og feiltypen fra Claude), hele svarteksten går til app_feil.
async function httpFeil(tjeneste, r) {
  const t = await r.text().catch(() => '');
  let type = '';
  try { type = JSON.parse(t)?.error?.type || ''; } catch {}
  logError(tjeneste, `${tjeneste} svarte med feil ${r.status}`, { raa: t.slice(0, 2000) });
  return new Error(`${tjeneste} svarte med feil ${r.status}${type ? ' (' + type + ')' : ''}`);
}

const baseUrl = (u) => String(u || '').trim().replace(/\/+$/, '').replace(/\/v1$/, '');

// ---------- Lokal KI-tjenesten på denne PC-en (localhost:9932) ----------
// Tjenesten har en egen dør for denne utvidelsen (/api/utvidelse/). Den laster modellen ved behov, bruker 8192 i
// tekstminne, har «tenking» av og tvinger svaret inn i SCHEMA.

const erLokalKI = (base) => /^https?:\/\/(localhost|127\.0\.0\.1):9932$/.test(base);

async function lokalKI(base, sti, kropp, signal) {
  let r;
  try {
    r = await fetch(base + '/api/utvidelse/' + sti, {
      method: 'POST', // alltid POST: da sender Chrome Origin, som er slik tjenesten kjenner igjen utvidelsen
      headers: { 'Content-Type': 'application/json', 'X-LokalKI': '1' },
      body: JSON.stringify(kropp || {}),
      signal,
    });
  } catch (e) {
    if (signal?.aborted) throw e;
    throw new LocalError('down', 'Fikk ikke kontakt med Lokal KI. Er den startet?');
  }
  const j = await r.json().catch(() => ({}));
  if (r.ok) return j;
  const kode = j.feil?.kode || r.status;
  logError('Lokal KI', `Lokal KI svarte med feil ${r.status} (${kode})`, { raa: String(j.feil?.tekst || '') });
  // Opptatt eller fullt skjermkort: som «for treg», så Claude kan ta over. Vi laster aldri ut det Tor bruker.
  if (['KREVER_BYTTE', 'FAAR_IKKE_PLASS', 'OPPTATT'].includes(kode)) throw new LocalError('slow', j.feil.tekst);
  // 403/404 på adressen: tjenesten har ikke fått døra for utvidelsen, eller kjenner den ikke igjen.
  if (r.status === 403 || kode === 'UKJENT') throw new LocalError('down', `Lokal KI slipper ikke inn utvidelsen (${kode}).`);
  throw new Error(j.feil?.tekst || `Lokal KI svarte med feil ${r.status}.`);
}

async function correctLokalKI(base, msg, s) {
  const j = await lokalKI(base, 'retting', {
    modell: s.localModel || undefined,
    system: SYSTEM,
    bruker: buildUserPrompt(msg, 600),
    skjema: SCHEMA,
  }, msg.__signal);
  warmed.add(base);
  return parseJson(j.tekst || '');
}

// ---------- Andre lokale tjenere (Ollama / LM Studio, begge snakker «OpenAI-språket») ----------

async function listLocalModels(url) {
  const base = baseUrl(url);
  if (erLokalKI(base)) return (await lokalKI(base, 'modeller')).modeller.map((m) => m.id);
  let r;
  try {
    r = await fetch(base + '/v1/models');
  } catch {
    throw new Error(`Fikk ikke kontakt med ${base}. Er Ollama/LM Studio startet, og er adressen riktig?`);
  }
  if (r.status === 403) throw new Error('Ollama avviste forespørselen (403). Sett OLLAMA_ORIGINS=chrome-extension://* og start Ollama på nytt.');
  if (!r.ok) throw new Error(`Den lokale KI-en svarte med feil ${r.status}.`);
  const j = await r.json();
  return (j.data || []).map((m) => m.id).filter((id) => !/embed/i.test(id));
}

let lastLocal = null; // {base, model} – brukes for å tømme minnet etterpå

// Ber Ollama slippe modellen fra minnet (grafikkminnet blir ledig igjen).
async function unloadLocal() {
  if (!lastLocal) return;
  warmed.clear();
  const { base, model } = lastLocal;
  if (erLokalKI(base)) return lokalKI(base, 'slipp', {}).catch(() => {});
  try {
    await fetch(base + '/api/generate', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ model, keep_alive: 0 }),
    });
  } catch {}
}

// Ollamas eget grensesnitt: lar oss slå av «tenking» og gi modellen nok minne til teksten.
// Laster modellen inn før første bit – det kan ta tid og teller ikke mot tidsgrensen.
async function warmUp(base, model) {
  const key = base + '|' + model;
  if (warmed.has(key)) return;
  try {
    const r = await fetch(base + '/api/generate', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ model, keep_alive: '2m' }),
      signal: AbortSignal.timeout(180000),
    });
    if (r.status === 404) return; // ikke Ollama
    if (r.ok) warmed.add(key);
  } catch {}
}

async function correctOllamaNative(base, model, msg) {
  const body = {
    model,
    stream: false,
    think: false,
    format: SCHEMA,
    keep_alive: '2m', // slippes uansett etter 2 min hvis noe stopper underveis
    options: { temperature: 0, num_ctx: 8192 },
    messages: [
      { role: 'system', content: SYSTEM },
      { role: 'user', content: buildUserPrompt(msg, 600) },
    ],
  };
  lastLocal = { base, model };
  const send = () =>
    fetch(base + '/api/chat', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      signal: msg.__signal,
    });
  let r = await send();
  if (r.status === 404) return null; // ikke Ollama (f.eks. LM Studio) – bruk standardveien
  if (r.status === 400) {
    const t = await r.text();
    if (/think/i.test(t)) {
      delete body.think; // modellen kan ikke tenke i det hele tatt – prøv uten
      r = await send();
    } else {
      logError('Lokal KI', 'Lokal KI svarte med feil 400', { raa: t.slice(0, 2000) });
      throw new Error('Lokal KI svarte med feil 400');
    }
  }
  if (r.status === 403) throw new Error('Ollama avviste forespørselen (403). Sett OLLAMA_ORIGINS=chrome-extension://* og start Ollama på nytt.');
  if (!r.ok) throw await httpFeil('Lokal KI', r);
  const j = await r.json();
  return parseJson(j.message?.content || '');
}

async function pickModel(base, s) {
  if (s.localModel) return s.localModel;
  try {
    const t = await fetch(base + '/api/tags');
    if (t.ok) {
      const list = ((await t.json()).models || []).filter((m) => !/embed/i.test(m.name)).sort((a, b) => a.size - b.size);
      if (list[0]) return list[0].name;
    }
  } catch {}
  return '';
}

async function correctLocal(msg, s) {
  const base0 = baseUrl(s.localUrl);
  const lk = erLokalKI(base0); // velger og laster modellen selv
  if (lk) lastLocal = { base: base0, model: s.localModel };
  const model0 = lk ? '' : await pickModel(base0, s);
  if (model0) {
    s = { ...s, localModel: model0 };
    await warmUp(base0, model0);
  }
  const ctrl = new AbortController();
  // Lokal KI laster modellen i samme kall, så den første biten får lengre tid.
  const tidMs = lk && !warmed.has(base0) ? 2 * LOCAL_TIMEOUT_MS : LOCAL_TIMEOUT_MS;
  const timer = setTimeout(() => ctrl.abort(), tidMs);
  try {
    return await correctLocalInner({ ...msg, __signal: ctrl.signal }, s);
  } catch (e) {
    if (ctrl.signal.aborted) {
      throw new LocalError('slow', `Den lokale KI-en brukte over ${tidMs / 1000} sekunder. Skjermkortet er kanskje opptatt (f.eks. av et spill).`);
    }
    if (e instanceof LocalError) throw e;
    if (/Fikk ikke kontakt/.test(e?.message || '')) throw new LocalError('down', e.message);
    throw e;
  } finally {
    clearTimeout(timer);
  }
}

async function correctLocalInner(msg, s) {
  const base = baseUrl(s.localUrl);
  if (erLokalKI(base)) return correctLokalKI(base, msg, s);
  // Modellen er alt valgt av pickModel i correctLocal (den minste, skåner skjermkortet). Finnes ingen der,
  // spør vi OpenAI-veien (LM Studio).
  let model = s.localModel;
  if (!model) {
    const models = await listLocalModels(base);
    model = models[0];
    if (!model) throw new Error('Ingen modell er lastet ned i den lokale KI-en ennå.');
  }
  try {
    const native = await correctOllamaNative(base, model, msg);
    if (native) return native;
  } catch (e) {
    if (e instanceof TypeError) throw new Error(`Fikk ikke kontakt med den lokale KI-en på ${base}. Er Ollama/LM Studio startet?`);
    throw e;
  }
  const body = {
    model,
    temperature: 0,
    stream: false,
    max_tokens: 3000,
    messages: [
      { role: 'system', content: SYSTEM },
      { role: 'user', content: buildUserPrompt(msg) },
    ],
    response_format: { type: 'json_schema', json_schema: { name: 'caption_fixes', strict: true, schema: SCHEMA } },
  };
  // Slå av «tenking» – den gjør rettingen tregere uten å hjelpe på denne oppgaven.
  body.reasoning_effort = 'none';
  const send = () =>
    fetch(base + '/v1/chat/completions', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      signal: msg.__signal,
    });
  let r;
  try {
    r = await send();
    if (r.status === 400) {
      // Noen servere kjenner ikke reasoning_effort – prøv uten.
      delete body.reasoning_effort;
      r = await send();
    }
  } catch {
    throw new Error(`Fikk ikke kontakt med den lokale KI-en på ${base}. Er Ollama/LM Studio startet?`);
  }
  if (r.status === 403) throw new Error('Ollama avviste forespørselen (403). Sett OLLAMA_ORIGINS=chrome-extension://* og start Ollama på nytt.');
  if (!r.ok) throw await httpFeil('Lokal KI', r);
  const j = await r.json();
  return parseJson(j.choices?.[0]?.message?.content || '');
}

// ---------- Claude ----------

async function correctClaude(msg, s) {
  if (!s.claudeKey) throw new Error('Mangler Claude API-nøkkel. Legg den inn i innstillingene.');
  const modell = s.claudeModel || DEFAULTS.claudeModel;
  const tvungen = /haiku/.test(modell);
  let r;
  try {
    r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-api-key': s.claudeKey,
        'anthropic-version': '2023-06-01',
        'anthropic-dangerous-direct-browser-access': 'true',
      },
      body: JSON.stringify({
        model: modell,
        max_tokens: 8000,
        // Sonnet 5.5 avviser tvunget verktøyvalg med 400 (som i loft-coach og mote): da virket ikke Claude her i det hele
        // tatt. Den får velge selv og beskjed i systemteksten; svarer den med JSON i teksten, leses det under (ko-chrome-10).
        system: tvungen ? SYSTEM : SYSTEM + '\n\nReport the result by calling the tool report_fixes.',
        tools: [{ name: 'report_fixes', description: 'Report the corrected caption lines.', input_schema: SCHEMA }],
        tool_choice: tvungen ? { type: 'tool', name: 'report_fixes' } : { type: 'auto' },
        messages: [{ role: 'user', content: buildUserPrompt(msg) }],
      }),
      signal: AbortSignal.timeout(CLAUDE_TIMEOUT_MS), // henger nettet, står ikke pillen på «Retter» for alltid
    });
  } catch (e) {
    if (e?.name === 'TimeoutError') throw new Error(`Claude svarte ikke på ${CLAUDE_TIMEOUT_MS / 1000} sekunder`);
    throw new Error('Fikk ikke kontakt med Claude (nettverksfeil)');
  }
  if (r.status === 401) throw new Error('Claude avviste API-nøkkelen (401). Sjekk nøkkelen i innstillingene.');
  if (!r.ok) throw await httpFeil('Claude', r);
  const j = await r.json();
  const tool = (j.content || []).find((c) => c.type === 'tool_use');
  if (tool && tool.input) return parseJson(tool.input);
  const text = (j.content || []).filter((c) => c.type === 'text').map((c) => c.text).join('');
  return parseJson(text);
}

// ---------- Chromes innebygde KI (Gemini Nano) – kjøres i et skjult «offscreen»-dokument ----------

async function ensureOffscreen() {
  if (await chrome.offscreen.hasDocument()) return;
  try {
    await chrome.offscreen.createDocument({
      url: 'tekstretter/offscreen.html',
      reasons: ['WORKERS'],
      justification: 'Kjører Chromes innebygde språkmodell lokalt for å rette teksting.',
    });
  } catch (e) {
    if (!/single offscreen/i.test(String(e))) throw e;
  }
}

globalThis.TV_OFFSCREEN = ensureOffscreen; // brukes også av Reddit-oppsummeringen (moduler/reddit-sett.js)

async function correctNano(msg) {
  const lang = (msg.lang || 'en').slice(0, 2);
  if (!NANO_LANGS.includes(lang)) {
    throw new Error(`Chromes innebygde KI støtter ikke språket «${msg.lang}». Bruk lokal KI eller Claude.`);
  }
  await ensureOffscreen();
  const res = await chrome.runtime.sendMessage({ target: 'offscreen', type: 'nano', payload: { ...msg, lang } });
  if (!res) throw new Error('Fikk ikke svar fra Chromes innebygde KI.');
  if (res.error) throw new Error(res.error);
  return res;
}

// ---------- Meldinger ----------

chrome.runtime.onMessage.addListener((msg, sender, sendResponse) => {
  if (!msg || msg.target === 'offscreen') return false;

  if (msg.type === 'correct') {
    (async () => {
      const s = await getSettings();
      const engine = msg.engine || s.engine;
      if (engine === 'claude') return correctClaude(msg, s);
      if (engine === 'nano') return correctNano(msg);
      return correctLocal(msg, s);
    })()
      .then(sendResponse)
      .catch(async (e) => {
        const message = e?.message || String(e);
        await logError('retting (' + (msg.engine || 'standard') + ')', message, { videoId: msg.meta?.videoId });
        sendResponse({ error: message, code: e?.code || null });
      });
    return true;
  }

  // Innholdsskriptet på YouTube får bare vite OM det finnes en nøkkel, aldri selve nøkkelen.
  if (msg.type === 'harClaudeNokkel') {
    getSettings().then((s) => sendResponse({ har: !!s.claudeKey }), () => sendResponse({ har: false }));
    return true;
  }

  if (msg.type === 'unloadLocal') {
    unloadLocal().then(() => sendResponse({ ok: true }));
    return true;
  }

  if (msg.type === 'listLocalModels') {
    listLocalModels(msg.url)
      .then((models) => sendResponse({ models }))
      .catch((e) => sendResponse({ error: e?.message || String(e) }));
    return true;
  }

  if (msg.type === 'logError') {
    logError(msg.where || 'side', msg.message, { videoId: msg.videoId }).then(() => sendResponse({ ok: true }));
    return true;
  }

  return false;
});

chrome.runtime.onInstalled.addListener(async () => {
  const s = await chrome.storage.local.get(Object.keys(DEFAULTS));
  const missing = {};
  for (const [k, v] of Object.entries(DEFAULTS)) if (!(k in s)) missing[k] = v;
  if (Object.keys(missing).length) await chrome.storage.local.set(missing);
});
