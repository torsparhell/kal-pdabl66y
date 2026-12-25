// Bakgrunnsskriptet til Ro. Gjør det innholdsskriptene ikke får lov til selv, og holder innstillingene
// i takt med appen. Lastes etter felles.js og vendor/autoconsent/bakgrunn-deler.js (manifestet).
// Våre egne meldinger har feltet «ro». Autoconsent (kapselspørsmål) bruker «type».
const { RO, TV_AC } = globalThis;
const api = RO.api;
const MAKS_BYTES = 6 * 1024 * 1024;

// ---------- appen: innstillingene ligger i nøkkelringen, delt med appen (SafariWebExtensionHandler) ----------
// Endringer fra menyen merkes «usendt» til appen har bekreftet dem. Svarer ikke appen (eller nøkkelringen sier nei),
// står merket, og neste synk sender dem før den henter – så de verken blir liggende bare i Safari eller blir
// overskrevet av appen (kodegjennomgang 21.12.2026, ro-1).
// «roGrunnlag» er innstillingene slik appen sist hadde dem. De sendes med, så appen kan flette endringen herfra med det
// som er endret i appen i mellomtiden, i stedet for at den ene kastes (etter-ro-04).
let sistSynk = 0;
const tilApp = async (innst) => api.runtime.sendNativeMessage('no.sparhell.ro',
  { type: 'lagre', innst, grunnlag: (await api.storage.local.get('roGrunnlag')).roGrunnlag });
// Appen har lagret `innst`: ta over det den svarte. Er noe endret her imens, står det usendt med det gamle grunnlaget.
async function bekreft(innst, svar) {
  const naa = await RO.hent();
  if (naa.endret !== innst.endret) return;
  const ny = svar && svar.innst ? RO.fyll(svar.innst) : { ...naa };
  delete ny.usendt;
  await api.storage.local.set({ ro: ny, roGrunnlag: ny });
}
async function fraApp(tving) {
  if (!tving && Date.now() - sistSynk < 20000) return;
  sistSynk = Date.now();
  try {
    let lokal = await RO.hent();
    if (lokal.usendt) {
      const s = await tilApp(lokal);
      if (s && s.ok !== false) await bekreft(lokal, s);
    }
    const svar = await api.runtime.sendNativeMessage('no.sparhell.ro', { type: 'hent' });
    if (!svar || !svar.innst) return;
    lokal = await RO.hent();
    if (lokal.usendt) return;
    const ny = RO.fyll(svar.innst);
    await api.storage.local.set((ny.endret || 0) > (lokal.endret || 0) ? { ro: ny, roGrunnlag: ny } : { roGrunnlag: ny });
  } catch (e) { /* appen svarte ikke – vi bruker det vi har og prøver igjen neste gang */ }
}
// Gir { ok: true } når appen har lagret, ellers { ok: true, venter: '<grunn>' }: endringen virker i Safari med en gang
// og sendes til appen ved neste synk.
async function lagre(innst) {
  innst.endret = Date.now() / 1000;
  innst.usendt = true;
  await api.storage.local.set({ ro: innst });
  try {
    const s = await tilApp(innst);
    if (s && s.ok === false) return { ok: true, venter: s.feil || 'appen lagret ikke' };
    await bekreft(innst, s);
    return { ok: true };
  } catch (e) {
    return { ok: true, venter: 'fikk ikke kontakt med appen' };
  }
}
async function endreSide(side, fn) {
  await fraApp(true); // det appen har endret siden sist, først – ellers skrives det over
  const innst = await RO.hent();
  const j = { ...(innst.sider[side] || {}) };
  fn(j);
  if (!j.mork && !(j.fjernet || []).length && !j.pauset && !j.indre) delete innst.sider[side];
  else innst.sider = { ...innst.sider, [side]: j };
  return lagre(innst);
}

// ---------- reklame: regelsettet i regler/reklame.json, og unntak for nettsteder som er satt på pause ----------
async function oppdaterReklame(innst) {
  try {
    await api.declarativeNetRequest.updateEnabledRulesets(innst.reklame
      ? { enableRulesetIds: ['reklame'] } : { disableRulesetIds: ['reklame'] });
    const pausede = Object.keys(innst.sider).filter((s) => innst.sider[s].pauset);
    await api.declarativeNetRequest.updateDynamicRules({
      removeRuleIds: [1],
      addRules: pausede.length ? [{ id: 1, priority: 2, action: { type: 'allow' },
        condition: { initiatorDomains: pausede } }] : [],
    });
  } catch (e) { /* eldre Safari uten støtte – reklamen slipper gjennom */ }
}

