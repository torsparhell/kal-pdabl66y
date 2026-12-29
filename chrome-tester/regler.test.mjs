// Prøver av Tors verktøy (Chrome) uten nettleser og nett: node --test chrome-tester/*.mjs
// Ligger utenfor chrome/, så de ikke pakkes med til butikken. 22.12.2026.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const rot = new URL('../chrome/', import.meta.url);
const les = (f) => fs.readFileSync(new URL(f, rot), 'utf8');
// Venter til noe har skjedd (høyst 5 s), ikke en fast tid: på en travel maskin holdt ikke 20 ms.
async function til(sjekk) { for (let i = 0; i < 500 && !sjekk(); i++) await new Promise((r) => setTimeout(r, 10)); return sjekk(); }

function lager(start = {}) {
  const data = { ...start }, lyttere = [];
  return {
    data, lyttere,
    get(n, cb) {
      const ut = {};
      for (const [k, s] of Array.isArray(n) ? n.map((x) => [x]) : typeof n === 'string' ? [[n]] : Object.entries(n)) {
        const v = k in data ? data[k] : s; if (v !== undefined) ut[k] = v;
      }
      if (cb) cb(ut); return Promise.resolve(ut);
    },
    set(o, cb) { Object.assign(data, o); cb && cb(); return Promise.resolve(); },
  };
}
const chromeStub = (sync = {}) => ({ runtime: { id: 'x', lastError: null }, storage: { sync: lager(sync), local: lager(), onChanged: { addListener() {} } } });

// Et lite dokument: nok til at innholdsskriptene starter. Alt ukjent er en funksjon som gjør ingenting.
function side(href, ekstra = {}) {
  const el = { classList: { toggle() {}, contains: () => false, add() {}, remove() {} }, dataset: {}, appendChild() {}, getAttribute: () => null };
  const d = { documentElement: el, body: el, readyState: 'complete', title: '', addEventListener() {}, querySelector: () => null, querySelectorAll: () => [], createElement: () => ({ ...el }) };
  const g = { console, URL, URLSearchParams, setTimeout, clearTimeout, setInterval() {}, requestAnimationFrame: (f) => setTimeout(f, 0), Date, Promise, performance,
    location: new URL(href), history: { replaceState() {} }, navigator: {}, sessionStorage: { getItem: () => null, setItem() {} },
    localStorage: { getItem: () => null, setItem() {} }, document: d, addEventListener() {}, MutationObserver: class { observe() {} disconnect() {} },
    HTMLVideoElement: class {}, HTMLInputElement: class {}, HTMLTextAreaElement: class {}, chrome: chromeStub(), ...ekstra };
  g.window = g; g.top = g; g.globalThis = g;
  vm.createContext(g);
  g.kjor = (...filer) => filer.forEach((f) => vm.runInContext(les(f), g, { filename: f }));
  return g;
}

test('manifestet peker bare på filer som finnes, og versjonen er gyldig', () => {
  const m = JSON.parse(les('manifest.json'));
  const filer = [m.background.service_worker, m.action.default_popup, m.options_ui.page, m.chrome_url_overrides.newtab, ...Object.values(m.icons),
    ...m.content_scripts.flatMap((c) => [...(c.js || []), ...(c.css || [])]), ...m.web_accessible_resources.flatMap((w) => w.resources)];
  for (const f of filer) assert.ok(fs.existsSync(new URL(f, rot)), f);
  assert.match(m.version, /^\d+\.\d+\.\d+$/);
  assert.ok([...m.description].length <= 132);
  assert.deepEqual([...m.permissions].sort(), ['activeTab', 'offscreen', 'scripting', 'storage'], 'nye tillatelser slår av utvidelsen til Tor godtar dem');
});

test('hver innstilling i registeret har en standardverdi', () => {
  const g = side('https://x.no/');
  g.kjor('kjerne/innstillinger.js');
  vm.runInContext(les('kjerne/moduler.js') + ';globalThis.K = TV_KATEGORIER; globalThis.S = TV_STEDSVALG;', g);
  for (const v of [...g.K.flatMap((k) => k.valg), ...g.S]) if (v.nokkel && v.std === undefined) assert.ok(v.nokkel in g.TV.STANDARD, v.nokkel);
});

test('nettsted', () => {
  const g = side('https://x.no/'); g.kjor('kjerne/innstillinger.js');
  const { nettsted } = g.TV;
  assert.equal(nettsted('www.vg.no'), 'vg.no');
  assert.equal(nettsted('old.reddit.com'), 'reddit.com');
  assert.equal(nettsted('news.bbc.co.uk'), 'bbc.co.uk');
  assert.equal(nettsted('192.168.1.10'), '192.168.1.10');
  assert.equal(nettsted('localhost'), 'localhost');
});

