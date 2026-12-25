/* Handle – den delte dagligvarelista for nettsidene (Tor 21.12.2026, skisse 3A).
   Samme liste, samme data og samme oppførsel som felles/Handle/*.swift (HandleLager og HandleListeView; fila ligger utenfor den mappa så Xcode ikke pakker den inn i appene):
   tabellen hjem_liste med liste = 'handle', databasefunksjonen handle_varer, kø uten nett, angre i boblen nederst.
   Én fil for begge nettsidene (gjoreliste/ og hjem/) – lag aldri en egen handleliste i en av dem.
   Bruk: Handle.init({sb, hvem, endret}); Handle.last(); Handle.rad(poeng) gir raden; Handle.apne() åpner lista. */
window.Handle = (function () {
  "use strict";
  const LAGER = "handle-lager-v1", TABELL = "hjem_liste";
  let S = { varer: [], kjente: [], handlet: [], ko: [], oppdatert: null };
  try { const l = JSON.parse(localStorage.getItem(LAGER) || "null"); if (l && Array.isArray(l.varer)) S = Object.assign(S, l); } catch (e) {}
  /* Hver åpen side har sin egen kø (handle-ko-<side>), så Gjøreliste og Hjem åpne samtidig uten nett ikke skriver over
     hverandres endringer (ko-handle-4, kontroll 22.12.2026). Køen til en side som er lukket (eller ikke har levd på ti
     minutter), tas over av neste side som åpnes – og den gamle felles køen i lageret, én gang. Å sende det samme to
     ganger er ufarlig: nye rader legges inn bare én gang, og oppdatering og sletting gir samme svar. */
  const KO = "handle-ko-", SIDE = Math.random().toString(36).slice(2, 10) || "x", DOD = 600000;
  const lesKo = (k) => { try { const v = JSON.parse(localStorage.getItem(k) || "[]"); return Array.isArray(v) ? v : []; } catch (e) { return []; } };
  function taOver() {
    let ut = Array.isArray(S.ko) ? S.ko : [];
    try {
      const naa = Date.now(), nokler = [];
      for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (k && k.indexOf(KO) === 0) nokler.push(k); }
      nokler.forEach((k) => {
        let m = /^handle-ko-([a-z0-9]+)$/.exec(k);
        if (m) {
          if (m[1] === SIDE || naa - Number(localStorage.getItem(KO + "liv-" + m[1]) || 0) < DOD) return;
          ut = ut.concat(lesKo(k)); localStorage.removeItem(k); localStorage.removeItem(KO + "liv-" + m[1]); localStorage.setItem(KO + "tatt-" + m[1], String(naa)); return;
        }
        m = /^handle-ko-(liv|tatt)-([a-z0-9]+)$/.exec(k);
        // Merket «tatt» står i et døgn, så en side som våkner sent, får vite det
        if (m && m[2] !== SIDE && localStorage.getItem(KO + m[2]) === null && naa - Number(localStorage.getItem(k) || 0) > (m[1] === "tatt" ? 864e5 : DOD)) localStorage.removeItem(k);
      });
    } catch (e) {}
    return ut.sort((a, b) => (a.tid || 0) - (b.tid || 0));
  }
  /* Endringene i køen legges oppå den lagrede lista: den kan være skrevet av den andre siden */
  function medKo() {
    S.ko.forEach((e) => {
      const f = e.felter || {}, v = S.varer.concat(S.handlet).find((x) => x.id === e.id);
      if (e.art === "settInn") { if (!v) S.varer.push({ id: e.id, tekst: f.tekst, done: false, done_at: null, laget_av: f.laget_av, created_at: new Date(e.tid || Date.now()).toISOString() }); return; }
      S.varer = S.varer.filter((x) => x.id !== e.id); S.handlet = S.handlet.filter((x) => x.id !== e.id);
      if (e.art === "slett" || !v) return;
      Object.assign(v, f); if (v.done) S.handlet.unshift(v); else S.varer.push(v);
    });
    S.varer.sort((x, y) => (x.created_at < y.created_at ? -1 : 1));
  }
  S.ko = taOver(); if (S.ko.length) medKo();
  let borte = false; // logget ut: ingenting skrives før siden lastes på nytt
  const liv = (t) => { if (!borte) try { localStorage.setItem(KO + "liv-" + SIDE, String(t)); } catch (e) {} };
  /* Våkner en side som har sovet så lenge at en annen tok køen, sender den ikke de samme endringene en gang til */
  function sjekkTatt() { try { const t = Number(localStorage.getItem(KO + "tatt-" + SIDE) || 0); if (t) { localStorage.removeItem(KO + "tatt-" + SIDE); S.ko = S.ko.filter((x) => (x.tid || 0) > t); } } catch (e) {} liv(Date.now()); }
  /* angreVis(tekst)/angreSkjul(): siden rundt viser angre-boblen når lista ikke er åpen (flisa i Hjem) */
  let C = { sb: null, hvem: null, endret: function () {}, angreVis: null, angreSkjul: null };
  let sistAlt = 0;
  let angre = null, angreT = null, sender = false, endringsNr = 0, feil = null, frakoblet = null, lastet = !!S.oppdatert;
  let ark = null, side = "liste", lagtTil = [], fantes = null, sok = "";

  const esc = (s) => String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const lagre = () => {
    if (borte) return;
    // Køen først og hver for seg: den skal lagres selv om lista ikke får plass
    try { if (S.ko.length) localStorage.setItem(KO + SIDE, JSON.stringify(S.ko)); else localStorage.removeItem(KO + SIDE); } catch (e) {}
    try { localStorage.setItem(LAGER, JSON.stringify(Object.assign({}, S, { ko: [] }))); } catch (e) {}
  };
  const hvem = () => (C.hvem && C.hvem()) || localStorage.getItem("handle-hvem") || "Tor";
  const iso = () => new Date().toISOString();
  const nyId = () => (crypto.randomUUID ? crypto.randomUUID() : "h" + Date.now() + Math.random().toString(16).slice(2));
  const liten = (s) => String(s || "").trim().toLowerCase();

  /* Liten forbokstav midt i oppramsingen, men forkortelser beholdes («OLW-chips», «TV-pute», «C-vitamin»). Som i appene. */
  function midtISetning(n) { const r = n.split(/\s/)[0].slice(1); return r[0] === "-" || /\p{Lu}/u.test(r) ? n : n.charAt(0).toLowerCase() + n.slice(1); }
  /* «Melk, egg, kaffe og kattemat» – hele navn, aldri kuttet. Mer enn seks: de fem første «og 7 til». */
  function varetekst(navn) {
    if (!navn.length) return "";
    let d = [navn[0]].concat(navn.slice(1).map(midtISetning));
    if (d.length > 6) d = d.slice(0, 5).concat([(d.length - 5) + " til"]);
    return d.length === 1 ? d[0] : d.slice(0, -1).join(", ") + " og " + d[d.length - 1];
  }
  function pleier() { const paa = new Set(S.varer.map((v) => liten(v.tekst))); return S.kjente.filter((k) => !paa.has(liten(k.tekst))).slice(0, 3); }
  function forslag(tekst) {
    const s = liten(tekst), paa = new Set(S.varer.map((v) => liten(v.tekst)));
    const ledige = S.kjente.filter((k) => !paa.has(liten(k.tekst)));
    if (!s) return ledige.slice(0, 6);
    const a = ledige.filter((k) => liten(k.tekst).startsWith(s)), b = ledige.filter((k) => !liten(k.tekst).startsWith(s) && liten(k.tekst).includes(s));
    return a.concat(b).filter((k) => liten(k.tekst) !== s).slice(0, 6);
  }

  /* ---------- endringer: lagres i nettleseren med en gang og sendes når det er nett ---------- */
  function iKo(op) { glemAvvist(op); leggIKo(op); lagre(); C.endret(); sendKo(); }
  function leggIKo(op) {
    endringsNr++; op.tid = Date.now();
    // En oppdatering slås sammen med en ventende oppdatering av samme rad; laget og slettet uten nett sendes aldri.
    const i = S.ko.map((x) => x.id).lastIndexOf(op.id);
    if (op.art === "oppdater" && i >= 0 && S.ko[i].art === "oppdater" && !(i === 0 && sender)) Object.assign(S.ko[i].felter, op.felter);
    else if (op.art === "slett" && S.ko.some((x) => x.id === op.id && x.art === "settInn" && !x.forsokt) && !(sender && S.ko[0] && S.ko[0].id === op.id)) S.ko = S.ko.filter((x) => x.id !== op.id);
    else S.ko.push(op);
  }
  /* Endringer serveren avviste, ligger i banneret til «Prøv igjen» (som HandleLager.provIgjen i appene). Har du gjort noe nytt
     med varen etterpå (angret, krysset av på nytt eller slettet), gjelder ikke den avviste endringen lenger. */
  const navnPaa = {};
  const foreldet = (gammel, ny) => gammel.id === ny.id && (ny.art === "slett" || (ny.art === "oppdater" && gammel.art === "oppdater"));
  function varenavn(op) { const v = S.varer.concat(S.handlet).find((x) => x.id === op.id); return (op.felter && op.felter.tekst) || (v && v.tekst) || navnPaa[op.id]; }
  function avvistFeil(kode, avvist) {
    const navn = [...new Set(avvist.map(varenavn).filter(Boolean))];
    return { tjeneste: "Lagring på serveren", kode, avvist, tekst: navn.length ? "Serveren avviste endringen av " + navn.map((n) => "«" + n + "»").join(", ") + "." : "En endring i handlelista ble avvist." };
  }
  function glemAvvist(ny) {
    if (!feil || !feil.avvist || !feil.avvist.some((x) => foreldet(x, ny))) return;
    const igjen = feil.avvist.filter((x) => !foreldet(x, ny));
    feil = igjen.length ? avvistFeil(feil.kode, igjen) : null;
  }
  function provIgjen() {
    fullforAngre(); // en sletting i angre-boblen gjelder: den tar varen ut av det som prøves igjen
    const avvist = (feil && feil.avvist) || []; feil = null;
    avvist.forEach((op) => {
      const n = liten(varenavn(op)), f = op.felter && Object.assign({}, op.felter);
      // Har du lagt varen inn på nytt i mellomtiden, skal den ikke stå to ganger
      if (op.art === "settInn" && S.varer.some((v) => v.id !== op.id && liten(v.tekst) === n)) return;
      leggIKo({ art: op.art, id: op.id, felter: f });
      // Krysset av etter at innleggingen ble avvist: varen skal ikke komme tilbake på lista
      const h = op.art === "settInn" && S.handlet.find((v) => v.id === op.id);
      if (h && h.done_at) leggIKo({ art: "oppdater", id: op.id, felter: { done: true, done_at: h.done_at, updated_at: h.done_at } });
    });
    if (avvist.length) { lagre(); C.endret(); }
    tegn(); last(true);
  }
  function leggTil(tekst) {
    const t = String(tekst || "").trim();
    if (!t) return "tom";
    if (S.varer.some((v) => liten(v.tekst) === liten(t))) return "fantes";
    const id = nyId(), v = { id, tekst: t, done: false, done_at: null, laget_av: hvem(), created_at: iso() };
    S.varer.push(v);
    iKo({ art: "settInn", id, felter: { id, liste: "handle", tekst: t, laget_av: v.laget_av } });
    tegn(); return "ny";
  }
  function kryssAv(id) {
    const i = S.varer.findIndex((v) => v.id === id); if (i < 0) return;
    fullforAngre();
    const v = S.varer.splice(i, 1)[0], naa = iso();
    navnPaa[id] = v.tekst;
    v.done = true; v.done_at = naa; S.handlet.unshift(v);
    // Poengene for tom liste gis av databasen (triggeren hjem_liste_handle_poeng) – likt i alle appene og på begge nettsidene.
    visAngre({ art: "handlet", vare: v });
    iKo({ art: "oppdater", id, felter: { done: true, done_at: naa, updated_at: naa } });
    try { navigator.vibrate && navigator.vibrate(10); } catch (e) {}
    tegn();
  }
  function slett(id) {
    const i = S.varer.findIndex((v) => v.id === id); if (i < 0) return;
    fullforAngre();
    endringsNr++;
    const v = S.varer.splice(i, 1)[0];
    navnPaa[id] = v.tekst;
    visAngre({ art: "slettet", vare: v });
    lagre(); C.endret(); tegn();
  }
  function visAngre(a) {
    angre = a; clearTimeout(angreT); angreT = setTimeout(fullforAngre, 6000);
    if (!ark && C.angreVis) C.angreVis("«" + a.vare.tekst + "» er " + (a.art === "handlet" ? "handlet" : "slettet"));
  }
  /* Gjør ferdig det som står i angre-boblen: en sletting legges i køen. Også når siden lukkes. */
  function fullforAngre() {
    if (!angre) return;
    const a = angre; angre = null; clearTimeout(angreT);
    if (C.angreSkjul) C.angreSkjul();
    if (a.art === "slettet") iKo({ art: "slett", id: a.vare.id });
    tegn();
  }
  function angreSiste() {
    if (!angre) return;
    const a = angre, v = a.vare; angre = null; clearTimeout(angreT);
    if (C.angreSkjul) C.angreSkjul();
    v.done = false; v.done_at = null;
    S.handlet = S.handlet.filter((x) => x.id !== v.id);
    if (!S.varer.some((x) => x.id === v.id)) { S.varer.push(v); S.varer.sort((x, y) => (x.created_at < y.created_at ? -1 : 1)); }
    if (a.art === "handlet") iKo({ art: "oppdater", id: v.id, felter: { done: false, done_at: null, updated_at: iso() } });
    else { endringsNr++; lagre(); C.endret(); }
    tegn();
  }
  addEventListener("pagehide", fullforAngre);
  /* Lukkes siden, kan neste side ta køen med en gang */
  addEventListener("pagehide", (e) => { if (!e.persisted) liv(0); });
  addEventListener("pageshow", sjekkTatt);
  document.addEventListener("visibilitychange", () => { if (document.visibilityState === "visible") sjekkTatt(); });
  liv(Date.now()); setInterval(() => liv(Date.now()), 20000);
  if (S.ko.length) lagre();

  /* ---------- nett ---------- */
  const nettfeil = (e) => !navigator.onLine || /Failed to fetch|NetworkError|Load failed|timeout|avbrutt/i.test(String((e && e.message) || e || ""));
  async function sendKo() {
    if (sender || !C.sb) return; sjekkTatt(); sender = true;
    try {
      while (S.ko.length) {
        const e = S.ko[0]; e.forsokt = true; lagre();
        let svar;
        try {
          if (e.art === "settInn") svar = await C.sb.from(TABELL).upsert(e.felter, { onConflict: "id", ignoreDuplicates: true });
          else if (e.art === "oppdater") svar = await C.sb.from(TABELL).update(e.felter).eq("id", e.id);
          else svar = await C.sb.from(TABELL).delete().eq("id", e.id);
        } catch (x) { svar = { error: x, status: 0 }; }
        const kode = svar.status || 0;
        if (svar.error) {
          // Nett, 401, 408, 429 og 5xx: endringen blir liggende og prøves igjen. Andre 4xx: serveren har avvist den.
          if (nettfeil(svar.error) || kode === 0 || kode === 401 || kode === 408 || kode === 429 || kode >= 500) { frakoblet = navigator.onLine ? "Får ikke kontakt med serveren" : "Uten nett"; tegn(); return; }
          S.ko = S.ko.filter((x) => x !== e); lagre();
          // Angret eller slettet mens den ble sendt: det nyeste ligger i køen og sendes etterpå
          if (!S.ko.some((x) => foreldet(e, x))) feil = avvistFeil("HTTP " + kode, ((feil && feil.avvist) || []).concat([e]));
          console.warn("Handle", svar.error); tegn();
          continue;
        }
        S.ko = S.ko.filter((x) => x !== e); lagre();
        // En henting som gikk samtidig, kan ha lest lista før denne endringen: da brukes ikke svaret (kontroll 22.12.2026)
        endringsNr++;
        if (!S.ko.length) C.endret();
      }
    } finally { sender = false; }
  }
  /* alt: hent også «Handlet» og tidligere kjøp nå (når lista åpnes). Ellers høyst hvert tiende minutt – de endres
     sjelden – og siden tegnes og lagres bare når noe faktisk er endret (funn yt-handle-2). */
  async function last(alt) {
    if (!C.sb) return;
    await sendKo();
    const nr = endringsNr, siden = new Date(Date.now() - 30 * 864e5).toISOString(), felt = "id,tekst,done,done_at,laget_av,created_at";
    const medAlt = alt === true || Date.now() - sistAlt > 600000, tom = { data: null, error: null };
    try {
      const [a, f, k] = await Promise.all([
        C.sb.from(TABELL).select(felt).eq("liste", "handle").eq("done", false).order("created_at"),
        medAlt ? C.sb.from(TABELL).select(felt).eq("liste", "handle").eq("done", true).gte("done_at", siden).order("done_at", { ascending: false }).limit(100) : tom,
        medAlt ? C.sb.rpc("handle_varer", { antall: 200 }) : tom,
      ]);
      const e = a.error || f.error || k.error;
      if (e) throw Object.assign(new Error(e.message || "feil"), { status: a.status || f.status || k.status });
      const for_ = JSON.stringify([S.varer, S.handlet, S.kjente]), status = String(frakoblet) + lastet;
      frakoblet = null; lastet = true; S.oppdatert = iso();
      if (nr === endringsNr && !S.ko.length) {
        S.varer = (a.data || []).filter((v) => !(angre && angre.art === "slettet" && angre.vare.id === v.id));
        if (medAlt) { S.handlet = f.data || []; S.kjente = (k.data || []).map((x) => ({ tekst: x.tekst, ganger: x.ganger })); sistAlt = Date.now(); }
      }
      const endret = JSON.stringify([S.varer, S.handlet, S.kjente]) !== for_;
      if (endret) { lagre(); C.endret(); }
      if (endret || status !== String(frakoblet) + lastet) tegn();
    } catch (e) {
      frakoblet = nettfeil(e) ? (navigator.onLine ? "Får ikke kontakt" : "Uten nett") : "Får ikke kontakt med serveren";
      if (!lastet && !nettfeil(e)) feil = { tjeneste: "Henting av handlelista", kode: e.status ? "HTTP " + e.status : "ukjent feil", tekst: "Lista kunne ikke hentes." };
      console.warn("Handle", e); tegn();
    }
  }

  /* ---------- det som synes ---------- */
  const CSS = `
.hdl-rad{display:flex;gap:10px;align-items:center;width:100%;text-align:left;background:var(--surface,var(--kort,#fff));color:inherit;border:1px solid var(--line,rgba(128,128,128,.25));border-radius:10px;padding:10px 12px;font:inherit;cursor:pointer;margin:0 0 8px}
.hdl-rad .hi{font-size:1.25rem;width:28px;text-align:center;flex:none}.hdl-rad .ht{flex:1;min-width:0}.hdl-rad .ht b{font-weight:500;display:block}.hdl-rad .ht span{display:block;font-size:.82rem;opacity:.7;overflow-wrap:anywhere}
.hdl-rad .hp{flex:none;font-size:.78rem;font-weight:700;color:var(--accent,#2f8f5b);background:color-mix(in srgb,var(--accent,#2f8f5b) 15%,transparent);border-radius:999px;padding:2px 9px}
.hdl-bg{position:fixed;inset:0;background:rgba(0,0,0,.35);z-index:70;display:flex;align-items:flex-end;justify-content:center}
.hdl-ark{background:var(--bg,#f5f6f4);color:var(--fg,inherit);width:min(100vw,560px);height:min(100dvh,820px);border-radius:16px 16px 0 0;display:flex;flex-direction:column;overflow:hidden;position:relative;font:inherit}
@media(min-width:700px){.hdl-bg{align-items:center}.hdl-ark{border-radius:16px}}
.hdl-topp{display:flex;align-items:center;gap:6px;padding:10px 12px;border-bottom:1px solid var(--line,rgba(128,128,128,.25))}
.hdl-topp h2{flex:1;margin:0;font-size:1.15rem}.hdl-topp button{min-width:44px;min-height:44px;border:0;background:none;color:var(--accent,#2f8f5b);font:600 .95rem inherit;cursor:pointer;border-radius:8px}
.hdl-inn{flex:1;overflow:auto;padding:12px;overscroll-behavior:contain}
.hdl-bunn{display:flex;justify-content:flex-end;padding:10px 12px calc(10px + env(safe-area-inset-bottom,0px));border-top:1px solid var(--line,rgba(128,128,128,.25))}
.hdl-liste{background:var(--surface,var(--kort,#fff));border:1px solid var(--line,rgba(128,128,128,.25));border-radius:12px;overflow:hidden}
.hdl-v{display:flex;align-items:center;gap:8px;padding:2px 6px 2px 2px;border-bottom:1px solid var(--line,rgba(128,128,128,.25));min-height:44px}.hdl-v:last-child{border-bottom:0}
.hdl-v .c{width:44px;height:44px;flex:none;border:0;background:none;cursor:pointer;display:grid;place-items:center}.hdl-v .c i{width:22px;height:22px;border-radius:50%;border:1.5px solid currentColor;opacity:.45;display:block}
.hdl-v .n{flex:1;min-width:0;overflow-wrap:anywhere}.hdl-v .av{font-size:.85rem;opacity:.65;flex:none}.hdl-v .x{min-width:44px;min-height:44px;border:0;background:none;color:inherit;opacity:.45;font-size:1.1rem;cursor:pointer;flex:none}
.hdl-h{font-size:.8rem;font-weight:600;opacity:.65;margin:16px 4px 6px;text-transform:none}
.hdl-chips{display:flex;flex-wrap:wrap;gap:8px}.hdl-chip{border:1px solid var(--line,rgba(128,128,128,.35));background:var(--surface,var(--kort,#fff));color:inherit;border-radius:18px;min-height:36px;max-width:100%;padding:4px 14px;font:inherit;text-align:left;cursor:pointer;overflow-wrap:anywhere}.hdl-hv .hdl-chip{flex:none;white-space:nowrap}
.hdl-ny{min-height:44px;padding:0 18px;border:0;border-radius:10px;background:var(--accent,#2f8f5b);color:#fff;font:600 1rem inherit;cursor:pointer}
.hdl-tom{text-align:center;padding:28px 12px;opacity:.7}.hdl-tom b{display:block;font-size:1.05rem;margin-bottom:4px;opacity:1}
.hdl-status{background:var(--surface,var(--kort,#fff));border:1px solid var(--line,rgba(128,128,128,.25));border-radius:12px;padding:10px 12px;margin-bottom:10px;font-size:.9rem}.hdl-status b{display:block}.hdl-status button{margin:6px 8px 0 0;min-height:36px;padding:0 12px;border-radius:999px;border:1px solid var(--line,rgba(128,128,128,.35));background:none;color:inherit;font:inherit;cursor:pointer}
.hdl-angre{position:absolute;left:50%;transform:translateX(-50%);bottom:calc(76px + env(safe-area-inset-bottom,0px));background:var(--fg,#1d2420);color:var(--bg,#fff);border-radius:999px;padding:4px 8px 4px 16px;display:flex;gap:10px;align-items:center;font-size:.9rem;max-width:calc(100% - 24px);box-shadow:0 6px 24px rgba(0,0,0,.2)}
.hdl-angre button{min-height:44px;min-width:44px;border:0;background:none;color:inherit;font:700 .9rem inherit;cursor:pointer}
.hdl-felt{display:flex;gap:8px}.hdl-felt input{flex:1;min-height:44px;border:1px solid var(--line,rgba(128,128,128,.35));border-radius:10px;padding:0 12px;font:inherit;font-size:1rem;background:var(--surface,var(--kort,#fff));color:inherit}
.hdl-felt button{min-height:44px;padding:0 14px;border:0;border-radius:10px;background:var(--accent,#2f8f5b);color:#fff;font:600 .95rem inherit;cursor:pointer;white-space:nowrap}.hdl-felt button:disabled{opacity:.4}
.hdl-lagt{margin:10px 4px 0;font-size:.9rem}.hdl-lagt span{opacity:.65}
.hdl-f{display:flex;align-items:center;gap:10px;width:100%;min-height:44px;padding:0 12px;border:0;border-bottom:1px solid var(--line,rgba(128,128,128,.25));background:none;color:inherit;font:inherit;text-align:left;cursor:pointer}.hdl-f:last-child{border-bottom:0}.hdl-f i{color:var(--accent,#2f8f5b);font-style:normal;font-weight:700}
.hdl-hv{display:flex;align-items:center;gap:10px;min-height:52px;padding:4px 12px;border-bottom:1px solid var(--line,rgba(128,128,128,.25))}.hdl-hv:last-child{border-bottom:0}.hdl-hv .n{flex:1;min-width:0;overflow-wrap:anywhere}.hdl-hv .n span{display:block;font-size:.82rem;opacity:.65}
.hdl-valg{display:flex;gap:8px;margin:6px 0}.hdl-valg button{flex:1;min-height:44px;border-radius:10px;border:1px solid var(--line,rgba(128,128,128,.35));background:var(--surface,var(--kort,#fff));color:inherit;font:inherit;cursor:pointer}.hdl-valg button.on{background:var(--accent,#2f8f5b);border-color:transparent;color:#fff;font-weight:600}
@media(prefers-reduced-motion:no-preference){.hdl-ark{animation:hdl-opp .22s ease-out}@keyframes hdl-opp{from{transform:translateY(24px);opacity:.6}}}`;
  function stil() { if (document.getElementById("hdl-css")) return; const s = document.createElement("style"); s.id = "hdl-css"; s.textContent = CSS; document.head.appendChild(s); }

  /* Raden i Gjøreliste og Hjem: handlekurv, «Handle N ting», varene i grått og +poeng. null når lista er tom (uten visTom). */
  function rad(poeng, visTom) {
    stil();
    if (!S.varer.length && !visTom) return null;
    const b = document.createElement("button"); b.type = "button"; b.className = "hdl-rad"; b.setAttribute("data-hdl-rad", "");
    const n = S.varer.length;
    b.innerHTML = '<span class="hi" aria-hidden="true">🛒</span><span class="ht"><b>' + (n ? (n === 1 ? "Handle 1 ting" : "Handle " + n + " ting") : "Handleliste") + "</b><span>" +
      esc(n ? varetekst(S.varer.map((v) => v.tekst)) : "Ingenting å handle. Trykk for å legge til.") + "</span></span>" +
      (poeng ? '<span class="hp" aria-label="' + poeng + ' poeng når alt er handlet">+' + poeng + "</span>" : "");
    b.onclick = apne;
    return b;
  }

  function apne() {
    stil();
    if (ark) return;
    side = "liste";
    const bg = document.createElement("div"); bg.className = "hdl-bg"; bg.setAttribute("role", "dialog"); bg.setAttribute("aria-label", "Handle");
    bg.innerHTML = '<div class="hdl-ark"></div>';
    bg.addEventListener("click", (e) => { if (e.target === bg) lukk(); });
    bg.addEventListener("keydown", (e) => { if (e.key === "Escape") { if (side === "liste") lukk(); else { ferdigNy(); side = "liste"; tegn(); } } });
    document.body.appendChild(bg); ark = bg;
    tegn(); last(true);
  }
  function lukk() { if (!ark) return; ferdigNy(); fullforAngre(); ark.remove(); ark = null; C.endret(); }
  /* Det som står i feltet når «Ny vare» lukkes, legges også til – ingenting han har skrevet går tapt. */
  function ferdigNy() { if (side === "ny" && sok.trim()) leggTil(sok); sok = ""; lagtTil = []; fantes = null; }

  function tegn() {
    if (!ark) return;
    const a = ark.firstChild, rull = (a.querySelector(".hdl-inn") || {}).scrollTop || 0;
    if (side === "stille") return;
    if (side === "ny") { tegnNy(a); return; }
    if (side === "handlet") { tegnHandlet(a); return; }
    if (side === "innst") { tegnInnst(a); return; }
    let h = '<div class="hdl-topp"><h2>Handle</h2><button data-a="innst" aria-label="Innstillinger" title="Innstillinger">⚙︎</button><button data-a="handlet" aria-label="Handlet" title="Handlet">🕘</button><button data-a="lukk">Lukk</button></div><div class="hdl-inn">';
    if (feil) h += '<div class="hdl-status"><b>' + esc(feil.tjeneste) + " feilet (" + esc(feil.kode) + ")</b>" + esc(feil.tekst) + '<div><button data-a="igjen">Prøv igjen</button><button data-a="skjul">Skjul</button></div></div>';
    if (frakoblet) h += '<div class="hdl-status"><b>' + esc(frakoblet) + "</b>" + (S.ko.length ? (S.ko.length === 1 ? "1 endring sendes når nettet er tilbake." : S.ko.length + " endringer sendes når nettet er tilbake.") : "Lista virker som før. Det du endrer, sendes når nettet er tilbake.") + "</div>";
    if (!S.varer.length) h += '<div class="hdl-liste"><div class="hdl-tom">' + (lastet ? "<b>Ingenting å handle</b>Legg til varer med pluss, eller trykk på en vare du pleier å kjøpe." : "Henter lista") + "</div></div>";
    else h += '<div class="hdl-liste">' + S.varer.map((v) => '<div class="hdl-v" data-id="' + esc(v.id) + '"><button class="c" data-a="kryss" aria-label="Kryss av ' + esc(v.tekst) + '"><i></i></button><span class="n">' + esc(v.tekst) + "</span>" +
      (v.laget_av && v.laget_av !== hvem() ? '<span class="av">' + esc(v.laget_av) + "</span>" : "") + '<button class="x" data-a="slett" aria-label="Slett ' + esc(v.tekst) + '">×</button></div>').join("") + "</div>";
    const p = pleier();
    if (p.length) h += '<div class="hdl-h">Pleier å kjøpe</div><div class="hdl-chips">' + p.map((k) => '<button class="hdl-chip" data-pl="' + esc(k.tekst) + '" aria-label="Legg ' + esc(k.tekst) + ' på lista">+ ' + esc(k.tekst) + "</button>").join("") + "</div>";
    h += '</div><div class="hdl-bunn"><button class="hdl-ny" data-a="ny"><span aria-hidden="true">+</span> Ny vare</button></div>';
    if (angre) h += '<div class="hdl-angre" role="status"><span>«' + esc(angre.vare.tekst) + "» er " + (angre.art === "handlet" ? "handlet" : "slettet") + '</span><button data-a="angre">Angre</button></div>';
    a.innerHTML = h;
    a.querySelector(".hdl-inn").scrollTop = rull;
    a.querySelectorAll("[data-a]").forEach((b) => b.onclick = () => {
      const id = (b.closest("[data-id]") || { dataset: {} }).dataset.id, x = b.dataset.a;
      if (x === "kryss") kryssAv(id); else if (x === "slett") slett(id); else if (x === "angre") angreSiste(); else if (x === "lukk") lukk();
      else if (x === "igjen") provIgjen(); else if (x === "skjul") { feil = null; tegn(); }
      else { side = x; sok = ""; lagtTil = []; fantes = null; if (x === "handlet") last(true); tegn(); }
    });
    a.querySelectorAll("[data-pl]").forEach((b) => b.onclick = () => leggTil(b.dataset.pl));
  }

  /* Arket «Ny vare». Tekstfeltet lages én gang og blir stående: bare linjene under (lagt til, forslag) tegnes på nytt
     mens han skriver, så fokus, markør, autokorrektur og sammensatte tegn ikke forstyrres (funn yt-handle-2). */
  function tegnNy(a) {
    let inp = a.querySelector(".hdl-felt input");
    if (!inp) {
      a.innerHTML = '<div class="hdl-topp"><h2>Ny vare</h2><button data-a="ferdig">Ferdig</button></div><div class="hdl-inn"><form class="hdl-felt"><input placeholder="Vare" enterkeyhint="done" autocomplete="off" aria-label="Vare"><button type="submit">+ Legg til</button></form><div data-under></div></div>';
      inp = a.querySelector(".hdl-felt input"); inp.value = sok;
      inp.oninput = () => { sok = inp.value; tegnNy(a); };
      a.querySelector("form").onsubmit = (e) => { e.preventDefault(); leggNy(inp.value); };
      a.querySelector("[data-a=ferdig]").onclick = () => { ferdigNy(); side = "liste"; tegn(); };
      inp.focus();
    }
    if (inp.value !== sok) inp.value = sok;
    a.querySelector("form button").disabled = !sok.trim();
    const f = forslag(sok), under = a.querySelector("[data-under]");
    under.innerHTML = (lagtTil.length ? '<div class="hdl-lagt"><span>Lagt til: </span><b>' + esc(varetekst(lagtTil)) + "</b></div>" : "") +
      (fantes ? '<div class="hdl-lagt"><span>«' + esc(fantes) + "» står på lista fra før.</span></div>" : "") +
      (f.length ? '<div class="hdl-h">Kjøpt før</div><div class="hdl-liste">' + f.map((k) => '<button class="hdl-f" data-pl="' + esc(k.tekst) + '" aria-label="Legg ' + esc(k.tekst) + ' på lista"><i aria-hidden="true">+</i>' + esc(k.tekst) + "</button>").join("") + "</div>" : "");
    under.querySelectorAll("[data-pl]").forEach((b) => { b.onmousedown = (e) => e.preventDefault(); b.onclick = () => leggNy(b.dataset.pl); });
  }
  function leggNy(t) { const navn = String(t || "").trim(), r = leggTilStille(navn); if (r === "ny") { lagtTil.push(navn); fantes = null; } else if (r === "fantes") fantes = navn; sok = ""; tegn(); }
  /* Som leggTil, men uten å tegne (arket «Ny vare» tegner selv) */
  function leggTilStille(t) { const s = side; side = "stille"; const r = leggTil(t); side = s; return r; }

  function tegnHandlet(a) {
    const sett = new Set(), rader = S.handlet.filter((v) => { const k = liten(v.tekst); if (sett.has(k)) return false; sett.add(k); return true; });
    const paa = new Set(S.varer.map((v) => liten(v.tekst)));
    a.innerHTML = '<div class="hdl-topp"><h2>Handlet</h2><button data-a="ferdig">Ferdig</button></div><div class="hdl-inn">' +
      (rader.length ? '<div class="hdl-liste">' + rader.map((v) => '<div class="hdl-hv"><span class="n">' + esc(v.tekst) + (v.done_at ? "<span>Handlet " + esc(new Date(v.done_at).toLocaleDateString("nb-NO", { day: "numeric", month: "long" })) + "</span>" : "") + "</span>" +
        (paa.has(liten(v.tekst)) ? '<span class="av">✓ På lista</span>' : '<button class="hdl-chip" data-pl="' + esc(v.tekst) + '" aria-label="Legg ' + esc(v.tekst) + ' på lista igjen">+ På lista</button>') + "</div>").join("") + "</div>"
        : '<div class="hdl-liste"><div class="hdl-tom"><b>Ingenting handlet ennå</b>Varer du krysser av, havner her i 30 dager.</div></div>') + "</div>";
    a.querySelectorAll("[data-pl]").forEach((b) => b.onclick = () => { leggTilStille(b.dataset.pl); tegn(); });
    a.querySelector("[data-a=ferdig]").onclick = () => { side = "liste"; tegn(); };
  }

  function tegnInnst(a) {
    const h = hvem(), egen = !C.hvem;
    a.innerHTML = '<div class="hdl-topp"><h2>Innstillinger</h2><button data-a="ferdig">Ferdig</button></div><div class="hdl-inn">' +
      '<div class="hdl-h">Hvem bruker denne enheten</div>' +
      (egen ? '<div class="hdl-valg">' + ["Tor", "Elisabeth"].map((n) => '<button data-hv="' + n + '" class="' + (h === n ? "on" : "") + '">' + n + "</button>").join("") + "</div>" : '<div class="hdl-status"><b>' + esc(h) + "</b>Byttes i innstillingene på denne siden.</div>") +
      '<div class="hdl-lagt"><span>Varer den andre har lagt inn, får navnet i grått til høyre.</span></div>' +
      '<div class="hdl-h">Synk</div><div class="hdl-status"><b>Sist hentet</b>' + (S.oppdatert ? esc(new Date(S.oppdatert).toLocaleString("nb-NO", { day: "numeric", month: "long", hour: "2-digit", minute: "2-digit" })) : "Ikke ennå") +
      (S.ko.length ? "<br>" + (S.ko.length === 1 ? "1 endring sendes når nettet er tilbake." : S.ko.length + " endringer sendes når nettet er tilbake.") : "") + "</div></div>";
    a.querySelectorAll("[data-hv]").forEach((b) => b.onclick = () => { localStorage.setItem("handle-hvem", b.dataset.hv); tegn(); });
    a.querySelector("[data-a=ferdig]").onclick = () => { side = "liste"; tegn(); };
  }

  return {
    init: function (o) { C = Object.assign(C, o || {}); stil(); },
    last, leggTil, kryssAv, slett, angreSiste, apne, lukk, rad, varetekst, pleier,
    /* Før utlogging: hvor mange endringer som venter (en sletting i angre-boblen er med), og sending av dem */
    venter: () => S.ko.length + (angre && angre.art === "slettet" ? 1 : 0),
    sendAlt: async function () { fullforAngre(); for (let i = 0; i < 50 && sender; i++) await new Promise((r) => setTimeout(r, 100)); await sendKo(); return !S.ko.length; },
    varer: () => S.varer.slice(), antall: () => S.varer.length, aapen: () => !!ark,
    /* Tømmer alt i nettleseren (når siden logger ut) */
    tom: function () { angre = null; clearTimeout(angreT); endringsNr++; S = { varer: [], kjente: [], handlet: [], ko: [], oppdatert: null }; lastet = false; borte = true;
      try { localStorage.removeItem(LAGER); Object.keys(localStorage).filter((k) => k.indexOf(KO) === 0).forEach((k) => localStorage.removeItem(k)); } catch (e) {} },
  };
})();