// ---------- henting for mørk modus (stilark og bilder fra andre domener) ----------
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

// ---------- Dark Readers rettelser for enkeltnettsteder (vendor/darkreader/rettelser.json) ----------
let rettelserKlar = null;
function lastRettelser() {
  if (!rettelserKlar) {
    rettelserKlar = fetch(api.runtime.getURL('vendor/darkreader/rettelser.json')).then((r) => r.json()).then((d) => {
      const kart = new Map();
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
  for (let i = 0; i < Math.max(1, deler.length - 1); i++) {
    for (const k of kart.get(deler.slice(i).join('.')) || []) {
      if (monsterPasser(k.monster, u.hostname, u.pathname) && (!best || k.monster.length > best.monster.length)) best = k;
    }
  }
  const s = best ? best.rett : {};
  return {
    invert: [...(felles.invert || []), ...(s.invert || [])],
    css: [felles.css || '', s.css || ''].join('\n'),
    ignoreInlineStyle: [...(felles.ignoreInlineStyle || []), ...(s.ignoreInlineStyle || [])],
    ignoreImageAnalysis: [...(felles.ignoreImageAnalysis || []), ...(s.ignoreImageAnalysis || [])],
  };
}

// ---------- kapselspørsmål (DuckDuckGo autoconsent, vendor/autoconsent) ----------
let acRegler = null;
const acLastRegler = () =>
  acRegler || (acRegler = fetch(api.runtime.getURL('vendor/autoconsent/compact-rules.json')).then((r) => r.json()));
const AC_OPPSETT = TV_AC.extensionDefaultConfig({
  logs: { lifecycle: false, rulesteps: false, detectionsteps: false, evals: false, errors: false, messages: false, waits: false },
  performanceLoggingEnabled: false,
});
const tilRamme = (tabId, frameId, melding) =>
  api.tabs.sendMessage(tabId, melding, { frameId }).catch(() => api.tabs.sendMessage(tabId, melding).catch(() => {}));

async function autoconsent(melding, avsender) {
  const tabId = avsender.tab.id;
  const frameId = avsender.frameId || 0;
  if (melding.type === 'init') {
    const adresse = avsender.url || avsender.tab.url;
    const innst = await RO.hent();
    const paa = innst.kapsler && !RO.pauset(innst, RO.nettsted(new URL(adresse).hostname));
    const regler = paa
      ? { autoconsent: [], compact: TV_AC.filterCompactRules(await acLastRegler(), { url: adresse, mainFrame: frameId === 0 }) }
      : { autoconsent: [] };
    tilRamme(tabId, frameId, { type: 'initResp', rules: regler, config: { ...AC_OPPSETT, enabled: paa } });
  } else if (melding.type === 'eval') {
    const funksjon = TV_AC.snippets[melding.snippetId];
    let resultat = false;
    if (funksjon) {
      try {
        const [r] = await api.scripting.executeScript({ target: { tabId, frameIds: [frameId] }, world: 'MAIN', func: funksjon });
        resultat = r && r.result;
      } catch (e) { /* siden er borte, eller Safari kan ikke kjøre i sidens verden – regelen prøver andre steg */ }
    }
    tilRamme(tabId, frameId, { id: melding.id, type: 'evalResp', result: resultat });
  }
}
const AC_TYPER = new Set(['init', 'eval', 'popupFound', 'optOutResult', 'optInResult', 'selfTestResult',
  'autoconsentDone', 'autoconsentError', 'report', 'visualDelay', 'cmpDetected']);

// ---------- mas: nyhetsbrev-bokser, varselspørsmål og annet (uBlock-listene, vendor/ublock) ----------
let masKlar = null;
const CSS_ESC = (s) => s.replace(/([^\w-])/g, '\\$1');
function lastMas() {
  if (!masKlar) {
    masKlar = fetch(api.runtime.getURL('vendor/ublock/regler.json')).then((r) => r.json()).then((d) => {
      const generelle = [...d.klasser.map((k) => '.' + CSS_ESC(k)), ...d.ider.map((i) => '#' + CSS_ESC(i)), ...d.andre];
      return { ...d, generelle };
    });
  }
  return masKlar;
}
async function masFor(adresse) {
  const u = new URL(adresse);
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
  return { velgere: [...r.generelle, ...egne].filter(brukes) };
}

// ---------- sponsorinnslag (SponsorBlocks liste, CC BY-NC-SA 4.0, sponsor.ajay.app) ----------
// Bare de fire første tegnene av videoens hash sendes, så tjeneren vet ikke hvilken video det er.
async function sponsorFor(prefiks, kategorier) {
  const lov = ['sponsor', 'intro', 'outro', 'selfpromo', 'interaction'];
  const valg = (Array.isArray(kategorier) ? kategorier : []).filter((k) => lov.includes(k));
  if (!valg.length) valg.push('sponsor');
  if (!/^[0-9a-f]{4}$/.test(prefiks)) throw new Error('ugyldig prefiks');
  const svar = await fetch('https://sponsor.ajay.app/api/skipSegments/' + prefiks + '?categories=' + encodeURIComponent(JSON.stringify(valg)), { credentials: 'omit' });
  if (svar.status === 404) return [];
  if (!svar.ok) throw new Error('HTTP ' + svar.status);
  return svar.json();
}

// ---------- meldinger ----------
api.runtime.onMessage.addListener((melding, avsender, svar) => {
  if (!melding) return false;
  if (!melding.ro) {
    if (avsender.tab && AC_TYPER.has(melding.type)) autoconsent(melding, avsender).catch(() => {});
    return false;
  }
  const adresse = avsender.url || (avsender.tab && avsender.tab.url) || '';
  const jobber = {
    synk: () => fraApp(!!melding.tving).then(() => ({ ok: true })),
    hent: () => hent(melding.url),
    feil: () => api.runtime.sendNativeMessage('no.sparhell.ro', { type: 'feil', melding: String(melding.melding).slice(0, 500) }),
    rettelser: () => rettelserFor(adresse),
    mas: () => masFor(adresse),
    sponsor: () => sponsorFor(melding.prefiks, melding.kategorier),
    mork: () => endreSide(melding.side, (j) => { if (melding.valg === 'folg') delete j.mork; else j.mork = melding.valg; }),
    indre: () => endreSide(melding.side, (j) => { if (melding.valg === 'folg') delete j.indre; else j.indre = melding.valg; }),
    pause: () => endreSide(melding.side, (j) => { if (melding.paa) j.pauset = true; else delete j.pauset; }),
    // Med en lesbar beskrivelse (navn), så Nettsteder i appen kan vise hva det var (ro-5).
    fjern: () => endreSide(melding.side, (j) => {
      j.fjernet = [...new Set([...(j.fjernet || []), melding.velger])];
      if (melding.navn) j.navn = { ...(j.navn || {}), [melding.velger]: String(melding.navn).slice(0, 80) };
    }),
    blokker: async () => {
      await fraApp(true);
      const innst = await RO.hent();
      if (innst.blokkert.some((b) => RO.ascii(b.side) === RO.ascii(melding.side))) return { ok: true };
      innst.blokkert = [...innst.blokkert, { side: melding.side, modus: 'alltid', dager: [1, 2, 3, 4, 5], fra: 480, til: 960 }];
      return lagre(innst);
    },
    // Angre fra boblen i siden (ro-6): ta bort en blokkering eller en fjernet ting igjen.
    avblokker: async () => {
      await fraApp(true);
      const innst = await RO.hent();
      innst.blokkert = innst.blokkert.filter((b) => RO.ascii(b.side) !== RO.ascii(melding.side));
      return lagre(innst);
    },
    angreFjern: () => endreSide(melding.side, (j) => { j.fjernet = (j.fjernet || []).filter((v) => v !== melding.velger); if (j.navn) delete j.navn[melding.velger]; }),
  };
  if (!jobber[melding.ro]) return false;
  jobber[melding.ro]().then(svar, (e) => svar({ feil: String((e && e.message) || e) }));
  return true;
});

// Autoconsent åpner en kanal fra hver side (til pakkens utviklerpanel, som vi ikke har). Lukkes med en gang.
if (api.runtime.onConnect) api.runtime.onConnect.addListener((kanal) => kanal.disconnect());

RO.lytt(oppdaterReklame);
RO.hent().then(oppdaterReklame);
fraApp(true);