function smaafiks(href = 'https://vg.no/', ekstra) {
  const g = side(href, ekstra); g.TV_TEST = {}; g.kjor('kjerne/innstillinger.js', 'moduler/smaafiks.js'); return g.TV_TEST;
}
test('rene lenker', () => {
  const { renUrl } = smaafiks();
  assert.equal(renUrl('https://vg.no/a?utm_source=x&id=4&fbclid=y'), 'https://vg.no/a?id=4');
  assert.equal(renUrl('https://vg.no/a?id=4'), 'https://vg.no/a?id=4');
  assert.equal(renUrl('https://www.google.com/url?q=https%3A%2F%2Fnrk.no%2F%3Futm_medium%3Dm'), 'https://nrk.no/');
  assert.equal(renUrl('https://www.youtube.com/watch?v=abc&t=30&si=z'), 'https://www.youtube.com/watch?v=abc&t=30');
  assert.equal(renUrl('https://www.instagram.com/p/A/?img_index=3&igsh=q'), 'https://www.instagram.com/p/A/?img_index=3', 'hvilket bilde beholdes');
  assert.equal(renUrl('mailto:a@b.no?utm_source=x'), 'mailto:a@b.no?utm_source=x');
});

test('ekte datoer: bare dato gir ikke et oppdiktet klokkeslett, og årsskiftet', () => {
  const { lesDato, fmt } = smaafiks();
  const iAar = new Date().getFullYear();
  const a = lesDato(`${iAar}-12-20`);
  assert.equal(a.bareDato, true);
  assert.equal(a.d.getDate(), 20);
  assert.doesNotMatch(fmt(a.d, a.bareDato), /\d\d:\d\d/);
  const nyttaar = lesDato(`${iAar}-01-01`);
  assert.equal(nyttaar.d.getFullYear(), iAar, 'blir ikke nyttårsaften året før');
  assert.match(fmt(lesDato('2019-12-31T23:30:00+01:00').d), /2019/);
  assert.doesNotMatch(fmt(new Date()), new RegExp(String(iAar)));
  assert.equal(lesDato('2026'), null);
  assert.equal(lesDato('P3D'), null);
  assert.equal(lesDato(null), null);
});

test('Reddit-registeret: adresser og fingeravtrykk', async () => {
  const { _test: t } = await import(new URL('moduler/reddit-sett.js', rot));
  assert.equal(t.normUrl('https://www.youtube.com/watch?v=AbC&t=1'), 'youtu.be/AbC');
  assert.equal(t.normUrl('/r/norge/comments/1/'), '');
  assert.equal(t.normUrl('https://i.redd.it/ab.jpg?x=1'), t.normUrl('https://i.redd.it/ab.jpg'));
  assert.equal(t.bits(0xffffffff), 32);
  t.leggIMinnet({ id: 't3_a', hi: 0b1111, lo: 0 });
  assert.equal(t.likSett([0b1111 ^ 0b11, 0]), 't3_a');
  assert.equal(t.likSett([0xffff0000, 0xffff]), null);
});

test('Tekstretter: rettinger som ligner godtas, omskriving avvises, og svaret kan være JSON i tekst', async () => {
  const g = side('https://x.no/'); g.kjor('tekstretter/core.js');
  const { analyzeFix, buildCues, findCue } = g.TekstCore;
  assert.ok(analyzeFix('so when i finally wrote miss peregrine', 'so when i finally wrote Mistborn'));
  assert.equal(analyzeFix('hello there', 'hello there'), null);
  assert.equal(analyzeFix('a b c', ''), null);
  assert.equal(analyzeFix('one two three', 'elephants dance tonight'), null);
  const c = buildCues(JSON.stringify({ events: [{ tStartMs: 0, dDurationMs: 900, segs: [{ utf8: 'hei' }] }, { tStartMs: 9000, dDurationMs: 900, segs: [{ utf8: 'der' }] }] }));
  assert.equal(c.length, 2);
  assert.equal(findCue(c, 9100), 1);
  const { parseJson } = await import(new URL('tekstretter/prompt.js', rot));
  assert.deepEqual(parseJson('Her:\n```json\n{"fixes":[{"i":3,"text":"x"}],"terms":[]}\n```').fixes, [{ i: 3, text: 'x' }]);
});

