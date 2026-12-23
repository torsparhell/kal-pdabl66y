// «Er du over 18?» (Tor 23.12.2026: «klikke seg gjennom alle sånne»). Svarer ja på aldersspørsmål.
// Trykker bare en knapp når den selv sier at du er gammel nok, eller er et kort «ja/enter» i en boks som spør om 18.
// Fødselsdato, ID-sjekk og innlogging røres ikke. «La popups være her» og bryteren i Innstillinger skrur det av.
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement)) return;
  const SPOR = /(\b18\b|\b18\s*\+|\+\s*18\b|\b21\s*\+|of (legal )?age|aldersgrense|over atten|adults? only|mature content|nsfw)/i;
  const NEI = /\b(no|nei|not|ikke|under|younger|yngre|exit|leave|avslutt|tilbake|back)\b/i;
  const KJOP = /(kjøp|betal|buy|pay|subscribe|abonner|register|registrer|sign ?up|logg? ?inn|log ?in|verify|verifiser|bankid|vipps)/i;
  // Teksten sier selv at du er gammel nok
  const TYDELIG = /((i\s*(am|'m|’m)|yes[,!]?\s*i\s*(am|'m|’m)?|jeg\s+er|ja[,!]?\s*jeg\s+er)\s*(over|at least|minst|fylt)?\s*(18|21)|(yes|ja)[,!]?\s*(i\s*(am|'m|’m)\s*)?(over\s*)?(18|21)\b|\b(18|21)\s*(\+|or older|eller eldre)\s*[-–,]?\s*(enter|gå inn|continue|fortsett)|(enter|continue|gå inn)\b.*\b(18|21)\s*\+)/i;
  const KORT = /^\s*(yes|ja|enter|gå inn|continue|fortsett|i agree|jeg bekrefter|confirm|bekreft|view|vis)( (site|siden|community|innhold))?\s*[.!]?\s*$/i;

  let paa = false;
  let ferdig = 0;      // høyst tre trykk per side, så en side som spør igjen og igjen ikke går i ring
  const trykket = new WeakSet();

  const tekst = (el) => (el.innerText || el.value || el.getAttribute('aria-label') || '').trim();
  const synlig = (el) => el.getClientRects().length > 0 && getComputedStyle(el).visibility !== 'hidden';

  // Boksen rundt knappen: nærmeste forelder (høyst 6 opp) som spør om alder og ikke er en hel lang side
  function sporOmAlder(el) {
    for (let p = el.parentElement, i = 0; p && i < 6; p = p.parentElement, i++) {
      if (p === document.body || p === document.documentElement) break;
      const t = p.innerText || '';
      if (t.length > 1500) return false;
      if (SPOR.test(t)) return !p.querySelector('select, input[type=date], input[type=number], input[type=tel], input[type=password]');
    }
    return false;
  }

  function let_() {
    if (!paa || ferdig >= 3) return;
    // Reddits egen side «over 18?» (gamle Reddit): knappen heter bare «yes»/«continue»
    let kandidat = /(^|\.)reddit\.com$/.test(location.hostname) && location.pathname.startsWith('/over18')
      ? document.querySelector('button[name="over18"][value="yes"]') : null;
    if (!kandidat) {
      for (const el of document.querySelectorAll('button, a, input[type=button], input[type=submit], [role=button]')) {
        if (trykket.has(el)) continue;
        const t = tekst(el);
        if (!t || t.length > 60 || KJOP.test(t)) continue;
        const tydelig = TYDELIG.test(t) && !/\b(under|not|ikke|younger|yngre)\b/i.test(t);
        if (!tydelig && !(KORT.test(t) && !NEI.test(t) && sporOmAlder(el))) continue;
        if (!synlig(el)) continue;
        kandidat = el;
        break;
      }
    }
    if (!kandidat || trykket.has(kandidat)) return;
    trykket.add(kandidat);
    ferdig++;
    kandidat.click();
  }

  let vent = 0;
  const snart = () => { if (!vent) vent = setTimeout(() => { vent = 0; let_(); }, 500); };
  new MutationObserver(snart).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'style', 'open', 'hidden'] });
  document.addEventListener('DOMContentLoaded', snart);
  addEventListener('load', snart);

  async function les() {
    const d = await TV.hent(['tv.mas.alder', 'tv.mas.unntak']);
    paa = !!d['tv.mas.alder'] && !(d['tv.mas.unntak'] || {})[TV.nettsted(location.hostname)];
    snart();
  }
  les();
  TV.lytt((n) => { if (n === 'tv.mas.alder' || n === 'tv.mas.unntak') les(); });
})();
