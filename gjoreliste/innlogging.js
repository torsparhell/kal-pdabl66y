/* Innloggingen for nettsidene Gjøreliste og Hjem (tofaktor og passkey, Tor 29.12.2026).
   Én fil for begge – lag aldri en egen innlogging i en av dem.

   Passordet eller e-postlenken er bare HALVE innloggingen når kontoen har en bekreftet kode-app. Derfor går de gjennom
   en egen klient (inn) som bare lever i minnet. Først når koden er godtatt, får sidens egen klient (sb) økta, og først da
   lagres den og siden begynner å hente og sende. Køer og lokale kopier røres aldri her.

   Bruk: Innlogging.init({sb, lagKlient, skjema, start, feilTekst, klasser}); Innlogging.passord(epost, passord);
   Innlogging.avvist() når databasen svarer 401; await Innlogging.ubekreftet() før en endring kastes. */
window.Innlogging = (function () {
  "use strict";
  let C = null, inn = null, startet = false, avgjort = false, kode = null, sistAvvist = 0;

  /* ---------- er økta bekreftet? ---------- */
  function innhold(token) {
    try {
      const d = String(token).split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
      return JSON.parse(decodeURIComponent(escape(atob(d + "=".repeat((4 - d.length % 4) % 4)))));
    } catch (e) { return {}; }
  }
  function bekreftet(okt) {
    const j = innhold(okt && okt.access_token);
    return j.aal === "aal2" || (Array.isArray(j.amr) && j.amr.some((a) => a && a.method === "passkey"));
  }
  const faktorer = (bruker) => ((bruker && bruker.factors) || []).filter((f) => f.status === "verified" && f.factor_type === "totp");
  /* Konto uten kode-app virker som før */
  const ferdig = (okt) => bekreftet(okt) || !faktorer(okt.user).length;

  /* ---------- skjermene ---------- */
  function melding(t) { const m = C.skjema.querySelector("#loginmsg"); if (m) m.textContent = t || ""; }
  function visSkjema(t) { if (startet) return; kode = null; kodeskjema().hidden = true; C.skjema.hidden = false; melding(t); }
  function slippInn(okt) {
    if (startet) return;
    startet = true; kode = null; kodeskjema().hidden = true; C.skjema.hidden = true;
    C.start(okt);
  }
  let kf = null;
  function kodeskjema() {
    if (kf) return kf;
    const k = C.klasser || {};
    kf = document.createElement("form"); kf.className = "login"; kf.id = "kodeform"; kf.hidden = true; kf.noValidate = true;
    kf.innerHTML = '<h1>Skriv koden</h1><p class="' + (k.tekst || "") + '" id="kodehjelp">Fra Proton Authenticator</p>' +
      '<input id="kode" class="' + (k.felt || "") + '" type="text" inputmode="numeric" autocomplete="one-time-code" aria-label="Kode" aria-describedby="kodehjelp kodemsg">' +
      '<p id="kodemsg" class="' + (k.tekst || "") + '" role="alert"></p><button type="button" id="kodetilbake" class="' + (k.tilbake || "") + '">Tilbake</button>';
    const f = kf.querySelector("#kode");
    f.oninput = () => { const t = f.value.replace(/\D/g, "").slice(0, 6); if (t !== f.value) f.value = t; if (t.length === 6) sendKode(t); };
    kf.onsubmit = (e) => { e.preventDefault(); if (f.value.length === 6) sendKode(f.value); };
    kf.querySelector("#kodetilbake").onclick = tilbake;
    C.skjema.after(kf);
    return kf;
  }
  function visKode(klient, okt) {
    if (startet) return;
    kode = { klient, okt, sender: false };
    C.skjema.hidden = true; melding("");
    const s = kodeskjema(), f = s.querySelector("#kode");
    s.querySelector("#kodemsg").textContent = ""; f.value = ""; f.readOnly = false; s.hidden = false; f.focus();
  }

  /* ---------- koden ---------- */
  const uteAvNett = (e) => navigator.onLine === false || !e.status || e.status >= 500;
  async function sendKode(tall) {
    const k = kode; if (!k || k.sender) return;
    k.sender = true;
    const f = kf.querySelector("#kode"), m = kf.querySelector("#kodemsg");
    f.readOnly = true; m.textContent = "Sjekker koden";
    let feil = null, okt = null;
    try {
      for (const x of faktorer(k.okt.user)) {
        const r = await k.klient.auth.mfa.challengeAndVerify({ factorId: x.id, code: tall });
        feil = r.error;
        if (!feil) { okt = r.data; break; }
        if (feil.code !== "mfa_verification_failed") break;
      }
      if (okt && k.klient !== C.sb && kode === k) feil = await taIBruk(okt);
    } catch (e) { feil = e; }
    if (kode !== k || startet) return; // gått tilbake eller alt inne
    if (!feil && okt) { const { data } = await C.sb.auth.getSession(); if (data.session) { slippInn(data.session); return; } feil = {}; }
    k.sender = false; f.readOnly = false; f.value = ""; f.focus();
    if (!feil) feil = {};
    if (feil.code === "mfa_verification_failed" || feil.status === 422) m.textContent = "Feil kode. Prøv igjen.";
    else if (feil.status === 429) m.textContent = "For mange forsøk. Vent litt og prøv igjen.";
    else if (uteAvNett(feil)) m.textContent = "Fikk ikke sjekket koden. Se om du er på nett, og prøv igjen.";
    else visSkjema("Innloggingen har gått ut. Logg inn på nytt.");
  }
  /* Den halve økta avsluttes. Det som venter på å bli sendt, ligger urørt i nettleseren. */
  function tilbake() {
    const k = kode; visSkjema("");
    if (k) k.klient.auth.signOut({ scope: "local" }).catch(() => {});
  }
  /* Den ferdige økta flyttes til sidens egen klient, som lagrer den og sier fra (SIGNED_IN) */
  async function taIBruk(okt) {
    const { error } = await C.sb.auth.setSession({ access_token: okt.access_token, refresh_token: okt.refresh_token });
    return error;
  }
  /* Etter passord eller e-postlenke: rett inn, eller spør etter koden */
  async function motta(okt) {
    if (!ferdig(okt)) { visKode(inn, okt); return null; }
    return taIBruk(okt);
  }

  /* ---------- passord og passkey ---------- */
  async function passord(email, password) {
    const { data, error } = await inn.auth.signInWithPassword({ email, password });
    return error || motta(data.session);
  }
  const kanPasskey = () => !!(window.PublicKeyCredential && navigator.credentials && navigator.credentials.get && inn.auth.signInWithPasskey);
  function passkeyknapp() {
    if (!kanPasskey()) return;
    const b = document.createElement("button"), p = document.createElement("p"), k = C.klasser || {};
    b.type = "button"; b.id = "passkeybtn"; b.className = k.passkey || ""; b.textContent = "Bruk passkey";
    p.className = k.tekst || ""; p.textContent = "Eller med passord og kode";
    C.skjema.querySelector("h1").after(b, p);
    b.onclick = async () => {
      b.disabled = true; melding("");
      let feil = null;
      try {
        const { data, error } = await inn.auth.signInWithPasskey();
        feil = error || (data && data.session ? await taIBruk(data.session) : {});
      } catch (e) { feil = e; }
      b.disabled = false;
      if (!feil) return;
      const grunn = (feil.cause && feil.cause.name) || feil.name || "";
      if (grunn === "NotAllowedError" || grunn === "AbortError") melding("Passkey ble ikke brukt.");
      else if (navigator.onLine === false || /fetch|network|Load failed/i.test(feil.message || "")) melding(C.feilTekst(feil));
      else melding("Passkey virket ikke. Bruk passord og kode.");
      console.warn("Passkey", feil);
    };
  }

  /* ---------- oppstart ---------- */
  async function oppstart() {
    const lenke = (await inn.auth.getSession()).data.session;
    const lagret = (await C.sb.auth.getSession()).data.session;
    avgjort = true;
    if (startet) return;
    if (lenke && !(lagret && bekreftet(lagret) && lagret.user.id === lenke.user.id)) {
      const feil = await motta(lenke);
      if (feil) visSkjema(C.feilTekst(feil));
      return;
    }
    if (!lagret) return visSkjema("");
    if (!ferdig(lagret)) return visKode(C.sb, lagret);
    slippInn(lagret);
    /* Kan ha fått kode-app etter at økta ble lagret: spør serveren i bakgrunnen, så siden fortsatt åpner uten nett */
    if (!bekreftet(lagret)) sjekkBruker();
  }
  /* Har kontoen fått kode-app: hent økta på nytt (da følger den nye brukeren med) og start siden igjen, som spør etter koden */
  async function sjekkBruker() {
    const { data } = await C.sb.auth.getUser();
    if (!data || !faktorer(data.user).length) return;
    const { data: ny, error } = await C.sb.auth.refreshSession();
    if (!error && ny.session && !ferdig(ny.session)) location.reload();
  }
  /* Databasen svarte 401. Høyst én sjekk i minuttet. */
  function avvist() {
    if (!startet || Date.now() - sistAvvist < 60000) return;
    sistAvvist = Date.now();
    C.sb.auth.getSession().then(({ data }) => { if (data.session && !bekreftet(data.session)) return sjekkBruker(); }).catch(() => {});
  }
  /* Er økta ubekreftet på en konto med kode-app? Da er et nei fra databasen ikke et nei til selve endringen. */
  async function ubekreftet() {
    try {
      const { data } = await C.sb.auth.getSession();
      if (!data.session) return true;
      if (bekreftet(data.session)) return false;
      const r = await C.sb.auth.getUser();
      return !!r.error || faktorer(r.data.user).length > 0;
    } catch (e) { return true; }
  }

  function init(valg) {
    C = valg;
    inn = C.lagKlient({ persistSession: false, autoRefreshToken: false, detectSessionInUrl: true, storageKey: "innlogging-halv", experimental: { passkey: true } });
    passkeyknapp();
    C.sb.auth.onAuthStateChange((hendelse, okt) => {
      if (hendelse === "SIGNED_OUT") { if (startet) location.reload(); else if (avgjort && kode && kode.klient === C.sb) visSkjema("Innloggingen har gått ut. Logg inn på nytt."); return; }
      if (avgjort && okt && okt.user && !startet && ferdig(okt)) slippInn(okt);
    });
    oppstart().catch((e) => { avgjort = true; visSkjema(C.feilTekst(e)); });
  }
  return { init, passord, avvist, ubekreftet, _bekreftet: bekreftet, _ferdig: ferdig };
})();