test('Tekstretter: Sonnet får ikke tvunget verktøyvalg (400), Haiku får det', async () => {
  const kropper = [];
  const lok = lager({ engine: 'claude', claudeKey: 'k' });
  let mottak;
  globalThis.chrome = { storage: { local: lok }, runtime: { onMessage: { addListener: (f) => { mottak = f; } }, onInstalled: { addListener() {} } }, offscreen: {} };
  const ekte = globalThis.fetch;
  globalThis.fetch = async (u, o) => { kropper.push(JSON.parse(o.body)); return new Response(JSON.stringify({ content: [{ type: 'text', text: '{"fixes":[{"i":0,"text":"hei"}],"terms":[]}' }] })); };
  try {
    await import(new URL('tekstretter/background.js', rot));
    const spor = () => new Promise((ok) => mottak({ type: 'correct', lines: [{ i: 0, text: 'hai' }] }, {}, ok));
    lok.data.claudeModel = 'claude-sonnet-5-5';
    assert.deepEqual((await spor()).fixes, [{ i: 0, text: 'hei' }]);
    lok.data.claudeModel = 'claude-haiku-5-5';
    await spor();
  } finally { globalThis.fetch = ekte; delete globalThis.chrome; }
  assert.deepEqual(kropper[0].tool_choice, { type: 'auto' });
  assert.equal(kropper[1].tool_choice.type, 'tool');
});

test('sponsor: en feil huskes ikke som «ingen sponsorer»', async () => {
  let kall = 0;
  const ur = [];
  const g = side('https://www.youtube.com/watch?v=abcdefghijk', {
    crypto: globalThis.crypto, TextEncoder, postMessage() {}, TV_SEND: async () => (++kall === 1 ? { feil: 'HTTP 503' } : []),
    setTimeout: (f, ms) => { ur.push([f, ms]); return 0; },
  });
  g.kjor('moduler/sponsor.js');
  const igjen = await til(() => ur.find(([, ms]) => ms === 20000));
  assert.equal(kall, 1);
  assert.ok(igjen, 'nytt forsøk er planlagt');
  igjen[0](); await til(() => kall === 2); await new Promise((r) => setTimeout(r, 50));
  assert.equal(kall, 2);
  assert.equal(ur.filter(([, ms]) => ms >= 20000).length, 1, 'ferdig når tjeneren har svart');
});

// «Er du over 18?»: en liten boks med tekst over en knapperad, slik funnene 25.12.2026 ble sett
async function alder(tekst, knapper, { dialog = false } = {}) {
  let lest = 0;
  const trykk = [];
  const g = side('https://x.no/', { HTMLHtmlElement: Object, getComputedStyle: () => ({ visibility: 'visible' }),
    setTimeout: (f) => setTimeout(f, 0), chrome: chromeStub({ 'tv.mas.alder': true }) });
  const nod = (innerText, parentElement, erDialog) => ({ innerText, parentElement, querySelector: () => null, matches: () => erDialog });
  const boks = nod(tekst + '\n' + knapper.join('\n'), g.document.body, dialog);
  const rad = nod(knapper.join('\n'), boks, false);
  const els = knapper.map((t) => ({ innerText: t, parentElement: rad, getClientRects: () => [1], getAttribute: () => null, click: () => trykk.push(t) }));
  g.document.querySelectorAll = () => { lest++; return els; };
  g.kjor('kjerne/innstillinger.js', 'moduler/alder.js');
  await til(() => lest > 0);
  return trykk[0] ?? null;
}

test('over 18: trykker aldri når boksen gjelder noe annet enn alder og inngang', async () => {
  const faller = [
    ['Vil du slette mappa?', 'Ja, 18 stk'],
    ['Delete account?', 'Ja, 18 filer skal slettes'],
    ['Du har 18, vil du tømme papirkurven?', 'Ja'],
    ['Erase all 18+ photos?', 'Confirm'],
    ['Empty the trash? 18+ items', 'Confirm'],
    ['Publiser innlegget med NSFW-merke?', 'Bekreft'],
    ['Aldersgrense 18 år. Si opp medlemskapet ditt?', 'Ja'],
    ['18+ arrangement. Avlys arrangementet for alle deltakere?', 'Bekreft'],
    ['Block mature content on this account?', 'Confirm'],
    ['Vil du slette mappa?', 'Jeg er over 18'],
    ['Arkivere over 18 filer?', 'Ja, over 18'],
    ['Vil du ha 18 stk?', 'Ja, 18 stk'],
    ['NSFW. Meld deg av listen', 'Bekreft'],
    ['18+ innhold. Innlegget publiseres nå', 'Fortsett'],
  ];
  for (const [tekst, knapp] of faller) for (const dialog of [false, true])
    assert.equal(await alder(tekst, [knapp, 'Nei'], { dialog }), null, `${tekst} / ${knapp}`);
});

