const DEFAULTS = {
  enabled: true,
  engine: 'local',
  localUrl: 'http://localhost:11434',
  localModel: '',
  claudeKey: '',
  claudeModel: 'claude-sonnet-5-5',
  markFixes: true,
  showOriginal: false,
  autoFallback: true,
};
const $ = (id) => document.getElementById(id);
let settings = { ...DEFAULTS };
let tabId = null;

const save = (patch) => {
  Object.assign(settings, patch);
  return chrome.storage.local.set(patch);
};

function fmtTime(ms) {
  const s = Math.floor(ms / 1000);
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = String(s % 60).padStart(2, '0');
  return h ? `${h}:${String(m).padStart(2, '0')}:${sec}` : `${m}:${sec}`;
}

// ---------- Innstillinger ----------
async function loadSettings() {
  const s = await chrome.storage.local.get(Object.keys(DEFAULTS));
  settings = { ...DEFAULTS, ...s };
  $('enabled').checked = settings.enabled;
  $('showOriginal').checked = settings.showOriginal;
  $('markFixes').checked = settings.markFixes;
  $('autoFallback').checked = settings.autoFallback;
  updateFallbackHint();
  $('localUrl').value = settings.localUrl;
  $('claudeKey').value = settings.claudeKey;
  $('claudeModel').value = settings.claudeModel;
  if (settings.localModel) {
    const o = new Option(settings.localModel, settings.localModel, true, true);
    $('localModel').add(o);
  }
  showEngine(settings.engine);
}

function showEngine(engine) {
  document.querySelectorAll('#engineSeg button').forEach((b) => b.classList.toggle('on', b.dataset.engine === engine));
  document.querySelectorAll('.panel').forEach((p) => p.classList.toggle('on', p.dataset.panel === engine));
  if (engine === 'nano') checkNano();
}

$('enabled').addEventListener('change', (e) => save({ enabled: e.target.checked }));
$('showOriginal').addEventListener('change', (e) => save({ showOriginal: e.target.checked }));
$('markFixes').addEventListener('change', (e) => save({ markFixes: e.target.checked }));
$('autoFallback').addEventListener('change', (e) => save({ autoFallback: e.target.checked }).then(updateFallbackHint));
function updateFallbackHint() {
  $('fallbackHint').textContent =
    settings.autoFallback && !settings.claudeKey ? 'Krever Claude API-nøkkel – legg den inn under «Claude».' : '';
}
$('claudeKey').addEventListener('input', (e) => save({ claudeKey: e.target.value.trim() }).then(updateFallbackHint));
$('claudeModel').addEventListener('change', (e) => save({ claudeModel: e.target.value }));
$('localModel').addEventListener('change', (e) => save({ localModel: e.target.value }));
$('localUrl').addEventListener('input', (e) => save({ localUrl: e.target.value.trim() }));
document.querySelectorAll('#engineSeg button').forEach((b) =>
  b.addEventListener('click', () => {
    save({ engine: b.dataset.engine });
    showEngine(b.dataset.engine);
  })
);

