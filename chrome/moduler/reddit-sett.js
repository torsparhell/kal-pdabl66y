// Bakgrunnsdelen av Reddit-modulen (Tor 19.12.2026): registeret over innlegg Tor har sett, og fingeravtrykk av bildene.
// Importeres av bakgrunn.js. Innholdsskriptet moduler/reddit.js spør hit.
//
// Registeret ligger i Supabase (tabellen reddit_sett, Edge-funksjonen reddit-sett) fra 19.12.2026, så Claude kan sjekke
// det og alle Chrome-kontoene deler det. IndexedDB «tv-reddit» er en kopi i nettleseren, så oppslag går uten nett.
// Nøkkelen (Tors private, aldri i repoet): chrome.storage.local «tv.reddit.nokkel» eller fila reddit-nokkel.txt i
// utviklerkopien. Uten nøkkel virker alt som før, bare lokalt. Reddits egen Hide brukes i tillegg (fra reddit.js).
// Plass: ca. 60 byte per innlegg – 300 000 innlegg er rundt 20 MB. Ingen KI og ingen kostnad.
//
// Fingeravtrykk: dHash, 64 bit regnet fra miniatyrbildet (9×8 gråtoner, lys/mørk mellom naboer). Samme bilde lastet
// opp på nytt, med nytt navn, litt annen komprimering eller størrelse, gir nesten samme tall. Like nok = høyst
// LIKHET bit forskjellige. Ensfargede bilder (nesten bare 0 eller 1) lagres uten avtrykk, ellers blir alt likt.

const DB_NAVN = 'tv-reddit';
const LIKHET = 5;
const UTEN_AVTRYKK = 0xffffffff; // hi-verdi som betyr «ikke noe avtrykk»

let klar = null;
const ider = new Set();
const urler = new Map();       // normalisert lenke → id
let hi = new Uint32Array(4096), lo = new Uint32Array(4096), antall = 0;
let avtrykkId = [];            // id for hvert fingeravtrykk, samme rekkefølge som hi/lo
const avtrykkFor = new Map();  // miniatyr-URL → [hi, lo] | null (bare i minnet)

function apne() {
  return new Promise((ok, feil) => {
    const r = indexedDB.open(DB_NAVN, 1);
    r.onupgradeneeded = () => r.result.createObjectStore('sett', { keyPath: 'id' });
    r.onsuccess = () => ok(r.result);
    r.onerror = () => feil(r.error);
  });
}

function leggIMinnet(rad) {
  ider.add(rad.id);
  if (rad.u) urler.set(rad.u, rad.id);
  if (rad.hi !== undefined && rad.hi !== UTEN_AVTRYKK) {
    if (antall === hi.length) {
      const nh = new Uint32Array(hi.length * 2), nl = new Uint32Array(hi.length * 2);
      nh.set(hi); nl.set(lo); hi = nh; lo = nl;
    }
    hi[antall] = rad.hi; lo[antall] = rad.lo; avtrykkId[antall] = rad.id; antall++;
  }
}

function last() {
  if (!klar) {
    klar = apne().then((db) => new Promise((ok, feil) => {
      const t = db.transaction('sett').objectStore('sett').openCursor();
      t.onsuccess = () => {
        const c = t.result;
        if (!c) return ok(db);
        leggIMinnet(c.value);
        c.continue();
      };
      t.onerror = () => feil(t.error);
    }));
    klar.catch(() => { klar = null; });
  }
  return klar;
}

const bits = (x) => { x -= (x >>> 1) & 0x55555555; x = (x & 0x33333333) + ((x >>> 2) & 0x33333333); return (((x + (x >>> 4)) & 0x0f0f0f0f) * 0x01010101) >>> 24; };

function likSett(a) {
  if (!a) return null;
  const [h, l] = a;
  for (let i = 0; i < antall; i++) if (bits(hi[i] ^ h) + bits(lo[i] ^ l) <= LIKHET) return avtrykkId[i] || '?';
  return null;
}

