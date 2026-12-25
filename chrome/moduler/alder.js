// «Er du over 18?» (Tor 23.12.2026: «klikke seg gjennom alle sånne»). Svarer ja på aldersspørsmål.
// Trykker bare en knapp når den selv sier at du er gammel nok, eller er et kort «ja/enter» i en boks som spør om 18.
// Fødselsdato, ID-sjekk og innlogging røres ikke. «La popups være her» og bryteren i Innstillinger skrur det av.
(() => {
  if (!(document.documentElement instanceof HTMLHtmlElement)) return;
  // Et ekte aldersspørsmål – ikke bare tallet 18 (25.12.2026: «avgang 18:25» og «møte 18. januar» ble bekreftet).
  // Klokkeslett, dato, beløp og antall skal aldri gi treff.
  const SPOR = new RegExp([
    // «18+», ikke «2 18+ 3» eller «18 + 25 kr»
    /(?<![\d.,:+])\b(18|21)\+(?!\s?\d)/,
    // «Er du over 18?», «I am 21», «du må være minst 18», «you must be at least 18 to enter». Bare aldersord mellom, og tallet må
    // være slutten på spørsmålet eller etterfølges av år: «er du sikker på at du vil slette 18 filer» ble bekreftet (25.12.2026).
    /\b(are you|i am|i['’]m|you are|you must (be|have turned)|er du|har du|du har|jeg (er|har)|du (er|må være|må ha))(\s+(now|already|legally|at least|over|above|older than|the age of|aged?|minst|allerede|fylt|eldre enn))*\s+(18|21)(?=\s*($|[?!,;:\x29"»+]|[-–](?!\s?\d)|\.(?!\d| *[a-zæøå]{3})|(years?|yrs|år)\b(?! (of (experience|service)|med|siden|igjen))|(or|and|eller|og) (older|over|above|eldre)\b|to (enter|view|continue|access|see|use|visit|proceed|watch|join)\b|for å (gå|se|komme|vise|fortsette|besøke)\b))/,
    // «over 18?», «fylt 18 år», «at least 21 years» – ikke «i over 18 år» eller «under 18 år gammel konto»
    /(?<!\b(i|in|for) )\b(over|under|at least|minst|fylt|older than|eldre enn) (18|21)(\s?\?| ?(years?\b(?! of experience)|yrs\b|år\b(?! (med|siden|gam(mel|le))\b)))/,
    // «18 år eller eldre», «18 years of age», «21 or older»
    /\b(18|21) ?((years?|yrs|år)( of age)?,? )?(or older|or over|and over|and older|eller eldre|og over)\b/,
    /\b(18|21) (years|år) of age\b/,
    /aldersgrense|aldersbekreftelse|age verification|(confirm|verify) your age|bekreft (din alder|alderen)|of (legal )?age\b|over atten|adults? only|mature content|nsfw/,
  ].map((r) => r.source).join('|'), 'i');
  // Bokser som gjelder kjøp, sending eller sletting: der trykkes aldri et kort «Ja» eller «Bekreft», uansett hva som ellers står
  const HANDLING = /\b(slett\w*|delete\w*|remove|fjern\w*|send|sender|sendes|sending|bestill\w*|avbestill\w*|your order|booking|overfør\w*|transfer|totalt?|beløp|sum|kr|nok|usd|eur)(?![\wæøå])|[$€£]/i;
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
      if (SPOR.test(t)) return !HANDLING.test(t) && !p.querySelector('select, input[type=date], input[type=number], input[type=tel], input[type=password]');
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
