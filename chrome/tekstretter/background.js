// Tekstretter 1.0.7 (Tors egen kode), lagt inn i Tors verktøy 12.12.2026. Lastes av ../bakgrunn.js.
import { SYSTEM, SCHEMA, buildUserPrompt, parseJson, DEFAULTS, NANO_LANGS } from './prompt.js';

async function getSettings() {
  const s = await chrome.storage.local.get(Object.keys(DEFAULTS));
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

// ---------- Appen «Lokal KI» på denne PC-en (30.12.2026) ----------
// Den har en egen dør for denne utvidelsen. Uten modellnavn velger den en som alt står inne, ellers laster den en selv,
// og den kaster aldri ut en modell Tor bruker.
const LOKAL_KI = 'http://127.0.0.1:9932/api/utvidelse/';
let brukteLokalKI = ''; // døra vi sist brukte, så vi kan be den slippe modellen
const kallLokalKi = (rot, sti, kropp, signal) =>
  fetch(rot + sti, { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-LokalKI': '1' }, body: JSON.stringify(kropp || {}), signal });

// Andre PC-er når Lokal KI over Tailscale. PC-en med appen deler adressen sin gjennom Chrome-synken (ligger aldri i koden).
const FJERNADRESSE = /^https:\/\/[a-z0-9-]+\.[a-z0-9-]+\.ts\.net:\d{4,5}$/;
async function delAdressen() {
  try {
    const { adresse } = await (await kallLokalKi(LOKAL_KI, 'adresse')).json();
    if (FJERNADRESSE.test(adresse || '') && (await chrome.storage.sync.get('lokalKiAdresse')).lokalKiAdresse !== adresse) await chrome.storage.sync.set({ lokalKiAdresse: adresse });
  } catch {}
}
// Først Lokal KI på denne PC-en, ellers den på PC-en hjemme.
async function lokalKi(sti, kropp, signal) {
  try {
    const r = await kallLokalKi(LOKAL_KI, sti, kropp, signal);
    brukteLokalKI = LOKAL_KI;
    delAdressen();
    return r;
  } catch (e) {
    if (!(e instanceof TypeError)) throw e;
    const { lokalKiAdresse } = await chrome.storage.sync.get('lokalKiAdresse');
    if (!FJERNADRESSE.test(lokalKiAdresse || '')) throw e;
    brukteLokalKI = lokalKiAdresse + '/api/utvidelse/';
    return kallLokalKi(brukteLokalKI, sti, kropp, signal);
  }
}

// Ber Lokal KI slippe modellen den lastet for oss (grafikkminnet blir ledig igjen).
async function unloadLocal() {
  const rot = brukteLokalKI;
  if (!rot) return;
  brukteLokalKI = '';
  try { await kallLokalKi(rot, 'slipp'); } catch {}
}

async function correctLokalKI(msg) {
  const signal = AbortSignal.timeout(LOCAL_TIMEOUT_MS * 2); // modellen må kanskje lastes inn først
  try {
    const r = await lokalKi('retting', { system: SYSTEM, bruker: buildUserPrompt(msg, 600), skjema: SCHEMA }, signal);
    if (!r.ok) throw new LocalError('down', (await httpFeil('Lokal KI', r)).message);
    return parseJson((await r.json()).tekst || '');
  } catch (e) {
    if (signal.aborted) throw new LocalError('slow', 'Lokal KI brukte for lang tid. Skjermkortet er kanskje opptatt.');
    if (e instanceof TypeError) throw new LocalError('down', 'Fikk ikke kontakt med Lokal KI. Er PC-en hjemme på?');
    throw e;
  }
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
      return correctLokalKI(msg);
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
