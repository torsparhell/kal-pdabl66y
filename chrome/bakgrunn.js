// Bakgrunnsskriptet til Tors verktøy. Gjør det innholdsskriptene ikke får lov til selv.
// Våre egne meldinger har feltet «tv» med navnet på jobben. Autoconsent (kapselspørsmål) bruker «type».
// Andre meldinger (Dark Readers egne) overses.
// Skriptet er en modul (manifestet: "type": "module") fordi Tekstretter er skrevet slik.
// De to første filene er vanlige skript som legger TV og TV_AC på globalThis.
import './kjerne/feillogg.js';
import './kjerne/innstillinger.js';
import './vendor/autoconsent/bakgrunn-deler.js';
import './tekstretter/background.js';
import { redditSjekk, redditSett, redditAntall, redditLyshet, redditSammendrag, redditDiagnose } from './moduler/reddit-sett.js';
const { TV, TV_AC } = globalThis;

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
let egneKlar = null;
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
    // Tors egne rettelser (kjerne/egne-rettelser.json) legges oppå Dark Readers for samme nettsted.
    egneKlar = fetch(chrome.runtime.getURL('kjerne/egne-rettelser.json')).then((r) => r.json()).then((d) => d.sider, () => []);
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
  const egne = (await egneKlar).filter((r) => r.m.some((m) => monsterPasser(m, u.hostname, u.pathname)));
  return {
    invert: [...(felles.invert || []), ...(s.invert || []), ...egne.flatMap((r) => r.invert || [])],
    css: [felles.css || '', s.css || '', ...egne.map((r) => r.css || '')].join('\n'),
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
  // Svar til akkurat det dokumentet som spurte (Tor 21.12.2026, «no eval #» i feillista): med bare frameId kan
  // svaret havne i et nytt dokument i samme ramme (siden er lastet på nytt eller byttet), som ikke kjenner spørsmålet.
  const hvem = avsender.documentId ? { documentId: avsender.documentId } : { frameId };
  const maal = avsender.documentId ? { tabId, documentIds: [avsender.documentId] } : { tabId, frameIds: [frameId] };
  if (melding.type === 'init') {
    const adresse = avsender.url || avsender.origin + '/';
    const d = await TV.hent(['tv.mas.klikk', 'tv.mas.unntak']);
    const paa = !!d['tv.mas.klikk'] && !(d['tv.mas.unntak'] || {})[TV.nettsted(new URL(adresse).hostname)];
    const regler = paa
      ? { autoconsent: [], compact: TV_AC.filterCompactRules(await acLastRegler(), { url: adresse, mainFrame: frameId === 0 }) }
      : { autoconsent: [] };
    chrome.tabs.sendMessage(tabId, { type: 'initResp', rules: regler, config: { ...AC_OPPSETT, enabled: paa } }, hvem)
      .catch(() => { /* fanen er lukket */ });
  } else if (melding.type === 'eval') {
    const funksjon = TV_AC.snippets[melding.snippetId];
    let resultat = false;
    if (funksjon) {
      try {
        const [r] = await chrome.scripting.executeScript({ target: maal, world: 'MAIN', func: funksjon });
        resultat = r && r.result;
      } catch (e) { /* siden er borte eller sperret */ }
    }
    chrome.tabs.sendMessage(tabId, { id: melding.id, type: 'evalResp', result: resultat }, hvem)
      .catch(() => { /* fanen er lukket */ });
  }
}
const AC_TYPER = new Set(['init', 'eval', 'popupFound', 'optOutResult', 'optInResult', 'selfTestResult',
  'autoconsentDone', 'autoconsentError', 'report', 'visualDelay', 'cmpDetected']);

// ---------- mas: nyhetsbrev-bokser, varselspørsmål og annet (uBlock-listene) ----------
// regler.json lages av vendor/ublock/oppdater.py. Vi svarer med ferdig CSS som skjuler elementene.
let masKlar = null;
function lastMas() {
  if (!masKlar) {
    masKlar = fetch(chrome.runtime.getURL('vendor/ublock/regler.json')).then((r) => r.json()).then((d) => {
      const generelle = [...d.klasser.map((k) => '.' + CSS_ESC(k)), ...d.ider.map((i) => '#' + CSS_ESC(i)), ...d.andre];
      return { ...d, generelle };
    });
  }
  return masKlar;
}
// Klassenavn og id-er fra listene er vanlige navn; tegn som trenger det, får skråstrek foran.
const CSS_ESC = (s) => s.replace(/([^\w-])/g, '\\$1');
const SKJUL = '{display:none!important}\n';