// ---------- Supabase ----------
const FN = 'https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/reddit-sett';
const PUB = 'sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH';
let nokkelKlar = null;
function nokkel() {
  if (!nokkelKlar) nokkelKlar = (async () => {
    const d = await chrome.storage.local.get('tv.reddit.nokkel');
    if (d['tv.reddit.nokkel']) return String(d['tv.reddit.nokkel']).trim();
    try { const r = await fetch(chrome.runtime.getURL('reddit-nokkel.txt'), { cache: 'no-store' }); if (r.ok) return (await r.text()).trim(); } catch (e) { /* */ }
    return '';
  })();
  return nokkelKlar;
}
async function server(kropp) {
  const n = await nokkel();
  if (!n) return null;
  const r = await fetch(FN, { method: 'POST', headers: { 'content-type': 'application/json', 'x-tv-nokkel': n, apikey: PUB }, body: JSON.stringify(kropp),
    signal: AbortSignal.timeout(15000) }); // henger tjeneren, skal ikke innleggene vente på den
  if (!r.ok) throw new Error('reddit-sett ' + r.status);
  return r.json();
}
let sistHentet = 0, henter = null;
// Nye rader fra serveren (også fra de andre Chrome-ene) inn i minnet og kopien, høyst én gang i minuttet.
function synk(db) {
  if (henter || Date.now() - sistHentet < 60e3) return henter || Promise.resolve();
  henter = (async () => {
    try {
      let etter = (await chrome.storage.local.get('tv.reddit.synk'))['tv.reddit.synk'] || null;
      for (let n = 0; n < 100; n++) {
        const svar = await server({ handling: 'hent', etter });
        if (!svar) break;
        const nye = (svar.rader || []).filter((r) => !ider.has(r.id)).map((r) => ({ id: r.id, u: r.u || undefined, t: Date.parse(r.t),
          hi: r.hi == null ? UTEN_AVTRYKK : r.hi, lo: r.lo == null ? 0 : r.lo }));
        nye.forEach(leggIMinnet);
        if (nye.length) await skrivLokalt(db, nye);
        if (svar.rader && svar.rader.length) { etter = svar.rader[svar.rader.length - 1].t; await chrome.storage.local.set({ 'tv.reddit.synk': etter }); }
        if (!svar.neste) break;
      }
      // Første gang: det som bare lå lokalt fra før 19.12.2026, lastes opp.
      if (!(await chrome.storage.local.get('tv.reddit.lastetOpp'))['tv.reddit.lastetOpp'] && await nokkel()) {
        const alle = await new Promise((ok) => { const r = db.transaction('sett').objectStore('sett').getAll(); r.onsuccess = () => ok(r.result || []); r.onerror = () => ok([]); });
        for (let i = 0; i < alle.length; i += 500) {
          await server({ handling: 'lagre', rader: alle.slice(i, i + 500).map((r) => ({ id: r.id, u: r.u,
            hi: r.hi === UTEN_AVTRYKK ? null : r.hi, lo: r.hi === UTEN_AVTRYKK ? null : r.lo })) });
        }
        await chrome.storage.local.set({ 'tv.reddit.lastetOpp': true });
      }
      // Det som ikke kom fram sist (uten nett), sendes nå.
      const ute = (await chrome.storage.local.get('tv.reddit.ute'))['tv.reddit.ute'] || [];
      // Tjeneren tar høyst 500 per kall (25.12.2026: resten av en lang kø ble slettet uten å være sendt).
      for (let i = 0; i < ute.length; i += 500) await server({ handling: 'lagre', rader: ute.slice(i, i + 500) });
      if (ute.length) {
        // Det som kom i køen mens vi sendte, blir stående til neste gang.
        const sendt = new Set(ute.map((r) => r.id));
        const rest = ((await chrome.storage.local.get('tv.reddit.ute'))['tv.reddit.ute'] || []).filter((r) => !sendt.has(r.id));
        if (rest.length) await chrome.storage.local.set({ 'tv.reddit.ute': rest });
        else await chrome.storage.local.remove('tv.reddit.ute');
      }
      sistHentet = Date.now();
    } catch (e) { console.error('[Tors verktøy] Reddit-registeret i Supabase', e); sistHentet = Date.now(); }
    finally { henter = null; }
  })();
  return henter;
}
function skrivLokalt(db, rader) {
  return new Promise((ok, feil) => {
    const tx = db.transaction('sett', 'readwrite');
    const s = tx.objectStore('sett');
    rader.forEach((r) => s.put(r));
    tx.oncomplete = ok;
    tx.onerror = () => feil(tx.error);
  });
}