// ---------- Lokal KI ----------
function normUrl(u) {
  u = String(u || '').trim();
  if (!u) u = DEFAULTS.localUrl;
  if (!/^https?:\/\//i.test(u)) u = 'http://' + u;
  return u.replace(/\/+$/, '').replace(/\/v1$/, '');
}

async function connectLocal() {
  const url = normUrl($('localUrl').value);
  $('localUrl').value = url;
  await save({ localUrl: url });
  const state = $('localState');
  state.className = 'small';
  state.textContent = 'Kobler til';
  // Tors verktøy har alt tilgang til alle adresser – ingen ekstra spørsmål om tillatelse.
  const res = await chrome.runtime.sendMessage({ type: 'listLocalModels', url });
  if (res?.error) {
    state.className = 'small feil';
    state.textContent = res.error;
    return;
  }
  const sel = $('localModel');
  sel.length = 1;
  for (const id of res.models) sel.add(new Option(id, id, false, id === settings.localModel));

  state.className = 'small ok';
  state.textContent = res.models.length ? `Tilkoblet – ${res.models.length} modell${res.models.length === 1 ? '' : 'er'}` : 'Tilkoblet, men ingen modeller er lastet ned';
}
$('connect').addEventListener('click', connectLocal);

// ---------- Chromes innebygde KI ----------
async function checkNano() {
  const st = $('nanoState');
  const btn = $('nanoDownload');
  if (!('LanguageModel' in self)) {
    st.textContent = 'Finnes ikke i denne Chrome-versjonen.';
    btn.disabled = true;
    return;
  }
  const a = await LanguageModel.availability({
    expectedInputs: [{ type: 'text', languages: ['en'] }],
    expectedOutputs: [{ type: 'text', languages: ['en'] }],
  });
  btn.disabled = a === 'available' || a === 'unavailable';
  st.className = 'small' + (a === 'available' ? ' ok' : a === 'unavailable' ? ' feil' : '');
  st.textContent = { available: 'Klar', downloadable: 'Ikke lastet ned', downloading: 'Laster ned', unavailable: 'Kan ikke kjøre på denne maskinen' }[a] || a;
}
$('nanoDownload').addEventListener('click', async () => {
  const st = $('nanoState');
  try {
    const s = await LanguageModel.create({
      expectedInputs: [{ type: 'text', languages: ['en'] }],
      expectedOutputs: [{ type: 'text', languages: ['en'] }],
      monitor(m) {
        m.addEventListener('downloadprogress', (e) => {
          st.textContent = `Laster ned ${Math.round(e.loaded * 100)} %`;
        });
      },
    });
    s.destroy();
    checkNano();
  } catch (e) {
    st.className = 'small feil';
    st.textContent = e.message || String(e);
  }
});

// ---------- Gjeldende video ----------
async function refreshVideo() {
  if (tabId == null) return;
  let r;
  try {
    r = await chrome.tabs.sendMessage(tabId, { type: 'getStatus' }, { frameId: 0 });
  } catch {
    r = null;
  }
  const title = $('vTitle');
  const status = $('vStatus');
  if (!r || !r.videoId) {
    title.textContent = 'Åpne en YouTube-video';
    status.textContent = r ? '' : 'Last inn YouTube-siden på nytt hvis du nettopp installerte utvidelsen.';
    $('vButtons').hidden = true;
    $('vBar').hidden = true;
    $('vChanges').textContent = '';
    return;
  }
  title.textContent = r.title || 'YouTube-video';
  const st = r.status || {};
  status.className = 'status' + (st.state === 'error' ? ' feil' : '');
  status.textContent = r.hint && !r.hasCues ? r.hint : st.message || '';
  $('vBar').hidden = st.state !== 'working';
  $('vBarFill').style.width = (st.progress || 0) + '%';
  $('vButtons').hidden = !r.hasCues;
  $('rerunClaude').hidden = r.engine === 'claude';

  const ul = $('vChanges');
  ul.textContent = '';
  for (const c of r.changes || []) {
    const li = document.createElement('li');
    const t = document.createElement('span');
    t.className = 't';
    t.textContent = fmtTime(c.time);
    const body = document.createElement('span');
    if (c.from) {
      const s = document.createElement('s');
      s.textContent = c.from;
      body.append(s, ' → ');
    }
    const b = document.createElement('b');
    b.textContent = c.to || '(fjernet)';
    body.append(b);
    li.append(t, body);
    li.title = 'Hopp hit i videoen';
    li.addEventListener('click', () => chrome.tabs.sendMessage(tabId, { type: 'seek', ms: c.time }, { frameId: 0 }));
    ul.append(li);
  }
}

$('rerun').addEventListener('click', () => chrome.tabs.sendMessage(tabId, { type: 'rerun', clearCache: true }, { frameId: 0 }));
$('rerunClaude').addEventListener('click', () => {
  if (!settings.claudeKey) {
    save({ engine: 'claude' });
    showEngine('claude');
    $('claudeKey').focus();
    return;
  }
  chrome.tabs.sendMessage(tabId, { type: 'rerun', engine: 'claude' }, { frameId: 0 });
});

// ---------- Feillogg ----------
async function loadLog() {
  const { errorLog = [] } = await chrome.storage.local.get('errorLog');
  $('logCount').textContent = errorLog.length ? `(${errorLog.length})` : '';
  const ul = $('logList');
  ul.textContent = '';
  for (const e of errorLog.slice(0, 20)) {
    const li = document.createElement('li');
    const tid = document.createElement('div');
    tid.className = 'tid';
    tid.textContent = new Date(e.time).toLocaleString('nb-NO') + ' · ' + e.where + (e.videoId ? ' · ' + e.videoId : '');
    const msg = document.createElement('div');
    msg.textContent = e.message;
    li.append(tid, msg);
    ul.append(li);
  }
}
$('logCopy').addEventListener('click', async () => {
  const { errorLog = [] } = await chrome.storage.local.get('errorLog');
  const text = errorLog.length
    ? errorLog.map((e) => `${e.time} [${e.where}] ${e.videoId || ''} ${e.message}`).join('\n')
    : 'Feilloggen er tom.';
  let ok = false;
  try {
    await navigator.clipboard.writeText(text);
    ok = true;
  } catch {}
  if (!ok) {
    const ta = document.createElement('textarea');
    ta.value = text;
    document.body.append(ta);
    ta.select();
    ok = document.execCommand('copy');
    ta.remove();
  }
  $('logCopy').textContent = ok ? `Kopiert (${errorLog.length})` : 'Kunne ikke kopiere';
  setTimeout(() => ($('logCopy').textContent = 'Kopier'), 1500);
});
// «Tøm» med Angre i boblen nederst (kodegjennomgang 21.12.2026: slettet alt med ett trykk).
let angreTid = null;
$('logClear').addEventListener('click', async () => {
  const { errorLog = [] } = await chrome.storage.local.get('errorLog');
  if (!errorLog.length) return;
  await chrome.storage.local.set({ errorLog: [] });
  loadLog();
  document.querySelectorAll('.boble').forEach((b) => b.remove());
  clearTimeout(angreTid);
  const b = document.createElement('div');
  b.className = 'boble';
  b.setAttribute('role', 'status');
  const t = document.createElement('span');
  t.textContent = 'Feilloggen er tømt';
  const k = document.createElement('button');
  k.textContent = 'Angre';
  k.addEventListener('click', async () => {
    b.remove();
    const { errorLog: nye = [] } = await chrome.storage.local.get('errorLog');
    await chrome.storage.local.set({ errorLog: nye.concat(errorLog).slice(0, 50) });
    loadLog();
  });
  b.append(t, k);
  document.body.append(b);
  angreTid = setTimeout(() => b.remove(), 7000);
});

// ---------- Start ----------
(async () => {
  await loadSettings();
  loadLog();
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  if (tab && /^https:\/\/www\.youtube\.com\//.test(tab.url || '')) tabId = tab.id;
  refreshVideo();
  setInterval(refreshVideo, 1000);
  setInterval(loadLog, 3000);
})();

// Tors verktøy: tilbake til menyen på T-knappen.
document.getElementById('tilbake').addEventListener('click', () => { location.href = '../meny/meny.html'; });