// Bare hovedsiden får de ca. 10 000 generelle reglene; rammer (reklame, innebygde spillere) får bare reglene
// for sitt eget nettsted – nyhetsbrev-bokser ligger nesten alltid i selve siden (kodegjennomgang 21.12.2026).
// Svaret huskes per nettsted, så det ikke regnes ut på nytt for hver side og ramme.
const masMinne = new Map();
async function masFor(adresse, hovedside) {
  const u = new URL(adresse);
  const d = await TV.hent(['tv.mas.popups', 'tv.mas.unntak']);
  if (!d['tv.mas.popups'] || (d['tv.mas.unntak'] || {})[TV.nettsted(u.hostname)]) return { css: '' };
  const noek = u.hostname + '|' + (hovedside ? 1 : 0);
  if (masMinne.has(noek)) return { css: masMinne.get(noek) };
  const r = await lastMas();
  const deler = u.hostname.split('.');
  const verter = deler.map((_, i) => deler.slice(i).join('.')).filter((v) => v.includes('.') || deler.length === 1);
  const unntak = new Set(r.unntak['*'] || []);
  const egne = [];
  for (const v of verter) {
    for (const x of r.unntak[v] || []) unntak.add(x);
    for (const x of r.steder[v] || []) egne.push(x);
  }
  const brukes = (velger) => !unntak.has(velger) && !(r.ikkePaa[velger] || []).some((n) => verter.includes(n));
  const css = [...(hovedside ? r.generelle : []), ...egne].filter(brukes).map((v) => v + SKJUL).join('');
  if (masMinne.size > 200) masMinne.clear();
  masMinne.set(noek, css);
  return { css };
}

// ---------- musebevegelser (moduler/musebevegelser.js) ----------
// «Åpne lukket fane igjen» uten den nye tillatelsen «sessions» (den ville slått av utvidelsen på alle kontoene til
// Tor godtok den): vi husker adressen til hver fane og de siste lukkede selv. Fanens historikk følger ikke med.
// Adressene ligger i chrome.storage.session, ikke i minnet: bakgrunnsskriptet sovner etter ca. 30 s, og da var
// kartet tomt når fanen ble lukket (kodegjennomgang 21.12.2026). session tømmes når Chrome lukkes.
const FANER = 'tv.mus.faner';
let faneKo = Promise.resolve(); // skrivingene i rekkefølge, så to raske endringer ikke overskriver hverandre
const faneEndre = (fn) => (faneKo = faneKo.then(async () => {
  const d = await chrome.storage.session.get({ [FANER]: {}, 'tv.mus.lukket': [] });
  const ny = fn(d[FANER], d['tv.mus.lukket']);
  if (ny) await chrome.storage.session.set(ny);
}).catch((e) => globalThis.TV_LOGG_FEIL && globalThis.TV_LOGG_FEIL({ sted: 'bakgrunn.faner', melding: String(e && e.message || e) })));
const husk = (id, url) => faneEndre((kart) => (kart[id] === url ? null : { [FANER]: { ...kart, [id]: url } }));
chrome.tabs.onUpdated.addListener((id, endring, fane) => { if (endring.url && /^https?:/.test(endring.url)) husk(id, endring.url); });
chrome.tabs.onRemoved.addListener((id, info) => faneEndre((kart, lukket) => {
  const url = kart[id];
  if (!url) return null;
  const rest = { ...kart };
  delete rest[id];
  return info.isWindowClosing ? { [FANER]: rest } : { [FANER]: rest, 'tv.mus.lukket': [url, ...lukket].slice(0, 25) };
}));
// Faner som var åpne før utvidelsen startet (Chrome startet, utvidelsen oppdatert), får adressen med en gang.
const huskAlle = () => chrome.tabs.query({}).then((faner) => faneEndre((kart) => {
  const ny = { ...kart };
  for (const f of faner) if (f.url && /^https?:/.test(f.url)) ny[f.id] = f.url;
  return { [FANER]: ny };
}));
chrome.runtime.onStartup.addListener(huskAlle);
chrome.runtime.onInstalled.addListener(huskAlle);
async function gjenapne(fane) {
  let url = null;
  await faneEndre((kart, lukket) => { url = lukket[0]; return url ? { 'tv.mus.lukket': lukket.slice(1) } : null; });
  if (url) await chrome.tabs.create({ url, index: fane.index + 1 });
}
async function musHandling(m, fane) {
  if (m.gjor === 'lukk') { if (fane.url && /^https?:/.test(fane.url)) await husk(fane.id, fane.url); await chrome.tabs.remove(fane.id); }
  else if (m.gjor === 'nyFane') await chrome.tabs.create({ index: fane.index + 1, openerTabId: fane.id });
  else if (m.gjor === 'lenke' && /^https?:/.test(m.url || '')) await chrome.tabs.create({ url: m.url, index: fane.index + 1, openerTabId: fane.id, active: false });
  else if (m.gjor === 'gjenapne') await gjenapne(fane);
  else if (m.gjor === 'dupliser') await chrome.tabs.duplicate(fane.id);
  return { ok: true };
}