// Lenker til bilder og video hos andre (imgur, youtube …) sammenlignes på adressen. Innlegg som peker på seg selv
// (tekstinnlegg, galleri, v.redd.it-video uten miniatyr) har ingen nyttig adresse.
function normUrl(url) {
  try {
    const u = new URL(url, 'https://old.reddit.com');
    const vert = u.hostname.replace(/^(www|old|new|m|i)\./, '');
    if (/(^|\.)reddit\.com$/.test(vert) || vert === 'redd.it' && !u.pathname.match(/\.\w{3,4}$/)) return '';
    if (/(^|\.)youtube\.com$/.test(vert) && u.searchParams.get('v')) return 'youtu.be/' + u.searchParams.get('v');
    return (vert + u.pathname).replace(/\/+$/, '').toLowerCase();
  } catch (e) { return ''; }
}

async function avtrykk(miniatyr) {
  if (!miniatyr) return null;
  if (avtrykkFor.has(miniatyr)) return avtrykkFor.get(miniatyr);
  let svar = null;
  try {
    const r = await fetch(miniatyr, { credentials: 'omit', cache: 'force-cache' });
    if (r.ok) {
      const bilde = await createImageBitmap(await r.blob());
      const c = new OffscreenCanvas(9, 8);
      const g = c.getContext('2d');
      g.drawImage(bilde, 0, 0, 9, 8);
      bilde.close && bilde.close();
      const p = g.getImageData(0, 0, 9, 8).data;
      const gra = [];
      for (let i = 0; i < 72; i++) gra.push(p[i * 4] * 0.299 + p[i * 4 + 1] * 0.587 + p[i * 4 + 2] * 0.114);
      let h = 0, l = 0, en = 0;
      for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) {
        const bit = gra[y * 9 + x] > gra[y * 9 + x + 1] ? 1 : 0;
        const n = y * 8 + x;
        en += bit;
        if (n < 32) h = (h | (bit << n)) >>> 0; else l = (l | (bit << (n - 32))) >>> 0;
      }
      if (en >= 6 && en <= 58) svar = [h, l];
    }
  } catch (e) { /* bildet kom ikke: sammenlign uten */ }
  if (avtrykkFor.size > 5000) avtrykkFor.clear();
  avtrykkFor.set(miniatyr, svar);
  return svar;
}

// innlegg: [{ id, url, miniatyr }] → { skjul: [{ id, grunn: 'sett' | 'duplikat' }] }
export async function redditSjekk(innlegg) {
  const db = await last();
  await synk(db);
  const skjul = [];
  await Promise.all((innlegg || []).slice(0, 200).map(async (p) => {
    if (ider.has(p.id)) return skjul.push({ id: p.id, grunn: 'sett' });
    const u = normUrl(p.url);
    if (u && urler.has(u)) return skjul.push({ id: p.id, grunn: 'duplikat', av: urler.get(u) });
    const av = likSett(await avtrykk(p.miniatyr));
    if (av) skjul.push({ id: p.id, grunn: 'duplikat', av });
  }));
  return { skjul };
}

