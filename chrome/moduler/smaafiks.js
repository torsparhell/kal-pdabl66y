// Små fikser for alle nettsider (Tor 21.12.2026, «kjente irritasjoner» 4–8). Hver har sin bryter under Nettsider.
//  tv.nett.datoer    – «for 3 uker siden» blir ekte dato der siden har den (<time datetime>, GitHub, Reddit)
//  tv.nett.rulling   – Tilbake havner der du var i lange lister som lastes på nytt
//  tv.nett.autoplay  – videoer starter ikke av seg selv (unntatt videotjenester og samtaler)
//  tv.nett.renLenker – sporing (utm_, fbclid …) og omveier (google.com/url, l.facebook.com) tas bort
//  tv.nett.lim       – liming i felt virker også der siden sperrer den; høyreklikk og merking slås på igjen
//  tv.nett.varsler   – «Vil du ha varsler?» avvises (selve koden: varsler-side.js, sidens verden)
//  tv.nett.felt      – tekst du skriver i felt tas vare på, og kan hentes tilbake hvis den forsvant (som gamle Opera)
(() => {
  if (window.__tvSmaafiks) return; window.__tvSmaafiks = true;
  const NOKLER = ['tv.nett.datoer', 'tv.nett.rulling', 'tv.nett.autoplay', 'tv.nett.renLenker', 'tv.nett.lim',
    'tv.nett.varsler', 'tv.nett.felt'];
  const valg = {};
  const topp = window === window.top;
  const vert = location.hostname.replace(/^www\./, '');
  const paaSted = (liste) => liste.some((d) => vert === d || vert.endsWith('.' + d));

  // ================= 7. Rene lenker =================
  const SPORING = /^(utm_\w+|fbclid|gclid|gclsrc|dclid|gbraid|wbraid|msclkid|yclid|twclid|ttclid|li_fat_id|mc_cid|mc_eid|igshid|igsh|_hsenc|_hsmi|__hssc|__hstc|__hsfp|hsCtaTracking|mkt_tok|oly_anon_id|oly_enc_id|vero_id|vero_conv|ref_src|ref_url|s_cid|_ga|_gl|spm|scm|trk|trkCampaign|sc_cid|ncid|cmpid|wt_mc|at_medium|at_campaign|ocid|srsltid)$/i;
  const SPORING_STED = { 'youtube.com': /^(si|pp|feature)$/, 'youtu.be': /^(si|feature)$/, 'spotify.com': /^si$/,
    'twitter.com': /^(s|t)$/, 'x.com': /^(s|t)$/, 'instagram.com': /^(igshid|igsh)$/, 'amazon.com': /^(ref|ref_|pf_rd_\w+|pd_rd_\w+|psc|qid|sr)$/ };
  function renUrl(href) {
    let u; try { u = new URL(href, location.href); } catch { return href; }
    if (!/^https?:$/.test(u.protocol)) return href;
    // Omveier: pakk ut målet
    const h = u.hostname.replace(/^www\./, '');
    const ut = (p) => { const m = u.searchParams.get(p); return m && /^https?:/i.test(m) ? m : null; };
    let mal = null;
    if (/^google\.[a-z.]+$/.test(h) && u.pathname === '/url') mal = ut('q') || ut('url');
    else if (/^(l|lm)\.facebook\.com$/.test(h) || (h === 'facebook.com' && u.pathname === '/l.php')) mal = ut('u');
    else if (h === 'l.instagram.com' || h === 'out.reddit.com') mal = ut('u') || ut('url');
    else if (h === 'youtube.com' && u.pathname === '/redirect') mal = ut('q');
    else if (h === 'linkedin.com' && u.pathname.startsWith('/redir')) mal = ut('url');
    if (mal) return renUrl(mal);
    const sted = Object.entries(SPORING_STED).find(([d]) => h === d || h.endsWith('.' + d))?.[1];
    let endret = false;
    for (const k of [...u.searchParams.keys()]) {
      if (SPORING.test(k) || (sted && sted.test(k))) { u.searchParams.delete(k); endret = true; }
    }
    return endret ? u.toString() : href;
  }
  function renAdresse() {
    const ny = renUrl(location.href);
    if (ny !== location.href) try { history.replaceState(history.state, '', ny); } catch {}
  }
  // Lenken gjøres ren før du klikker, høyreklikker («Kopier lenkeadresse») eller drar den.
  function renLenke(e) {
    if (!valg['tv.nett.renLenker']) return;
    const a = e.target.closest?.('a[href]');
    if (!a) return;
    const ny = renUrl(a.href);
    if (ny !== a.href) a.href = ny;
  }
  ['mousedown', 'contextmenu', 'dragstart', 'focusin'].forEach((t) => document.addEventListener(t, renLenke, true));
  // Kopierer du en adresse som tekst, blir den også ren.
  document.addEventListener('copy', (e) => {
    if (!valg['tv.nett.renLenker']) return;
    const tekst = String(getSelection() || '').trim();
    if (!/^https?:\/\/\S+$/.test(tekst)) return;
    const ny = renUrl(tekst);
    if (ny === tekst) return;
    e.clipboardData.setData('text/plain', ny);
    e.preventDefault();
  }, true);

  // ================= 8. Liming der siden sperrer den =================
  // Siden får prøve først (kodefelt som fordeler sifre o.l. virker som før). Ble limingen stoppet og feltet
  // er uendret etterpå, limes teksten inn likevel.
  document.addEventListener('paste', (e) => {
    if (!valg['tv.nett.lim']) return;
    const f = e.target;
    if (!(f instanceof HTMLInputElement || f instanceof HTMLTextAreaElement) || f.readOnly || f.disabled) return;
    const tekst = e.clipboardData?.getData('text/plain');
    if (!tekst) return;
    const for_ = f.value;
    setTimeout(() => {
      if (!e.defaultPrevented || f.value !== for_ || document.activeElement !== f) return;
      f.focus();
      if (!document.execCommand('insertText', false, tekst)) {
        const a = f.selectionStart ?? f.value.length, b = f.selectionEnd ?? a;
        f.setRangeText(tekst, a, b, 'end');
        f.dispatchEvent(new Event('input', { bubbles: true }));
      }
    }, 0);
  }, true);

  // ================= 6. Videoer som starter av seg selv =================
  const VIDEOSTEDER = ['youtube.com', 'youtube-nocookie.com', 'nebula.tv', 'reddit.com', 'twitch.tv', 'vimeo.com',
    'netflix.com', 'tv.nrk.no', 'radio.nrk.no', 'spotify.com', 'max.com', 'disneyplus.com', 'viaplay.no', 'viaplay.com',
    'play.tv2.no', 'primevideo.com', 'amazon.com', 'apple.com', 'meet.google.com', 'teams.microsoft.com',
    'teams.live.com', 'zoom.us', 'whereby.com', 'facebook.com', 'messenger.com', 'discord.com', 'soundcloud.com',
    'tiktok.com', 'instagram.com', 'nebula.app', 'kick.com', 'dailymotion.com', 'plex.tv', 'jellyfin.org'];
  const tillatt = new WeakSet();
  document.addEventListener('play', (e) => {
    const v = e.target;
    if (!valg['tv.nett.autoplay'] || !(v instanceof HTMLVideoElement) || tillatt.has(v)) return;
    if (paaSted(VIDEOSTEDER) || v.loop || v.srcObject) return; // videotjenester, GIF-erstattere, kamera i samtaler
    if (navigator.userActivation?.isActive) { tillatt.add(v); return; } // du trykket nettopp
    // Spilleren viser ofte reklame eller en intro i et eget element først. Startet du den, skal videoen etterpå også få
    // gå (trykket ditt gjelder bare i noen sekunder, så den ble satt på pause – ko-chrome-03).
    let p = v.parentElement;
    for (let n = 0; n < 3 && p && p !== document.body; n++, p = p.parentElement) {
      if ([...p.querySelectorAll('video')].some((x) => x !== v && tillatt.has(x))) { tillatt.add(v); return; }
    }
    v.pause(); // trykker du play selv, har siden «brukeraktivering» og videoen får spille
  }, true);

  // ================= 4. Ekte datoer =================
  const RELATIV = /\b(ago|siden|just now|akkurat nå|nå nettopp|yesterday|i går|today|i dag|last (week|month|year)|forrige|now)\b|^\s*\d+\s*(s|m|min|h|t|d|w|u|mo|y|år|hr|hrs|mins?|sek|timer?|dager?|uker?|måneder?)\.?\s*$/i;
  // Bare dato (2026-12-20): JavaScript leser den som midnatt i London, så det sto «20. des. 01:00». Klokkeslettet er
  // ukjent og vises ikke. Bare årstall eller måned er for lite til å bytte ut teksten (ko-chrome-04).
  function lesDato(tekst) {
    const t = String(tekst || '').trim();
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(t);
    if (m) return { d: new Date(+m[1], +m[2] - 1, +m[3]), bareDato: true };
    if (/^\d{4}(-\d{2})?$/.test(t)) return null;
    const d = new Date(t);
    return isNaN(d) ? null : { d, bareDato: false };
  }
  const fmt = (d, bareDato) => {
    const iAar = d.getFullYear() === new Date().getFullYear();
    const dato = d.toLocaleDateString('nb-NO', { day: 'numeric', month: 'short', ...(iAar ? {} : { year: 'numeric' }) });
    if (bareDato) return dato;
    return dato + ' ' + d.toLocaleTimeString('nb-NO', { hour: '2-digit', minute: '2-digit' });
  };
  function ekteDatoer() {
    for (const el of document.querySelectorAll('relative-time:not([format="datetime"]), time-ago:not([format="datetime"])')) {
      el.setAttribute('format', 'datetime'); el.setAttribute('lang', 'nb');
    }
    for (const t of document.querySelectorAll('time[datetime]')) {
      if (t.dataset.tvDato === t.textContent) continue;
      const tekst = t.textContent.trim();
      if (!tekst || tekst.length > 40 || !RELATIV.test(tekst)) continue;
      const l = lesDato(t.getAttribute('datetime'));
      if (!l) continue;
      const ny = fmt(l.d, l.bareDato);
      if (!t.title) t.title = tekst;
      t.textContent = ny;
      t.dataset.tvDato = ny;
    }
    // Reddit (ny utforming): <faceplate-timeago ts="…">
    for (const f of document.querySelectorAll('faceplate-timeago[ts]')) {
      const d = new Date(f.getAttribute('ts'));
      if (isNaN(d)) continue;
      const ny = fmt(d);
      const mal = f.querySelector('time') || f;
      if (mal.textContent !== ny && RELATIV.test(mal.textContent.trim())) mal.textContent = ny;
    }
  }

  // ================= 5. Tilbake til samme sted =================
  // Lagrer hvor langt du har rullet per adresse. Når du kommer tilbake og siden starter øverst (fordi lista
  // lastes på nytt), rulles det ned dit du var så snart innholdet er langt nok – i høyst 8 sekunder,
  // og aldri hvis du selv begynner å rulle.
  const RNOKKEL = 'tv-rulling:';
  let lagreTid = 0, gjenoppretter = false;
  addEventListener('scroll', () => {
    if (!valg['tv.nett.rulling'] || !topp || gjenoppretter) return;
    const n = Date.now(); if (n - lagreTid < 300) return; lagreTid = n;
    try { sessionStorage.setItem(RNOKKEL + location.href, String(Math.round(scrollY))); } catch {}
  }, { passive: true });
  function gjenopprett() {
    if (!valg['tv.nett.rulling'] || !topp) return;
    let mal; try { mal = +sessionStorage.getItem(RNOKKEL + location.href); } catch { return; }
    if (!mal || mal < 400) return;
    const slutt = Date.now() + 8000;
    let avbrutt = false;
    gjenoppretter = true;
    setTimeout(() => { gjenoppretter = false; }, 8000);
    const stopp = () => { avbrutt = true; gjenoppretter = false; };
    ['wheel', 'touchstart', 'keydown', 'mousedown'].forEach((t) => addEventListener(t, stopp, { once: true, passive: true, capture: true }));
    const prov = () => {
      if (avbrutt || Date.now() > slutt) { gjenoppretter = false; return; }
      if (Math.abs(scrollY - mal) < 50) { gjenoppretter = false; return; } // siden klarte det selv
      if (document.documentElement.scrollHeight - innerHeight >= mal) { scrollTo(0, mal); gjenoppretter = false; return; }
      setTimeout(prov, 150);
    };
    setTimeout(prov, 200);
  }
  const navType = () => performance.getEntriesByType?.('navigation')?.[0]?.type;
  addEventListener('popstate', () => setTimeout(gjenopprett, 50));
  addEventListener('pageshow', (e) => { if (!e.persisted && navType() === 'back_forward') gjenopprett(); });

  // ================= 14. Tekst i felt tas vare på =================
  // Det du skriver i tekstfelt og skrivebokser (minst 20 tegn) lagres lokalt i Chrome (chrome.storage.local, aldri
  // på nettet) per side og felt. Kommer du tilbake og feltet er tomt, tilbyr en boble å hente teksten. Sendes
  // skjemaet, merkes teksten som sendt og beholdes i 30 minutter – feiler sendingen (utlogget, nettfeil) og feltet
  // kommer tomt tilbake, er teksten der fortsatt (feilregisteret 21.12.2026: før ble den slettet i det du sendte).
  // Passord, kortnummer og lignende lagres aldri. Eldre enn 7 dager: borte (bakgrunn.js rydder).
  const FPREFIKS = 'tv-felt:';
  const FMAKS_ALDER = 7 * 864e5;
  const FSENDT_ALDER = 30 * 60e3;
  const utgaatt = (l) => !l || Date.now() - (l.tid || 0) > FMAKS_ALDER || (l.sendt && Date.now() - l.sendt > FSENDT_ALDER);
  const AUTO_NEI = /^(cc-|current-password|new-password|one-time-code|username)/;
  const FELT_UNNTAK = ['docs.google.com', 'sheets.google.com', 'slides.google.com']; // lagrer selv
  function tekstfelt(el) {
    if (paaSted(FELT_UNNTAK)) return null;
    if (!el || el.closest?.('[data-tv-boble]')) return null;
    if (el instanceof HTMLTextAreaElement) return el.readOnly || el.disabled ? null : el;
    if (el instanceof HTMLInputElement) {
      if (!/^(text|search|)$/.test(el.type) || el.readOnly || el.disabled) return null;
      if (AUTO_NEI.test(el.autocomplete || '') || /pass|kort|card|cvc|cvv|iban|konto|pin|otp|kode|code/i.test((el.name || '') + (el.id || ''))) return null;
      return el;
    }
    const ce = el.closest?.('[contenteditable=""],[contenteditable="true"],[role="textbox"]');
    return ce && ce.isContentEditable ? ce : null;
  }
  const verdi = (f) => ('value' in f && !(f.isContentEditable) ? f.value : f.innerText) || '';
  function feltNokkel(f) {
    const navn = f.name || f.id || f.getAttribute('aria-label') || f.getAttribute('placeholder') || f.tagName;
    const like = [...document.querySelectorAll(f.tagName)].filter((x) => (x.name || x.id || x.getAttribute('aria-label') || x.getAttribute('placeholder') || x.tagName) === navn);
    return FPREFIKS + location.origin + location.pathname + location.search + '#' + navn + '#' + Math.max(0, like.indexOf(f));
  }
  const fTimer = new WeakMap();
  const skrevet = new WeakSet(); // felt det faktisk er skrevet i på denne siden
  // Nøkler det er lagret til på denne siden. Bare de kan slettes når teksten blir kort: det som er reddet fra før,
  // står til det er skrevet nok til å erstatte det (25.12.2026: noen få tegn før «Hent teksten» slettet alt).
  const egne = new Set();
  const lagre = (k, data) => { egne.add(k); chrome.storage.local.set({ [k]: data }); };
  const glem = (k) => { if (egne.has(k)) chrome.storage.local.remove(k); };
  document.addEventListener('input', (e) => {
    if (!valg['tv.nett.felt']) return;
    const f = tekstfelt(e.target); if (!f) return;
    skrevet.add(f);
    clearTimeout(fTimer.get(f));
    fTimer.set(f, setTimeout(() => {
      const t = verdi(f);
      const k = feltNokkel(f);
      if (t.trim().length < 20 || t.length > 20000) { glem(k); return; }
      lagre(k, { t, tid: Date.now(), tittel: document.title.slice(0, 120) });
    }, 600));
  }, true);
  // Chatter sender med Enter og tømmer feltet uten skjema: er feltet tomt like etter, er teksten sendt.
  // Tekst som er merket som sendt fra et skjema, får stå til de 30 minuttene er gått.
  const sjekkTomt = (e) => {
    const f = tekstfelt(e.target); if (!f) return;
    setTimeout(() => {
      // Et felt som var tomt fra start, sletter aldri det som er reddet (25.12.2026: borte etter to klikk).
      if (!skrevet.has(f) || verdi(f).trim()) return;
      const k = feltNokkel(f);
      chrome.storage.local.get(k, (d) => { if (d[k] && !d[k].sendt) glem(k); });
    }, 400);
  };
  document.addEventListener('keydown', (e) => { if (e.key === 'Enter' && !e.shiftKey) sjekkTomt(e); }, true);
  document.addEventListener('focusout', sjekkTomt, true);
  document.addEventListener('submit', (e) => {
    if (!valg['tv.nett.felt']) return;
    for (const el of e.target.querySelectorAll?.('textarea, input, [contenteditable]') || []) {
      const f = tekstfelt(el); if (!f) continue;
      clearTimeout(fTimer.get(f)); // en ventende lagring skal ikke skrive over merket
      const t = verdi(f);
      const k = feltNokkel(f);
      if (t.trim().length < 20 || t.length > 20000) { glem(k); continue; }
      lagre(k, { t, tid: Date.now(), sendt: Date.now(), tittel: document.title.slice(0, 120) });
    }
  }, true);
  const tilbudt = new WeakSet();
  function tilbyTekst(f) {
    if (!valg['tv.nett.felt'] || tilbudt.has(f) || verdi(f).trim()) return;
    tilbudt.add(f);
    const k = feltNokkel(f);
    chrome.storage.local.get(k, (d) => {
      const lagret = d[k];
      if (utgaatt(lagret)) { if (lagret) chrome.storage.local.remove(k); return; }
      if (verdi(f).trim()) return;
      const kl = new Date(lagret.tid);
      const naar = (Date.now() - lagret.tid < 864e5 ? '' : kl.toLocaleDateString('nb-NO', { day: 'numeric', month: 'short' }) + ' ') +
        'kl. ' + kl.toLocaleTimeString('nb-NO', { hour: '2-digit', minute: '2-digit' });
      TV_BOBLE('Du skrev noe her ' + naar + '.', { knapp: 'Hent teksten', tid: 15000, vedKnapp: () => {
        f.focus();
        if (f.isContentEditable || !('value' in f)) document.execCommand('insertText', false, lagret.t);
        else if (!document.execCommand('insertText', false, lagret.t)) {
          f.value = lagret.t; f.dispatchEvent(new Event('input', { bubbles: true }));
        }
      } });
    });
  }
  document.addEventListener('focusin', (e) => { const f = tekstfelt(e.target); if (f) tilbyTekst(f); }, true);
  // Gammel tekst ryddes av bakgrunnsskriptet (bakgrunn.js, ryddLokalt). Her leses aldri hele lageret: der ligger
  // også Claude-nøkkelen til Tekstretter og Reddit-nøkkelen, og de skal ikke inn på nettsider (feilregisteret 21.12.2026).

  // ================= felles =================
  let planlagt = false;
  const obs = new MutationObserver(() => {
    if (planlagt) return; planlagt = true;
    // Høyst fire ganger i sekundet: sider som endrer seg hele tiden, ble ellers gjennomsøkt for hvert bilde, i alle rammer
    setTimeout(() => { planlagt = false; if (valg['tv.nett.datoer']) ekteDatoer(); }, 250);
  });
  function bruk() {
    document.documentElement.classList.toggle('tv-lim', !!valg['tv.nett.lim']);
    document.documentElement.classList.toggle('tv-varsler', !!valg['tv.nett.varsler']);
    if (valg['tv.nett.renLenker'] && topp) renAdresse();
    if (valg['tv.nett.datoer']) {
      ekteDatoer();
      obs.observe(document.documentElement, { childList: true, subtree: true });
    } else obs.disconnect();
  }
  if (globalThis.TV_TEST) Object.assign(globalThis.TV_TEST, { renUrl, lesDato, fmt }); // chrome-tester/
  TV.hent(NOKLER).then((d) => {
    Object.assign(valg, d);
    bruk();
    // SPA-er (Reddit, YouTube …) bytter adresse uten å laste siden – vask den nye også.
    let sist = location.href;
    setInterval(() => { if (location.href !== sist) { sist = location.href; if (valg['tv.nett.renLenker'] && topp) renAdresse(); } }, 1000);
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', bruk, { once: true });
  });
  TV.lytt((n, v) => { if (NOKLER.includes(n)) { valg[n] = v; bruk(); } });
})();