// ---------- feillogg (Tor 17.12.2026) ----------
// Skriver til app_feil i Supabase (bare innsetting er lov med den offentlige nøkkelen). Samme feil høyst én gang
// i timen, og høyst 40 i døgnet, så en feil i en løkke ikke fyller tabellen. Nettsiden lagres bare som vertsnavn.
const SB = 'https://oqdjxiokzjepznvhbvkn.supabase.co/rest/v1/app_feil';
const SB_NOKKEL = 'sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH';
// Sperren ligger i chrome.storage.session, så den ikke nullstilles hver gang bakgrunnsskriptet sovner
// (kodegjennomgang 21.12.2026). Databasen har i tillegg en egen grense per app (app_feil_sperre).
let feilKo = Promise.resolve();
const feilSperre = (noek) => (feilKo = feilKo.then(async () => {
  const naa = Date.now(), dag = new Date().toISOString().slice(0, 10);
  const d = await chrome.storage.session.get({ 'tv.feil.sendt': {}, 'tv.feil.dag': { dag: '', antall: 0 } });
  const sendt = d['tv.feil.sendt'];
  let idag = d['tv.feil.dag'].dag === dag ? d['tv.feil.dag'] : { dag, antall: 0 };
  if (naa - (sendt[noek] || 0) < 3600e3 || idag.antall >= 40) return false;
  for (const k of Object.keys(sendt)) if (naa - sendt[k] >= 3600e3) delete sendt[k];
  sendt[noek] = naa;
  idag = { dag, antall: idag.antall + 1 };
  await chrome.storage.session.set({ 'tv.feil.sendt': sendt, 'tv.feil.dag': idag });
  return true;
}).catch(() => false));
globalThis.TV_LOGG_FEIL = async (f, side) => {
  try {
    const noek = (f.sted || '') + '|' + (f.melding || '');
    if (!(await feilSperre(noek))) return;
    const mf = chrome.runtime.getManifest();
    let vert = '';
    try { vert = side ? new URL(side).hostname : ''; } catch (e) { /* */ }
    await fetch(SB, {
      method: 'POST',
      headers: { apikey: SB_NOKKEL, Authorization: 'Bearer ' + SB_NOKKEL, 'Content-Type': 'application/json', Prefer: 'return=minimal' },
      body: JSON.stringify({
        app: 'tors-verktoy', plattform: 'chrome', versjon: mf.version_name || mf.version,
        sted: String(f.sted || 'ukjent').slice(0, 300), melding: String(f.melding || '').slice(0, 1000),
        detaljer: { stack: String(f.stack || '').slice(0, 4000), nettsted: vert, nettleser: navigator.userAgent.slice(0, 200),
          utvikling: !('update_url' in mf) },
      }),
    });
  } catch (e) { /* uten nett: dropp */ }
};

// ---------- spør før nye faner (moduler/faner.js) ----------
// Siden viser en liten linje øverst (Tor 20.12.2026: T-menyen som popup var alt for stor).
async function nyFane(url, fane) {
  if (!/^https?:/i.test(String(url || ''))) return { ok: false };
  chrome.tabs.sendMessage(fane.id, { tv: 'faneBoks', url }, { frameId: 0 }).catch(() => {});
  return { ok: true };
}