test('over 18: vanlige aldersspørsmål besvares fortsatt', async () => {
  const gaar = [
    ['Are you over 18?', 'Yes'],
    ['Er du over 18 år?', 'Ja'],
    ['Are you at least 18 years old and willing to see adult content?', 'Continue'],
    ['This website contains adult material. You must be at least 18 to enter.', 'Enter'],
    ['Har du fylt 18 år?', 'Ja, 18 år'],
    ['Age verification\nHow old are you?', 'I am 18 or older'],
    ['Velkommen', 'Jeg er over 18'],
    ['Aldersgrense 18 år. Vil du gå inn på siden?', 'Gå inn'],
  ];
  for (const [tekst, knapp] of gaar) assert.equal(await alder(tekst, [knapp, 'Nei'], { dialog: true }), knapp, `${tekst} / ${knapp}`);
});

test('tekst i felt: noen få tegn sletter ikke det som er reddet fra før', async () => {
  const lyttere = {};
  class Felt { constructor() { this.value = ''; this.tagName = 'TEXTAREA'; this.name = 'm'; } closest() { return null; } getAttribute() { return null; } }
  const chrome = chromeStub();
  chrome.storage.local.remove = (k) => { delete chrome.storage.local.data[k]; };
  const g = side('https://x.no/skjema', { chrome, HTMLTextAreaElement: Felt, scrollY: 0, setTimeout: (f) => setTimeout(f, 0) });
  const f = new Felt();
  g.document.addEventListener = (t, fn) => (lyttere[t] ||= []).push(fn);
  g.document.querySelectorAll = (s) => (s === 'TEXTAREA' ? [f] : []);
  g.document.documentElement.classList.toggle = () => {};
  g.kjor('kjerne/innstillinger.js', 'moduler/smaafiks.js');
  const k = 'tv-felt:https://x.no/skjema#m#0';
  chrome.storage.local.data[k] = { t: 'en lang tekst som ble reddet forrige gang', tid: Date.now() };
  const skriv = async (v) => { f.value = v; lyttere.input.forEach((l) => l({ target: f })); await new Promise((r) => setTimeout(r, 30)); };
  const gaaUt = async () => { lyttere.focusout.forEach((l) => l({ target: f })); await new Promise((r) => setTimeout(r, 30)); };
  await new Promise((r) => setTimeout(r, 30));
  await skriv('Hei');
  assert.ok(chrome.storage.local.data[k], 'står etter noen få tegn');
  await skriv(''); await gaaUt();
  assert.ok(chrome.storage.local.data[k], 'står etter tømt felt');
  await skriv('en helt ny tekst som er lang nok til å lagres');
  assert.match(chrome.storage.local.data[k].t, /helt ny/);
  await skriv('');
  assert.equal(chrome.storage.local.data[k], undefined, 'egen tekst som viskes ut, slettes');
});


test('YouTube-forsiden: visninger, kanaler og abonnementer', () => {
  const g = side('https://www.youtube.com/');
  g.addEventListener = () => {};
  g.kjor('kjerne/innstillinger.js', 'moduler/youtube-demp.js');
  const { tall, visninger, kanalNokkel, kanalerFra } = g.TV_YT_DEMP;
  for (const [t, n] of [['376K', 376000], ['1.2M views', 1200000], ['1,2 mill. visninger', 1200000], ['1 234 visninger', 1234], ['49,999 views', 49999],
    ['12k visninger', 12000], ['No views', 0], ['Ingen visninger', 0], ['376 thousand views', 376000], ['2w ago', 2], ['Linus', null]]) assert.equal(tall(t), n, t);
  assert.equal(visninger([['1.3K', '1.3 thousand views'], ['2d ago', '2 days ago']]), 1300);
  assert.equal(visninger([['2d ago', '2 days ago'], ['Scheduled', null]]), null);
  assert.equal(kanalNokkel('/@LinusTechTips/videos'), '/@linustechtips');
  assert.equal(kanalNokkel('/@Bl%C3%A5b%C3%A6r'), '/@blåbær');
  assert.equal(kanalNokkel('/channel/UCXuqSBlHAE6Xw-yeJA0Tunw'), 'UCXuqSBlHAE6Xw-yeJA0Tunw');
  assert.equal(kanalNokkel('/watch'), '');
  const k = { channelRenderer: { channelId: 'UCXuqSBlHAE6Xw-yeJA0Tunw', navigationEndpoint: { browseEndpoint: { canonicalBaseUrl: '/@LinusTechTips' } } } };
  const html = (o) => '<script>var ytInitialData = ' + JSON.stringify(o) + ';</script>';
  assert.deepEqual([...kanalerFra(html({ a: [k] })).nokler], ['UCXuqSBlHAE6Xw-yeJA0Tunw', '/@linustechtips']);
  assert.equal(kanalerFra(html({ a: [k, { continuationItemRenderer: {} }] })).komplett, false);
  assert.equal(kanalerFra('<html></html>'), null);
});