// innlegg: [{ id, url, miniatyr }] → lagres som sett
export async function redditSett(innlegg) {
  const db = await last();
  const rader = [];
  // Id-ene inn i minnet med en gang, før fingeravtrykkene hentes (det tar tid), så en sjekk som kommer samtidig
  // ser dem (Tor 19.12.2026: samme innlegg kom igjen fem ganger).
  const nye = (innlegg || []).slice(0, 200).filter((p) => p.id && !ider.has(p.id));
  nye.forEach((p) => ider.add(p.id));
  for (const p of nye) {
    const a = await avtrykk(p.miniatyr);
    const rad = { id: p.id, u: normUrl(p.url) || undefined, t: Date.now(),
      hi: a ? a[0] : UTEN_AVTRYKK, lo: a ? a[1] : 0 };
    leggIMinnet(rad);
    rader.push({ ...rad, tittel: p.tittel, sub: p.sub, grunn: p.grunn, av: p.av });
  }
  if (rader.length) {
    await skrivLokalt(db, rader.map(({ id, u, t, hi: h, lo: l }) => ({ id, u, t, hi: h, lo: l })));
    const tilServer = rader.map((r) => ({ id: r.id, u: r.u, hi: r.hi === UTEN_AVTRYKK ? null : r.hi, lo: r.hi === UTEN_AVTRYKK ? null : r.lo,
      tittel: r.tittel, sub: r.sub, grunn: r.grunn, duplikat_av: r.av }));
    try { await server({ handling: 'lagre', rader: tilServer }); }
    catch (e) {
      const d = await chrome.storage.local.get('tv.reddit.ute');
      await chrome.storage.local.set({ 'tv.reddit.ute': (d['tv.reddit.ute'] || []).concat(tilServer).slice(-2000) });
    }
  }
  return { lagret: rader.length, totalt: ider.size };
}

export async function redditAntall() {
  await last();
  return { totalt: ider.size };
}

// Er bildet et lyst «dokument» (skjermbilde av tekst, tweet, notat)? Andelen nesten hvite, grå piksler.
// Bilder med farger (foto) får > 0,6 bare når de er nesten helt hvite.
const lyshetFor = new Map();
export async function redditLyshet(url) {
  if (!/^https:/.test(String(url || ''))) return { hvit: 0 };
  if (lyshetFor.has(url)) return lyshetFor.get(url);
  let hvit = 0, farge = 0, lys = 0;
  try {
    const r = await fetch(url, { credentials: 'omit', cache: 'force-cache' });
    if (r.ok) {
      const bilde = await createImageBitmap(await r.blob());
      const c = new OffscreenCanvas(32, 32);
      const g = c.getContext('2d');
      g.drawImage(bilde, 0, 0, 32, 32);
      bilde.close && bilde.close();
      const p = g.getImageData(0, 0, 32, 32).data;
      let n = 0;
      for (let i = 0; i < p.length; i += 4) {
        const mx = Math.max(p[i], p[i + 1], p[i + 2]), mn = Math.min(p[i], p[i + 1], p[i + 2]);
        if (mn > 215 && mx - mn < 25) n++;
        if (mx - mn > 40) farge++;
        lys += p[i] * 0.299 + p[i + 1] * 0.587 + p[i + 2] * 0.114;
      }
      hvit = n / 1024; farge /= 1024; lys /= 1024;
    }
  } catch (e) { /* */ }
  if (lyshetFor.size > 2000) lyshetFor.clear();
  const svar = { hvit, farge, lys };
  lyshetFor.set(url, svar);
  return svar;
}

// Oppsummering av en artikkel (Tor 19.12.2026: Skydance-nyheten). Gjøres i det skjulte dokumentet til Tekstretter,
// som kan bruke DOMParser og Chromes innebygde Summarizer. Én om gangen, husket i minnet.
const sammendragFor = new Map();
let sammendragKo = Promise.resolve();
export function redditSammendrag(url) {
  if (!/^https?:/.test(String(url || ''))) return Promise.resolve({ feil: 'ugyldig adresse' });
  if (sammendragFor.has(url)) return sammendragFor.get(url);
  const jobb = sammendragKo.then(async () => {
    await globalThis.TV_OFFSCREEN();
    return (await chrome.runtime.sendMessage({ target: 'offscreen', type: 'sammendrag', url })) || { feil: 'intet svar' };
  });
  sammendragKo = jobb.catch(() => {});
  const svar = jobb.catch((e) => ({ feil: String((e && e.message) || e) }));
  if (sammendragFor.size > 300) sammendragFor.clear();
  sammendragFor.set(url, svar);
  return svar;
}

export async function redditDiagnose(info) {
  try { return (await server({ handling: 'diagnose', versjon: chrome.runtime.getManifest().version, info })) || { feil: 'ingen nøkkel' }; }
  catch (e) { return { feil: String(e) }; }
}

export const _test = { bits, normUrl, likSett, leggIMinnet };