// ---------- rydding i lokal lagring ----------
// Gjøres her og ikke i innholdsskriptene: i chrome.storage.local ligger også Claude-nøkkelen til Tekstretter og
// Reddit-nøkkelen, og et innholdsskript som leser hele lageret, drar dem inn på fremmede nettsider
// (feilregisteret 21.12.2026). Høyst én gang i timen, når bakgrunnsskriptet våkner. Leser bare navnene på
// nøklene først, og så bare «tv-felt:» (tekst i felt) og «fix:» (Tekstretters rettinger).
const RYDD_TID = 'tv.rydd.tid';
async function ryddLokalt() {
  const naa = Date.now();
  const sist = (await chrome.storage.local.get(RYDD_TID))[RYDD_TID] || 0;
  if (naa - sist < 3600e3) return;
  await chrome.storage.local.set({ [RYDD_TID]: naa });
  const navn = chrome.storage.local.getKeys
    ? await chrome.storage.local.getKeys()
    : Object.keys(await chrome.storage.local.get(null)); // eldre Chrome enn 130
  const gamle = [];
  const felt = navn.filter((n) => n.startsWith('tv-felt:'));
  if (felt.length) {
    const d = await chrome.storage.local.get(felt);
    for (const n of felt) {
      const v = d[n];
      // 7 dager for tekst som står igjen, 30 minutter for tekst som er sendt med et skjema (moduler/smaafiks.js).
      if (!v || naa - (v.tid || 0) > 7 * 864e5 || (v.sendt && naa - v.sendt > 30 * 60e3)) gamle.push(n);
    }
  }
  const fikser = navn.filter((n) => n.startsWith('fix:'));
  if (fikser.length > 300) {
    const d = await chrome.storage.local.get(fikser);
    fikser.sort((a, b) => (d[b]?.savedAt || 0) - (d[a]?.savedAt || 0));
    gamle.push(...fikser.slice(300));
  }
  if (gamle.length) await chrome.storage.local.remove(gamle);
}
ryddLokalt().catch((e) => console.error('[Tors verktøy] Rydding i lokal lagring:', e));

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
    mas: () => masFor(avsender.url || avsender.tab.url, avsender.frameId === 0),
    mus: () => musHandling(melding, avsender.tab),
    nyFane: () => nyFane(melding.url, avsender.tab),
    faneValg: async () => { await chrome.tabs.create({ url: melding.url, index: avsender.tab.index + 1, openerTabId: avsender.tab.id }); return { ok: true }; },
    redditSjekk: () => redditSjekk(melding.innlegg),
    redditSett: () => redditSett(melding.innlegg),
    redditAntall: () => redditAntall(),
    redditLyshet: () => redditLyshet(melding.url),
    redditSammendrag: () => redditSammendrag(melding.url),
    redditDiagnose: () => redditDiagnose(melding.info),
    feil: async () => { await globalThis.TV_LOGG_FEIL(melding.feil || {}, avsender.url || avsender.tab.url); return { ok: true }; },
  };
  if (!jobber[melding.tv]) return false;
  jobber[melding.tv]().then(svar, (e) => svar({ feil: String((e && e.message) || e) }));
  return true;
});

// Autoconsent åpner en kanal fra hver side (til pakkens utviklerpanel, som vi ikke har). Vi lukker den med en
// gang: en åpen kanal gir feilen «moved into back/forward cache» når du går tilbake og fram (Tor 12.12.2026).
chrome.runtime.onConnect.addListener((kanal) => kanal.disconnect());

// ---------- utviklerkopien oppdaterer seg selv (Tor 14.12.2026) ----------
// Bare når utvidelsen er lastet inn upakket. Claude legger nye filer i mappa (utviklerkopi.py), og utvikling.txt
// skrives sist. Hvert minutt leses den fra disken; er den ny, lastes utvidelsen inn på nytt – men aldri mens en
// fane spiller lyd, fordi omlastingen ville stoppe Jevn lyd midt i en video.
chrome.management.getSelf((meg) => {
  if (!meg || meg.installType !== 'development') return;
  const naa = chrome.runtime.getManifest().version_name || '';
  const sjekk = async () => {
    try {
      const svar = await fetch(chrome.runtime.getURL('utvikling.txt'), { cache: 'no-store' });
      if (!svar.ok) return;
      const ny = (await svar.text()).trim();
      if (!ny || ny === naa) return;
      const spiller = await chrome.tabs.query({ audible: true });
      if (spiller.length) return; // prøver igjen neste minutt
      // Husk at vi oppdaterte, så T-knappen kan vise «ny» etter omlastingen.
      await chrome.storage.local.set({ 'tv.utvikling.ny': ny });
      chrome.runtime.reload();
    } catch (e) { /* fila mangler eller er midt i en skriving – prøver igjen */ }
  };
  // Ikke noe «ny»-merke på T-knappen lenger (Tor 19.12.2026: «sykt lite synlig», og utviklerkopien oppdaterer seg
  // selv, så han trenger ikke varsel). Menyen sier fortsatt «Oppdatert til …» øverst første gang den åpnes.
  chrome.action.setBadgeText({ text: '' });
  chrome.alarms.create('tv-utvikling', { periodInMinutes: 1 });
  chrome.alarms.onAlarm.addListener((a) => { if (a.name === 'tv-utvikling') sjekk(); });
  sjekk();
});