test('sponsor: ett trykk på Angre freder hele blokken', async () => {
  const lytt = {}, vindu = {}, bobler = [];
  const g = side('https://www.youtube.com/watch?v=abcdefghijk', { crypto: globalThis.crypto, TextEncoder, Uint8Array, postMessage() {},
    TV_SEND: async () => [{ videoID: 'abcdefghijk', segments: [
      { category: 'sponsor', segment: [100, 130], UUID: 'a' }, { category: 'sponsor', segment: [102, 128], UUID: 'b' }, { category: 'sponsor', segment: [400, 430], UUID: 'c' }] }],
    TV_BOBLE: (t, v) => bobler.push({ t, ...v }) });
  g.document.addEventListener = (n, f) => { lytt[n] = f; };
  g.addEventListener = (n, f) => { vindu[n] = f; };
  g.kjor('moduler/sponsor.js');
  // YouTube deler samme blokk i biter som ligger rett etter hverandre
  const yt = [[130, 150], [150, 170], [172, 190]].map(([fra, til]) => ({ fra, til }));
  vindu.message({ source: vm.runInContext('window', g), data: { 'tv-hopp-frem': { videoId: 'abcdefghijk', deler: yt } } });
  const v = new g.HTMLVideoElement(); v.duration = 1000; v.currentTime = 100.1;
  const spill = (til) => { for (; v.currentTime < til; v.currentTime += 0.25) { const f = v.currentTime; lytt.timeupdate({ target: v }); if (v.currentTime !== f) return f; } return null; };
  assert.ok(await til(() => { lytt.timeupdate({ target: v }); return bobler.length; }), 'hopper over blokken');
  while (spill(195) !== null); // hoppene som følger rett etter
  assert.ok(bobler.length >= 3);
  bobler.at(-1).vedKnapp();
  assert.ok(Math.abs(v.currentTime - 100.1) < 0.01, 'Angre går til der han var');
  const n = bobler.length;
  assert.equal(spill(399), null, 'hele blokken spilles uten nye hopp');
  assert.equal(bobler.length, n);
  assert.notEqual(spill(405), null, 'neste sponsor hoppes fortsatt over');
});

test('sponsor: punktet Tor velger på tidslinja vinner over hoppingen', async () => {
  const lytt = {}, bobler = [];
  const g = side('https://www.youtube.com/watch?v=abcdefghijk', { crypto: globalThis.crypto, TextEncoder, Uint8Array, postMessage() {},
    TV_SEND: async () => [{ videoID: 'abcdefghijk', segments: [{ category: 'sponsor', segment: [100, 130], UUID: 'a' }, { category: 'sponsor', segment: [400, 430], UUID: 'c' }] }],
    TV_BOBLE: (t, v) => bobler.push({ t, ...v }) });
  const v = new g.HTMLVideoElement(); Object.assign(v, { duration: 1000, currentTime: 50 });
  g.document.addEventListener = (n, f) => { lytt[n] = f; };
  g.document.querySelector = (q) => (q === '#movie_player video' ? v : null);
  g.kjor('moduler/sponsor.js');
  await new Promise((r) => setTimeout(r, 100));
  const tikk = (t) => { v.currentTime = t; lytt.timeupdate({ target: v }); return v.currentTime; };
  const linje = { closest: (q) => q.includes('ytp-progress-bar-container') || null };
  // uten tidslinja (piltast): hoppes som før
  v.currentTime = 110; lytt.seeking({ target: v });
  assert.equal(tikk(110), 130);
  // drar forbi det første innslaget og slipper midt i det andre
  lytt.pointerdown({ button: 0, target: linje });
  v.currentTime = 110; lytt.seeking({ target: v }); assert.equal(tikk(110), 110, 'hopper ikke mens han drar');
  v.currentTime = 415; lytt.seeking({ target: v }); lytt.pointerup({});
  for (let t = 415; t < 435; t++) assert.equal(tikk(t), t);
  assert.equal(tikk(105), 130, 'innslaget han bare dro forbi, hoppes fortsatt over');
  // vanlig klikk: hoppet kommer etter at knappen er sluppet
  lytt.pointerdown({ button: 0, target: linje }); lytt.pointerup({}); v.currentTime = 120; lytt.seeking({ target: v });
  assert.equal(tikk(121), 121);
});
