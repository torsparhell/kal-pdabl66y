// ==UserScript==
// @name         TOPAS-skall
// @description  Kompakt mobilvisning av dagsverk, sanntid og sirkulærer i TOPAS
// @version      0.8.0
// @match        https://tog.personell.vy.no/*
// @match        https://tog.personell.vy.no/
// @run-at       document-idle
// @inject-into  page
// @noframes
// ==/UserScript==

(function () {
  let lastMainHtml = '';   // det som sist ble tegnet i hovedfeltet (render)
  let wbMemo = { plan: undefined, v: null }, adMemo = { plan: undefined, v: null };   // workBlocks/allDrives
// SharePoint-området legges inn i appen (Innstillinger → Interne adresser), ikke i koden
const SP_SITE = () => (window.__jobbOppsett || {}).sp || '';
const SP_URL = () => (window.__jobbOppsett || {}).spUrl || 'https://nsbas.sharepoint.com';
  'use strict';
  if (window.__topasSkall) return;
  window.__topasSkall = true;

  const OFF_KEY = 'topas-skall-av';
  const TZ = 'Europe/Oslo';

  // ---------- hjelpere ----------
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  // Én formatterer for klokkeslett og én for dag, laget én gang: før ble det laget en ny for hvert klokkeslett,
  // flere hundre per tegning av togsiden (feiljakt 22.12.2026). Samme tekst som før, også for ugyldige datoer.
  const HM_FMT = new Intl.DateTimeFormat('nb-NO', { hour: '2-digit', minute: '2-digit', timeZone: TZ });
  const DAG_FMT = new Intl.DateTimeFormat('nb-NO', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' });
  const fmt = (f, iso) => { const d = new Date(iso); return isNaN(d) ? 'Invalid Date' : f.format(d); };
  const hm = (iso) => (iso ? fmt(HM_FMT, iso) : '');
  const dayLabel = (iso) => (iso ? fmt(DAG_FMT, iso) : '');
  const isoDate = (iso) => (iso || '').slice(0, 10);
  const shortName = (n) => String(n || '').replace(/\s+stasjon$/i, '').replace(/\s+godsterminal$/i, '');
  const dur = (a, b) => { const m = Math.round((new Date(b) - new Date(a)) / 60000); return m > 0 ? `${Math.floor(m / 60)} t ${m % 60} m` : ''; };
  const fmtDelay = (d) => (d == null ? '' : d === 0 ? '0' : d > 0 ? '+' + d : '−' + Math.abs(d));
  const trainNo = (s) => String(s || '').replace(/\D/g, '');
  const now = () => Date.now();

  async function api(path) {
    const r = await fetch(path, { credentials: 'same-origin', cache: 'no-store', headers: { accept: 'application/json' }, signal: AbortSignal.timeout(20000) });
    if (!r.ok) throw new Error(path + ' ' + r.status);
    const ct = r.headers.get('content-type') || '';
    if (!ct.includes('json')) throw new Error(path + ' ikke JSON');
    return r.json();
  }


  // ---------- telefonliste ----------
  // I appen Jobb kommer telefonlisten fra appen selv (importert fil), ikke fra skriptet.
  const PHONEBOOK = String(window.__jobbTlf || '').trim().split('\n').filter(Boolean).map((l) => { const [ln, fn, tel, depot] = l.split(';'); return { ln, fn, tel, depot }; });
  const norm = (s) => String(s || '').toLowerCase().normalize('NFKC').replace(/ö/g, 'ø').replace(/[éè]/g, 'e').replace(/ä/g, 'æ').replace(/[.\-]/g, ' ').replace(/\s+/g, ' ').trim();
  // Finn telefonnummer for et navn fra TOPAS (fornavn kan ha flere ledd, liste kan ha forkortelser)
  // Telefonlista normaliseres én gang, og svaret huskes per navn: før ble hele lista normalisert på nytt for hver
  // kollega ved hver tegning (feiljakt 22.12.2026). Lista endres ikke mens siden står (den kommer med siden).
  const TLF_NORM = PHONEBOOK.map((p) => { const ln = norm(p.ln); return { p, ln, lnT: ln.split(' '), fnT: norm(p.fn).split(' ').filter(Boolean) }; });
  const tlfMemo = new Map();
  function lookupPhone(firstName, lastName) {
    const k = String(firstName) + '\u0000' + String(lastName);
    if (!tlfMemo.has(k)) tlfMemo.set(k, lookupPhoneBeregn(firstName, lastName));
    return tlfMemo.get(k);
  }
  function lookupPhoneBeregn(firstName, lastName) {
    const ln = norm(lastName), lnT = ln.split(' '), fnTokens = norm(firstName).split(' ').filter(Boolean);
    const cands = TLF_NORM.filter((n) => n.ln === ln || n.lnT.includes(ln) || lnT.includes(n.ln)).map((n) => n.p);
    if (!cands.length) return null;
    const fnAv = new Map(TLF_NORM.map((n) => [n.p, n.fnT]));
    const score = (p) => { const t = fnAv.get(p); if (t[0] && t[0] === fnTokens[0]) return 2; return t.some((x) => x.length > 1 && fnTokens.includes(x)) ? 1 : 0; };
    const ranked = cands.map((p) => ({ p, s: score(p) })).filter((x) => x.s > 0).sort((a, b) => b.s - a.s);
    if (!ranked.length) return null;
    if (ranked.length > 1 && ranked[0].s === ranked[1].s) return null; // tvetydig: ikke gjett
    return ranked[0].p;
  }

  // ---------- Jobb-appen ----------
  // I appen er Dagsverk, Tog og Sirkulærer egne faner (egne nettvinduer). Appen setter
  // window.__jobbView før skriptet starter; da låses visningen og skallets egen meny skjules.
  const APP = typeof window.__jobbView === 'string' ? window.__jobbView : null;
  const toApp = (msg) => { try { window.webkit.messageHandlers.jobb.postMessage(msg); return true; } catch (e) { return false; } };
  // iPhone-appen (12.12.2026) viser selv tittel, dagbytte, oppdater-knapp og søk etter tognummer i systemets
  // linjer, og setter window.__jobbNativ. Da tegner ikke skallet det samme en gang til. Android setter det ikke.
  const NATIV = !!APP && window.__jobbNativ === true;
  let lastTopp = '';
  const meldTopp = (o) => { const k = JSON.stringify(o); if (k !== lastTopp) { lastTopp = k; toApp({ topp: o }); } };

  // Dagens dato i Norge. TOPAS sin «curr» kan være neste dagsverk når dagens er ferdig.
  const osloToday = () => new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Oslo' });
  const relLabel = (iso) => {
    if (!iso) return '';
    const d = Math.round((Date.parse(isoDate(iso)) - Date.parse(osloToday())) / 86400000);
    return d === 0 ? 'I dag' : d === -1 ? 'I går' : d === 1 ? 'I morgen' : dayLabel(iso);
  };
  const isToday = (p) => !!p && isoDate(p.date) === osloToday();

  // ---------- ATC-tabell ----------
  // Tallene står ikke i koden (repoet er offentlig, Tor 21.12.2026): appen legger tabellen Tor har limt inn under
  // Innstillinger → Interne adresser i window.__jobbOppsett.atc = { t, r, los, kilde }.
  // Lengde: still inn = hundre-meter (1–9). Tilsetningstid (T): etter lengde og bremsegruppe.
  // Retardasjon (R): etter bremseprosent og bremsegruppe. Største hastighet: km/t / 10.
  const ATC = () => (window.__jobbOppsett || {}).atc || null;
  const pad2 = (n) => String(n).padStart(2, '0'), pad3 = (n) => String(n).padStart(3, '0');
  function atc(v) {
    if (!v) return null;
    const g = /^G/i.test(v.bremsegruppe || '') ? 'G' : 'P';
    const out = { gruppe: g };
    if (v.sth) out.sth = pad2(Math.min(12, Math.floor(v.sth / 10)));
    if (v.lengde) {
      out.lengde = v.lengde > 900 ? null : String(Math.ceil(v.lengde / 100));
      const t = ((ATC() || {}).t || []).find((r) => v.lengde <= r[0]);
      out.t = t ? pad2(g === 'G' ? t[2] : t[1]) : null;
    }
    if (v.bremseprosent) {
      const r = ((ATC() || {}).r || []).find((x) => v.bremseprosent >= x[0] && v.bremseprosent <= x[1]);
      const val = r ? (g === 'G' ? r[3] : r[2]) : null;
      out.r = val == null ? null : pad3(val);
      if (v.bremseprosent > 142 && ATC()) out.r = pad3(104);
      if (v.bremseprosent < 30) out.rLav = true;
    }
    return out;
  }
  function atcTable() {
    const tab = ATC();
    if (!tab || !tab.t || !tab.r) return '<div class="atct"><b>ATC-tabellen er ikke lagt inn</b><br>Lim den inn én gang under Innstillinger → Interne adresser → ATC-tabell.</div>';
    const T = tab.t, R = tab.r, L = tab.los || [];
    const row = (c) => '<tr>' + c.map((x) => `<td>${x == null ? '' : esc(x)}</td>`).join('') + '</tr>';
    return `<div class="atct"><b>Tilsetningstid (T)</b><table><tr><th>Meter</th><th>P-R</th><th>G</th></tr>${T.map((r, i) => row([(i ? T[i - 1][0] + 1 : 1) + '–' + r[0], pad2(r[1]), pad2(r[2])])).join('')}</table>
      <b>Retardasjon (R)</b><table><tr><th>Brems-%</th><th>P-R</th><th>G</th></tr>${R.map((r) => row([r[0] === r[1] ? r[0] : r[0] + '–' + r[1], pad3(r[2]), r[3] == null ? '' : pad3(r[3])])).join('')}</table>
      <b>Løslokomotiv</b><table><tr><th>Type</th><th>Brutto</th><th>Dyn.</th><th>G</th><th>P</th><th>R</th><th>%P</th><th>%R</th></tr>${L.map(row).join('')}</table>
      <div class="xs mut"><b>Lengde:</b> still inn hundremeter (1–100 m = 1, 801–900 m = 9)<br><b>Største hastighet:</b> km/t ÷ 10 (10 = 01, 120 = 12)${tab.kilde ? '<br>' + esc(tab.kilde) : ''}</div></div>`;
  }

  // ---------- tilstand ----------
  const S = {
    view: APP || 'dag', day: 'curr', dayAuto: true, info: {}, showAtc: false, plan: null, planAt: 0,
    trains: {}, // key `${id}|${date}` -> { data, at }
    train: null, // { id, date }
    circs: null, circQ: '', circFilter: 'naa',
    events: null, eventsAt: 0,
    err: '', loading: false,
    steder: [], fido: null, prognose: (() => { try { return localStorage.getItem('jobb-prognose') || 'gronn'; } catch (e) { return 'gronn'; } })(), editTel: null, togMeny: false, togFane: 'sanntid', traffic: {}, // ansattnummer som får nytt telefonnummer nå
  };

  // Telefonnumre du selv legger inn. Lagres bare i Safari på denne telefonen.
  const TEL_KEY = 'topas-skall-tlf';
  const tels = (() => { try { return JSON.parse(localStorage.getItem(TEL_KEY) || '{}'); } catch (e) { return {}; } })();
  // Hurtigreferanse for skifting: sporet loket står i og sporet stammen står i, per tog og dato
  const SKIFT_KEY = 'jobb-skift';
  const skift = (() => { try { return JSON.parse(localStorage.getItem(SKIFT_KEY) || '{}'); } catch (e) { return {}; } })();
  const saveSkift = () => {
    // Rydd bort gamle tog (over 3 dager) ved hver lagring – før skjedde det bare i en handler ingen bruker lenger (feiljakt 12.12)
    const cut = new Date(Date.now() - 3 * 864e5).toISOString().slice(0, 10);
    for (const x of Object.keys(skift)) { const d = x.split('|').pop() || ''; if (/^\d{4}-\d{2}-\d{2}$/.test(d) && d < cut) delete skift[x]; }
    // Dagsverk og Tog er hvert sitt nettvindu med hver sin kopi i minnet: flett med det som alt er lagret,
    // ellers skrev de over hverandre (avkryssing og minimert skifteboks kom tilbake etter omstart)
    let ut = skift;
    try {
      const lagret = JSON.parse(localStorage.getItem(SKIFT_KEY) || '{}');
      ut = {};
      for (const k of Object.keys(lagret)) { const d = k.split('|').pop() || ''; if (!(/^\d{4}-\d{2}-\d{2}$/.test(d) && d < cut)) ut[k] = lagret[k]; }
      for (const k of Object.keys(skift)) ut[k] = { ...(ut[k] || {}), ...skift[k] };
    } catch (e) { ut = skift; }
    try { localStorage.setItem(SKIFT_KEY, JSON.stringify(ut)); } catch (e) { /* privat modus */ }
  };
  const saveTels = () => { try { localStorage.setItem(TEL_KEY, JSON.stringify(tels)); } catch (e) { /* privat modus */ } };
  const telHref = (n) => 'tel:' + String(n).replace(/[^\d+]/g, '');

  // ---------- stil ----------
  const CSS = `
  :host { all: initial; }
  * { box-sizing: border-box; }
  .app {
    --bg:#f3f6f5; --surf:#ffffff; --surf2:#e6eeeb; --hi:#d5ebe4; --line:#d3dfdb;
    --tx:#10201c; --mut:#4d615c; --dim:#6f827d; --acc:#0a6b58; --early:#0a6b58; --late:#a84d00;
    --warnbg:#fdf0dc; --warntx:#6b3d05; --you:#fff6c7; --youtx:#5b4a00; --badge:#ece3a3;
    position: fixed; inset: 0; z-index: 2147483000; background: var(--bg); color: var(--tx);
    font: 400 14px/1.3 -apple-system, BlinkMacSystemFont, "SF Pro Text", Inter, system-ui, sans-serif;
    font-variant-numeric: tabular-nums; display: flex; flex-direction: column;
    padding-top: env(safe-area-inset-top); -webkit-text-size-adjust: 100%;
  }
  @media (prefers-color-scheme: dark) {
    .app {
      --bg:#0b1816; --surf:#13241f; --surf2:#13241f; --hi:#1e3a33; --line:#1d332d;
      --tx:#e4eeeb; --mut:#a3b8b3; --dim:#7f9792; --acc:#7fd8c2; --early:#7fd8c2; --late:#f2a65a;
      --warnbg:#3a2a12; --warntx:#f6c98a; --you:#2a2a16; --youtx:#f3e27a; --badge:#3b3f22;
    }
  }
  button { font: inherit; color: inherit; background: none; border: 0; padding: 0; cursor: pointer; }
  .main { flex: 1; overflow-y: auto; -webkit-overflow-scrolling: touch; padding: 0 10px 12px; }
  .hdr { display: flex; align-items: center; gap: 10px; padding: 10px 6px 6px; }
  .hdr h1 { margin: 0; font-size: 19px; font-weight: 700; }
  .oppm { display: flex; align-items: center; gap: 14px; padding: 2px 6px 8px; }
  .oppm-tid { font-size: 44px; font-weight: 700; line-height: 1; letter-spacing: -.02em; font-variant-numeric: tabular-nums; color: var(--acc); }
  .oppm-txt { display: flex; flex-direction: column; font-size: 15px; } .oppm-txt span { font-size: 13px; color: var(--mut); }
  .delt { padding: 0 6px 8px; font-size: 13px; color: var(--mut); line-height: 1.5; } .delt .dn { font-weight: 700; color: var(--tx); }
  .delthdr { display: flex; align-items: center; gap: 12px; padding: 10px 12px; margin: 8px 0 6px; border-radius: 12px; background: var(--surf2); border-left: 4px solid var(--acc); }
  .delthdr.del2 { margin-top: 18px; }
  .delthdr .dh-tid { font-size: 24px; font-weight: 700; font-variant-numeric: tabular-nums; color: var(--acc); }
  .delthdr b { display: block; font-size: 16px; } .delthdr span { font-size: 13px; color: var(--mut); }
  .iconbtn[disabled] { opacity: .3; }
  .grow { flex: 1; min-width: 0; }
  .mut { color: var(--mut); } .dim { color: var(--dim); } .sm { font-size: 12px; } .xs { font-size: 11px; }
  .iconbtn { width: 40px; height: 40px; border-radius: 10px; background: var(--surf2); display: flex; align-items: center; justify-content: center; flex-shrink: 0; }
  .seg { display: grid; grid-template-columns: repeat(3, 1fr); gap: 3px; background: var(--surf2); border-radius: 10px; padding: 3px; margin: 2px 0 8px; }
  .seg button { height: 32px; border-radius: 8px; font-size: 13px; color: var(--mut); }
  .seg button.on { background: var(--acc); color: var(--bg); font-weight: 700; }
  .circban { display: flex; align-items: center; gap: 10px; width: 100%; text-align: left; padding: 14px 14px; margin: 0 0 10px; border-radius: 12px; background: #f08a00; color: #1a1000; font-size: 15px; }
  .circban b { font-size: 16px; }
  .tpoban { display: block; width: 100%; text-align: left; padding: 14px; margin: 0 0 10px; border-radius: 12px; background: #ffd60a; color: #2a2200; font-size: 14px; line-height: 1.4; }
  .tpoban b { display: block; font-size: 16px; margin-bottom: 4px; } .tpoban .ga { display: block; text-align: right; margin-top: 6px; font-weight: 600; }
  .pinfo { display: flex; gap: 8px; align-items: baseline; padding: 4px 10px 8px 62px; font-size: 14px; color: var(--mut); list-style: none; }
  .pinfo .pico { color: var(--dim); }
  .plink { color: var(--acc); font-weight: 600; text-decoration: none; }
  .sref-wrap { margin: 0 0 10px; padding: 8px; border-radius: 14px; background: var(--surf2); }
  .sref-top { display: flex; align-items: center; gap: 6px; padding: 0 2px 8px; font-size: 15px; }
  .sref-top .lokre { width: 40px; height: 40px; background: var(--bg); }
  .sref-call { display: inline-flex; align-items: center; height: 40px; padding: 0 12px; border-radius: 10px; background: #34c759; color: #fff; font-weight: 700; font-size: 14px; text-decoration: none; }
  .sref-lo { padding: 0 2px 8px; } .sref-lo .sref-call { width: 100%; justify-content: center; height: 44px; font-size: 16px; }
  .sref-tl { display: inline-flex; gap: 4px; } .sref-tl input { flex: 1; min-width: 0; height: 44px; border-radius: 10px; font-size: 16px; padding: 0 10px; border: 1px solid var(--line); background: var(--surf); color: var(--tx); -webkit-appearance: none; }
  /* Nummerfeltet på egen linje, så hjelpeteksten får plass (25.12.2026) */
  .sref-top { flex-wrap: wrap; } .sref-top .sref-tl { order: 9; flex: 1 0 100%; } .sref-lo .sref-tl { display: flex; } .sref-tl .tk { min-height: 44px; }
  .sref-note { font-size: 13px; padding: 0 2px 8px; color: var(--late); font-weight: 600; } .sref-note.ok { color: var(--early); }
  .sref-chip { flex-shrink: 0; min-width: 44px; padding: 0 10px; border-radius: 12px; background: #000; color: #fff; font-weight: 800; font-size: 15px; font-variant-numeric: tabular-nums; border: 1px solid rgba(127,127,127,.35); }
  .chiprow { display: flex; justify-content: flex-end; gap: 6px; margin: 0 0 10px; } .chiprow .sref-chip { height: 44px; }
  .sref-mini { display: flex; align-items: center; gap: 8px; width: 100%; min-height: 44px; text-align: left; padding: 0 12px; margin: 0 0 10px; border-radius: 12px; background: var(--surf2); font-size: 14px; }
  .task.skjema { display: flex; align-items: center; gap: 10px; border: 1px dashed rgba(127,127,127,.5); }
  .task.skjema.due { border: 2px solid var(--late); background: rgba(242,166,90,.14); }
  .task.skjema.done { opacity: .8; border-style: solid; border-color: rgba(52,199,89,.6); }
  /* Sendt: raden spretter litt og haken lyser grønt (kodegjennomgang 21.12.2026) */
  .task.skjema.pop { animation: skPop .55s cubic-bezier(.3,1.6,.5,1); }
  .task.skjema.pop .sk-sub { color: #34c759; font-weight: 600; }
  @keyframes skPop { 0% { transform: scale(.97); } 60% { transform: scale(1.02); } 100% { transform: scale(1); } }
  @media (prefers-reduced-motion: reduce) { .task.skjema.pop { animation: none; } }
  .task.skjema.err { border: 2px solid var(--late); } .task.skjema.err .sk-sub { color: var(--late); }
  .task.skjema.sending { opacity: .85; }
  .task.skjema .t-main { flex: 1; min-width: 0; } .task.skjema .sk-sub { white-space: normal; }
  .skban { margin: 0 0 10px; } .skban .task.skjema { background: var(--surf2); }
  .sk-btns { display: flex; gap: 6px; flex-shrink: 0; }
  .sk-btns button { min-width: 52px; height: 44px; border-radius: 10px; font-weight: 700; font-size: 15px; background: var(--acc); color: var(--bg); }
  .sk-btns button + button { background: var(--surf2); color: var(--tx); border: 1px solid rgba(127,127,127,.5); }
  .srefs { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
  .sref { position: relative; display: flex; flex-direction: column; align-items: center; justify-content: center; min-height: 84px; border-radius: 12px; background: #000; color: #fff; border: 1px solid rgba(127,127,127,.35); }
  .sref-lab { font-size: 12px; font-weight: 600; letter-spacing: .06em; text-transform: uppercase; opacity: .7; }
  .sref-val { font-size: 38px; font-weight: 800; line-height: 1.05; font-variant-numeric: tabular-nums; }
  .sref { width: 100%; font: inherit; }
  .sref-g { background: #1d6b3a; } .sref-g .sref-val { font-size: 26px; }
  .lokwrap { display: flex; gap: 6px; margin: 0 0 10px; } .lokwrap .lokban { margin: 0; flex: 1; min-width: 0; }
  .lokre { flex-shrink: 0; width: 44px; border-radius: 12px; background: var(--surf2); font-size: 20px; color: var(--acc); }
  .lokre[disabled] { opacity: .4; }
  .lokmeta { display: flex; align-items: center; gap: 8px; padding: 6px 4px 0; font-size: 13px; color: var(--mut, #888); }
  .lokmeta .tk { min-height: 36px; }
  .lokban { display: flex; align-items: center; gap: 8px; width: 100%; text-align: left; padding: 11px 12px; margin: 0 0 10px; border-radius: 12px; background: var(--surf2); font-size: 15px; }
  .info { background: var(--surf); border-radius: 12px; padding: 10px 12px; margin: 0 0 10px; }
  .irow { display: flex; gap: 10px; align-items: center; padding: 4px 0; }
  .ilab { width: 40px; flex-shrink: 0; font-size: 12px; font-weight: 700; text-transform: uppercase; letter-spacing: .04em; color: var(--mut); }
  .tk.sm { height: 32px; padding: 0 10px; font-size: 13px; }
  .atc { display: grid; grid-template-columns: repeat(4, 1fr); gap: 6px; margin: 6px 0 2px; }
  .atc div { background: var(--surf2); border-radius: 10px; padding: 6px 4px; text-align: center; }
  .atc span { display: block; font-size: 11px; color: var(--mut); }
  .atc b { font-size: 22px; font-variant-numeric: tabular-nums; }
  .atcbtn { margin-top: 8px; font-size: 13px; color: var(--acc); font-weight: 600; }
  .atct { margin-top: 8px; font-size: 12px; } .atct b { display: block; margin: 8px 0 4px; }
  .atct table { width: 100%; border-collapse: collapse; font-variant-numeric: tabular-nums; }
  .atct td, .atct th { border-bottom: 1px solid var(--line); padding: 3px 4px; text-align: left; }
  section.rest { margin: 4px 0 20px; }
  .rrow { display: flex; gap: 10px; align-items: center; width: 100%; text-align: left; padding: 9px 6px; border-bottom: 1px solid var(--line); font-size: 15px; }
  .rrow .rt { width: 92px; font-variant-numeric: tabular-nums; color: var(--mut); font-size: 13px; }
  .warn { display: flex; align-items: center; gap: 8px; padding: 9px 12px; border-radius: 10px; background: var(--warnbg); color: var(--warntx); margin: 4px 0 8px; font-size: 13px; width: 100%; text-align: left; }
  .list { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 2px; }
  .task { display: flex; align-items: center; gap: 10px; min-height: 46px; padding: 4px 10px; border-radius: 10px; width: 100%; text-align: left; }
  .task.drive { background: var(--surf); }
  .task.now { background: var(--hi); }
  .task.done { opacity: .55; }
  .t-time { width: 44px; flex-shrink: 0; display: flex; flex-direction: column; line-height: 1.15; }
  .t-time b { font-size: 14px; } .t-time span { font-size: 11px; color: var(--dim); }
  .t-main { flex: 1; min-width: 0; display: flex; flex-direction: column; line-height: 1.2; }
  .t-main b, .t-main span { white-space: normal; overflow-wrap: anywhere; }
  .t-main b { font-size: 14px; } .t-main span { font-size: 12px; color: var(--mut); }
  .t-main b.light { font-weight: 500; }
  .live { flex-shrink: 0; display: flex; flex-direction: column; align-items: flex-end; line-height: 1.2; }
  .live b { font-size: 13px; } .live span { font-size: 11px; color: var(--mut); }
  .pill { flex-shrink: 0; font-size: 11px; font-weight: 700; padding: 3px 7px; border-radius: 6px; background: var(--acc); color: var(--bg); }
  .early { color: var(--early); } .late { color: var(--late); }
  .badge { font-size: 11px; font-weight: 700; padding: 2px 6px; border-radius: 5px; background: var(--badge); color: var(--youtx); }
  .cols, .stop { display: flex; align-items: center; gap: 8px; padding: 0 10px; }
  .cols { height: 24px; font-size: 11px; font-weight: 600; color: var(--dim); text-transform: uppercase; letter-spacing: .04em; border-bottom: 1px solid var(--line); position: sticky; top: 0; background: var(--bg); z-index: 1; }
  .stop { min-height: 28px; padding-top: 2px; padding-bottom: 2px; border-radius: 8px; }
  .stop.pass { color: var(--dim); }
  .stop.cur { background: var(--hi); font-weight: 600; }
  .stop.you { background: var(--you); color: var(--youtx); }
  .dot { width: 8px; height: 8px; border-radius: 4px; flex-shrink: 0; }
  .c-name { flex: 1; min-width: 0; white-space: normal; overflow-wrap: anywhere; font-size: 14px; }
  .c-sp { width: 22px; text-align: right; font-size: 13px; color: var(--mut); }
  .stop.dwell { height: auto; min-height: 28px; padding-top: 4px; padding-bottom: 4px; }
  .fm { display: inline-block; margin-left: 5px; padding: 0 4px; border-radius: 4px; font-size: 10px; font-weight: 700; line-height: 15px; vertical-align: 1px; background: rgba(127,127,127,.25); color: var(--tx); }
  .fm-k { background: rgba(242,166,90,.3); } .fm-ok { background: rgba(52,199,89,.3); }
  .tdrow { list-style: none; padding: 2px 0 6px 20px; }
  .tdbtn { display: flex; align-items: center; gap: 10px; min-height: 44px; padding: 0 12px; border-radius: 12px; background: rgba(242,166,90,.18); border: 1px solid rgba(242,166,90,.6); font-size: 15px; font-weight: 600; color: var(--tx); }
  .tdbox { width: 20px; height: 20px; border-radius: 6px; border: 2px solid var(--late); }
  .c-sub { display: block; font-size: 11px; font-weight: 400; color: var(--mut); }
  .c-arr { display: block; font-size: 11px; font-weight: 400; color: var(--mut); line-height: 1.2; }
  .stop.dwell .c-pl, .stop.dwell .c-ac, .stop.dwell .c-dv { line-height: 1.2; } .c-arr.late { color: var(--late); } .c-arr.early { color: var(--early); }
  .c-pl { width: 42px; text-align: right; font-size: 13px; color: var(--mut); }
  .c-ac { width: 42px; text-align: right; font-size: 14px; font-weight: 600; }
  .sted-tlf { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 6px; } .sted-tlf .tk { min-height: 44px; }
  .srad { display: flex; align-items: center; gap: 10px; width: 100%; min-height: 52px; padding: 6px 10px; text-align: left; color: var(--tx); }
  .srad-ik { width: 48px; height: 20px; flex: none; fill: none; stroke: var(--mut); stroke-width: 1.8; stroke-linecap: round; }
  .srad-tx { flex: 1; min-width: 0; display: flex; flex-direction: column; font-size: 16px; } .srad-tx small { font-size: 13px; color: var(--mut); }
  .srad-kode { font-size: 22px; font-weight: 700; letter-spacing: .06em; font-variant-numeric: tabular-nums; font-family: ui-monospace, Menlo, monospace; }
  .srad-chev { color: var(--dim); font-size: 20px; padding-left: 2px; }
  .srad-tlf { margin: 0 0 6px 70px; padding: 4px 0; }
  .stedlegg { margin: 2px 0 6px 60px; min-height: 44px; padding: 0 10px; font-size: 14px; color: var(--acc); text-align: left; }
  .progbar { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; padding: 4px 4px 8px; } .progbar .chips { margin: 0; }
  .c-dv { width: 28px; text-align: right; font-size: 13px; font-weight: 700; }
  .strike { text-decoration: line-through; }
  .ev { background: var(--warnbg); color: var(--warntx); border-radius: 10px; padding: 8px 12px; margin: 4px 0 8px; font-size: 13px; white-space: pre-line; }
  .search { width: 100%; height: 40px; padding: 0 12px; border-radius: 10px; border: 1px solid var(--line); background: var(--surf); color: var(--tx); font: inherit; font-size: 16px; }
  .chips { display: flex; gap: 6px; flex-wrap: wrap; margin: 8px 0; }
  .chips button { height: 32px; padding: 0 12px; border-radius: 16px; background: var(--surf2); color: var(--mut); font-size: 13px; }
  .chips button.on { background: var(--acc); color: var(--bg); font-weight: 700; }
  .circ { display: flex; flex-direction: column; gap: 2px; padding: 8px 10px; border-radius: 10px; background: var(--surf); width: 100%; text-align: left; }
  .circ .top { display: flex; justify-content: space-between; gap: 8px; font-size: 12px; color: var(--dim); }
  .circ b { font-size: 14px; } .circ span.rest { font-size: 12px; color: var(--mut); }
  .tabs { flex-shrink: 0; display: grid; grid-template-columns: repeat(4, 1fr); border-top: 1px solid var(--line); background: var(--surf); padding-bottom: env(safe-area-inset-bottom); }
  .tabs button { height: 52px; font-size: 13px; color: var(--mut); }
  .tabs button.on { color: var(--acc); font-weight: 700; }
  .tseg { display: flex; background: var(--surf2); border-radius: 10px; padding: 3px; margin: 0 0 8px; }
  .tseg button { flex: 1; height: 32px; border-radius: 8px; font-size: 14px; font-weight: 600; color: var(--mut); background: none; }
  .tseg button.on { background: var(--acc); color: var(--bg); }
  .tfast { position: sticky; top: 0; z-index: 2; background: var(--bg); padding: 4px 0; }
  .tfast .tseg { margin: 0; } .tfast .tseg button { position: relative; } .tfast .tseg button::after { content: ''; position: absolute; inset: -6px 0; }
  .tfast .tseg button.on { background: #ff9f0a; color: #1a1000; }
  .tfast ~ .cols { top: 46px; }
  .trafikk { border-left: 3px solid var(--acc); margin-left: 6px; }
  .tr-st { display: flex; align-items: center; gap: 8px; min-height: 30px; padding: 2px 0 2px 10px; position: relative; }
  .tr-st::before { content: ''; position: absolute; left: -6px; top: 50%; width: 9px; height: 9px; margin-top: -4.5px; border-radius: 50%; background: var(--acc); }
  .tr-st.pass::before { width: 5px; height: 5px; left: -4px; margin-top: -2.5px; }
  .tr-st.pass .tr-nm { font-style: italic; font-weight: 400; color: var(--mut); }
  .tr-st.here { background: var(--hi); border-radius: 0 8px 8px 0; }
  .tr-nm { flex: 0 0 104px; font-size: 14px; font-weight: 600; white-space: normal; overflow-wrap: anywhere; }
  .tr-ch, .tr-gap { display: flex; flex-wrap: wrap; gap: 4px; }
  .tr-gap { padding: 3px 0 3px 122px; position: relative; }
  .tr-gap::before { content: 'mellom'; position: absolute; left: 10px; top: 50%; transform: translateY(-50%); font-size: 11px; color: var(--dim); }
  .tr-gap .mt { border-style: dashed; }
  .mt { height: 26px; padding: 0 7px; border-radius: 6px; border: 1px solid var(--line); background: var(--surf); color: var(--tx); font-size: 13px; font-weight: 600; display: inline-flex; align-items: center; gap: 3px; font-variant-numeric: tabular-nums; }
  .mt .pil { font-size: 10px; color: var(--acc); }
  .mt.mot .pil { color: var(--late); }
  .mt.me { border: 2px solid #f0b400; }
  .togknapper { display: flex; gap: 6px; margin: 0 0 8px; }
  .tk { height: 40px; padding: 0 14px; border-radius: 10px; background: var(--surf2); color: var(--tx); font-size: 14px; font-weight: 600; display: inline-flex; gap: 6px; align-items: center; justify-content: center; text-decoration: none; }
  .tk-fido { flex: 1; background: var(--acc); color: var(--bg); }
  .togmeny { display: grid; grid-template-columns: repeat(2, 1fr); gap: 6px; margin: 0 0 10px; }
  .vo-link { display: flex; align-items: center; gap: 10px; min-height: 44px; padding: 8px 12px; margin: 0 0 8px; border-radius: 10px; background: var(--surf); color: var(--tx); text-decoration: none; font-size: 14px; }
  .vo-link span:nth-child(2) { flex: 1; color: var(--mut); }
  .people { background: var(--surf); border-radius: 12px; padding: 8px 10px; margin: 0 0 8px; display: flex; flex-direction: column; gap: 8px; }
  .person { display: flex; align-items: center; gap: 10px; }
  .person b { font-size: 14px; }
  .call, .addtel { flex-shrink: 0; min-width: 56px; height: 36px; padding: 0 12px; border-radius: 18px; display: flex; align-items: center; justify-content: center; font-size: 13px; font-weight: 700; text-decoration: none; }
  .call { background: var(--acc); color: var(--bg); }
  .addtel { background: var(--surf2); color: var(--acc); border: 1px solid var(--line); }
  .empty { padding: 24px 12px; text-align: center; color: var(--mut); }
  .err { margin: 6px 0; padding: 8px 12px; border-radius: 10px; background: var(--warnbg); color: var(--warntx); font-size: 13px; }
  /* ---- Ryddigere Dagsverk (Tor 1.12.2026, se jobb-ios/DESIGN.md): systemfarger, én gruppert liste som i Apples apper ---- */
  .app { --bg:#f2f2f7; --surf:#ffffff; --surf2:#e5e5ea; --hi:#e3f1ec; --line:rgba(60,60,67,.18); --tx:#000; --mut:rgba(60,60,67,.6); --dim:rgba(60,60,67,.45); font-size: 15px; }
  @media (prefers-color-scheme: dark) { .app { --bg:#000; --surf:#1c1c1e; --surf2:#2c2c2e; --hi:#123a31; --line:rgba(84,84,88,.6); --tx:#fff; --mut:rgba(235,235,245,.6); --dim:rgba(235,235,245,.4); } }
  .main { padding: 0 16px 16px; }
  .hdr { padding: 12px 0 4px; }
  .hdr h1 { font-size: 22px; letter-spacing: -.01em; }
  .iconbtn { width: 36px; height: 36px; border-radius: 18px; background: var(--surf2); color: var(--acc); font-size: 20px; font-weight: 600; }
  .oppm { padding: 6px 0 14px; gap: 14px; }
  .oppm-tid { font-size: 48px; }
  .oppm-txt b { font-size: 17px; } .oppm-txt span { font-size: 14px; }
  .sechdr { font-size: 13px; color: var(--mut); text-transform: uppercase; letter-spacing: .02em; padding: 14px 4px 6px; }
  .list { background: var(--surf); border-radius: 14px; overflow: hidden; gap: 0; margin: 0 0 12px; }
  .list > li { position: relative; }
  .list > li:not(:first-child):not(.pinfo)::before { content: ''; position: absolute; top: 0; left: 70px; right: 0; height: 1px; transform: scaleY(.5); background: var(--line); }
  .task, .task.drive { background: transparent; border-radius: 0; min-height: 50px; padding: 6px 14px; gap: 12px; }
  .task.skjema .t-main b { white-space: normal; }
  .task.now { background: var(--hi); box-shadow: inset 4px 0 0 var(--acc); }
  /* Forsinkelsen og «NÅ» på samme rad klemte tognummeret til én bokstav per linje: da går de ned på egen linje (25.12.2026) */
  .task.now { flex-wrap: wrap; } .task.now .t-main { min-width: 130px; } .task.now .live, .task.now .pill { margin-left: auto; }
  .task.done { opacity: .45; }
  .t-time { width: 46px; } .t-time b { font-size: 15px; } .t-time span { font-size: 12px; }
  .t-main b { font-size: 16px; font-weight: 600; } .t-main b.light { font-weight: 400; } .t-main span { font-size: 13px; }
  .pill { font-size: 12px; padding: 4px 8px; border-radius: 10px; }
  .pinfo { padding: 0 14px 10px 72px; margin-top: -4px; font-size: 13px; }
  .task.skjema, .task.skjema.due, .task.skjema.done, .task.skjema.err { border: 0; border-radius: 0; background: transparent; }
  .task.skjema.due { background: rgba(255,149,0,.12); box-shadow: inset 4px 0 0 #ff9500; }
  .task.skjema .t-time span { color: #ff9500; font-weight: 600; }
  .task.skjema.err .t-time span { color: var(--late); }
  .sk-btns button { min-width: 50px; height: 36px; border-radius: 18px; font-size: 15px; }
  .sk-btns button + button { border: 0; background: var(--surf2); }
  /* Trykkflate 44 pt uten å endre utseendet (gjennomgang 12.12.2026) */
  .sk-btns button, .iconbtn { position: relative; }
  .sk-btns button::after { content: ''; position: absolute; inset: -4px 0; }
  .iconbtn::after { content: ''; position: absolute; inset: -4px; }
  /* Trykkflate 44 pt uten å endre utseendet (feiljakt 12.12): Ring/Legg til (36) og filterchips (32) */
  .call, .addtel, .chips button { position: relative; }
  .call::after, .addtel::after { content: ''; position: absolute; inset: -4px 0; }
  .chips button::after { content: ''; position: absolute; inset: -6px 0; }
  .skban .task.skjema { background: var(--surf); border-radius: 14px; }
  /* «Send Ja» / «Send Nei» (12.12.2026): får ikke knappene plass ved siden av teksten, går de ned på egen linje */
  .task.skjema { flex-wrap: wrap; } .task.skjema .t-main { min-width: 130px; }
  .sk-btns { margin-left: auto; } .sk-btns button { padding: 0 12px; white-space: nowrap; }
  /* «Registrer uttak» / «Registrer innsett» (0.4.19): samme runde knapp som på skjemaraden, dempet så den ikke
     konkurrerer med «Send Ja». Får den ikke plass ved siden av teksten, går den ned på egen linje. */
  .task.iu { flex-wrap: wrap; } .task.iu .t-main { min-width: 130px; }
  .sk-btns button.iu-btn { background: var(--surf2); color: var(--acc); font-weight: 600; }
  /* Feilmelding med «Prøv igjen» */
  .errk { display: flex; align-items: center; gap: 10px; }
  .err-igjen { flex-shrink: 0; min-height: 44px; padding: 0 14px; border-radius: 22px; background: var(--warntx); color: var(--warnbg); font-size: 14px; font-weight: 700; white-space: nowrap; }
  /* «Dine tog» i Tog-fanen: tekstene brytes i stedet for å kuttes */
  .t-main.brytes b, .t-main.brytes span { white-space: normal; }
  .vo-link { background: var(--surf); border-radius: 14px; min-height: 52px; padding: 8px 14px; margin: 0 0 12px; gap: 12px; }
  .vo-link { display: grid; grid-template-columns: 1fr auto; row-gap: 2px; }
  .vo-link b { font-size: 13px; font-weight: 600; color: var(--mut); text-transform: uppercase; letter-spacing: .02em; grid-column: 1; }
  .vo-link span:nth-child(2) { font-size: 15px; color: var(--tx); grid-column: 1; }
  .vo-link span:nth-child(3) { grid-column: 2; grid-row: 1 / span 2; align-self: center; color: var(--dim); }
  .lokban, .sref-mini { background: var(--surf); border-radius: 14px; }
  .lokre { background: var(--surf); border-radius: 14px; }
  .info, .people, .circ { border-radius: 14px; }
  .warn, .ev, .err { border-radius: 14px; padding: 12px 14px; font-size: 14px; }
  .stedlegg { margin: 0 0 4px 58px; }
  .oppdatert { text-align: center; padding: 4px 0 8px; }
  .task.drive { -webkit-touch-callout: none; -webkit-user-select: none; user-select: none; }
  .lpmeny-bg { position: fixed; inset: 0; background: rgba(0,0,0,.25); z-index: 10; }
  .lpmeny { position: fixed; left: 12px; right: 12px; bottom: calc(12px + env(safe-area-inset-bottom)); z-index: 11; background: var(--surf); border-radius: 16px; overflow: hidden; box-shadow: 0 8px 30px rgba(0,0,0,.25); }
  .lpmeny .lp-tit { padding: 10px 16px; font-size: 13px; color: var(--mut); text-align: center; border-bottom: 1px solid var(--line); }
  .lpmeny button, .lpmeny a { display: block; width: 100%; min-height: 50px; padding: 0 16px; font-size: 17px; color: var(--acc); text-align: center; text-decoration: none; line-height: 50px; border-bottom: 1px solid var(--line); }
  .lpmeny .lp-av { font-weight: 600; border-bottom: 0; }
  `;

  // ---------- DOM ----------
  let host, root, mainEl;
  function mount() {
    host = document.createElement('div');
    host.id = 'topas-skall';
    root = host.attachShadow({ mode: 'open' });
    root.innerHTML = APP ? `<style>${CSS}</style><div class="app"><div class="main"></div></div>` : `<style>${CSS}</style><div class="app"><div class="main"></div><nav class="tabs" aria-label="Meny">
      <button data-act="tab" data-v="dag">Dagsverk</button>
      <button data-act="tab" data-v="tog">Tog</button>
      <button data-act="tab" data-v="sirk">Sirkulærer</button>
      <button data-act="tab" data-v="lenker">Lenker</button></nav></div>`;
    document.documentElement.appendChild(host);
    mainEl = root.querySelector('.main'); lastMainHtml = '';
    root.addEventListener('click', onClick);
    // Langt trykk på et tog i Dagsverk: liten meny (design-review 1.12.2026)
    let lpT = null, lpSkip = false;
    root.addEventListener('pointerdown', (e) => {
      const b = e.target.closest('.task.drive[data-act="train"]');
      if (!b) return;
      clearTimeout(lpT);
      lpT = setTimeout(() => {
        lpSkip = true;
        // iPhone-appen viser Apples eget valgark (Tor 13.12.2026, skisse «Langt trykk på et tog gir Apples valgark»).
        // Valgene kaller window.__jobbLpValg. Android har menyen her som før.
        if (NATIV && toApp({ lpmeny: { id: b.dataset.id, dato: b.dataset.date, tittel: 'Tog ' + b.dataset.id, vis: APP } })) return;
        S.meny = { id: b.dataset.id, date: b.dataset.date }; render();
      }, 500);
    });
    for (const ev of ['pointerup', 'pointercancel', 'pointermove']) root.addEventListener(ev, (e) => { if (ev !== 'pointermove' || Math.abs(e.movementY) > 4) clearTimeout(lpT); });
    root.addEventListener('click', (e) => { if (lpSkip) { lpSkip = false; e.stopPropagation(); e.preventDefault(); } }, true);
    root.addEventListener('contextmenu', (e) => { if (e.target.closest('.task.drive')) e.preventDefault(); });
    root.addEventListener('input', onInput);
    root.addEventListener('change', (e) => {
      const f = e.target.dataset && e.target.dataset.skift;
      if (!f) return;
      const k = e.target.dataset.key;
      skift[k] = { ...(skift[k] || {}), [f]: e.target.value };
      saveSkift();   // rydder gamle tog selv
      render();
    });
    document.documentElement.style.overflow = 'hidden';
  }

  function unmount() {
    if (host) host.remove();
    host = null;
    document.documentElement.style.overflow = '';
    showReturnPill();
  }

  // Liten knapp i original-TOPAS for å gå tilbake til skallet (viser også feil)
  // Appen skjuler vanlig TOPAS (stilen jobb-skjul) til skallet er på plass. Når skallet
  // ikke kan vises (innlogging, feil, en original TOPAS-side), må siden vises igjen.
  const unhide = () => { const st = document.getElementById('jobb-skjul'); if (st) st.remove(); };

  function showReturnPill(text) {
    unhide();
    // iPhone-appen: ingen flytende knapp – «Kompakt visning» står øverst i søylen så lenge vanlig TOPAS vises
    if (NATIV) { toApp({ topasOriginal: { vis: APP, pa: true, tekst: text || '' } }); return; }
    const old = document.getElementById('topas-skall-pill');
    if (old) { old.textContent = text || 'Skall'; return; }
    if (!document.body) return;
    const b = document.createElement('button');
    b.id = 'topas-skall-pill';
    b.textContent = text || 'Skall';
    b.setAttribute('aria-label', 'Tilbake til kompakt visning');
    b.style.cssText = 'position:fixed;right:12px;bottom:calc(84px + env(safe-area-inset-bottom));z-index:2147483000;height:40px;padding:0 16px;border-radius:20px;border:0;background:#0a6b58;color:#fff;font:600 14px -apple-system,system-ui,sans-serif;box-shadow:0 2px 8px rgba(0,0,0,.3)';
    b.onclick = () => { sessionStorage.removeItem(OFF_KEY); b.remove(); start(); };
    document.body.appendChild(b);
  }

  function openOriginal(path) {
    unhide();
    sessionStorage.setItem(OFF_KEY, '1');
    unmount();
    if (path) {
      if (location.pathname + location.hash === path) return;
      location.href = path;
    }
  }

  // ---------- data ----------
  // Siste dagsverk-data lagres på telefonen, så skallet kan vises med en gang neste gang
  // appen åpnes (mens nye data hentes i bakgrunnen). Tor 6.12.2026.
  const PLAN_KEY = 'jobb-dagsverk-cache';
  const readPlanCache = () => { try { const c = JSON.parse(localStorage.getItem(PLAN_KEY) || 'null'); return c && c.plan ? c : null; } catch (e) { return null; } };
  let fraCache = false; // skallet viser lagrede data og har ikke fått svar fra TOPAS ennå
  async function loadPlan(force) {
    if (!force && S.plan && now() - S.planAt < 60000 && !fraCache) return;
    S.plan = await api('/api/day-plan');
    S.planAt = now();
    fraCache = false;
    try { localStorage.setItem(PLAN_KEY, JSON.stringify({ plan: S.plan, at: S.planAt })); } catch (e) { /* privat modus */ }
    // Velg dagen som faktisk er i dag, så lenge du ikke selv har valgt en annen
    if (S.dayAuto) S.day = autoDay();
    try { await avklarTogDatoer(); } catch (e) { /* dagsverkets dato brukes */ }
    tellAppNext();
    tellAppDager();
  }

  // Hvilke datoer TOPAS har dagsverk for (forrige, denne, neste) – appen bruker det til «Se i Jobb»
  function tellAppDager() {
    if (!APP || !S.plan) return;
    const d = {};
    // Togene du selv kjører per dato (DRIVING.TRAIN). Resten av togene i dagsverket er pass.
    // Almanakk bruker det til «Kjør»/«Pass» på klokka, fordi TPO ikke skiller dem (Tor 7.12.2026).
    const kjorer = {};
    for (const k of ['prev', 'curr', 'next']) {
      const p = S.plan[k];
      if (!p || !p.date) continue;
      d[isoDate(p.date)] = k;
      kjorer[isoDate(p.date)] = [...new Set(tasksOf(p).filter((t) => t.type === 'DRIVING.TRAIN').map((t) => trainNo(t.display)).filter(Boolean))];
    }
    toApp({ planDager: d });
    toApp({ kjoreTog: kjorer });
  }
  // Vis dagsverket for en bestemt dato (fra appen: «Se i Jobb» i Almanakk eller TPO)
  function visDato(dato) {
    if (!S.plan) return false;
    const k = ['prev', 'curr', 'next'].find((x) => S.plan[x] && isoDate(S.plan[x].date) === dato);
    if (!k) return false;
    S.day = k; S.dayAuto = false; pendingScroll = true;
    if (host) { render(); refresh(false); }
    return true;
  }
  window.__jobbVisDag = (dato) => { window.__jobbOnsketDag = null; return visDato(String(dato)); };

  // Dagen som skal vises: et dagsverk som fortsatt pågår (også når toget er forsinket forbi
  // planlagt slutt) går foran dagens dato.
  function autoDay() {
    const t0 = now();
    const going = ['prev', 'curr', 'next'].find((x) => { const p = S.plan && S.plan[x]; return p && tasksOf(p).some((t) => taskOngoing(t, p, t0)); });
    return going || ['prev', 'curr', 'next'].find((x) => isToday(S.plan && S.plan[x])) || 'curr';
  }
  function curPlan() { return S.plan && S.plan[S.day]; }

  // Oppgavene i en plan sorteres én gang per plan-objekt (en ny henting gir et nytt objekt), ikke ved hvert kall:
  // tasksOf kalles for hver oppgave flere ganger per tegning (feiljakt 22.12.2026). Kopi ut, så ingen endrer lageret.
  const tasksMemo = new WeakMap();
  function tasksOf(plan) {
    if (!plan || typeof plan !== 'object') return [];
    let v = tasksMemo.get(plan);
    if (!v) { v = tasksOfBeregn(plan); tasksMemo.set(plan, v); }
    return v.slice();
  }
  function tasksOfBeregn(plan) {
    const out = [];
    for (const d of (plan && plan.dutyAggregates) || []) for (const t of d.taskAggregates || []) out.push(t);
    return out.sort((a, b) => new Date(a.startTime) - new Date(b.startTime));
  }

  async function loadTrain(id, date, force) {
    const k = id + '|' + date;
    const c = S.trains[k];
    if (!force && c && now() - c.at < 30000) return c.data;
    const data = await api(`/api/departure?trainId=${encodeURIComponent(id)}&date=${encodeURIComponent(date)}`);
    S.trains[k] = { data, at: now() };
    return data;
  }

  // Togets ruteDato (feiljakt 2026-12-12-gk-jobb-11): TOPAS gir dagsverkets dato på alle oppgavene, men toget går på
  // datoen det startet. Et tog du kjører etter midnatt i et kveldsdagsverk går som regel på neste dags dato, og et
  // nattog du tar over om morgenen på gårsdagens (28.12.2026: 4903 fra Kristiansand). En annen dato brukes bare når
  // TOPAS bekrefter at toget den dagen går fra stasjonen din på tiden i dagsverket – ellers dagsverkets dato som før.
  const togDatoer = {};
  const osloDato = (iso) => new Date(iso).toLocaleDateString('sv-SE', { timeZone: TZ });
  function togDato(t, p) {
    const base = isoDate(p && p.date);
    if (!t || t.type !== 'DRIVING.TRAIN' || !t.startTime) return base;
    const v = togDatoer[trainNo(t.display) + '|' + t.startTime];
    return (v && v.dato) || base;
  }
  const gaarFraStart = (d, t) => !!(d && Array.isArray(d.stops)) && d.stops.some((s) => {
    const pl = s.scheduledDepartureTime || s.scheduledArrivalTime;
    return s.stopId === t.startStation && !!pl && Math.abs(new Date(pl).getTime() - new Date(t.startTime).getTime()) < 90 * 60e3;
  });
  const forrigeDag = (iso) => new Date(Date.parse(iso + 'T12:00:00Z') - 86400e3).toISOString().slice(0, 10);
  // Første dato der toget går fra stasjonen din på tiden i dagsverket. '' = et oppslag feilet, prøv igjen senere.
  async function finnTogDato(t, datoer) {
    let feilet = false;
    for (const dato of datoer) {
      try {
        if (gaarFraStart(await loadTrain(trainNo(t.display), dato, false), t)) return dato;
      } catch (e) { feilet = true; }
    }
    return feilet ? '' : datoer[datoer.length - 2] || datoer[0];
  }
  async function avklarTogDatoer() {
    const jobber = [];
    for (const k of ['prev', 'curr', 'next']) {
      const p = S.plan && S.plan[k];
      for (const t of tasksOf(p)) {
        if (t.type !== 'DRIVING.TRAIN' || !t.startTime) continue;
        const base = isoDate(p.date), dag = osloDato(t.startTime);
        const key = trainNo(t.display) + '|' + t.startTime;
        const v = togDatoer[key];
        // Avklart: ferdig. Feilet oppslaget: prøv igjen etter 10 min (dagsverkets dato brukes imens)
        if (v && (v.dato || now() - v.at < 10 * 60e3)) continue;
        const datoer = [...new Set([dag > base ? dag : base, base, forrigeDag(base)])];
        jobber.push(finnTogDato(t, datoer).then((dato) => { togDatoer[key] = { dato, at: now() }; }));
      }
    }
    if (jobber.length) await Promise.all(jobber);
  }

  // Fins ikke toget på datoen (søk etter et nattog om morgenen): vis gårsdagens hvis det fortsatt er underveis
  async function finnPaagaaende(valgt) {
    try { await loadTrain(valgt.id, valgt.date, false); } catch (e) {
      if (!/ 404$/.test(String(e && e.message))) return;
      const dato = forrigeDag(valgt.date);
      const d = await loadTrain(valgt.id, dato, false).catch(() => null);
      const st = d && trainStatus(d);
      if (st && !st.finished) valgt.date = dato;
    }
  }

  async function loadTraffic(id, date, force) {
    const k = id + '|' + date;
    const c = S.traffic[k];
    if (!force && c && now() - c.at < 30000) return c.data;
    const data = await api(`/api/stretch-overview?trainId=${encodeURIComponent(id)}&countryCode=NO&nominalDate=${encodeURIComponent(date)}`);
    S.traffic[k] = { data, at: now() };
    return data;
  }

  async function loadEvents() {
    if (S.events && now() - S.eventsAt < 300000) return;
    try { S.events = await api('/api/events'); S.eventsAt = now(); } catch (e) { /* driftsmeldinger er valgfrie */ }
  }

  async function loadCircs() { if (!S.circs || now() - (S.circsAt || 0) > 10 * 60e3) { S.circs = await api('/api/circulars'); S.circsAt = now(); } }
  // Samme regel som TOPAS: sirkulærer du er mottaker av og ikke har kvittert
  const unackCircs = () => (S.circs || []).filter((c) => c.isRecipient && !(c.circularAck && c.circularAck.isAcknowledged));
  function circBanner() {
    const u = unackCircs();
    if (!u.length) return '';
    // Høyst to linjer: antallet og «Les ›», ikke numrene på sirkulærene (Tor 20.12.2026)
    return `<button class="circban" data-act="orig" data-path="/resources/order-control"><b>${u.length} ${u.length === 1 ? 'sirkulære' : 'sirkulærer'} må kvitteres</b><span class="grow"></span>Les ›</button>`;
  }
  // Vakter endret i TPO (fra appen, Tor 20.12.2026): stort gult banner over sirkulærene, én linje per dag.
  // Gult, så det skiller seg fra det oransje sirkulærbanneret. Trykk åpner TPO-fanen med Godta og Avvis.
  function tpoBanner() {
    const l = S.tpoEnd || [];
    if (!l.length || !NATIV) return '';
    // Én linje per dag (Tor 20.12.2026). Er det mange (ny periode i TPO), de fire første, så oppmøtet ikke havner under kanten
    const vis = l.length > 5 ? l.slice(0, 4) : l;
    return `<button class="tpoban" data-act="tposide"><b>⚠ ${l.length === 1 ? '1 vakt' : l.length + ' vakter'} endret i TPO</b>${vis.map((x) => esc(x)).join('<br>')}${l.length > vis.length ? '<br>og ' + (l.length - vis.length) + ' til' : ''}<span class="ga">Godta eller avvis ›</span></button>`;
  }
  // Antallet som må kvitteres (sirkulærer + dagsverk) til appen: tall på Dagsverk-fanen og app-ikonet
  // (Tor 12.12.2026). Sendes bare når både sirkulærene og ferske dagsverk fra TOPAS er hentet, og bare ved endring.
  // Appen (og Android) ignorerer meldinger den ikke kjenner.
  let lastKvitter = -1;
  function tellAppKvitter() {
    if (!APP || !S.circs || !S.plan || fraCache) return;
    const datoer = new Set();
    for (const k of ['prev', 'curr', 'next']) { const p = S.plan[k]; if (p && p.requiresAcknowledgement) datoer.add(String(p.date || k)); }
    const sirk = unackCircs().length;
    const n = sirk + datoer.size;
    if (n === lastKvitter) return;
    lastKvitter = n;
    toApp({ kvitter: { antall: n, sirkulaerer: sirk, dagsverk: datoer.size } });
  }

  // Omkjøring (f.eks. annet spor Sandvika–Asker): TOPAS sorterer stasjonene etter plantid og
  // blander inn den andre kjøreveien, så stasjoner du har passert havner etter der du er.
  // Her sorteres passerte stasjoner etter faktisk tid, og stasjoner på den planlagte veien som
  // toget ikke kjørte (ingen faktisk tid, men beregnet tid før siste passering) legges til side.
  const actT = (s) => { const x = s.actualDepartureTime || s.actualArrivalTime; return x ? new Date(x).getTime() : null; };
  const expT = (s) => { const x = s.estimatedDepartureTime || s.estimatedArrivalTime || s.scheduledDepartureTime || s.scheduledArrivalTime; return x ? new Date(x).getTime() : null; };
  function arrangeStops(stops) {
    const idx = stops.map((s, i) => ({ s, i, a: actT(s) }));
    const acts = idx.filter((x) => x.a != null);
    let ordered = true;
    for (let k = 1; k < acts.length; k++) if (acts[k].a < acts[k - 1].a - 60e3) { ordered = false; break; }
    if (ordered) {
      const last = acts.length ? acts[acts.length - 1].i : -1;
      return { list: idx, last, rerouted: false, skipped: [] };
    }
    const passed = [...acts].sort((x, y) => x.a - y.a);
    const lastA = passed[passed.length - 1].a;
    const maxI = Math.max(...acts.map((x) => x.i));
    const rest = idx.filter((x) => x.a == null);
    const skipped = rest.filter((x) => x.i < maxI && (expT(x.s) || 0) < lastA);
    const upcoming = rest.filter((x) => !skipped.includes(x)).sort((x, y) => (expT(x.s) || 0) - (expT(y.s) || 0) || x.i - y.i);
    const list = [...passed, ...upcoming];
    return { list, last: passed[passed.length - 1].i, lastPos: passed.length - 1, rerouted: true, skipped: skipped.map((x) => x.s) };
  }

  // «Grønn bølge»-prognose: fra siste faktiske passering kjører toget planlagt kjøretid mellom
  // stasjonene. Kryssinger bortfaller så lenge toget er forsinket (oppholdet kortes ned til 1 min),
  // men det går aldri fra en stasjon der det står etter planen (kryssing eller stopp) før rutetid.
  // Kommer du tidlig til en oppsatt kryssing, står du til rutetid.
  function greenWave(stops, ar, curPos) {
    const out = new Map();
    if (curPos < 0) return out;
    const t = (x) => (x ? new Date(x).getTime() : null);
    const cur = ar.list[curPos].s;
    let prevDep = t(cur.actualDepartureTime) || t(cur.actualArrivalTime);
    let prevSDep = t(cur.scheduledDepartureTime) || t(cur.scheduledArrivalTime);
    if (prevDep == null || prevSDep == null) return out;
    // Står du på en stasjon med oppsatt opphold (kryssing)? TOPAS fører ofte samme tid som
    // ankomst og avgang når toget kommer inn, så «avgang» regnes som ekte bare når den er
    // senere enn ankomsten. Ellers står du til rutetid (minst 1 min).
    const cArr = t(cur.actualArrivalTime), cDep = t(cur.actualDepartureTime);
    const cSArr = t(cur.scheduledArrivalTime) || prevSDep;
    const curDwell = prevSDep - cSArr >= 60e3;
    const ikkeGaatt = cDep == null || (cArr != null && cDep - cArr < 30e3);
    if (ikkeGaatt && (curDwell || (!cur.justPassingThrough && cDep == null))) {
      prevDep = Math.max(prevSDep, (cArr ?? prevDep) + 60e3);
      out.set(ar.list[curPos].i, { arr: cArr ?? prevDep, dep: prevDep, dv: Math.round((prevDep - prevSDep) / 60e3), stop: true, cur: true });
    }
    for (let k = curPos + 1; k < ar.list.length; k++) {
      const s = ar.list[k].s;
      const sArr = t(s.scheduledArrivalTime) || t(s.scheduledDepartureTime);
      const sDep = t(s.scheduledDepartureTime) || sArr;
      if (sArr == null) continue;
      const run = Math.max(0, sArr - prevSDep);
      const arr = prevDep + run;
      // Står toget etter planen (avgang etter ankomst), er det en kryssing eller et stopp:
      // da går det aldri før rutetid, uansett hva TOPAS sier om «kjører forbi».
      const stop = sDep - sArr >= 60e3;
      const dep = stop ? Math.max(sDep, arr + 60e3) : arr;
      out.set(ar.list[k].i, { arr, dep, dv: Math.round((dep - sDep) / 60e3), stop });
      prevDep = dep; prevSDep = sDep;
    }
    return out;
  }

  function trainStatus(data) {
    if (!data || !data.stops) return null;
    const ar = arrangeStops(data.stops);
    const last = ar.last;
    const lastStop = data.stops[data.stops.length - 1];
    const finished = !!actT(lastStop) && last === data.stops.length - 1;
    return { last, finished, started: last >= 0, pos: last >= 0 ? shortName(data.stops[last].stopName) : '', delay: data.delayInMinutes, rerouted: ar.rerouted };
  }

  // ---------- visninger ----------
  // Feilmeldingen med en kort knapp, så det alltid er noe å trykke på (12.12.2026)
  const errBox = () => (S.err ? `<div class="err errk"><span class="grow">${esc(S.err)}</span><button class="err-igjen" data-act="refresh">Prøv igjen</button></div>` : '');
  // Avviket til et tog som er underveis, fra sanntid som alt er hentet (ingen nye kall)
  function liveHtml(id, date) {
    const c = S.trains[id + '|' + date];
    const ts = c && trainStatus(c.data);
    if (!ts || !ts.started || ts.finished) return '';
    const cls = ts.delay > 0 ? 'late' : 'early';
    return `<div class="live"><b class="${cls}">${ts.delay === 0 ? 'i rute' : fmtDelay(ts.delay) + ' min'}</b><span>ved ${esc(ts.pos)}</span></div>`;
  }
  function taskTitle(t) {
    const d = t.display || '';
    switch (t.type) {
      case 'DRIVING.TRAIN': return 'Kjør ' + d;
      case 'P1.PREPARATION.TASK': return 'Uttak ' + String(t.display2 || '').replace(/[[\]]/g, '');
      case 'D2.DISPOSAL.TASK': return 'Innsett ' + String(t.display2 || '').replace(/[[\]]/g, '');
      default: return d || t.externalType || t.type;
    }
  }
  // «Innsett og uttak» (0.4.19): oppgaver der det står uttak eller innsett får en knapp som åpner fanen i appen.
  // Typen fra TOPAS først, ellers teksten på oppgaven (store og små bokstaver). Kjøring har ingen knapp.
  function innsettUttak(t) {
    if (t.type === 'DRIVING.TRAIN') return '';
    if (t.type === 'P1.PREPARATION.TASK') return 'uttak';
    if (t.type === 'D2.DISPOSAL.TASK') return 'innsett';
    const s = [t.display, t.display2, t.externalType].map((x) => String(x || '')).join(' ').toLowerCase();
    return /uttak/.test(s) ? 'uttak' : /innsett/.test(s) ? 'innsett' : '';
  }
  function taskSub(t) {
    const a = shortName(t.startStationName || t.startStation), b = shortName(t.endStationName || t.endStation);
    let s = a && b && a !== b ? `${a} → ${b}` : a || b;
    if (t.type === 'ATTENDANCE.TASK' && t.display2) s += ' · ' + String(t.display2).replace(/[[\]]/g, '').replace('-', ' → ');
    return s;
  }

  // Kollegaer på togene du selv kjører denne dagen: fra dagsverket og fra sanntid per tog.
  // Bare DRIVING.TRAIN teller: folk på tog du bare reiser med (pass), eller som TOPAS henger på uttak/innsett,
  // skal ikke vises (Tor 7.12.2026).
  function colleagues(p) {
    if (!p) return [];
    const me = p.employeeId;
    const mine = tasksOf(p).filter((t) => t.type === 'DRIVING.TRAIN');
    const seen = new Map();
    const add = (x) => {
      if (!x || !x.employeeNumber || x.employeeNumber === me) return;
      const key = x.employeeNumber + '|' + x.trainId;
      if (seen.has(key)) return;
      const leg = mine.find((t) => trainNo(t.display) === trainNo(x.trainId));
      if (!leg) return;
      let rel = 'på ' + x.trainId, kind = 'other';
      if (leg && x.endStation === leg.startStation) { kind = 'before'; rel = `kjører ${x.trainId} før deg, du tar over på ${shortName(leg.startStationName)}`; }
      else if (leg && x.startStation === leg.endStation) { kind = 'after'; rel = `tar over ${x.trainId} etter deg på ${shortName(leg.endStationName)}`; }
      else if (x.startStation && x.endStation) rel = `${x.trainId} ${x.startStation}–${x.endStation}`;
      const hit = lookupPhone(x.firstName, x.lastName);
      seen.set(key, { emp: x.employeeNumber, name: [x.firstName, x.lastName].filter(Boolean).join(' '), role: x.roleOnBoard || '', duty: x.dutyId || '', gsmr: x.gsmrNumber || '', listTel: hit ? hit.tel : '', rel, kind, train: trainNo(x.trainId), leg, legStart: leg && shortName(leg.startStationName), legEnd: leg && shortName(leg.endStationName), role2: x.roleOnBoard || '', verne: x.isVerneombud, akan: x.isAkanContact });
    };
    for (const t of mine) { const s = t.staffOnboardAggregate; (Array.isArray(s) ? s : s ? [s] : []).forEach(add); }
    for (const t of mine) { const c = S.trains[trainNo(t.display) + '|' + togDato(t, p)]; ((c && c.data && c.data.staffOnboardAggregate) || []).forEach(add); }
    return [...seen.values()];
  }

  // Kollega som infolinje i dagslista; navnet ringer (nummer fra telefonlista)
  const PERSON = '\u0000P\u0000';
  const roleName = (r) => ({ CONDUCTOR: 'konduktør', DRIVER: 'lokfører', TRAINEE: 'aspirant' }[String(r).toUpperCase()] || String(r).toLowerCase());
  function personLine(text, c) {
    const tel = tels[c.emp] || c.listTel;
    const name = tel ? `<a class="plink" href="${esc(telHref(tel))}">${esc(c.name || 'Ukjent')}</a>` : `<b>${esc(c.name || 'Ukjent')}</b>`;
    return `<li class="pinfo"><span class="pico" aria-hidden="true">↳</span><span>${text.replace(PERSON, name)}${c.duty ? ` <span class="dim">· dv ${esc(c.duty)}</span>` : ''}</span></li>`;
  }

  // Delt dagsverk: del 1 slutter et annet sted enn den starter (f.eks. Alnabru → KRS), og del 2
  // starter der neste dag. Gir [del1, del2] som { key, p, duties, tasks }, eller bare én del.
  function dayPart(k) {
    const p = S.plan && S.plan[k];
    const tasks = tasksOf(p);
    return p ? { key: k, p, duties: p.dutyAggregates || [], tasks } : null;
  }
  // Stasjonen du hører til: der dagsverk oftest både starter og slutter (de siste 30 dagene appen har sett). Trengs for å skille
  // «ut i dag, hjem i morgen» fra «hjem i går, ny tur i dag» – begge er A→B og så B→A (25.12.2026).
  const HJEM_KEY = 'jobb-hjemstasjon';
  function hjemstasjon() {
    let sett = {};
    try { sett = JSON.parse(localStorage.getItem(HJEM_KEY) || '{}') || {}; } catch (e) { /* tomt */ }
    const foer = JSON.stringify(sett);
    for (const k of ['prev', 'curr', 'next']) {
      const x = dayPart(k);
      if (!x || !x.tasks.length || !x.p.date) continue;
      const a = x.tasks[0].startStation, b = x.tasks[x.tasks.length - 1].endStation;
      if (a && a === b) sett[isoDate(x.p.date)] = a; else delete sett[isoDate(x.p.date)];
    }
    sett = Object.fromEntries(Object.entries(sett).sort((a, b) => (a[0] < b[0] ? 1 : -1)).slice(0, 30));
    if (JSON.stringify(sett) !== foer) { try { localStorage.setItem(HJEM_KEY, JSON.stringify(sett)); } catch (e) { /* privat modus */ } }
    const antall = {};
    for (const s of Object.values(sett)) antall[s] = (antall[s] || 0) + 1;
    return Object.keys(antall).sort((a, b) => antall[b] - antall[a])[0] || '';
  }
  function splitPair(k) {
    const order = ['prev', 'curr', 'next'], i = order.indexOf(k);
    const me = dayPart(k);
    if (!me || !me.tasks.length) return me ? [me] : [];
    const hjem = hjemstasjon();
    // Tiden mellom delene når de hører sammen, ellers 0
    const linked = (a, b) => {
      if (!a || !b || !a.tasks.length || !b.tasks.length) return 0;
      const aFirst = a.tasks[0], aLast = a.tasks[a.tasks.length - 1], bFirst = b.tasks[0], bLast = b.tasks[b.tasks.length - 1];
      // Del 1 må gå hjemmefra. Vet vi ikke hvor hjemme er, må del 2 ende der del 1 startet.
      const hjemmefra = hjem ? aFirst.startStation === hjem : bLast.endStation === aFirst.startStation;
      const away = aLast.endStation && aLast.endStation !== aFirst.startStation;
      const gap = new Date(bFirst.startTime) - new Date(aLast.endTime);
      return away && hjemmefra && bFirst.startStation === aLast.endStation && gap > 0 && gap < 22 * 3600e3 ? gap : 0;
    };
    const nxt = i < 2 ? dayPart(order[i + 1]) : null, prv = i > 0 ? dayPart(order[i - 1]) : null;
    const fram = linked(me, nxt), bak = linked(prv, me);
    // Passer dagen med begge naboene, hører den til den med kortest hvile
    if (bak && (!fram || bak <= fram)) return [prv, me];
    return fram ? [me, nxt] : [me];
  }

  function renderDag() {
    const p = curPlan();
    const parts = splitPair(S.day);
    const delt = parts.length === 2;
    const allDuties = parts.flatMap((x) => x.duties);
    const first = allDuties[0], lastPart = parts[parts.length - 1];
    const lastD = lastPart && lastPart.duties[lastPart.duties.length - 1];
    const lastTask = lastPart && lastPart.tasks[lastPart.tasks.length - 1];
    const label = {};
    for (const k of ['prev', 'curr', 'next']) label[k] = relLabel(S.plan && S.plan[k] && S.plan[k].date) || { prev: 'Forrige', curr: 'Denne', next: 'Neste' }[k];
    const nums = parts.map((x) => x.duties.map((d) => d.dutyId).join(', ')).filter(Boolean);
    const ord = ['prev', 'curr', 'next'], di = ord.indexOf(S.day);
    const dayNav = `<button class="iconbtn" data-act="day" data-v="${ord[di - 1] || ''}" ${di > 0 ? '' : 'disabled'} aria-label="${esc(label[ord[di - 1]] || 'Forrige dag')}">${ICON_BACK}</button>` +
      `<button class="iconbtn" data-act="day" data-v="${ord[di + 1] || ''}" ${di < 2 ? '' : 'disabled'} aria-label="${esc(label[ord[di + 1]] || 'Neste dag')}">${ICON_FWD}</button>`;
    let h;
    if (NATIV) {
      // Tittel, dag, forrige/neste dag og Oppdater står i appens egne linjer – oppmøtet blir øverst
      meldTopp({ tittel: nums.length ? 'Dagsverk ' + nums.join(' → ') : 'Dagsverk', dag: S.day !== 'curr' ? String(label[S.day] || '') : '', forrige: di > 0, neste: di < 2 });
      // Forrige/neste dag vannrett øverst i siden, som i TPO – ikke i søylen (Tor 21.12.2026)
      const dagTxt = parts[0] && parts[0].p && parts[0].p.date ? dayLabel(parts[0].p.date) : String(label[S.day] || '');
      h = `<div class="hdr dagnav">${dayNav.split('</button>')[0]}</button><div class="grow" style="text-align:center;font-weight:600">${esc(dagTxt)}</div>${dayNav.split('</button>')[1]}</button></div>`;
    } else {
      h = `<div class="hdr"><div class="grow"><h1>${nums.length ? 'Dagsverk ' + esc(nums.join(' → ')) : 'Dagsverk'}</h1>${S.day !== 'curr' ? `<div class="sm" style="color:var(--late);font-weight:600">${esc(label[S.day])}</div>` : ''}</div>
      ${dayNav}<button class="iconbtn" data-act="refresh" aria-label="Oppdater">${ICON_REFRESH}</button></div>`;
    }
    if (first) {
      const sluttTid = lastTask && new Date(lastTask.endTime) > new Date(lastD.endTime) ? lastTask.endTime : lastD.endTime;
      h += `<div class="oppm"><div class="oppm-tid">${hm(first.startTime)}</div>
        <div class="oppm-txt"><b>Oppmøte ${esc(shortName(first.startStationName))}</b><span>${esc(dayLabel(parts[0].p.date))}</span>${delt ? '' : `<span>Ferdig ${hm(sluttTid)} · ${dur(first.startTime, sluttTid)}</span>`}</div></div>`;
    }
    h += errBox();
    for (const x of parts) {
      if (x.p.requiresAcknowledgement) h += `<button class="warn" data-act="orig" data-path="/"><b>Dagsverket må kvitteres${delt ? ' (' + esc(dayLabel(x.p.date)) + ')' : ''}</b><span class="grow"></span>Åpne TOPAS</button>`;
      if (x.p.note) h += `<div class="ev">${esc(x.p.note)}</div>`;
    }
    if (!parts.some((x) => x.tasks.length)) return h + `<div class="empty">${S.loading ? 'Henter' : 'Ingen oppgaver denne dagen.'}</div>`;
    // Snarvei til vognopptakene for dagens tog på SharePoint (åpnes med SharePoint-snarveien)
    h += voLink(parts[0]);
    parts.forEach((x, n) => {
      if (delt) {
        const d0 = x.duties[0], a = x.tasks[0];
        const st = n === 0 ? d0.startTime : (a ? a.startTime : d0.startTime);
        h += `<div class="delthdr${n ? ' del2' : ''}"><div class="dh-tid">${hm(st)}</div><div class="grow"><b>Dagsverk ${esc(x.duties.map((d) => d.dutyId).join(', '))}${n === 1 ? ' – retur' : ''}</b><span>${esc(dayLabel(x.p.date))} · start ${esc(shortName((a && (a.startStationName || a.startStation)) || d0.startStationName))}</span></div></div>`;
        if (n > 0) h += voLink(x);
      }
      if (!delt) h += '<div class="sechdr">Oppgaver</div>';
      h += renderTaskList(x.p, x.tasks);
    });
    // iPhone (12.12.2026): feilet hentingen, står det «uten nett» i stedet for «henter nytt …» («Prøv igjen» står i feilboksen
    // øverst), og linja blir oransje når kopien er over ett døgn gammel. Android (uten NATIV) har teksten som før.
    const kopiFeil = NATIV && fraCache && !!S.err && !S.loading;
    const kopiGammel = kopiFeil && now() - S.planAt > 86400000;
    h += `<div class="xs dim oppdatert"${kopiGammel ? ' style="color:var(--late);font-weight:600"' : ''}>${fraCache ? 'Lagret kopi fra ' + esc(relLabel(new Date(S.planAt).toLocaleDateString('sv-SE', { timeZone: 'Europe/Oslo' })).toLowerCase()) + ' kl. ' : 'Oppdatert '}${hm(new Date(S.planAt).toISOString())}${fraCache ? (kopiFeil ? ' – uten nett' : ' – henter nytt') : ''}</div>`;
    return h;
  }

  function leftTxt(ms) {
    const m = Math.max(0, Math.ceil(ms / 60000));
    return m < 60 ? `${m} min igjen` : `${Math.floor(m / 60)} t ${m % 60} min igjen`;
  }

  // «I rute til stammen»-skjemaet: 40 min før avgang med første tog fra Alnabru i økta
  const SKJEMA_KEY = 'jobb-skjema';
  const skjemaDone = (() => { try { return JSON.parse(localStorage.getItem(SKJEMA_KEY) || '{}'); } catch (e) { return {}; } })();
  const saveSkjema = () => { try { localStorage.setItem(SKJEMA_KEY, JSON.stringify(skjemaDone)); } catch (e) { /* privat modus */ } };
  // Svar fra appen: sender / sendt / feil
  // Uten status (Angre i appen): raden får knappene tilbake.
  window.__jobbSkjemaStatus = (key, st) => {
    if (st && (st.status === 'sender' || st.status === 'venter') && !st.at) st.at = Date.now();
    if (st && st.status === 'sendt') st.sendtAt = Date.now();   // liten belønning når raden blir grønn
    if (st) skjemaDone[key] = st; else delete skjemaDone[key];
    saveSkjema(); if (host) render();
  };
  function needsSkjema(t) {
    if (t.type !== 'DRIVING.TRAIN') return false;
    const fromAln = /alnabru/i.test(t.startStationName || '') || /^aln/i.test(t.startStation || '');
    if (!fromAln) return false;
    const b = blockOf(t.startTime);
    if (!b) return false;
    const first = allDrives().find((x) => new Date(x.t.startTime) >= b.st && new Date(x.t.startTime) <= b.en);
    return !!first && first.t.startTime === t.startTime;
  }
  const skjemaState = (key) => {
    const v = skjemaDone[key];
    if (typeof v === 'string') return { svar: v, status: 'aapnet' };
    // Avbrutt mens den sendte: kan være sendt – aldri «ikke sendt» (kodegjennomgang 21.12.2026)
    if (v && v.status === 'sender' && Date.now() - (v.at || 0) > 120e3) return { ...v, status: 'usikker', msg: 'Sendingen ble avbrutt – skjemaet kan likevel være sendt' };
    if (v && v.status === 'venter' && Date.now() - (v.at || 0) > 120e3) return { ...v, status: 'feil', msg: 'Sendingen ble avbrutt før den startet' };
    return v || null;
  };
  function skjemaInfo(p, t) {
    const tog = trainNo(t.display), dato = togDato(t, p), key = tog + '|' + dato;
    const at = new Date(new Date(t.startTime).getTime() - 40 * 60e3);
    const st = skjemaState(key);
    let sub = 'Var loket på stammen 40 min før avgang?', cls = '';
    if (st && st.status === 'sender') { sub = 'Sender skjemaet'; cls = ' sending'; }
    // iPhone-appen venter noen sekunder før den sender, med «Angre» i boblen nederst
    else if (st && st.status === 'venter') { sub = `Sender «${st.svar === 'ja' ? 'Ja' : 'Nei'}» om noen sekunder`; cls = ' sending'; }
    else if (st && st.status === 'sendt') { sub = `✓ Sendt kl. ${esc(st.tid || '')}: ${esc(st.msg || (st.svar === 'ja' ? 'Ja' : 'Nei'))}`; cls = ' done' + (Date.now() - (st.sendtAt || 0) < 1500 ? ' pop' : ''); }
    else if (st && st.status === 'feil') { sub = `✗ Ikke sendt: ${esc(st.msg || '')}`; cls = ' err'; }
    // Kan være sendt: si det, og la Tor sjekke i skjemaet før han sender igjen (aldri blindt to ganger)
    else if (st && st.status === 'usikker') { sub = `<b>Kan være sendt</b> (${st.svar === 'ja' ? 'Ja' : 'Nei'}): ${esc(st.msg || '')}.<br>Åpne og se om Forms sier at svaret er registrert, før du trykker Send.`; cls = ' err'; }
    else if (st) sub = `Åpnet med «${st.svar === 'ja' ? 'Ja' : 'Nei'}» – husk å trykke Send`;
    const t0 = now(), due = !(st && st.status === 'sendt') && t0 >= at.getTime() - 30 * 60e3 && t0 < new Date(t.startTime).getTime() + 30 * 60e3;
    // Sendt: ingen Send-knapper igjen – ett trykk til ville sendt skjemaet en gang til
    const btns = st && st.status === 'sendt' ? ''
      : st && (st.status === 'sender' || st.status === 'venter') ? '<span class="pill">Sender</span>'
      : st && st.status === 'usikker' ? `<div class="sk-btns"><button data-act="skjemasendt" data-tog="${esc(tog)}" data-dato="${esc(dato)}">Var sendt</button><button data-act="skjema" data-v="${esc(st.svar)}" data-aapne="1" data-tog="${esc(tog)}" data-dato="${esc(dato)}">Åpne</button></div>`
      : st && st.status === 'feil' ? `<div class="sk-btns"><button data-act="skjema" data-v="${esc(st.svar)}" data-aapne="1" data-tog="${esc(tog)}" data-dato="${esc(dato)}">Åpne</button></div>`
      : `<div class="sk-btns"><button data-act="skjema" data-v="ja" data-tog="${esc(tog)}" data-dato="${esc(dato)}">Send Ja</button><button data-act="skjema" data-v="nei" data-tog="${esc(tog)}" data-dato="${esc(dato)}">Send Nei</button></div>`;
    return { tog, at, due, html: `<div class="task skjema${due ? ' due' : ''}${cls}"><div class="t-time"><b>${hm(at.toISOString())}</b><span>skjema</span></div>
      <div class="t-main"><b>Lok til stamme – ${esc(tog)}</b><span class="sk-sub">${sub}</span></div>${btns}</div>` };
  }
  function skjemaRow(p, t) {
    if (!APP) return '';
    return `<li>${skjemaInfo(p, t).html}</li>`;
  }
  // Øverst på Dagsverk når det er tid for skjemaet (30 min før til 30 min etter avgang), så du slipper å lete
  function skjemaBanner() {
    if (!APP) return '';
    for (const x of allDrives()) {
      if (!needsSkjema(x.t)) continue;
      const inf = skjemaInfo(x.p, x.t);
      if (inf.due || ['sender', 'venter'].includes((skjemaState(inf.tog + '|' + togDato(x.t, x.p)) || {}).status)) return `<div class="skban">${inf.html}</div>`;
    }
    return '';
  }


  // Koder og telefonnumre for stedet (lagt inn av deg i appen, lagret i nøkkelringen på telefonen)
  window.__jobbSetTpoEndringer = (list) => { const ny = Array.isArray(list) ? list.map(String) : []; if (JSON.stringify(ny) === JSON.stringify(S.tpoEnd || [])) return; S.tpoEnd = ny; if (host) render(); };
  window.__jobbSetSteder = (list) => { S.steder = Array.isArray(list) ? list : []; if (host) render(); };
  const stedNorm = (x) => String(x || '').toLowerCase().replace(/[^a-zæøå]/g, '');
  function stedFor(name) {
    const n = stedNorm(name);
    if (!n) return null;
    return (S.steder || []).find((s) => { const m = stedNorm(s.navn); return m && (n === m || n.startsWith(m)); }) || null;
  }
  function stedInfo(name) {
    if (!APP) return '';
    const st = stedFor(name);
    if (!st) return '';
    const felt = st.felt || [];
    if (!felt.length) return `<li><button class="stedlegg" data-act="steder" data-v="${esc(st.navn)}">Legg inn koder og telefonnumre for ${esc(st.navn)} ›</button></li>`;
    // Tor 7.12.2026: hver kode er én kompakt rad i oppgavelista (trykk = endre), i stedet for grå boks med svarte fliser
    const nokkel = '<svg class="srad-ik" viewBox="0 0 24 24" aria-hidden="true"><circle cx="8" cy="15" r="4"/><path d="M10.85 12.15 19 4M18 5l2 2M15 8l2 2"/></svg>';
    const koder = felt.filter((f) => f.type !== 'tlf').map((f) => `<li><button class="srad" data-act="steder" data-v="${esc(st.navn)}" aria-label="${esc(st.navn)}, ${esc(f.navn)}: ${esc(f.verdi)}. Trykk for å endre">${nokkel}<span class="srad-tx"><span>${esc(st.navn)}</span><small>${esc(f.navn)}</small></span><b class="srad-kode">${esc(f.verdi)}</b><span class="srad-chev" aria-hidden="true">›</span></button></li>`).join('');
    const tlf = felt.filter((f) => f.type === 'tlf').map((f) => `<a class="tk sm" href="${esc(telHref(f.verdi))}">${ICON_PHONE} ${esc(f.navn)}</a>`).join('');
    const tlfLi = tlf ? `<li><div class="sted-tlf srad-tlf">${tlf}${koder ? '' : `<button class="tk sm" data-act="steder" data-v="${esc(st.navn)}" aria-label="Endre koder og telefonnumre for ${esc(st.navn)}">Endre</button>`}</div></li>` : '';
    return koder + tlfLi;
  }

  // Lenke til vognopptakene for togene i en del av dagsverket, med det appen har funnet
  function voLink(part) {
    const ids = [...new Set(part.tasks.filter((t) => t.type === 'DRIVING.TRAIN').map((t) => trainNo(t.display)).filter(Boolean))];
    if (!ids.length) return '';
    const url = SP_URL() + '#fd-tog=' + ids.join(',') + '&dato=' + isoDate(part.p.date);
    const txt = ids.map((id) => {
      const inf = S.info[id] || {}, v = inf.vogn;
      if (!v) return APP ? `${id} – ${inf.vognStatus ? 'ikke lagt ut ennå' : 'ser etter'}` : id;
      return `${id} · ${v.lengde != null ? v.lengde + ' m' : '–'} · ${v.vekt != null ? v.vekt + ' t' : '–'}${inf.vognNy ? ` · nytt opptak ${inf.vognNy}` : ''}`;
    }).join(' / ');
    return `<a class="vo-link" href="${esc(url)}" target="_blank" rel="noopener"><b>Vognopptak</b><span>${esc(txt)}</span><span aria-hidden="true">›</span></a>`;
  }

  // Merker fra FIDO per stasjon (K+, ubetjent, kunngjøringer), slått på i Innstillinger
  window.__jobbSetFido = (o) => { S.fido = o || null; if (host) render(); };
  function fidoMarks(trainId, date, stopName) {
    const f = S.fido;
    if (!f || !f.stasjoner || String(f.tog) !== String(trainNo(trainId)) || (f.dato && date && f.dato !== date)) return '';
    const n = stedNorm(stopName);
    const st = f.stasjoner.find((x) => { const m = stedNorm(x.navn); return m && n && (m === n || m.startsWith(n) || n.startsWith(m)); });
    if (!st) return '';
    const v = f.vis || {};
    let h = '';
    if (v.k && st.kpluss) h += '<span class="fm">K+</span>';
    if (v.u && st.ubetjent) h += '<span class="fm" aria-label="Ubetjent">△</span>';
    if (v.kg && st.kunngj) h += `<span class="fm fm-k" aria-label="${st.kunngj} kunngjøringer">⚠︎${st.kunngj}</span>`;
    return h;
  }

  function renderTaskList(p, tasks) {
    if (!tasks.length) return '<div class="empty">Ingen oppgaver.</div>';
    let h = '';
    const folk = colleagues(p);
    const t0 = now();
    let curIdx = -1;
    const today = isToday(p);
    if (today || tasks.some((t) => taskOngoing(t, p, t0))) {
      curIdx = tasks.findIndex((t) => taskOngoing(t, p, t0));
      if (curIdx < 0) curIdx = tasks.findIndex((t) => new Date(t.startTime).getTime() + shiftFor(t, p) > t0);
    }
    const stedSett = new Set();
    const stedOnce = (name) => { const st = stedFor(name); if (!st || stedSett.has(st.navn)) return ''; stedSett.add(st.navn); return stedInfo(name); };
    h += '<ol class="list">' + tasks.map((t, ti) => {
      const sh = t.type === 'DRIVING.TRAIN' ? 0 : shiftFor(t, p);
      const st = new Date(t.startTime).getTime() + sh;
      const et = t.type === 'DRIVING.TRAIN' ? effEnd(t, togDato(t, p)) : new Date(t.endTime).getTime() + sh;
      const isNow = t0 >= st && t0 < et;
      const done = t0 >= et;
      const drive = t.type === 'DRIVING.TRAIN';
      const live = drive ? liveHtml(trainNo(t.display), togDato(t, p)) : '';
      const cls = ['task', drive ? 'drive' : '', isNow ? 'now' : '', done && !isNow ? 'done' : ''].join(' ');
      const attrs = drive ? `data-act="train" data-id="${esc(trainNo(t.display))}" data-date="${esc(togDato(t, p))}"` : '';
      const mine = drive ? folk.filter((c) => c.train === trainNo(t.display)) : [];
      const before = mine.filter((c) => c.kind === 'before').map((c) => personLine(`Du tar over fra ${PERSON} på ${esc(c.legStart || '')}`, c)).join('');
      const after = mine.filter((c) => c.kind !== 'before').map((c) => c.kind === 'after'
        ? personLine(`${PERSON} tar over etter deg på ${esc(c.legEnd || '')}`, c)
        : personLine(`${PERSON}${c.role2 ? ' (' + esc(roleName(c.role2)) + ')' : ''} er også på toget`, c)).join('');
      const stedFør = ti === 0 ? stedOnce(t.startStationName || t.startStation) : '';
      // iPhone-appen: uttak og innsett får knappen «Registrer uttak» / «Registrer innsett» på raden. Raden er da ikke
      // selv en knapp (den gjorde ingenting fra før). Android (uten NATIV) er uendret.
      const iu = NATIV ? innsettUttak(t) : '';
      if (iu) {
        return stedFør + before + `<li ${ti === curIdx && ti > 2 ? 'data-cur="1"' : ''}><div class="${cls} iu">
        <div class="t-time"><b>${hm(t.startTime)}</b><span>${hm(t.endTime)}</span></div>
        <div class="t-main"><b class="light">${esc(taskTitle(t))}</b><span>${esc(taskSub(t))}</span></div>
        ${isNow ? `<span class="pill">NÅ · ${leftTxt(et - t0)}</span>` : ''}<div class="sk-btns"><button class="iu-btn" data-act="innsettuttak" data-v="${iu}">Registrer ${iu}</button></div></div></li>` + after + stedOnce(t.endStationName || t.endStation);
      }
      return stedFør + (needsSkjema(t) ? skjemaRow(p, t) : '') + before + `<li ${ti === curIdx && ti > 2 ? 'data-cur="1"' : ''}><button class="${cls}" ${attrs}>
        <div class="t-time"><b>${hm(t.startTime)}</b><span>${hm(t.endTime)}</span></div>
        <div class="t-main"><b class="${drive ? '' : 'light'}">${esc(taskTitle(t))}</b><span>${esc(taskSub(t))}</span></div>
        ${live}${isNow ? `<span class="pill">NÅ · ${leftTxt(et - t0)}</span>` : drive ? '<span class="mut" aria-hidden="true">›</span>' : ''}</button></li>` + after + stedOnce(t.endStationName || t.endStation);
    }).join('') + '</ol>';
    return h;
  }

  function myLegFor(id, dato) {
    // Kjører du samme tognummer to dager på rad, gjelder oppgaven den dagen toget du ser på går
    for (const k of dato ? ['curr', 'next', 'prev'] : []) {
      const p = S.plan && S.plan[k];
      const t = tasksOf(p).find((x) => x.type === 'DRIVING.TRAIN' && trainNo(x.display) === id && togDato(x, p) === dato);
      if (t) return t;
    }
    for (const k of ['curr', 'next', 'prev']) {
      const t = tasksOf(S.plan && S.plan[k]).find((x) => x.type === 'DRIVING.TRAIN' && trainNo(x.display) === id);
      if (t) return t;
    }
    return null;
  }

  // Lok (fra vendingsliste, lokparkering og GTPS) og vognopptak med ATC-verdier – fylles av appen
  function infoCard(d) {
    const inf = S.info[String(d.trainId)] || {};
    let h = '<section class="info">';
    if (inf.lok) {
      const l = inf.lok;
      h += `<div class="irow"><span class="ilab">Lok</span><span class="grow"><b>${esc(l.tekst || '')}</b>${l.sted ? `<div class="xs mut" style="white-space:pre-line">${esc(l.sted)}</div>` : ''}${l.kilde ? `<div class="xs dim">${esc(l.kilde)}</div>` : ''}</span>${l.kart ? `<button class="tk sm" data-act="kart" data-v="${esc(l.kart)}">Kart</button>` : ''}</div>`;
      h += lokMeta(inf);
    } else if (APP) {
      h += `<div class="irow"><span class="ilab">Lok</span><span class="grow mut sm">${esc(inf.lokStatus || 'Leter i vendingslista')}</span></div>`;
      if (inf.lokStatus) h += lokMeta(inf);
    }
    const v = inf.vogn;
    if (v) {
      const a = atc(v) || {};
      h += `<div class="irow"><span class="ilab">Tog</span><span class="grow"><b>${v.lengde ? v.lengde + ' m' : '–'} · ${v.vekt ? v.vekt + ' t' : '–'}</b>
        <div class="xs mut">Brems ${v.bremseprosent ? v.bremseprosent + ' %' : '–'} ${esc(v.bremsegruppe || '')} · sth ${v.sth || '–'}${v.loktype ? ' · ' + esc(v.loktype) : ''}</div></span></div>
        <div class="atc"><div><span>Sth</span><b>${a.sth || '–'}</b></div><div><span>Lengde</span><b>${a.lengde || '–'}</b></div><div><span>T</span><b>${a.t || '–'}</b></div><div><span>R</span><b>${a.r || (a.rLav ? '&lt;30 %' : '–')}</b></div></div>
        <div class="xs mut" style="padding:2px 2px 0">ATC for gruppe <b>${a.gruppe === 'G' ? 'G' : 'P-R'}</b>${v.laget ? ' · vognopptak laget ' + esc(v.laget) : ''}<br>Kontroller mot vognopptaket</div>`;
    } else if (APP) {
      h += `<div class="irow"><span class="ilab">Tog</span><span class="grow mut sm">${esc(inf.vognStatus || 'Vognopptaket er ikke klart ennå')}</span></div>`;
    }
    h += `<button class="atcbtn" data-act="atc">${S.showAtc ? 'Skjul ATC-tabell' : 'ATC-tabell'}</button>${S.showAtc ? atcTable() : ''}</section>`;
    return (inf.lok || v || APP) ? h : '';
  }

  // Arbeidsøkter: oppgaver med under 3 t mellomrom hører sammen. Et delt dagsverk (f.eks. ut
  // til KRS, hvile, og retur neste dag) blir da to økter. Lange oppgaver som ikke er kjøring (hvile/overnatting) teller ikke.
  // Regnes bare ut på nytt når S.plan er byttet ut – før ble alle arbeidsøktene bygget for hver kjøreoppgave
  // (kvadratisk med antall oppgaver, kodegjennomgang 21.12.2026)
  function workBlocks() {
    if (wbMemo.plan === S.plan && wbMemo.v) return wbMemo.v;
    const v = workBlocksBeregn();
    wbMemo = { plan: S.plan, v };
    return v;
  }
  function workBlocksBeregn() {
    const iv = [], seen = new Set();
    for (const k of ['prev', 'curr', 'next']) {
      const p = S.plan && S.plan[k];
      for (const d of (p && p.dutyAggregates) || []) {
        const key = d.dutyId + '|' + d.startTime;
        if (seen.has(key)) continue;
        seen.add(key);
        const ts = (d.taskAggregates || []).filter((t) => t.type === 'DRIVING.TRAIN' || new Date(t.endTime) - new Date(t.startTime) < 3 * 3600e3)
          .map((t) => ({ st: new Date(t.startTime), en: new Date(t.endTime) })).sort((a, b) => a.st - b.st);
        const ds = new Date(d.startTime), de = new Date(d.endTime);
        if (!ts.length) { iv.push({ st: ds, en: de, duty: d.dutyId, from: shortName(d.startStationName) }); continue; }
        ts[0].st = ds < ts[0].st ? ds : ts[0].st;   // oppmøtet hører til første økt
        ts[0].duty = d.dutyId; ts[0].from = shortName(d.startStationName);
        if (de - ts[ts.length - 1].en < 3 * 3600e3 && de > ts[ts.length - 1].en) ts[ts.length - 1].en = de;
        iv.push(...ts.map((t) => ({ ...t, duty: d.dutyId })));
      }
    }
    iv.sort((a, b) => a.st - b.st);
    const blocks = [];
    for (const x of iv) {
      const b = blocks[blocks.length - 1];
      if (b && x.st - b.en < 3 * 3600e3) { if (x.en > b.en) b.en = x.en; }
      else blocks.push({ st: x.st, en: x.en, duty: x.duty, from: x.from || '' });
    }
    return blocks;
  }
  function blockOf(iso) {
    const t = new Date(iso);
    return workBlocks().find((b) => b.st <= t && t <= b.en) || null;
  }
  // Dagsverk-siden: hvilket lok du skal ha til neste tog, og hvor det står
  let lokBannerShown = false;
  function lokBanner() {
    const t = pickTrain();
    const inf = t && S.info[t.id];
    const l = inf && inf.lok;
    if (!l && !(inf && inf.lokStatus)) return '';
    const main = l ? `<b>${esc(t.id)}: ${esc(l.tekst)}</b>${l.sted ? `<div class="xs" style="white-space:pre-line">${esc(l.sted)}</div>` : ''}`
                   : `<b>${esc(t.id)}: lok ikke funnet</b><div class="xs">${esc(inf.lokStatus)}</div>`;
    const lest = APP ? (inf.lokHenter ? ' · henter' : inf.lokHentet ? ` · lest ${esc(inf.lokHentet)}` : '') : '';
    lokBannerShown = true;
    const chips = skiftParts().chips;
    return `<div class="lokwrap"><button class="lokban" data-act="train" data-id="${esc(t.id)}" data-date="${esc(t.date)}"><span class="grow">${main.replace(/<\/div>$/, lest + '</div>')}</span>›</button>${APP ? `<button class="lokre" data-act="lokrefresh" ${inf.lokHenter ? 'disabled' : ''} aria-label="Hent lokparkering på nytt">${ICON_REFRESH}</button>` : ''}${chips}</div>`;
  }
  // Skifting og parkering: to svarte bokser (lok og stamme) med knapp for å ringe teamleder.
  // Start: lokets spor er forhåndsutfylt fra lokparkering. Slutt (siste tog hjem til Alnabru):
  // parkeringen fra lokparkering, med tydelig beskjed om den er funnet og når.
  // Boksen kan minimeres og tas fram igjen. Nummeret til teamleder lagres bare på telefonen.
  const LOK_SPOR = ['R52', 'R53', 'R54', 'R55'];
  const STAMME_SPOR = ['R31', 'R32', 'R42', 'R43', 'R44', 'R45'];
  const TL_KEY = 'jobb-teamleder';
  const getTL = () => { try { return localStorage.getItem(TL_KEY) || ''; } catch (e) { return ''; } };
  // Lokoppsetter: vises når loket ikke har et spor i lokparkering. Nummeret lagres bare på telefonen.
  const LO_KEY = 'jobb-lokoppsetter';
  const kladd = (k) => { try { return localStorage.getItem(k + '-kladd') || ''; } catch (e) { return ''; } };
  const getLO = () => { try { return localStorage.getItem(LO_KEY) || ''; } catch (e) { return ''; } };
  const isAln = (t) => /alnabru/i.test(t.endStationName || '') || /^aln/i.test(t.endStation || '');
  const drv = (x) => ({ id: trainNo(x.t.display), date: togDato(x.t, x.p), st: new Date(x.t.startTime), en: new Date(x.t.endTime), task: x.t });

  function skiftTargets() {
    const t0 = now(), bl = workBlocks(), drives = allDrives().map(drv);
    const inBlock = (b) => drives.filter((d) => d.st >= b.st && d.st <= b.en);
    const out = {};
    // start: første tog i økta du er på eller skal på (innen 24 t), til 30 min etter avgang
    const bs = bl.find((b) => b.en > t0 && b.st - t0 < 24 * 3600e3);
    const f = bs && inBlock(bs)[0];
    const fromAln = (t) => /alnabru/i.test(t.startStationName || '') || /^aln/i.test(t.startStation || '');
    if (f && fromAln(f.task) && t0 < f.st.getTime() + 30 * 60e3) out.start = f;
    // slutt: siste tog i økta (nå eller ferdig for under 2 t siden) som ender på Alnabru
    const be = bl.find((b) => b.st <= t0 && t0 < b.en.getTime() + 2 * 3600e3);
    const ds = be ? inBlock(be) : [];
    const l = ds[ds.length - 1];
    if (l && isAln(l.task) && t0 >= l.st && !(out.start && out.start.id === l.id)) out.park = l;
    return out;
  }
  function isParkTrain(id, startIso) {
    const bl = workBlocks(), st = new Date(startIso);
    const b = bl.find((x) => x.st <= st && st <= x.en);
    if (!b) return false;
    const ds = allDrives().map(drv).filter((d) => d.st >= b.st && d.st <= b.en);
    const l = ds[ds.length - 1];
    return !!l && l.id === id && l.st.getTime() === st.getTime() && isAln(l.task);
  }

  function loCall() {
    const lo = getLO();
    return lo ? `<div class="sref-lo"><a class="sref-call" href="${esc(telHref(lo))}">Ring lokoppsetter</a></div>`
              : `<div class="sref-lo"><span class="sref-tl"><input type="tel" inputmode="tel" placeholder="Lokoppsetters nr." value="${esc(kladd(LO_KEY))}" data-loinp="1" aria-label="Lokoppsetters telefonnummer"><button class="tk sm" data-act="losave">Lagre</button></span></div>`;
  }
  function skiftBox(kind, d) {
    const key = kind + '|' + d.id + '|' + d.date;
    const mine = skift[key] || {};
    const inf = S.info[d.id] || {};
    const l = inf.lok;
    let auto = '', note = '';
    if (kind === 'start') {
      auto = l && l.sted ? (l.sted.match(/R5[2-5]/) || [])[0] || '' : '';
      if (!auto) note = `<div class="sref-note">Ikke funnet på spor i lokparkering${inf.lokHentet ? ' (lest ' + esc(inf.lokHentet) + ')' : ''} – spør teamleder eller lokoppsetter</div>`;
    } else {
      auto = (l && l.park) || '';
      note = auto ? `<div class="sref-note ok">✓ Funnet i lokparkering kl. ${esc(inf.parkTid || inf.lokHentet || '')}: ${esc(l.parkDetaljer || (l.parkStatus === 'står der' ? 'loket står på ' + auto : 'planlagt ' + auto))}</div>`
                  : l && l.parkStatus === 'ikke planlagt' ? `<div class="sref-note">Parkeringen er ikke planlagt ennå${inf.lokHentet ? ' (lest ' + esc(inf.lokHentet) + ')' : ''} – ring vaktleder eller lokoppsetter</div>`
                  : `<div class="sref-note">Ikke funnet i lokparkering${inf.lokHentet ? ' (lest ' + esc(inf.lokHentet) + ')' : ''} – spør teamleder eller lokoppsetter</div>`;
    }
    const lok = mine.lok || auto, stamme = mine.stamme || '';
    const title = kind === 'start' ? `Skifting ${esc(d.id)}` : `Parkering ${esc(d.id)}`;
    if (mine.min) {
      // Minimert: liten knapp på lok-linja over (se lokBanner)
      return { chip: `<button class="sref-chip" data-act="skiftmin" data-key="${esc(key)}" data-v="0" aria-label="Vis ${kind === 'start' ? 'skifting' : 'parkering'}: lok ${esc(lok || 'ikke valgt')}, stamme ${esc(stamme || 'ikke valgt')}">${kind === 'start' ? ICON_SWAP : '<b>P</b>'} ${esc(lok || '–')}/${esc(stamme || '–')}</button>` };
    }
    // Trykk på et felt: appen viser et ark med store knapper (lett å treffe i farta)
    const gspor = (v) => /^G-spor/.test(v || '');
    const box = (felt, label, val, opts) => gspor(val) ? `<button class="sref sref-g" data-act="sporvalg" data-key="${esc(key)}" data-felt="${felt}" data-opts="${opts.join(',')}" data-val="${esc(val)}" data-title="${esc(label)}" aria-label="${label}: G-spor. Trykk for å velge spor"><span class="sref-lab">${label}</span><span class="sref-val">🎉 G-spor 🥳</span></button>` : `<button class="sref" data-act="sporvalg" data-key="${esc(key)}" data-felt="${felt}" data-opts="${opts.join(',')}" data-val="${esc(val || '')}" data-title="${esc(label + ' – ' + (kind === 'start' ? 'skifting ' : 'parkering ') + d.id)}" aria-label="${label}: ${esc(val || 'ikke valgt')}. Trykk for å velge spor"><span class="sref-lab">${label}</span><span class="sref-val">${esc(val || 'Velg')}</span></button>`;
    const tl = getTL();
    const call = tl ? `<a class="sref-call" href="${esc(telHref(tl))}">Ring teamleder</a>`
                    : `<span class="sref-tl"><input type="tel" inputmode="tel" placeholder="Teamleders nr." value="${esc(kladd(TL_KEY))}" data-tlinp="1" aria-label="Teamleders telefonnummer"><button class="tk sm" data-act="tlsave">Lagre</button></span>`;
    return `<section class="sref-wrap"><div class="sref-top"><b class="grow">${title}</b>${call}
      <button class="lokre" data-act="lokrefresh" data-id="${esc(d.id)}" data-date="${esc(d.date)}" ${inf.lokHenter ? 'disabled' : ''} aria-label="Les lokparkering på nytt">${ICON_REFRESH}</button>
      <button class="lokre" data-act="skiftmin" data-key="${esc(key)}" data-v="1" aria-label="Minimer">${ICON_UP}</button></div>
      ${note}${auto ? '' : loCall()}<div class="srefs">${box('lok', 'Lok', lok, LOK_SPOR)}${box('stamme', 'Stamme', stamme, kind === 'park' ? ['totrinn'] : STAMME_SPOR)}</div></section>`;
  }
  // Skifting (start) står øverst i Dagsverk. Parkering (når du er ferdig for dagen) står nederst.
  function skiftParts() {
    if (!APP) return { boxes: '', chips: '', park: '' };
    const tg = skiftTargets();
    const start = tg.start && skiftBox('start', tg.start), park = tg.park && skiftBox('park', tg.park);
    const all = [park, start].filter(Boolean);
    return {
      boxes: typeof start === 'string' ? start : '',
      park: typeof park === 'string' ? park : '',
      chips: all.filter((x) => x.chip).map((x) => x.chip).join(''),
    };
  }
  function skiftRef() {
    const sp = skiftParts();
    // har lokBanner ikke vist knappene (ingen lokboks), vis dem på egen linje
    return (lokBannerShown ? '' : (sp.chips ? `<div class="chiprow">${sp.chips}</div>` : '')) + sp.boxes;
  }

  // «Oppdatert 19:42» og knapp for å lese lokparkering på nytt
  function lokMeta(inf) {
    if (!APP || !inf) return '';
    const txt = inf.lokHenter ? 'Henter lokparkering' : inf.lokHentet ? `Lokparkering lest ${esc(inf.lokHentet)}` : '';
    return `<div class="lokmeta"><span class="grow">${txt}</span><button class="tk sm" data-act="lokrefresh" ${inf.lokHenter ? 'disabled' : ''} aria-label="Hent lokparkering på nytt">${ICON_REFRESH} Hent på nytt</button></div>`;
  }

  // Resten av dagsverket etter dette toget
  function restOfDuty(leg) {
    if (!leg) return '';
    let plan = null;
    for (const k of ['prev', 'curr', 'next']) if (tasksOf(S.plan && S.plan[k]).includes(leg)) plan = S.plan[k];
    const rest = tasksOf(plan).filter((t) => new Date(t.startTime) >= new Date(leg.endTime) && t !== leg);
    if (!rest.length) return '<div class="xs dim" style="padding:4px 6px 16px">Ingen flere oppgaver i dagsverket etter dette toget.</div>';
    return `<section class="rest"><div class="xs dim" style="padding:0 2px 4px;font-weight:600;text-transform:uppercase;letter-spacing:.04em">Resten av dagsverket</div>` +
      rest.map((t) => {
        const drive = t.type === 'DRIVING.TRAIN';
        const inner = `<span class="rt">${hm(t.startTime)}–${hm(t.endTime)}</span><span class="grow">${esc(taskTitle(t))}</span>`;
        return drive ? `<button class="rrow" data-act="train" data-id="${esc(trainNo(t.display))}" data-date="${esc(togDato(t, plan))}">${inner}<span class="mut">›</span></button>` : `<div class="rrow">${inner}</div>`;
      }).join('') + '</section>';
  }

  function renderTrafikk(d) {
    const t = S.traffic[S.train.id + '|' + S.train.date];
    if (!t) return '<div class="empty">Henter trafikk</div>';
    const stops = (t.data && t.data.stopsWithMeetingTrains) || [];
    if (!stops.length) return '<div class="empty">Ingen trafikkdata for toget.</div>';
    const own = String(d.trainId);
    const chip = (m) => {
      const me = String(m.trainId) === own;
      const dl = m.delay == null ? '' : m.delay > 0 ? `<b class="late">+${m.delay}</b>` : m.delay < 0 ? `<b class="early">${m.delay}</b>` : '<b class="dim">0</b>';
      return `<button class="mt${me ? ' me' : ''}${m.direction === 'OPPOSITE' ? ' mot' : ''}" data-act="train" data-id="${esc(m.trainId)}" data-date="${esc(isoDate(m.nominalDate))}"${me ? ' data-cur' : ''}>` +
        `<span class="pil">${m.direction === 'OPPOSITE' ? '▲' : '▼'}</span>${esc(m.trainId)} ${dl}${m.track ? ` <span class="dim">(${esc(m.track)})</span>` : ''}</button>`;
    };
    const gap = (list) => list.length ? `<div class="tr-gap">${list.map(chip).join('')}</div>` : '';
    let h = '<div class="trafikk">';
    for (const st of stops) {
      const ms = st.meetingTrains || [];
      const at = ms.filter((m) => m.position === 'AT_STOP');
      h += gap(ms.filter((m) => m.position === 'BEFORE_RELATIVE_TO_SELECTED_ROUTE'));
      h += `<div class="tr-st${st.justPassingThrough ? ' pass' : ''}${at.some((m) => String(m.trainId) === own) ? ' here' : ''}"><span class="tr-nm">${esc(shortName(st.stopName))}</span><span class="tr-ch">${at.map(chip).join('')}</span></div>`;
      h += gap(ms.filter((m) => m.position === 'AFTER_RELATIVE_TO_SELECTED_ROUTE'));
    }
    return h + '</div><div class="xs dim" style="padding:8px 4px">▼ samme retning · ▲ motgående · (spor) · trykk et tog for sanntid</div>';
  }

  // Tog-fanen uten valgt tog (12.12.2026): én rad per kjøreoppgave i dagsverket som alt er hentet.
  // Trykk åpner den vanlige togsiden. I iPhone-appen vises lista også mens søkefeltet er åpent.
  function mineTog() {
    if (!S.plan) return '';
    const p = S.plan[autoDay()];
    let rader = tasksOf(p).filter((t) => t.type === 'DRIVING.TRAIN').map((t) => ({ t, p }));
    let tittel = p && (isToday(p) || rader.some((x) => taskOngoing(x.t, p, now()))) ? 'Dine tog i dag' : 'Dine tog ' + String(relLabel(p && p.date) || '').toLowerCase();
    let medDag = false;
    if (!rader.length) { rader = allDrives().filter((x) => new Date(x.t.endTime).getTime() > now()); tittel = 'Dine neste tog'; medDag = true; }
    if (!rader.length) return '';
    return `<div class="sechdr">${esc(tittel)}</div><ol class="list">` + rader.map(({ t, p: pl }) => {
      const id = trainNo(t.display), date = togDato(t, pl);
      const sub = [medDag ? relLabel(pl.date) : '', taskSub(t)].filter(Boolean).join(' · ');
      return `<li><button class="task drive" data-act="train" data-id="${esc(id)}" data-date="${esc(date)}">
        <div class="t-time"><b>${hm(t.startTime)}</b><span>${hm(t.endTime)}</span></div>
        <div class="t-main brytes"><b>${esc(id)}</b><span>${esc(sub)}</span></div>
        ${liveHtml(id, date)}<span class="mut" aria-hidden="true">›</span></button></li>`;
    }).join('') + '</ol>';
  }
  function renderTogListe() {
    const liste = mineTog();
    let h = NATIV ? '<div style="height:6px"></div>' : '<div class="hdr"><h1>Tog</h1></div>';
    h += errBox();
    if (liste) return h + liste + (NATIV ? '<div class="xs dim" style="padding:0 4px 8px">Andre tog: ' + (S.togListe ? 'skriv tognummeret i søkefeltet.' : 'trykk på søkeknappen og skriv tognummeret.') + '</div>' : '');
    if (!S.plan && S.loading) return h + '<div class="empty">Henter</div>';
    return h + `<div class="empty">${NATIV ? 'Ingen kjøreoppgaver i dagsverket. Søk på et tognummer for å se et tog.' : 'Ingen tog valgt. Trykk på en kjøreoppgave i dagsverket.'}</div>`;
  }

  function renderTog() {
    if (!S.train || S.togListe) { if (NATIV) meldTopp({ side: 'tog', tittel: '' }); return renderTogListe(); }
    const c = S.trains[S.train.id + '|' + S.train.date];
    const d = c && c.data;
    // iPhone-appen: «Tog 1234» står i navigasjonstittelen, ikke en gang til i siden (12.12.2026)
    if (NATIV) meldTopp({ side: 'tog', tittel: 'Tog ' + String((d && d.trainId) || S.train.id) });
    let h = APP ? '<div class="hdr">' : `<div class="hdr"><button class="iconbtn" data-act="tab" data-v="dag" aria-label="Tilbake">${ICON_BACK}</button>`;
    // Fant ikke toget (f.eks. feil nummer i søket): feilen med «Prøv igjen», og dine tog under
    if (!d) return (NATIV ? '<div style="height:6px"></div>' : h + `<div class="grow"><h1>${esc(S.train.id)}</h1></div></div>`) + (S.err ? errBox() + mineTog() : '<div class="empty">Henter</div>');
    const ts = trainStatus(d);
    const stops = d.stops || [];
    const leg = myLegFor(S.train.id, S.train.date);
    const dcls = d.delayInMinutes > 0 ? 'late' : 'early';
    h += `<div class="grow"><div style="display:flex;align-items:baseline;gap:8px">${NATIV ? '' : `<h1>${esc(d.trainId)}</h1>`}
      ${d.trainCompany ? `<span class="badge">${esc(d.trainCompany)}</span>` : ''}
      <span class="sm mut" style="white-space: normal; overflow-wrap: anywhere">${esc(shortName(stops[0] && stops[0].stopName))} → ${esc(shortName(stops[stops.length - 1] && stops[stops.length - 1].stopName))}</span></div>
      <div class="xs mut">${ts.finished ? 'Framme' : ts.started ? 'Ved ' + esc(ts.pos) : 'Ikke startet'}${leg ? ` · du kjører ${esc(shortName(leg.startStationName))} ${hm(leg.startTime)} → ${esc(shortName(leg.endStationName))}` : ''}</div></div>
      <div style="text-align:right;line-height:1.1"><div class="${dcls}" style="font-size:20px;font-weight:700">${d.cancelled === 'Y' ? 'Innst.' : fmtDelay(d.delayInMinutes)}</div><div class="xs dim">min</div></div></div>`;
    // FIDO for dette toget, og meny med TOPAS' andre togsider
    const [yy, mm, dd] = S.train.date.split('-');
    const fidoUrl = `https://fido.banenor.no/Rolle/Rute/${dd}.${mm}.${yy}/${encodeURIComponent(trainNo(d.trainId) || S.train.id)}`;
    h += `<div class="togknapper"><a class="tk tk-fido" href="${esc(fidoUrl)}" target="_blank" rel="noopener">FIDO for ${esc(d.trainId)}</a>
      <button class="tk" data-act="togmeny" aria-label="Flere valg" aria-expanded="${S.togMeny ? 'true' : 'false'}"><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="9.5"/><circle cx="8" cy="12" r=".6"/><circle cx="12" cy="12" r=".6"/><circle cx="16" cy="12" r=".6"/></svg></button></div>`;
    if (S.togMeny) {
      const nominal = S.train.date + 'T00:00:00.000Z';
      const hash = '#trainId=' + encodeURIComponent(d.trainId) + '&nominalDate=' + encodeURIComponent(nominal);
      const sider = [['Sanntid (TOPAS)', '/train-info/realtime/timetable'], ['APC', '/train-info/realtime/apc'], ['Hendelser', '/train-info/events'], ['Kjøretøy', '/train-info/rollingstock'], ['Personell', '/train-info/personnel']];
      h += `<div class="togmeny">${sider.map(([t, path]) => `<button class="tk" data-act="orig" data-path="${esc(path + hash)}">${esc(t)}</button>`).join('')}</div>`;
    }
    // iPhone-appen: valget står fast øverst, også når du ruller (Tor 28.12.2026, skisse). Android har det her som før.
    const seg = `<div class="tseg">${[['sanntid', 'Sanntid'], ['trafikk', 'Trafikk']].map(([v, t]) => `<button data-act="togfane" data-v="${v}"${S.togFane === v ? ' class="on"' : ''}>${t}</button>`).join('')}</div>`;
    if (NATIV) h = `<div class="tfast">${seg}</div>` + h; else h += seg;
    h += errBox();
    if (S.togFane === 'trafikk') return h + renderTrafikk(d);
    // driftsmeldinger for toget
    const evs = ((S.events && S.events.operationalInformationEvents) || []).filter((e) => (e.affectedTrains || []).some((t) => String(t.trainId) === String(d.trainId) && isoDate(t.nominalDate) === S.train.date));
    for (const e of evs) {
      const txt = (e.texts && e.texts.nB && (e.texts.nB.driver || e.texts.nB.conductor)) || '';
      if (txt) h += `<div class="ev">${esc(txt)}</div>`;
    }
    h += infoCard(d);
    h += `<div class="cols"><span style="width:8px"></span><span class="grow">Stasjon</span><span style="width:22px;text-align:right">Sp</span><span style="width:42px;text-align:right">Plan</span><span style="width:42px;text-align:right">Fakt.</span><span style="width:28px;text-align:right">Avv</span></div><ol class="list" style="gap:0;padding-top:2px">`;
    const ar = arrangeStops(stops);
    if (ar.rerouted) {
      h = h.replace('<div class="cols">', `<div class="ev">Toget har kjørt en annen vei enn planlagt. Stasjonene er sortert etter faktisk tid, ikke slik TOPAS viser dem.${ar.skipped.length ? ` Ikke kjørt forbi: ${esc(ar.skipped.map((x) => shortName(x.stopName)).join(', '))}.` : ''}</div><div class="cols">`);
    }
    const curPos = ar.list.findIndex((x) => x.i === ts.last);
    const gw = S.prognose !== 'topas' ? greenWave(stops, ar, curPos) : new Map();
    if (curPos >= 0 && !ts.finished && stops.length) {
      const endS = ar.list[ar.list.length - 1];
      const g = gw.get(endS.i);
      const back = [...gw.entries()].find(([, v]) => v.dv <= 0);
      const backStop = back && stops[back[0]];
      const prog = S.prognose !== 'topas'
        ? `${g ? `Framme ${esc(shortName(endS.s.stopName))} ca. ${hm(new Date(g.arr).toISOString())} (${fmtDelay(Math.round((g.arr - new Date(endS.s.scheduledArrivalTime || endS.s.scheduledDepartureTime).getTime()) / 60e3))})` : ''}${backStop && (ts.delay || 0) > 0 ? ` · i rute igjen ved ${esc(shortName(backStop.stopName))}` : ''}`
        : 'TOPAS sin beregning';
      h = h.replace('<div class="cols">', `<div class="progbar"><div class="chips">${[['gronn', 'Grønn bølge'], ['topas', 'TOPAS']].map(([k, l]) => `<button data-act="prognose" data-v="${k}" class="${(S.prognose || 'gronn') === k ? 'on' : ''}">${l}</button>`).join('')}</div><div class="xs mut">${prog}</div></div><div class="cols">`);
    }
    ar.list.forEach(({ s, i }, pos) => {
      const passed = pos < curPos, cur = pos === curPos && !ts.finished;
      const you = leg && (s.stopId === leg.startStation || s.stopId === leg.endStation);
      const plan = s.scheduledDepartureTime || s.scheduledArrivalTime;
      const actIso = s.actualDepartureTime || s.actualArrivalTime;
      const estIso = s.estimatedDepartureTime || s.estimatedArrivalTime;
      const gvAll = gw.get(i);
      // Endestasjonen når toget er framme: vis faktisk ankomst, ikke beregnet avgang
      const endeFramme = ts.finished && pos === ar.list.length - 1;
      const gv = !endeFramme && (!actIso || (gvAll && gvAll.cur)) ? gvAll : null;
      const act = gv ? hm(new Date(gv.stop ? gv.dep : gv.arr).toISOString()) : actIso ? hm(actIso) : estIso ? hm(estIso) : '';
      const dv = s.departureDelay ?? s.arrivalDelay;
      const trackChanged = s.actualTrack && s.scheduledTrack && s.actualTrack !== s.scheduledTrack;
      // Ankomst og opphold (kryssing o.l.): vises når toget står minst 1 min
      const sArrIso = s.scheduledArrivalTime, sDepIso = s.scheduledDepartureTime;
      const dwell = sArrIso && sDepIso ? Math.round((new Date(sDepIso) - new Date(sArrIso)) / 60e3) : 0;
      const hasDwell = dwell >= 1;
      const arrAct = s.actualArrivalTime ? hm(s.actualArrivalTime) : gv ? hm(new Date(gv.arr).toISOString()) : s.estimatedArrivalTime ? hm(s.estimatedArrivalTime) : '';
      // Avvik ved ankomst der toget står (f.eks. +5 inn til kryssingen, så i rute ut igjen)
      const arrMs = s.actualArrivalTime ? new Date(s.actualArrivalTime).getTime() : gvAll ? gvAll.arr : s.estimatedArrivalTime ? new Date(s.estimatedArrivalTime).getTime() : null;
      const arrDv = hasDwell && arrMs != null && sArrIso ? Math.round((arrMs - new Date(sArrIso).getTime()) / 60e3) : null;
      const arrDvTxt = arrDv != null ? `<small class="c-arr ${arrDv > 0 ? 'late' : 'early'}" style="${s.actualArrivalTime ? 'font-style:normal' : ''}">${fmtDelay(arrDv)}</small>` : '';
      const cls = ['stop', passed ? 'pass' : '', cur ? 'cur' : '', you && !cur ? 'you' : '', hasDwell ? 'dwell' : ''].join(' ');
      const dot = cur ? 'var(--acc)' : you ? 'var(--youtx)' : passed ? 'var(--line)' : 'transparent';
      const stopping = !s.justPassingThrough;
      let name = shortName(s.stopName);
      const takeover = leg && s.stopId === leg.startStation;
      if (!takeover && leg && s.stopId === leg.endStation) name += ' · du går av';
      // Der du tar over: et lite symbol i stedet for tekst, og huskelinja «Nye togdata lagt inn»
      const tdKey = 'td|' + trainNo(d.trainId) + '|' + S.train.date;
      const tdDone = !!skift[tdKey];
      // Nye togdata trengs bare der toget settes sammen (togets første stasjon), ikke ved vanlig førerbytte underveis
      const tdNeed = takeover && pos === 0;
      const tdIcon = takeover ? `<span class="fm" title="Du tar over her" aria-label="Du tar over her">▶</span>${tdNeed && tdDone ? '<span class="fm fm-ok" aria-label="Nye togdata lagt inn">✓ data</span>' : ''}` : '';
      // Trykk på en stasjon toget ikke har gått fra ennå: «Varsle når toget går herfra» (Tor 7.12.2026)
      const kanVarsle = APP && !s.actualDepartureTime && !s.actualArrivalTime && !ts.finished;
      const varsles = (S.varselKeys || []).includes(`${d.trainId}|${S.train.date}|${s.stopId}`);
      const vAttr = kanVarsle || varsles ? ` data-act="togvarsel" data-stop="${esc(String(s.stopId))}" data-navn="${esc(shortName(s.stopName))}" data-siste="${pos === ar.list.length - 1 ? '1' : ''}"` : '';
      const bell = varsles ? '<span class="fm fm-ok" aria-label="Følger toget">🔔</span>' : '';
      h += `<li class="${cls}${vAttr ? ' tapp' : ''}" ${cur ? 'data-cur="1"' : ''}${vAttr}><span class="dot" style="background:${dot}"></span>
        <span class="c-name" style="font-weight:${stopping ? 700 : 400}${s.cancelled === 'Y' ? ';text-decoration:line-through' : ''}">${esc(name)}${tdIcon}${bell}${fidoMarks(d.trainId, S.train.date, s.stopName)}${hasDwell ? `<small class="c-sub">${dwell} min opphold · ank. ${hm(sArrIso)}</small>` : ''}</span>
        <span class="c-sp" style="${trackChanged ? 'color:var(--late);font-weight:700' : ''}">${esc(s.actualTrack || s.plannedTrack || '')}</span>
        <span class="c-pl">${hasDwell ? `<small class="c-arr">${hm(sArrIso)}</small>` : ''}${hm(plan)}</span>
        <span class="c-ac" style="${actIso && !gv ? '' : 'font-style:italic;font-weight:400'}">${hasDwell ? `<small class="c-arr" style="${s.actualArrivalTime ? 'font-style:normal' : 'font-style:italic'}">${arrAct}</small>` : ''}${act}</span>
        <span class="c-dv ${(gv ? gv.dv : dv) > 0 ? 'late' : 'early'}" style="${gv ? 'font-style:italic;opacity:.8' : ''}">${arrDvTxt}${gv ? fmtDelay(gv.dv) : actIso ? fmtDelay(dv) : ''}</span></li>`;
      if (tdNeed && !tdDone && APP) {
        h += `<li class="tdrow"><button class="tdbtn" data-act="togdata" data-key="${esc(tdKey)}"><span class="tdbox" aria-hidden="true"></span>Nye togdata lagt inn</button></li>`;
      }
    });
    // Forklaringen bak et trykk, med én ting per linje – ikke en lang grå linje (kodegjennomgang 21.12.2026)
    h += `</ol><div class="xs mut" style="padding:8px 6px 2px">Oppdatert ${hm(new Date(c.at).toISOString())}${APP && !ts.finished ? ' · trykk på en stasjon for varsel' : ''}</div>
      <details class="xs" style="padding:2px 6px 8px"><summary class="mut">Slik leser du lista</summary><ul style="margin:4px 0 0;padding-left:18px;color:var(--tx)">
      <li><b>Fet</b> = stopp</li><li>Liten tid over = ankomst der toget står</li>
      <li><i>Kursiv</i> = beregnet (${S.prognose === 'topas' ? 'TOPAS' : 'grønn bølge: kryssinger bortfaller, aldri før rutetid fra stopp'})</li>
      <li>Farget spor = sporendring</li>${APP && ts.finished ? '<li>Toget er framme i TOPAS, så det er ingen varsler å slå på</li>' : ''}</ul></details>`;
    h += restOfDuty(leg);
    return h;
  }

  function renderSirk() {
    const antall = S.circs ? S.circs.length + ' publisert' : '';
    // iPhone-appen har «Sirkulærer» i navigasjonstittelen: ingen egen tittellinje, antallet står sist i filterraden (12.12.2026)
    let h = (NATIV ? '<div style="height:6px"></div>' : `<div class="hdr"><div class="grow"><h1>Sirkulærer</h1></div><span class="sm mut">${antall}</span></div>`) + `
      <button class="warn" data-act="orig" data-path="/resources/order-control"><b>Kvittering</b><span class="grow">gjøres i TOPAS</span>Åpne ›</button>
      <input class="search" type="search" placeholder="Søk: stasjon, bane eller nummer" value="${esc(S.circQ)}" data-inp="circQ" aria-label="Søk i sirkulærer">
      <div class="chips">${[['naa', 'Gjelder nå'], ['meg', 'Til meg'], ['fav', 'Favoritter'], ['alle', 'Alle']].map(([k, l]) => `<button data-act="cf" data-v="${k}" class="${S.circFilter === k ? 'on' : ''}">${l}</button>`).join('')}${NATIV && antall ? `<span class="sm mut" style="margin-left:auto;align-self:center">${antall}</span>` : ''}</div>`;
    h += errBox();
    if (!S.circs) return h + '<div class="empty">Henter</div>';
    const t0 = now(), q = S.circQ.trim().toLowerCase();
    let list = S.circs.filter((c) => {
      if (S.circFilter === 'naa' && !(new Date(c.validFrom) <= t0 && (!c.validTo || new Date(c.validTo).getTime() + 86400000 > t0))) return false;
      if (S.circFilter === 'meg' && !c.isRecipient) return false;
      if (S.circFilter === 'fav' && !c.isFavorite) return false;
      if (q && !(c.circularId + ' ' + c.title).toLowerCase().includes(q)) return false;
      return true;
    });
    list.sort((a, b) => new Date((b.publication && b.publication.publishedFrom) || b.validFrom) - new Date((a.publication && a.publication.publishedFrom) || a.validFrom));
    const shown = list.slice(0, 150);
    const d = (s) => (s ? new Date(s).toLocaleDateString('nb-NO', { day: '2-digit', month: '2-digit', year: '2-digit', timeZone: 'UTC' }) : '');
    h += '<ol class="list">' + shown.map((c) => {
      const lines = String(c.title || '').split(/\r?\n/).map((s) => s.trim()).filter(Boolean);
      // Titler kommer i STORE BOKSTAVER: gjør dem lesbare, men behold forkortelser og tognummer
      const ACR = /^\(?(SJN|TJN|ORV|FIDO|ETCS|STM|ERTMS|ATC|DSB|NSB|CN|GMB|OSLO S|S|V|DR)\)?[.,:]?$/;
      const SMALL = /^(i|og|på|til|av|for|fra|med|ved|om|en|et|kl\.?)$/;
      const fixWord = (w, title) => {
        if (/\d/.test(w) || ACR.test(w)) return w;
        const l = w.toLowerCase();
        return title && !SMALL.test(l) ? l.charAt(0).toUpperCase() + l.slice(1) : l;
      };
      const sentence = (s) => { const t = s.split(' ').map((w) => fixWord(w, false)).join(' '); return t.charAt(0).toUpperCase() + t.slice(1); };
      const titled = (s) => s.split(' ').map((w) => fixWord(w, true)).join(' ');
      const multi = lines.length > 1;
      const head = multi ? lines.slice(0, 2).map(titled).join(' · ') : sentence(lines[0] || '');
      const rest = lines.slice(2).map(sentence).join('. ');
      return `<li><button class="circ" data-act="circ" data-id="${esc(c.circularId)}"><div class="top"><span>${esc(c.circularId)}${c.isFavorite ? ' ★' : ''}</span><span>${d(c.validFrom)}–${d(c.validTo)}</span></div>
        <b>${esc(head)}</b>${rest ? `<span class="rest">${esc(rest)}</span>` : ''}</button></li>`;
    }).join('') + '</ol>';
    if (!list.length) h += '<div class="empty">Ingen treff.</div>';
    if (list.length > shown.length) h += `<div class="empty sm">Viser 150 av ${list.length}. Søk for å snevre inn.</div>`;
    return h;
  }

  // Snarveier du bruker ofte på jobb
  function renderLenker() {
    const p = S.plan && S.plan.curr;
    const d = new Date();
    const dd = String(d.getDate()).padStart(2, '0') + '.' + String(d.getMonth() + 1).padStart(2, '0') + '.' + d.getFullYear();
    const sp = SP_URL();
    const tog = [...new Set(tasksOf(p).filter((t) => t.type === 'DRIVING.TRAIN').map((t) => trainNo(t.display)).filter(Boolean))];
    const links = [
      { t: 'Vognopptak', s: tog.length ? 'Dine tog i dag: ' + tog.join(', ') : 'SharePoint', u: sp + '#fd-tog=' + tog.join(',') + '&dato=' + isoDate(p && p.date) },
      { t: 'Vendingsliste i dag', s: dd, u: sp + '/Delte%20dokumenter/Forms/AllItems.aspx?id=' + encodeURIComponent(SP_SITE() + '/Delte dokumenter/Vendingslister/' + dd) },
      { t: 'FIDO', s: 'Bane NOR', u: 'https://fido.banenor.no/Rolle/Foerer' },
      { t: 'GTPS', s: 'Lokposisjoner', u: 'https://gtps2.cargonet.no/login.page' },
      { t: 'Lokparkering', s: 'Alnabru', u: 'https://alnabru.cnlok.org' },
      { t: 'SharePoint', s: 'Operativ driftsinformasjon CN', u: sp },
    ];
    return `<div class="hdr"><div class="grow"><h1>Lenker</h1></div></div><ol class="list">` + links.map((l) => `<li><a class="task drive" href="${esc(l.u)}" target="_blank" rel="noopener" style="text-decoration:none;color:inherit">
      <div class="t-main"><b>${esc(l.t)}</b><span>${esc(l.s)}</span></div><span style="font-size:20px;opacity:.5">›</span></a></li>`).join('')
      + `<li style="margin-top:12px"><button class="task" data-act="orig"><div class="t-main"><b class="light">Vanlig TOPAS</b><span>Åpne den originale siden</span></div></button></li></ol>`;
  }

  const ICON_BACK = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M15 18l-6-6 6-6"/></svg>';
  // Ikoner på knappene i stedet for tegn og emoji (kodegjennomgang 21.12.2026)
  const ICON_FWD = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 18l6-6-6-6"/></svg>';
  const ICON_UP = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 15l6-6 6 6"/></svg>';
  const ICON_SWAP = '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" style="vertical-align:-2px"><path d="M7 7h13l-4-4M17 17H4l4 4"/></svg>';
  const ICON_PHONE = '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true" style="vertical-align:-2px"><path d="M6.6 10.8a15.1 15.1 0 0 0 6.6 6.6l2.2-2.2a1 1 0 0 1 1-.25 11.4 11.4 0 0 0 3.6.57 1 1 0 0 1 1 1V20a1 1 0 0 1-1 1A17 17 0 0 1 3 4a1 1 0 0 1 1-1h3.5a1 1 0 0 1 1 1c0 1.25.2 2.45.57 3.57a1 1 0 0 1-.25 1z"/></svg>';
  const ICON_REFRESH = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 12a9 9 0 1 1-3-6.7L21 8"/><path d="M21 3v5h-5"/></svg>';

  let lastView = '';
  let pendingScroll = true;
  function render() {
    if (!root) return;
    if (S.dayAuto && S.plan) S.day = autoDay();
    const scroll = mainEl.scrollTop;
    let html = S.view === 'tog' ? renderTog() : S.view === 'sirk' ? renderSirk() : S.view === 'lenker' ? renderLenker() : renderDag();
    if (S.view === 'dag') { lokBannerShown = false; const lb = lokBanner(); html = skjemaBanner() + lb + skiftRef() + html + skiftParts().park; }
    if (S.view === 'dag' || S.view === 'tog') html = (S.view === 'dag' ? tpoBanner() : '') + circBanner() + html;
    tellAppKvitter();
    // behold fokus i søkefeltet
    const active = root.activeElement && root.activeElement.dataset && root.activeElement.dataset.inp;
    const caret = active ? root.activeElement.selectionStart : 0;
    const telEl = root.querySelector('[data-telinp]');
    const telVal = telEl ? telEl.value : null;
    // Feltene for teamleder og lokoppsetter ble tømt ved hver nytegning (senest hvert 30. s) mens du skrev
    const beh = ['tlinp', 'loinp'].map((k) => { const e = root.querySelector('[data-' + k + ']'); return e ? [k, e.value, root.activeElement === e] : null; }).filter(Boolean);
    if (S.meny) {
      const m = S.meny, url = vognUrl(m.id, m.date);
      html += `<div class="lpmeny-bg" data-act="lpclose"></div><div class="lpmeny" role="menu" aria-label="Tog ${esc(m.id)}">
        <div class="lp-tit">Tog ${esc(m.id)}</div>
        <button role="menuitem" data-act="train" data-id="${esc(m.id)}" data-date="${esc(m.date)}">Vis toget</button>
        <a role="menuitem" href="${esc(url)}" target="_blank" rel="noopener">Vognopptak</a>
        <button role="menuitem" data-act="lokrefresh" data-id="${esc(m.id)}" data-date="${esc(m.date)}">Hent lokparkering på nytt</button>
        <button class="lp-av" data-act="lpclose">Avbryt</button></div>`;
    }
    // Bare bytt ut innholdet når noe faktisk er endret: før ble hele siden tegnet på nytt opptil tre ganger per
    // henting, og et trykk midt i en ny tegning kunne gå tapt (kodegjennomgang 21.12.2026)
    if (html !== lastMainHtml) {
      lastMainHtml = html;
      // Forklaringer som er foldet ut («Slik leser du lista») står åpne også etter en ny tegning (feiljakt 22.12.2026):
      // linja «Oppdatert HH:MM» endrer seg hvert minutt, og da klappet forklaringen sammen mens du leste.
      const apen = [...mainEl.querySelectorAll('details')].map((d) => d.open);
      mainEl.innerHTML = html;
      if (apen.some(Boolean)) { const nye = mainEl.querySelectorAll('details'); if (nye.length === apen.length) nye.forEach((d, i) => { if (apen[i]) d.open = true; }); }
      if (telVal != null) { const n = root.querySelector('[data-telinp]'); if (n) { n.value = telVal; n.focus(); } }
      for (const [k, v, f] of beh) { const n = root.querySelector('[data-' + k + ']'); if (n) { n.value = v; if (f) n.focus(); } }
    }
    root.querySelectorAll('.tabs button[data-v]').forEach((b) => b.classList.toggle('on', b.dataset.v === S.view));
    if (active) { const el = root.querySelector(`[data-inp="${active}"]`); if (el) { el.focus(); el.setSelectionRange(caret, caret); } }
    const key = S.view + (S.train ? S.train.id : '') + S.day + S.togFane + (S.togListe ? 'L' : '');
    if (key !== lastView) { lastView = key; pendingScroll = true; mainEl.scrollTop = 0; }
    else mainEl.scrollTop = scroll;
    sendSnapshot();
    // Som vanlig TOPAS: hopp til der du er (pågående oppgave / togets posisjon) så snart det finnes
    if (pendingScroll) {
      const cur = mainEl.querySelector('[data-cur]');
      if (cur) { cur.scrollIntoView({ block: 'center' }); pendingScroll = false; }
    }
  }

  // Et bilde av Dagsverk-siden til appen, så den kan vise det med en gang neste gang den åpnes,
  // før TOPAS i det hele tatt har lastet (Tor 6.12.2026). Bare ferske data, og bare når noe er endret.
  let lastSnap = '', snapT = null;
  function sendSnapshot() {
    if (APP !== 'dag' || S.view !== 'dag' || fraCache || S.err || S.meny || !root) return;
    clearTimeout(snapT);
    snapT = setTimeout(() => {
      if (!root) return;
      const html = root.innerHTML;
      if (html === lastSnap) return;
      lastSnap = html;
      const p = S.plan && S.plan[S.day];
      toApp({ dagCache: html, dato: p && p.date ? isoDate(p.date) : '', scroll: mainEl ? mainEl.scrollTop : 0 });
    }, 800);
  }

  // ---------- oppdatering ----------
  // To «hent alt på nytt» rett etter hverandre for samme visning, dag og tog deler én henting (feiljakt 22.12.2026):
  // når appen åpnes etter lang tid, ber både siden selv (visibilitychange) og appen (__jobbRefresh) om det samme,
  // og før ble dagsplanen og alle togene hentet dobbelt. Har visningen, dagen eller toget endret seg, hentes det på nytt.
  function refresh(force) {
    if (!force) return hent(false);
    const nokkel = S.view + '|' + S.day + '|' + (S.train ? S.train.id + '/' + S.train.date : '');
    const p0 = refresh.tvungen;
    if (p0 && p0.nokkel === nokkel) return p0.p;
    const mitt = { nokkel, p: null };
    refresh.tvungen = mitt;
    const ferdig = () => { if (refresh.tvungen === mitt) refresh.tvungen = null; };
    mitt.p = hent(true).then(ferdig, ferdig);
    return mitt.p;
  }
  async function hent(force) {
    S.err = '';
    S.loading = true;
    try {
      loadCircs().then(() => render()).catch(() => null); // for banneret om ukvitterte sirkulærer
      if (S.view === 'dag') {
        await loadPlan(force);
        render();
        const p = curPlan();
        const drives = tasksOf(p).filter((t) => t.type === 'DRIVING.TRAIN');
        // Uten force (timeren hvert 30. s): bare tog som pågår eller går innen 6 t, og tog som ikke er hentet ennå (feiljakt 12.12)
        const naa = now();
        const aktuelle = force ? drives : drives.filter((t) => {
          const dato = togDato(t, p);
          if (!S.trains[trainNo(t.display) + '|' + dato]) return true;
          return effEnd(t, dato) > naa - 10 * 60e3 && new Date(t.startTime).getTime() < naa + 6 * 3600e3;
        });
        await Promise.all(aktuelle.map((t) => loadTrain(trainNo(t.display), togDato(t, p), force).catch(() => null)));
        // Nå er forsinkelsene kjent: si fra til live-aktiviteten og klokka når økta varer lenger enn planen (23.12.2026)
        if (!fraCache) tellAppNext();
      } else if (S.view === 'tog') {
        if (!S.plan) await loadPlan(false).catch(() => null);
        if (!S.train && !S.togListe) S.train = pickTrain();
        if (S.train) await finnPaagaaende(S.train);
        if (S.train) { await Promise.all([loadTrain(S.train.id, S.train.date, force), loadEvents(), S.togFane === 'trafikk' ? loadTraffic(S.train.id, S.train.date, force) : null]); }
      } else if (S.view === 'sirk') {
        if (force) S.circs = null;
        await loadCircs();
      }
    } catch (e) {
      const msg = String((e && e.message) || '');
      // Utlogget mens appen er åpen (feiljakt 2026-12-12-gk-jobb-13): ta bort skallet og last TOPAS på nytt,
      // så innloggingen synes (og fylles inn) i stedet for at Dagsverk blir stående på en feilmelding.
      if (/ 40[13]$/.test(msg)) {
        S.loading = false;
        clearInterval(timer);
        unmount();
        showReturnPill('Skall: logg inn');
        location.reload();
        return;
      }
      // Forståelig tekst i stedet for TOPAS' rå feil (feiljakt 2026-12-12-gk-jobb-15)
      const navn = e && e.name;
      S.err = navn === 'TimeoutError' || navn === 'AbortError' ? 'TOPAS svarte ikke på 20 sekunder. Sjekk dekningen og prøv igjen.'
        : e instanceof TypeError && /load failed|failed to fetch|network/i.test(msg) ? 'Fikk ikke kontakt med TOPAS. Sjekk dekningen og prøv igjen.'
        : / 5\d\d$/.test(msg) ? 'TOPAS har problemer akkurat nå. Prøv igjen om litt.'
        : / 404$/.test(msg) && msg.startsWith('/api/departure') && S.train ? `Fant ikke tog ${S.train.id} ${String(relLabel(S.train.date) || S.train.date).toLowerCase()} i TOPAS. Sjekk nummeret.`
        : 'TOPAS klarte ikke å hente data' + (/ \d{3}$/.test(msg) ? ' (feil ' + msg.slice(-3) + ')' : '') + '. Prøv igjen.';
    }
    S.loading = false;
    S.sistHentet = Date.now();
    render();
  }

  // velg toget som pågår eller er neste i dagens dagsverk
  function allDrives() {
    if (adMemo.plan !== S.plan || !adMemo.v) adMemo = { plan: S.plan, v: allDrivesBeregn() };
    return adMemo.v.slice();
  }
  function allDrivesBeregn() {
    const out = [];
    for (const k of ['prev', 'curr', 'next']) {
      const p = S.plan && S.plan[k];
      if (!p) continue;
      for (const t of tasksOf(p)) if (t.type === 'DRIVING.TRAIN') out.push({ t, p });
    }
    const seen = new Set();
    return out.filter((x) => { const key = x.t.display + x.t.startTime; if (seen.has(key)) return false; seen.add(key); return true; })
      .sort((a, b) => new Date(a.t.startTime) - new Date(b.t.startTime));
  }
  // Når er en kjøreoppgave faktisk ferdig? Med sanntid: faktisk eller beregnet tid der du går av.
  // Er toget forsinket, varer oppgaven (og dagsverket) lenger enn planen – appen skal ikke hoppe
  // videre til neste dagsverk eller tog før du faktisk er framme.
  function effEnd(t, date) {
    const plan = new Date(t.endTime).getTime();
    if (t.type !== 'DRIVING.TRAIN') return plan;
    const c = S.trains[trainNo(t.display) + '|' + date];
    const d = c && c.data;
    if (!d || !d.stops) return plan;
    const st = d.stops.find((x) => x.stopId === t.endStation);
    if (st) {
      const a = actT(st);
      if (a != null) return a;
      const e = st.estimatedArrivalTime || st.estimatedDepartureTime;
      if (e) return Math.max(plan, new Date(e).getTime());
    }
    const ts = trainStatus(d);
    if (ts && !ts.finished && d.delayInMinutes > 0) return plan + d.delayInMinutes * 60e3;
    return plan;
  }
  // Forsinkelsen fra siste kjøreoppgave før `t` i samme økt (for å flytte oppgaver som kommer etter et forsinket tog)
  function shiftFor(t, p) {
    const st = new Date(t.startTime).getTime();
    let best = null;
    for (const x of tasksOf(p)) {
      if (x.type !== 'DRIVING.TRAIN') continue;
      const xe = new Date(x.endTime).getTime();
      if (xe <= st && st - xe < 3 * 3600e3 && (!best || xe > new Date(best.endTime).getTime())) best = x;
    }
    return best ? Math.max(0, effEnd(best, togDato(best, p)) - new Date(best.endTime).getTime()) : 0;
  }
  function taskOngoing(t, p, t0) {
    const sh = t.type === 'DRIVING.TRAIN' ? 0 : shiftFor(t, p);
    const st = new Date(t.startTime).getTime() + sh;
    const en = t.type === 'DRIVING.TRAIN' ? effEnd(t, togDato(t, p)) : new Date(t.endTime).getTime() + sh;
    return st <= t0 && en > t0;
  }

  // Toget du kjører nå, ellers det neste. Det forrige bare når det er mer enn 24 t til neste.
  function pickTrain() {
    const all = allDrives(), t0 = now();
    if (!all.length) return null;
    const pick = (x) => ({ id: trainNo(x.t.display), date: togDato(x.t, x.p), start: x.t.startTime, end: x.t.endTime });
    const cur = all.find((x) => new Date(x.t.startTime) <= t0 && effEnd(x.t, togDato(x.t, x.p)) > t0);
    if (cur) return pick(cur);
    const next = all.find((x) => new Date(x.t.startTime) > t0);
    const prev = [...all].reverse().find((x) => effEnd(x.t, togDato(x.t, x.p)) <= t0);
    if (next && (new Date(next.t.startTime) - t0 <= 24 * 3600e3 || !prev)) return pick(next);
    return prev ? pick(prev) : null;
  }
  // Fortell appen hvilket tog som er ditt neste (for FIDO, lok og vognopptak)
  let lastToldNext = '';
  function tellAppNext() {
    if (!APP) return;
    const t0 = now();
    const list = allDrives().filter((x) => effEnd(x.t, togDato(x.t, x.p)) > t0).slice(0, 4)
      .map((x) => { const b = blockOf(x.t.startTime); return { id: trainNo(x.t.display), date: togDato(x.t, x.p), start: x.t.startTime, end: x.t.endTime, oppmote: b ? b.st.toISOString() : '', park: isParkTrain(trainNo(x.t.display), x.t.startTime), fra: shortName(x.t.startStationName || x.t.startStation), til: shortName(x.t.endStationName || x.t.endStation), dv: ((x.p && x.p.dutyAggregates) || []).map((d) => d.dutyId).filter(Boolean).join(', ') }; });
    const key = JSON.stringify(list);
    // Tom liste sendes også (12.12.2026): tellAppNext kalles bare etter et nytt svar fra TOPAS, så tom betyr
    // «ingen tog», ikke «ikke lest ennå». Appen tømmer da widget, klokke og Brief (gamle utgaver lar tom liste ligge).
    if (key !== lastToldNext) { lastToldNext = key; toApp({ next: list }); }
    tellAppOkt(t0);
  }
  // Widgetene og live-aktiviteten (Tor 7.12.2026): økta du er på eller skal på – oppmøte, sted,
  // dagsverk og oppgavene i rekkefølge (oppmøteoppgaven tas ikke med, den er selve oppmøtet).
  let lastToldOkt = '';
  // Er toget forsinket, varer kjøringen og økta til du faktisk er framme. Før stoppet følgingen av toget ved planlagt
  // slutt, så posisjonen sto stille mens du fortsatt kjørte (Tor 23.12.2026).
  function driveSlutt(t, p) {
    const plan = new Date(t.endTime).getTime();
    return Math.min(Math.max(plan, effEnd(t, togDato(t, p))), plan + 6 * 3600e3);
  }
  function blokkSlutt(b) {
    const d = allDrives().filter((x) => { const s = new Date(x.t.startTime); return s >= b.st && s <= b.en; }).pop();
    return b.en.getTime() + (d ? driveSlutt(d.t, d.p) - new Date(d.t.endTime).getTime() : 0);
  }
  function tellAppOkt(t0) {
    const b = workBlocks().find((x) => blokkSlutt(x) > t0);
    let okt = null;
    if (b) {
      const seen = new Set(), oppg = [];
      for (const k of ['prev', 'curr', 'next']) {
        const p = S.plan && S.plan[k];
        for (const t of tasksOf(p)) {
          const st = new Date(t.startTime);
          if (st < b.st || st > b.en || t.type === 'ATTENDANCE.TASK') continue;
          const key = t.type + t.display + t.startTime;
          if (seen.has(key)) continue;
          seen.add(key);
          const drive = t.type === 'DRIVING.TRAIN';
          oppg.push({ tittel: taskTitle(t), sub: taskSub(t) || '', start: t.startTime, slutt: drive ? new Date(driveSlutt(t, p)).toISOString() : t.endTime, tog: drive ? trainNo(t.display) : '' });
        }
      }
      oppg.sort((a, c) => new Date(a.start) - new Date(c.start));
      okt = { oppmote: b.st.toISOString(), slutt: new Date(blokkSlutt(b)).toISOString(), sted: b.from || '', dv: String(b.duty || ''), oppg };
    }
    const key = JSON.stringify(okt);
    if (key !== lastToldOkt) { lastToldOkt = key; toApp({ okt: okt || false }); }
  }

  // Vognopptaket for et tog i SharePoint (menyen ved langt trykk)
  const vognUrl = (id, date) => SP_URL() + '#fd-tog=' + id + '&dato=' + date;

  // «Vis toget»: i Dagsverk-fanen bytter appen til Tog-fanen, ellers vises toget her
  function visTog(id, date) {
    if (APP && APP !== 'tog' && toApp({ train: { id, date } })) return;
    S.train = { id, date }; S.view = 'tog'; S.togFane = 'sanntid'; S.togListe = false; render(); refresh(false);
  }

  // Valgene i iPhone-appens valgark ved langt trykk – de samme som menyen over gjør.
  // «vognopptak» gir adressen tilbake; appen åpner den i SharePoint-fanen (som lenka i menyen).
  window.__jobbLpValg = (valg, id, date) => {
    id = String(id); date = String(date);
    if (valg === 'vis') visTog(id, date);
    else if (valg === 'lok') toApp({ lokRefresh: { id, date } });
    else if (valg === 'vognopptak') return vognUrl(id, date);
    return true;
  };

  function onClick(e) {
    const b = e.target.closest('[data-act]');
    if (!b) return;
    const a = b.dataset.act, v = b.dataset.v;
    if (S.meny) { S.meny = null; if (a === 'lpclose') { render(); return; } }
    if (a === 'tab') { if (APP && v !== APP && toApp({ go: v })) return; S.view = v; render(); refresh(false); }
    else if (a === 'day') { S.day = v; S.dayAuto = false; render(); refresh(false); }
    else if (a === 'refresh') refresh(true);
    else if (a === 'train') visTog(b.dataset.id, b.dataset.date);
    else if (a === 'cf') { S.circFilter = v; render(); }
    else if (a === 'togmeny') { S.togMeny = !S.togMeny; render(); }
    else if (a === 'atc') { S.showAtc = !S.showAtc; render(); }
    else if (a === 'kart') { toApp({ kart: v }); }
    else if (a === 'tposide') { toApp({ visSide: 'tpo' }); }
    else if (a === 'lokrefresh') { toApp({ lokRefresh: b.dataset.id ? { id: b.dataset.id, date: b.dataset.date } : true }); }
    else if (a === 'steder') { toApp({ steder: v || '' }); }
    else if (a === 'innsettuttak') { toApp({ innsettUttak: v || '' }); }
    else if (a === 'togvarsel' && S.train) { const d = (S.trains[S.train.id + '|' + S.train.date] || {}).data; toApp({ togVarsel: { origin: location.origin, trainId: String((d && d.trainId) || S.train.id), date: S.train.date, stopId: b.dataset.stop, navn: b.dataset.navn, siste: b.dataset.siste === '1', tog: trainNo((d && d.trainId) || S.train.id) } }); }
    else if (a === 'togdata') { skift[b.dataset.key] = { lagt: Date.now() }; saveSkift(); render(); }
    else if (a === 'prognose') { S.prognose = v; try { localStorage.setItem('jobb-prognose', v); } catch (e) { /* privat */ } render(); }
    else if (a === 'sporvalg') {
      const opts = b.dataset.opts.split(',');
      toApp({ sporvalg: { key: b.dataset.key, felt: b.dataset.felt, valg: opts[0] === 'totrinn' ? [] : opts, totrinn: opts[0] === 'totrinn', valgt: b.dataset.val, tittel: b.dataset.title } });
    }
    else if (a === 'skjema') {
      const key = b.dataset.tog + '|' + b.dataset.dato;
      const aapne = b.dataset.aapne === '1';
      if (!aapne) { skjemaDone[key] = { svar: v, status: NATIV ? 'venter' : 'sender', at: Date.now() }; saveSkjema(); }
      toApp({ skjema: { svar: v, tog: b.dataset.tog, dato: b.dataset.dato, aapne } });
      render();
    }
    else if (a === 'skjemasendt') {
      // «Var sendt»: Tor har sett at svaret kom fram – raden blir grønn og mister Send-knappene
      const key = b.dataset.tog + '|' + b.dataset.dato, gml = skjemaDone[key] || {};
      skjemaDone[key] = { svar: gml.svar, status: 'sendt', tid: gml.tid || hm(new Date().toISOString()), msg: gml.svar === 'ja' ? 'Ja' : 'Nei', at: Date.now(), sendtAt: Date.now() };
      saveSkjema(); render();
    }
    else if (a === 'skiftmin') { const k = b.dataset.key; skift[k] = { ...(skift[k] || {}), min: v === '1' }; saveSkift(); render(); }
    else if (a === 'losave' || a === 'tlsave') {
      const lo = a === 'losave', i = root.querySelector(lo ? '[data-loinp]' : '[data-tlinp]'), n = i && i.value.trim();
      // Tomt felt: sett markøren i feltet i stedet for å ikke gjøre noe
      if (!n) { if (i) { i.placeholder = 'Skriv nummeret først'; i.focus(); } return; }
      try { localStorage.setItem(lo ? LO_KEY : TL_KEY, n); localStorage.removeItem((lo ? LO_KEY : TL_KEY) + '-kladd'); } catch (e) { /* privat modus */ }
      render();
    }
    else if (a === 'togfane') { S.togFane = v; render(); refresh(false); }
    else if (a === 'circ') { const id = b.dataset.id; openOriginal(`/resources/circulars#pdfId=${encodeURIComponent(id)}&pdfOrigin=documentdistribution-circulars&pdfName=${encodeURIComponent(id)}`); }
    else if (a === 'orig') openOriginal(b.dataset.path || '');
  }
  let qTimer;
  function onInput(e) {
    // Telefonnummer som skrives, lagres som kladd med en gang – borte bare når Lagre er trykket (kodegjennomgang 21.12.2026)
    if (e.target.dataset && (e.target.dataset.loinp || e.target.dataset.tlinp)) {
      try { localStorage.setItem((e.target.dataset.loinp ? LO_KEY : TL_KEY) + '-kladd', e.target.value); } catch (er) { /* privat modus */ }
      return;
    }
    const k = e.target.dataset && e.target.dataset.inp;
    if (!k) return;
    S[k] = e.target.value;
    clearTimeout(qTimer);
    qTimer = setTimeout(render, 150);
  }

  let timer, starting = false, lastTry = 0;
  async function start() {
    if (host || starting) return;
    if (/^\/login/.test(location.pathname)) { unhide(); if (NATIV) toApp({ topasOriginal: { vis: APP, pa: false } }); return; } // la innloggingen være i fred
    starting = true; lastTry = now();
    // Vis de lagrede dataene med en gang, og hent nye i bakgrunnen (Tor 6.12.2026)
    const cache = !S.plan && readPlanCache();
    if (cache) {
      S.plan = cache.plan; S.planAt = cache.at || 0; fraCache = true;
      if (S.dayAuto) S.day = autoDay();
    } else {
      try { await loadPlan(true); } catch (e) {
        starting = false;
        toApp({ klar: false });
        showReturnPill('Skall: ' + (/40[13]/.test(e.message) ? 'logg inn' : 'feil – trykk'));
        return;
      }
    }
    starting = false;
    const pill = document.getElementById('topas-skall-pill');
    if (pill) pill.remove();
    mount();
    if (NATIV) toApp({ topasOriginal: { vis: APP, pa: false } });
    if (window.__jobbOnsketDag) { const d = window.__jobbOnsketDag; window.__jobbOnsketDag = null; visDato(d); }
    render();
    toApp({ klar: true });
    if (cache) {
      try { await loadPlan(true); } catch (e) {
        // Utlogget: ta bort de lagrede dataene fra skjermen så innloggingen synes
        if (/40[13]/.test(e.message)) { unmount(); showReturnPill('Skall: logg inn'); return; }
      }
      if (window.__jobbOnsketDag) { const d = window.__jobbOnsketDag; window.__jobbOnsketDag = null; visDato(d); }
      render();
    }
    refresh(false);
    clearInterval(timer);
    timer = setInterval(() => { if (host && document.visibilityState === 'visible' && !S.loading) refresh(false); }, 30000);
  }

  // Appen: oppdater skallet i stedet for å laste hele siden (da glimter vanlig TOPAS)
  window.__jobbRefresh = () => {
    if (host) { pendingScroll = true; refresh(true); return true; }
    return false;
  };

  // iPhone-appen: «Kompakt visning» i søylen – det samme som «Skall»-knappen gjør på Android
  window.__jobbSkall = () => {
    try { sessionStorage.removeItem(OFF_KEY); } catch (e) { /* privat modus */ }
    const p = document.getElementById('topas-skall-pill');
    if (p) p.remove();
    start();
    return true;
  };

  // Svar fra arket med sporknapper
  window.__jobbSetSpor = (key, felt, val) => {
    skift[key] = { ...(skift[key] || {}), [felt]: val };
    saveSkift();
    if (host) render();
  };
  window.__jobbSetInfo = (all) => { S.info = all || {}; if (host) render(); };
  // Etter en stund borte: vis toget du kjører nå / skal kjøre (som ved første åpning)
  window.__jobbTogVarsel = (k) => { S.varselKeys = Array.isArray(k) ? k : []; if (host) render(); };
  window.__jobbResetTrain = () => { S.train = null; S.togListe = false; S.togFane = 'sanntid'; if (host) { pendingScroll = true; refresh(true); } };

  window.__jobbShowTrain = (id, date) => {
    S.train = { id: String(id), date: String(date) }; S.togFane = 'sanntid'; S.togListe = false;
    if (host) { render(); refresh(false); }
  };
  // iPhone-appen: søkefeltet i Tog er åpnet (vis «Dine tog») eller lukket (tilbake til toget)
  window.__jobbTogListe = (vis) => {
    if (!!vis === !!S.togListe) return;
    S.togListe = !!vis;
    if (host) { render(); if (!vis) refresh(false); }
  };
  // iPhone-appen: forrige (-1) eller neste (1) dagsverk fra knappene i verktøylinja
  window.__jobbDag = (steg) => {
    const ord = ['prev', 'curr', 'next'], i = ord.indexOf(S.day) + (steg < 0 ? -1 : 1);
    if (!host || i < 0 || i > 2) return false;
    S.day = ord[i]; S.dayAuto = false; render(); refresh(false);
    return true;
  };
  // Ny dag (appen har stått åpen over natta): velg dagens dagsverk igjen
  let lastDay = osloToday();
  setInterval(() => { if (osloToday() !== lastDay) { lastDay = osloToday(); S.dayAuto = true; S.planAt = 0; if (host) refresh(true); } }, 60000);

  // Tilbake i forgrunnen: hent alt på nytt bare når det er over et minutt siden sist (kodegjennomgang 21.12.2026)
  document.addEventListener('visibilitychange', () => { if (host && document.visibilityState === 'visible' && Date.now() - (S.sistHentet || 0) > 60e3) refresh(true); });

  if (sessionStorage.getItem(OFF_KEY)) showReturnPill();
  else start();
})();
