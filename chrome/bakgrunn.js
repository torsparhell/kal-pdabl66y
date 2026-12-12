// Bakgrunnsskriptet til Tors verktøy. Gjør det innholdsskriptene ikke får lov til selv.
// Våre egne meldinger har feltet «tv» med navnet på jobben. Autoconsent (kapselspørsmål) bruker «type».
// Andre meldinger (Dark Readers egne) overses.
importScripts('kjerne/innstillinger.js', 'vendor/autoconsent/bakgrunn-deler.js');

const MAKS_BYTES = 6 * 1024 * 1024;

// ---------- henting for mørk modus ----------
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

// ---------- Dark Readers rettelser for enkeltnettsteder ----------
// rettelser.json: { felles: {...}, sider: [{ m: ['docs.google.com', '*.arxiv.org', 'side.no/sti'], invert, css, ... }] }
let rettelserKlar = null;
function lastRettelser() {
  if (!rettelserKlar) {
    rettelserKlar = fetch(chrome.runtime.getURL('vendor/darkreader/rettelser.json')).then((r) => r.json()).then((d) => {
      const kart = new Map(); // vertsnavn uten «*.» og «www.» → [{ monster, rett }]
      for (const rett of d.sider) {
        for (const monster of rett.m) {
          const vert = monster.replace(/^[a-z]+:\/\//, '').split('/')[0].replace(/^\*\./, '').replace(/^www\./, '');
          if (!kart.has(vert)) kart.set(vert, []);
          kart.get(vert).push({ monster, rett });
        }
      }
      return { felles: d.felles, kart };
    });
  }
  return rettelserKlar;
}

function monsterPasser(monster, vert, sti) {
  const [mVert, ...mSti] = monster.replace(/^[a-z]+:\/\//, '').split('/');
  const tilRegex = (s) => s.split('*').map((d) => d.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('.*');
  const v = vert.replace(/^www\./, '');
  const mv = mVert.replace(/^www\./, '');
  const vertOk = mv.startsWith('*.')
    ? new RegExp('^(.*\\.)?' + tilRegex(mv.slice(2)) + '$').test(v)
    : new RegExp('^' + tilRegex(mv) + '$').test(v);
  if (!vertOk) return false;
  if (!mSti.length || !mSti.join('/')) return true;
  return new RegExp('^/' + tilRegex(mSti.join('/'))).test(sti);
}

async function rettelserFor(adresse) {
  const { felles, kart } = await lastRettelser();
  const u = new URL(adresse);
  const deler = u.hostname.replace(/^www\./, '').split('.');
  let best = null;
  for (let i = 0; i < deler.length - 1 || i === 0; i++) {
    for (const k of kart.get(deler.slice(i).join('.')) || []) {
      if (monsterPasser(k.monster, u.hostname, u.pathname) && (!best || k.monster.length > best.monster.length)) best = k;
    }
    if (i >= deler.length - 1) break;
  }
  const s = best ? best.rett : {};
  return {
    invert: [...(felles.invert || []), ...(s.invert || [])],
    css: [felles.css || '', s.css || ''].join('\n'),
    ignoreInlineStyle: [...(felles.ignoreInlineStyle || []), ...(s.ignoreInlineStyle || [])],
    ignoreImageAnalysis: [...(felles.ignoreImageAnalysis || []), ...(s.ignoreImageAnalysis || [])],
    funnet: best ? best.monster : null,
  };
}

// ---------- sponsorhopping (YouTube) ----------
// Leser SponsorBlocks liste (CC BY-NC-SA 4.0, sponsor.ajay.app). Sender aldri inn noe.
// Vi spør med de fire første tegnene av en hash av video-ID-en, så tjeneren ikke får vite hvilken video det er.
async function sponsorHent(prefiks) {
  if (!/^[0-9a-f]{4}$/.test(prefiks)) throw new Error('ugyldig prefiks');
  const svar = await fetch('https://sponsor.ajay.app/api/skipSegments/' + prefiks +
    '?categories=' + encodeURIComponent('["sponsor"]'), { credentials: 'omit' });
  if (svar.status === 404) return [];
  if (!svar.ok) throw new Error('HTTP ' + svar.status);
  return svar.json();
}

// ---------- kapselspørsmål (autoconsent) ----------
let acRegler = null;
const acLastRegler = () =>
  acRegler || (acRegler = fetch(chrome.runtime.getURL('vendor/autoconsent/compact-rules.json')).then((r) => r.json()));
const AC_OPPSETT = TV_AC.extensionDefaultConfig({
  logs: { lifecycle: false, rulesteps: false, detectionsteps: false, evals: false, errors: false, messages: false, waits: false },
  performanceLoggingEnabled: false,
});

async function autoconsent(melding, avsender) {
  const tabId = avsender.tab.id;
  const frameId = avsender.frameId;
  if (melding.type === 'init') {
    const adresse = avsender.url || avsender.origin + '/';
    const d = await TV.hent(['tv.mas.klikk', 'tv.mas.unntak']);
    const paa = !!d['tv.mas.klikk'] && !(d['tv.mas.unntak'] || {})[TV.nettsted(new URL(adresse).hostname)];
    const regler = paa
      ? { autoconsent: [], compact: TV_AC.filterCompactRules(await acLastRegler(), { url: adresse, mainFrame: frameId === 0 }) }
      : { autoconsent: [] };
    chrome.tabs.sendMessage(tabId, { type: 'initResp', rules: regler, config: { ...AC_OPPSETT, enabled: paa } }, { frameId })
      .catch(() => { /* fanen er lukket */ });
  } else if (melding.type === 'eval') {
    const funksjon = TV_AC.snippets[melding.snippetId];
    let resultat = false;
    if (funksjon) {
      try {
        const [r] = await chrome.scripting.executeScript({ target: { tabId, frameIds: [frameId] }, world: 'MAIN', func: funksjon });
        resultat = r && r.result;
      } catch (e) { /* siden er borte eller sperret */ }
    }
    chrome.tabs.sendMessage(tabId, { id: melding.id, type: 'evalResp', result: resultat }, { frameId })
      .catch(() => { /* fanen er lukket */ });
  }
}
const AC_TYPER = new Set(['init', 'eval', 'popupFound', 'optOutResult', 'optInResult', 'selfTestResult',
  'autoconsentDone', 'autoconsentError', 'report', 'visualDelay', 'cmpDetected']);

// ---------- meldinger ----------
chrome.runtime.onMessage.addListener((melding, avsender, svar) => {
  if (!melding || !avsender.tab || avsender.id !== chrome.runtime.id) return false; // bare våre egne innholdsskript
  if (!melding.tv) {
    if (AC_TYPER.has(melding.type)) autoconsent(melding, avsender).catch(() => {});
    return false;
  }
  const jobber = {
    hent: () => hent(melding.url),
    rettelser: () => rettelserFor(avsender.url || avsender.tab.url),
    sponsor: () => sponsorHent(melding.prefiks),
  };
  if (!jobber[melding.tv]) return false;
  jobber[melding.tv]().then(svar, (e) => svar({ feil: String((e && e.message) || e) }));
  return true;
});

// Autoconsent åpner en kanal fra hver side (til pakkens utviklerpanel, som vi ikke har). Ta imot den,
// ellers skriver Chrome en feil i konsollen på hver side.
chrome.runtime.onConnect.addListener(() => {});
