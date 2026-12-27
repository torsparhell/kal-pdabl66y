// Slipper Chrome-utvidelsen «Tors verktøy» inn til Lokal KI – og bare den, og bare til retting av teksting.
// Egen dør under /api/utvidelse/: den ser aldri samtaler, filer, verktøy eller resten av API-et. Se INNKOBLING.md.
// Grense: et program på PC-en, eller en annen utvidelse med rett til å skrive om hoder, kan forfalske Origin. Slike har
// alt tilgang til hele Lokal KI, så døra gir dem ikke noe nytt. Teksting fra YouTube er ukjent tekst: modellen får ingen verktøy.
//   POST /api/utvidelse/modeller  -> { modeller:[{id,navn,gb,lastet}] }
//   POST /api/utvidelse/retting   { modell?, system, bruker, skjema } -> { tekst, modell }
//   POST /api/utvidelse/slipp     laster ut modellen denne døra selv lastet inn
import fs from 'node:fs';
import path from 'node:path';

const NAVN = 'Tors verktøy';
const ID = /^[a-p]{32}$/;
const KONTEKST = 8192;
const SAMTIDIGE = 3; // flere faner på en gang får beskjed om at den er opptatt

const lesJson = f => { try { return JSON.parse(fs.readFileSync(f, 'utf8').replace(/^\uFEFF/, '')); } catch { return null; } };
const mapper = d => { try { return fs.readdirSync(d, { withFileTypes: true }).filter(x => x.isDirectory()).map(x => x.name); } catch { return []; } };

/** ID-ene til installerte utvidelser som heter «Tors verktøy» i Chrome på denne PC-en (fra butikken eller lastet fra mappe). */
export function finnIder(brukerdata) {
  const ut = new Set();
  if (!brukerdata) return ut;
  for (const profil of mapper(brukerdata)) {
    if (profil !== 'Default' && !/^Profile \d+$/.test(profil)) continue;
    const p = path.join(brukerdata, profil);
    for (const id of mapper(path.join(p, 'Extensions'))) {
      if (ID.test(id) && mapper(path.join(p, 'Extensions', id)).some(v => {
        const m = lesJson(path.join(p, 'Extensions', id, v, 'manifest.json'));
        return m?.name === NAVN && /^https:\/\/clients2\.google\.com\//.test(m.update_url || '');
      })) ut.add(id);
    }
    // «Last inn upakket»: mappa ligger hvor som helst, og stien står i innstillingsfilene til Chrome.
    for (const fil of ['Secure Preferences', 'Preferences']) {
      for (const [id, e] of Object.entries(lesJson(path.join(p, fil))?.extensions?.settings || {})) {
        if (ID.test(id) && e?.location === 4 && typeof e.path === 'string' && lesJson(path.join(e.path, 'manifest.json'))?.name === NAVN) ut.add(id);
      }
    }
  }
  return ut;
}

const erLoopback = a => a === '::1' || /^(::ffff:)?127\./.test(a || '');

/**
 * d = { port, rot, brukerdata?, Feil, somFeil, oppstart, lesKropp, json, modeller(), erNedlastet(m), bareInkognito(m),
 *       lastet (Map), medModell, strom, samle, lastUt(id), loggFeil }
 */
export function lagUtvidelse(d) {
  const brukerdata = d.brukerdata ?? (process.env.LOCALAPPDATA && path.join(process.env.LOCALAPPDATA, 'Google', 'Chrome', 'User Data'));
  const verter = new Set([`localhost:${d.port}`, `127.0.0.1:${d.port}`]);
  let ider = new Set(), lestTid = 0;
  const vaare = new Map(); // modeller denne døra lastet inn: id -> { l, brukt } etter vårt siste svar
  let aktive = 0;

  function tillatte() {
    if (Date.now() - lestTid > 60000) {
      lestTid = Date.now();
      ider = finnIder(brukerdata);
      const fast = lesJson(path.join(d.rot, 'utvidelse.json'))?.id; // nødutvei om søket ikke finner den
      if (ID.test(fast || '')) ider.add(fast);
    }
    return ider;
  }

  // Alt må stemme: kallet kommer fra PC-en selv, ikke videresendt, fra nettopp vår utvidelse.
  // En nettside kan ikke sette Origin selv. Bare POST: da sender Chrome alltid Origin.
  function sjekk(req) {
    const h = req.headers;
    const nei = (kode, tekst) => { throw new d.Feil(403, kode, tekst); };
    if (!verter.has(String(h.host || '').toLowerCase()) || !erLoopback(req.socket?.remoteAddress)) nei('FEIL_VERT', 'Bare localhost.');
    if (Object.keys(h).some(n => n.startsWith('tailscale') || n.startsWith('x-forwarded') || n === 'forwarded')) nei('FALSK_LOKAL', 'Bare fra denne PC-en.');
    if (req.method !== 'POST') nei('METODE', 'Går ikke.');
    if (h['x-lokalki'] !== '1') nei('MANGLER_HODE', 'Mangler hodet X-LokalKI.');
    const id = /^chrome-extension:\/\/([a-p]{32})$/.exec(h.origin || '')?.[1];
    if (!id || !tillatte().has(id)) nei('FEIL_UTVIDELSE', 'Bare for utvidelsen «Tors verktøy».');
  }

  // modeller.json har ikke størrelse i GB; den regnes av filene.
  const gb = m => Math.round((m.filer || []).reduce((s, f) => s + (f.bytes || 0), 0) / 1e8) / 10;
  const kandidater = () => d.modeller().filter(m => m.type === 'tekst' && !d.bareInkognito(m) && d.erNedlastet(m));

  function velg(onsket) {
    const k = kandidater();
    if (onsket) { const m = k.find(x => x.id === onsket); if (m) return m; }
    // En som alt ligger inne, ellers den minste (skåner skjermkortet).
    const m = k.find(x => d.lastet.get(x.id)?.status === 'klar') || [...k].sort((a, b) => !!a.egen - !!b.egen || gb(a) - gb(b))[0];
    if (!m) throw new d.Feil(409, 'IKKE_LASTET_NED', 'Ingen modell er lastet ned i Lokal KI.');
    return m;
  }

  async function retting(req, res) {
    const k = (await d.lesKropp(req, 2e5)) || {};
    const tekst = (v, maks) => typeof v === 'string' && v.length > 0 && v.length <= maks;
    if (!tekst(k.system, 8000) || !tekst(k.bruker, 40000) || !k.skjema || typeof k.skjema !== 'object' || JSON.stringify(k.skjema).length > 4000) throw new d.Feil(400, 'UGYLDIG', 'Mangler tekst eller format.');
    const m = velg(k.modell);
    const l0 = d.lastet.get(m.id);
    const nok = l0 && l0.kontekst >= KONTEKST;
    const kontekst = nok ? undefined : m.kontekstvalg.find(x => x.tokens >= KONTEKST)?.tokens;
    const ac = new AbortController();
    res.on('close', () => { if (!res.writableFinished) ac.abort(new d.Feil(499, 'AVBRUTT', 'Svaret ble stoppet.')); });
    const kropp = {
      messages: [{ role: 'system', content: k.system }, { role: 'user', content: k.bruker }],
      stream: true, temperature: 0, max_tokens: 3000,
      response_format: { type: 'json_schema', json_schema: { name: 'caption_fixes', strict: true, schema: k.skjema } },
      chat_template_kwargs: { enable_thinking: false }, reasoning_effort: 'low', // «low» er det laveste gpt-oss har
    };
    if (aktive >= SAMTIDIGE) throw new d.Feil(409, 'OPPTATT', 'Lokal KI retter allerede i flere faner.');
    // Bare en modell vi lastet selv regnes som vår, og bare så lenge ingen andre har brukt den siden sist.
    const v = vaare.get(m.id), fortsattVaar = !!v && v.l === l0 && l0._brukt === v.brukt;
    if (v && !fortsattVaar) vaare.delete(m.id);
    let brukt = null;
    aktive++;
    try {
      // Ingen bytt: utvidelsen kaster aldri ut en modell Tor bruker. Da svarer døra KREVER_BYTTE.
      const svar = await d.medModell(m.id, { kontekst, signal: ac.signal }, (l, signal) => { brukt = l; return d.samle(d.strom(m, l, kropp, signal)); });
      d.json(res, { tekst: svar.tekst, modell: m.id });
    } finally {
      aktive--;
      // medModell har nå satt _brukt. Brukes modellen av andre etterpå, endres den, og da lar vi modellen ligge.
      if (brukt && (!l0 || fortsattVaar) && !brukt._aktive.size) vaare.set(m.id, { l: brukt, brukt: brukt._brukt });
    }
  }

  async function slipp(res) {
    if (!aktive) for (const [id, v] of [...vaare]) {
      const l = d.lastet.get(id);
      vaare.delete(id);
      if (l && l === v.l && l._brukt === v.brukt && !l.holdLastet && !l._aktive.size) await d.lastUt(id);
    }
    d.json(res, { ok: true });
  }

  /** Gir false når adressen ikke er vår. Ellers er kallet besvart (også med feil). */
  return async function utvidelse(req, res) {
    const p = new URL(req.url, 'http://localhost').pathname;
    if (!p.startsWith('/api/utvidelse/')) return false;
    try {
      sjekk(req);
      await d.oppstart;
      if (p === '/api/utvidelse/modeller') d.json(res, { modeller: kandidater().map(m => ({ id: m.id, navn: m.navn, gb: gb(m), lastet: d.lastet.get(m.id)?.status === 'klar' })) });
      else if (p === '/api/utvidelse/retting') await retting(req, res);
      else if (p === '/api/utvidelse/slipp') await slipp(res);
      else throw new d.Feil(404, 'UKJENT', 'Ukjent adresse.');
    } catch (e) {
      const f = d.somFeil(e);
      if (f.status >= 500) d.loggFeil(f.json);
      if (!res.headersSent && !res.destroyed) d.json(res, { feil: { ...f.json, ...f.ekstra } }, f.status);
    }
    return true;
  };
}
