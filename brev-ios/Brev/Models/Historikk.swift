import Foundation

/// Den siterte historikken under et svar i HTML-e-post (Tor 4.12.2026).
/// Samtalen viser allerede de tidligere e-postene som egne bobler, så historikken skjules der.
/// Delt mellom iPhone og Mac (ligger i Models fordi den mappen er delt).
enum Historikk {
    /// CSS som skjuler historikken. Gmail, Apple Mail, Thunderbird, Outlook på nett/PC
    /// (`#appendonsend`, `#divRplyFwdMsg`), Outlook på mobil (`#mail-editor-reference-message-container`),
    /// Spark (`messageReplySection`) og Yahoo.
    static let skjulCSS = """
    .gmail_quote, .gmail_extra, blockquote[type=cite], .moz-cite-prefix, blockquote,
    #appendonsend, #appendonsend ~ *:not(.brev-svar), #divRplyFwdMsg, #divRplyFwdMsg ~ *:not(.brev-svar),
    #mail-editor-reference-message-container, [name=messageReplySection], .yahoo_quoted
    { display: none !important; }
    """

    /// Outlook på PC (Word) merker ikke historikken med noen klasse – den starter med en blokk med fet
    /// «Fra:» fulgt av «Sendt:». Den fanges her (Tor 7.12.2026).
    private static let outlookHode = "(?is)<b[^>]*>\\s*(?:<span[^>]*>\\s*)?(?:Fra|From|Von|Från)\\s*:?\\s*(?:</span>\\s*)?:?\\s*</b>"
        + ".{0,4000}?<b[^>]*>\\s*(?:<span[^>]*>\\s*)?(?:Sendt|Sent|Gesendet|Skickat|Dato|Date)\\s*:"

    /// Der Outlook-historikken starter: blokka med strek over («border-top») like før «Fra:», ellers
    /// avsnittet «Fra:» står i.
    private static func outlookStart(_ html: String) -> String.Index? {
        guard let treff = html.range(of: outlookHode, options: .regularExpression) else { return nil }
        let før = html[html.index(treff.lowerBound, offsetBy: -min(600, html.distance(from: html.startIndex, to: treff.lowerBound)))..<treff.lowerBound]
        if let strek = før.range(of: "(?i)<div[^>]*border-top[^>]*>(?![\\s\\S]*<div[^>]*border-top)", options: .regularExpression) {
            return strek.lowerBound
        }
        if let blokk = før.range(of: "(?i)<(p|div)[\\s>](?![\\s\\S]*<(p|div)[\\s>])", options: .regularExpression) {
            return blokk.lowerBound
        }
        return treff.lowerBound
    }

    /// HTML-en slik den vises når historikken er skjult: CSS-en tar det som er merket, og Outlook på
    /// PC (umerket) kuttes bort her.
    static func skjult(_ html: String) -> String {
        guard let start = outlookStart(html) else { return html }
        return String(html[..<start])
    }

    /// Har e-posten historikk som `skjulCSS` skjuler? (Da vises «Vis historikk».)
    static func finnes(i html: String) -> Bool {
        if outlookStart(html) != nil { return true }
        let lower = html.lowercased()
        return ["gmail_quote", "type=\"cite\"", "type=cite", "divrplyfwdmsg", "<blockquote", "appendonsend",
                "mail-editor-reference-message-container", "messagereplysection", "yahoo_quoted"]
            .contains { lower.contains($0) }
    }

    /// HTML-en uten den siterte historikken: alt fra første sitat og ut kuttes.
    /// Brukes når noe skal leses ut av det avsenderen selv skrev, f.eks. navnet i signaturen –
    /// ellers ble signaturen til den som er sitert lest som avsenderens (Tor 7.12.2026).
    static func uten(_ html: String) -> String {
        let mønster = "(?i)<blockquote|<[a-z0-9]+[^>]*(gmail_quote|gmail_extra|moz-cite-prefix|divRplyFwdMsg"
            + "|appendonsend|mail-editor-reference-message-container|messageReplySection|yahoo_quoted)"
        let kort = skjult(html)
        guard let r = kort.range(of: mønster, options: .regularExpression) else { return kort }
        return String(kort[..<r.lowerBound])
    }

    /// Rydder historikken (Tor 7.12.2026: «helt horribelt»): Outlook-hodene («Fra/Sendt/Til/Kopi/Emne»)
    /// og «… skrev …:» blir én linje «Navn · 7. des. 13:12» (trykk for alt), signaturene i de siterte
    /// e-postene foldes til «Signatur …» (hilsen og navn står), «I N T E R N»-merker fjernes, tomme
    /// linjer slås sammen, tekst som har mistet linjeskiftene får dem igjen, og e-postadresser blir
    /// lenker som åpnes i Brev. Kjøres i appens egen JS-verden før `mottakereJS`; e-postens skript er av.
    static let ryddJS = #"""
(function () {
  var d = document.documentElement, body = document.body;
  if (!body || d.getAttribute('data-brev-rydd')) return;
  d.setAttribute('data-brev-rydd', '1');
  // Merkes når Brev faktisk endrer noe synlig, så kortet kan vise «Ryddet av Brev · Vis original»
  function endret() { d.setAttribute('data-brev-endret', '1'); }
  // Ren tekst med historikk som Brev har ryddet (SitatTekst) er alltid endret (Tor 9.12.2026)
  if (document.querySelector('meta[name="brev-ren-tekst"]')) endret();

  var stil = document.createElement('style');
  stil.textContent = ''
    + '.brev-hode{display:block;margin:12px 0 6px;padding-top:8px;border-top:1px solid rgba(0,0,0,.12);font-size:.9em;color:#6b7280;white-space:normal}'
    + '.brev-hode>summary,.brev-sig>summary{list-style:none;cursor:pointer}'
    + '.brev-hode>summary::-webkit-details-marker,.brev-sig>summary::-webkit-details-marker{display:none}'
    + '.brev-hode-navn{font-weight:600;color:#374151}'
    + '.brev-hode-alt{display:block;white-space:pre-line;margin-top:4px;font-size:.95em}'
    + '.brev-sig{display:block;margin:2px 0 6px;white-space:normal}'
    + '.brev-sig>summary{color:#9ca3af;font-size:.85em}'
    + '.brev-sig[open]>summary{margin-bottom:2px}'
    + '.brev-sig-alt{display:block;white-space:pre-line;color:#6b7280;font-size:.9em}';
  (document.head || d).appendChild(stil);

  var HOPP = { SCRIPT: 1, STYLE: 1, HEAD: 1, TITLE: 1 };
  var BLOKK = /^(P|DIV|TR|LI|H[1-6]|BLOCKQUOTE|TABLE|UL|OL|PRE|HR)$/;

  // 1. Tekst som har mistet linjeskiftene sine (stilen borte) får dem tilbake, og lange rekker
  //    med tomme linjer (Outlooks ren tekst) blir én tom linje
  function tekstnoder(rot) {
    var ut = [], w = document.createTreeWalker(rot, NodeFilter.SHOW_TEXT), n;
    while ((n = w.nextNode())) {
      var p = n.parentNode, hopp = false;
      while (p && p !== rot) { if (HOPP[p.nodeName]) { hopp = true; break; } p = p.parentNode; }
      if (!hopp) ut.push(n);
    }
    return ut;
  }
  tekstnoder(body).forEach(function (n) {
    if (n.data.indexOf('\n') < 0) return;
    var el = n.parentNode, ws = getComputedStyle(el).whiteSpace;
    if (ws.indexOf('pre') < 0) {
      // Ren tekst i en HTML-e-post som har mistet «white-space: pre-wrap»: tomme linjer i teksten avslører den
      if (!/\n[ \t\r]*\n/.test(n.data) || !el.closest('blockquote,pre,[style*="pre"]')) return;
      el.style.whiteSpace = 'pre-line';
      endret();
    }
    n.data = n.data.replace(/\r/g, '').replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n');
  });

  // 2. Klassifiseringsmerker («I N T E R N», «Å P E N») er støy
  var merke = /(^|\n|\s)(I N T E R N|Å P E N|B E G R E N S E T)(?=\s|$)/g;
  var merkeAlene = /^\s*(I N T E R N|INTERN|Intern|Internal|Å P E N|ÅPEN|Åpen|B E G R E N S E T|BEGRENSET)\s*$/;
  var sperret = /^\s*(I N T E R N|Å P E N|B E G R E N S E T)\s*$/;
  // Vanlige ord («Intern», «Åpen») er bare merker øverst eller nederst i e-posten – inne i teksten er de innhold
  var alleNoder = tekstnoder(body), medTekst = alleNoder.filter(function (n) { return n.data.trim() !== ''; });
  var ytterst = [medTekst[0], medTekst[1], medTekst[medTekst.length - 2], medTekst[medTekst.length - 1]];
  alleNoder.forEach(function (n) {
    if (merkeAlene.test(n.data) && (sperret.test(n.data) || ytterst.indexOf(n) >= 0)) {
      var el = n.parentNode;
      while (el && el !== body && (el.textContent || '').trim() === n.data.trim() && el.parentNode !== body) {
        if (!el.parentNode || (el.parentNode.textContent || '').trim() !== n.data.trim()) break;
        el = el.parentNode;
      }
      if (el && el !== body && (el.textContent || '').trim() === n.data.trim() && !el.querySelector('img')) el.parentNode.removeChild(el);
      else n.data = '';
      endret();
    } else if (merke.test(n.data)) {
      merke.lastIndex = 0;
      n.data = n.data.replace(merke, '$1').replace(/\n{3,}/g, '\n\n');
      endret();
    }
  });

  // 3. All teksten som én streng, med linjeskift for <br> og blokker, og hvor hvert tegn står
  var S = '', biter = [];
  (function bygg() {
    var w = document.createTreeWalker(body, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, {
      // Svar-knappene og «Ryddet av Brev»-linja nederst er Brevs egne, ikke e-posten: ellers ble de foldet
      // inn i «Signatur …» sammen med signaturen, og knappene forsvant (Tor 17.12.2026)
      acceptNode: function (n) {
        if (HOPP[n.nodeName]) return NodeFilter.FILTER_REJECT;
        if (n.nodeType === 1 && n.classList && (n.classList.contains('brev-svar') || n.classList.contains('brev-ryddet'))) return NodeFilter.FILTER_REJECT;
        return NodeFilter.FILTER_ACCEPT;
      }
    }), n;
    while ((n = w.nextNode())) {
      if (n.nodeType === 3) {
        biter.push({ node: n, start: S.length, len: n.data.length });
        S += n.data.replace(/\r/g, ' ');
      } else if (n.nodeName === 'BR' || BLOKK.test(n.nodeName)) {
        S += '\n';
      }
    }
  })();
  function punkt(pos, slutt) {
    // Posisjon i S → (tekstnode, offset). Start: første tekstnode som har tegnet; slutt: siste.
    for (var i = 0; i < biter.length; i++) {
      var b = biter[i];
      if (slutt ? (pos > b.start && pos <= b.start + b.len) : (pos >= b.start && pos < b.start + b.len)) {
        return { node: b.node, off: pos - b.start };
      }
    }
    return null;
  }
  function inn(pos) { while (pos < S.length && /\s/.test(S[pos])) pos++; return pos; }
  function ut(pos) { while (pos > 0 && /\s/.test(S[pos - 1])) pos--; return pos; }

  // 4. Hodene i historikken: Outlook («Fra: … Sendt: … Til: … Emne: …») og «… skrev …:»
  var MND = { jan: 'jan.', feb: 'feb.', mar: 'mar.', apr: 'apr.', mai: 'mai', may: 'mai', jun: 'jun.', jul: 'jul.',
              aug: 'aug.', sep: 'sep.', okt: 'okt.', oct: 'okt.', nov: 'nov.', des: 'des.', dec: 'des.' };
  function kortDato(t) {
    var m = t.match(/(\d{1,2})\.?\s+([A-Za-zæøåÆØÅ]+)\.?,?\s+(\d{4})?[^\d\n]{0,8}(\d{1,2})[:.](\d{2})/);
    if (!m) {
      var e = t.match(/([A-Za-z]+)\s+(\d{1,2}),?\s+(\d{4})?[^\d\n]{0,8}(\d{1,2})[:.](\d{2})\s*(AM|PM)?/i);
      if (!e || !MND[e[1].slice(0, 3).toLowerCase()]) return t.trim().slice(0, 40);
      var h = +e[4]; if (e[6] && /pm/i.test(e[6]) && h < 12) h += 12; if (e[6] && /am/i.test(e[6]) && h === 12) h = 0;
      m = [null, e[2], e[1], e[3], String(h), e[5]];
    }
    var mnd = MND[m[2].slice(0, 3).toLowerCase()] || m[2];
    var år = m[3] && +m[3] !== new Date().getFullYear() ? ' ' + m[3] : '';
    return (+m[1]) + '. ' + mnd + år + ' ' + ('0' + m[4]).slice(-2) + ':' + m[5];
  }
  function kortNavn(t) {
    var n = t.replace(/<[^>]*>/g, '').replace(/\[[^\]]*\]/g, '').replace(/["']/g, '').trim();
    if (!n || n.indexOf('@') >= 0) {
      var a = (t.match(/[\w.+-]+@[\w.-]+/) || [n])[0];
      n = a.split('@')[0].split(/[._]/).map(function (o) { return o.charAt(0).toUpperCase() + o.slice(1); }).join(' ');
    }
    var k = n.match(/^([^,]+),\s*(.+)$/); if (k) n = k[2] + ' ' + k[1];
    return n;
  }

  var hoder = [];
  // Emnet til e-posten (lagt inn av Brev), uten Sv:/VS: – brukes til å finne slutten på «Emne:» når
  // Outlook har slått sammen historikken til én lang linje uten linjeskift
  var meta = document.querySelector('meta[name="brev-emne"]');
  var PREFIKS = /^(?:\s*(?:SV|Sv|sv|RE|Re|re|AW|Aw|VS|Vs|vs|FW|Fw|Fwd|FWD|WG|Videresendt)\s*:\s*)*/;
  var kjerne = meta ? (meta.getAttribute('content') || '').replace(PREFIKS, '').trim().toLowerCase() : '';
  var FELT = '(?:Til|To|Kopi|Cc|Kopie|Bcc|Blindkopi|Hvor|Where|Viktighet|Importance|Emne|Subject|Betreff|Ämne)';
  var nesteFelt = new RegExp('\\s' + FELT + '[ \\t]*:');
  var start = /(?:^|\n|\s)((?:-{3,}[^\n]{0,40}?-{3,}|_{10,})?\s*(?:Fra|From|Von|Från)[ \t]*:[ \t]*)/g;
  var m;
  while ((m = start.exec(S))) {
    var s0 = m.index + m[0].length - m[1].length;
    var rest = S.slice(s0 + m[1].length, s0 + m[1].length + 12000);
    var fra = rest.match(/^([^\n]{1,200}?)\s+(?:Sendt|Sent|Gesendet|Skickat|Dato|Date)[ \t]*:[ \t]*/);
    if (!fra) continue;
    var pos = fra[0].length;
    // Datoen: til neste felt eller linjeskift
    var dRest = rest.slice(pos), dSlutt = dRest.search(new RegExp('\\n|\\s' + FELT + '[ \\t]*:'));
    if (dSlutt < 0 || dSlutt > 100) dSlutt = Math.min(dRest.length, (dRest.match(/^[^\n]{0,100}/) || [''])[0].length);
    var dato = dRest.slice(0, dSlutt);
    pos += dSlutt;
    // Feltene etter: Til, Kopi, Hvor … og til slutt Emne
    for (var runde = 0; runde < 8; runde++) {
      var f = rest.slice(pos).match(new RegExp('^\\s+(' + FELT + ')[ \\t]*:[ \\t]*'));
      if (!f) break;
      pos += f[0].length;
      var v = rest.slice(pos);
      if (/^(Emne|Subject|Betreff|Ämne)$/i.test(f[1])) {
        var linje = v.match(/^[^\n]*/)[0];
        var lengde = linje.length;
        if (lengde > 200) {
          // Én lang linje: emnet er Sv:/VS: + e-postens eget emne
          var p = v.match(PREFIKS)[0].length;
          lengde = kjerne && v.slice(p, p + kjerne.length).toLowerCase() === kjerne ? p + kjerne.length : -1;
        }
        if (lengde < 0) { pos -= f[0].length; break; }   // vet ikke hvor emnet slutter: la det stå
        pos += lengde;
        break;
      }
      var neste = v.search(new RegExp('\\n|\\s' + FELT + '[ \\t]*:'));
      if (v[neste] === '\n') {
        // Linjeskift: feltet slutter her, med mindre neste linje fortsetter med et felt
        pos += neste;
      } else if (neste >= 0) {
        pos += neste;
      } else {
        pos += (v.match(/^[^\n]*/) || [''])[0].length;
        break;
      }
    }
    var s1 = inn(s0), e1 = ut(s0 + m[1].length + pos);
    if (e1 > s1) hoder.push({ s: s1, e: e1, navn: kortNavn(fra[1]), tid: kortDato(dato) });
    start.lastIndex = s0 + m[1].length + pos;
  }
  var skrev = /(?:^|\n)[ \t]*([^\n]{4,160}?)\b(skrev|wrote)\b([^\n]{0,120}?):[ \t]*(?=\n|$)/g;
  while ((m = skrev.exec(S))) {
    var s2 = inn(m.index), e2 = ut(m.index + m[0].length);
    if (!/\d/.test(m[0]) || hoder.some(function (h) { return s2 < h.e && e2 > h.s; })) continue;
    var før = m[1].replace(/^(Den|On)\s+/i, '').replace(/,\s*$/, ''), etter = m[3];
    var navn, tid;
    if (/skrev/i.test(m[2])) { navn = etter.trim() ? etter : før; tid = etter.trim() ? før : ''; }
    else {   // «On Mon, 7 Dec 2026 at 12:36, Tor Sparhell <…> wrote:»
      var deler = før.split(/,\s*(?=[^,]*$)/); navn = deler.length > 1 ? deler[1] : før; tid = deler.length > 1 ? deler[0] : '';
    }
    hoder.push({ s: s2, e: e2, navn: kortNavn(navn), tid: tid ? kortDato(tid) : '' });
  }
  hoder.sort(function (a, b) { return a.s - b.s; });

  // 5. Signaturer i de siterte e-postene: hilsenen og navnet står, resten foldes sammen
  var endringer = [];
  hoder.forEach(function (h, i) {
    endringer.push({ s: h.s, e: h.e, type: 'hode', h: h });
    var fra = h.e, til = i + 1 < hoder.length ? hoder[i + 1].s : S.length;
    var tekst = S.slice(fra, til);
    var hilsen = /(?:^|\n)[ \t]*(?:--[ \t]*\n|(?:Med vennlig hilsen|Vennlig hilsen|Med hilsen|Beste hilsen|Venlig hilsen|Hilsen|Mvh\.?|MVH|Best regards|Kind regards|Regards)[ \t,.!]*\n\s*[^\n]{1,60}\n)/i.exec(tekst)
      // Uten linjeskift (Outlook har slått sammen teksten): hilsenen og opptil tre ord med stor forbokstav er navnet
      || /(?:^|[\s.!])(?:Med vennlig hilsen|Vennlig hilsen|Med hilsen|Beste hilsen|Hilsen|Mvh\.?|MVH|Best regards|Kind regards)[ \t,.!]+(?:[A-ZÆØÅ][\wæøåÆØÅ.-]*[ \t]+){0,2}[A-ZÆØÅ][\wæøåÆØÅ.-]*/.exec(tekst);
    if (!hilsen) return;
    var s = inn(fra + hilsen.index + hilsen[0].length), e = ut(til);
    var rest = S.slice(s, e);
    if (rest.replace(/\s/g, '').length < 25 || rest.length > 1500) return;
    endringer.push({ s: s, e: e, type: 'sig' });
  });
  endringer.sort(function (a, b) { return b.s - a.s; });

  endringer.forEach(function (x) {
    var a = punkt(x.s, false), b = punkt(x.e, true);
    if (!a || !b) return;
    var r = document.createRange();
    try { r.setStart(a.node, a.off); r.setEnd(b.node, b.off); } catch (err) { return; }
    if (r.collapsed) return;
    var innhold = r.extractContents();
    var det = document.createElement('details'), sum = document.createElement('summary'), alt = document.createElement('span');
    if (x.type === 'hode') {
      det.className = 'brev-hode';
      var nv = document.createElement('span'); nv.className = 'brev-hode-navn'; nv.textContent = x.h.navn;
      sum.appendChild(nv);
      if (x.h.tid) sum.appendChild(document.createTextNode(' · ' + x.h.tid));
      alt.className = 'brev-hode-alt';
    } else {
      det.className = 'brev-sig';
      sum.textContent = 'Signatur …';
      alt.className = 'brev-sig-alt';
    }
    alt.appendChild(innhold);
    det.appendChild(sum); det.appendChild(alt);
    r.insertNode(det);
    endret();
  });

  // 6. Tomme Outlook-avsnitt etter hverandre blir ett
  Array.prototype.slice.call(body.querySelectorAll('p')).forEach(function (p) {
    var tom = function (el) { return el && el.nodeName === 'P' && !(el.textContent || '').replace(/[\s ]/g, '') && !el.querySelector('img'); };
    if (tom(p) && tom(p.previousElementSibling)) p.parentNode.removeChild(p);
  });

  // 7. E-postadresser i teksten blir lenker, så de åpnes i Brev og ikke i Mail
  tekstnoder(body).forEach(function (n) {
    var p = n.parentNode; while (p && p !== body) { if (p.nodeName === 'A') return; p = p.parentNode; }
    var re = /[\w.+-]+@[\w-]+(?:\.[\w-]+)+/g;
    if (!re.test(n.data)) return;
    re.lastIndex = 0;
    var frag = document.createDocumentFragment(), pos = 0, t;
    while ((t = re.exec(n.data))) {
      frag.appendChild(document.createTextNode(n.data.slice(pos, t.index)));
      var a = document.createElement('a'); a.href = 'mailto:' + t[0]; a.textContent = t[0];
      frag.appendChild(a); pos = t.index + t[0].length;
    }
    frag.appendChild(document.createTextNode(n.data.slice(pos)));
    n.parentNode.replaceChild(frag, n);
  });

  // 8. «Gå til EHF-oversikten» nederst i EHF-varsler fra Fiken: knappen står øverst i Brev i stedet
  //    (EHFOversiktKnapp, Tor 11.12.2026). Hele den lilla knappen (tabellen rundt lenka) fjernes.
  Array.prototype.slice.call(body.querySelectorAll('a[href*="fiken.no/foretak/"][href*="/ehf"]')).forEach(function (a) {
    if (!/EHF-oversikten/i.test(a.textContent || '')) return;
    var boks = a.closest('table.button') || a;
    boks.parentNode.removeChild(boks);
    endret();
  });

  // 9. Møteinvitasjoner (Tor 16.12.2026): kortet øverst viser alt alt, så Googles gjentatte dato, sted,
  //    gjesteliste, svarknapper og bunntekst tas bort. Aldri noe som inneholder starten på møteteksten
  //    eller en lenke til selve møtet (Meet, Teams, Zoom). «Vis original» viser alt.
  var inv = document.querySelector('meta[name="brev-invitasjon"]');
  if (inv) {
    var vern = (inv.getAttribute('content') || '').replace(/\s+/g, ' ').trim().toLowerCase();
    // Bare Googles egne invitasjoner (lenker til Google Kalender), og bare hele etiketter eller kjente setninger
    var google = !!body.querySelector('a[href*="calendar.google.com"]');
    var STOY = /^(invitasjon fra google kalender|invitation from google calendar|du mottar denne e-posten|you are receiving this|videresending av denne invitasjonen|forwarding this invitation|svar for |reply for |vis all informasjon om aktiviteten|view all event details|vis alle gjesteopplysninger|view all guest info)/i;
    var ETIKETT = /^(gjester|guests|deltakere|når|when|arrangør|organi[sz]er|ja|nei|kanskje|yes|no|maybe|flere alternativer|more options|finn ut mer|learn more)$/i;
    function rent(t) { return (t || '').replace(/\s+/g, ' ').trim(); }
    function trygg(el) {
      var t = rent(el.textContent).toLowerCase();
      if (vern && t.indexOf(vern) >= 0) return false;
      // Drive-/Docs-vedlegg i invitasjonen skal stå (feiljakt 16.12.2026)
      return !el.querySelector('a[href*="meet.google.com"],a[href*="teams.microsoft.com"],a[href*="zoom.us"],a[href*="drive.google.com"],a[href*="docs.google.com"]');
    }
    var fjern = [];
    var gaa = document.createTreeWalker(body, NodeFilter.SHOW_TEXT), tn;
    while ((tn = gaa.nextNode())) {
      var tt = rent(tn.data);
      if (!google || !(STOY.test(tt) || ETIKETT.test(tt))) continue;
      // Klatre til den største blokka som fortsatt er kort og trygg (en rad, en celle, bunnteksten).
      // Grensen var 1200 tegn og tok med seg kort personlig tekst og Drive-vedlegg (feiljakt 16.12.2026):
      // nå høyst 350 tegn, og aldri forbi den første blokka med en lenke til Google Kalender.
      var el = tn.parentNode, best = null;
      while (el && el !== body) {
        if (BLOKK.test(el.nodeName) || el.nodeName === 'TD') {
          if (rent(el.textContent).length > 350 || !trygg(el)) break;
          best = el;
          if (el.querySelector('a[href*="calendar.google.com"]')) break;
        }
        el = el.parentNode;
      }
      if (best && fjern.indexOf(best) < 0) fjern.push(best);
    }
    fjern.forEach(function (el) { if (el.isConnected) { el.parentNode.removeChild(el); endret(); } });
  }
})();
"""#

    /// Legger e-postens emne inn i HTML-en, så `ryddJS` finner slutten på «Emne:» i historikk som Outlook
    /// har slått sammen til én lang linje (Tor 7.12.2026)
    static func medEmne(_ html: String, _ emne: String, erInvitasjon: Bool = false, notater: String? = nil) -> String {
        func attr(_ t: String) -> String {
            t.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "<", with: "&lt;")
        }
        var meta = "<meta name=\"brev-emne\" content=\"\(attr(emne))\">"
        // Invitasjon (Tor 16.12.2026): ryddJS punkt 9 tar bort Googles gjentatte detaljer og bunntekst,
        // men aldri noe som inneholder starten på møteteksten
        if erInvitasjon {
            let start = (notater ?? "").components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }.prefix(6).joined(separator: " ")
            meta += "<meta name=\"brev-invitasjon\" content=\"\(attr(start))\">"
        }
        return meta + html
    }

    /// Lange mottakerlister i siterte og videresendte e-poster («Til: 34 adresser») foldes sammen til
    /// «Til: Marcus, Elin og 32 til» – trykk for å se hele lista (Tor 7.12.2026: «trenger ikke å lese
    /// denne sinnsyke listen»). Kjøres i appens egen JS-verden (e-postens skript er av) og bruker
    /// `<details>`, så åpning/lukking virker uten skript. Gjelder Outlook (PC, nett, mobil), Apple Mail
    /// og Gmail-videresending der etiketten står i fet skrift.
    static let mottakereJS = """
    (function () {
      var d = document.documentElement; if (!document.body || d.getAttribute('data-brev-mottakere')) return;
      d.setAttribute('data-brev-mottakere', '1');
      var stil = document.createElement('style');
      stil.textContent = 'details.brev-mottakere{display:block;margin:0}'
        + 'details.brev-mottakere>summary{list-style:none;cursor:pointer}'
        + 'details.brev-mottakere>summary::-webkit-details-marker{display:none}'
        + 'details.brev-mottakere>summary .brev-flere{color:#0a63d6}'
        + 'details.brev-mottakere[open]>summary .brev-flere{display:none}';
      document.head.appendChild(stil);
      var etikett = /^(til|to|kopi|kopi til|cc|bcc|blindkopi|mottakere|an|kopie)\\s*:?$/i;
      function navn(e) {
        e = e.replace(/\\s+/g, ' ').trim(); if (!e) return '';
        var m = e.match(/^(.*?)<([^>]*)>/), n = (m ? m[1] : e).replace(/["']/g, '').trim();
        var adr = m ? m[2] : e;
        if (!n || n.indexOf('@') >= 0) n = (adr.split('@')[0] || adr).split(/[._]/)
          .map(function (o) { return o.charAt(0).toUpperCase() + o.slice(1); }).join(' ');
        var k = n.match(/^([^,]+),\\s*(.+)$/); if (k) n = k[2] + ' ' + k[1];
        return n;
      }
      var etiketter = Array.prototype.slice.call(document.querySelectorAll('b,strong'));
      for (var i = 0; i < etiketter.length; i++) {
        var b = etiketter[i]; if (!b.isConnected) continue;
        var tekst = (b.textContent || '').trim(); if (!etikett.test(tekst)) continue;
        var blokk = b.closest('p,div,td,li,blockquote') || b.parentNode;
        // Slutten: første <br> eller neste fete etikett etter etiketten, ellers slutten av blokka
        var slutt = null, gå = document.createTreeWalker(blokk, NodeFilter.SHOW_ELEMENT), n;
        gå.currentNode = b;
        while ((n = gå.nextNode())) {
          if (b.contains(n)) continue;
          if (n.nodeName === 'BR' || ((n.nodeName === 'B' || n.nodeName === 'STRONG') && /:\\s*$/.test(n.textContent || ''))) { slutt = n; break; }
        }
        var r = document.createRange();
        r.setStartAfter(b);
        if (slutt) r.setEndBefore(slutt); else r.setEnd(blokk, blokk.childNodes.length);
        var liste = r.toString().replace(/^\\s*:\\s*/, '');
        var deler = (liste.indexOf(';') >= 0 ? liste.split(';') : liste.split(/,(?![^<]*>)/)).map(function (x) { return x.trim(); }).filter(Boolean);
        if (deler.length < 5) continue;
        var navnene = deler.slice(0, 2).map(navn);
        var innhold = r.extractContents();
        var det = document.createElement('details'); det.className = 'brev-mottakere';
        var sum = document.createElement('summary');
        var fet = b.cloneNode(true); sum.appendChild(fet);
        sum.appendChild(document.createTextNode(' ' + navnene.join(', ') + ' '));
        var flere = document.createElement('span'); flere.className = 'brev-flere';
        flere.textContent = 'og ' + (deler.length - 2) + ' til';
        sum.appendChild(flere);
        var hele = document.createElement('span'); hele.appendChild(innhold);
        det.appendChild(sum); det.appendChild(hele);
        b.parentNode.replaceChild(det, b);
        d.setAttribute('data-brev-endret', '1');
        if (slutt && slutt.nodeName === 'BR') slutt.parentNode.removeChild(slutt);
      }
    })();
    """

    /// Svarer "1" når `ryddJS`/`mottakereJS` har endret noe synlig i e-posten
    static let endretJS = "document.documentElement.getAttribute('data-brev-endret') || ''"

    /// Måler hvor høy e-posten faktisk er. `document.documentElement.scrollHeight` kan ikke brukes:
    /// den blir aldri lavere enn vinduet, så når historikken skjules (eller bildene blir mindre)
    /// sto det igjen et stort tomt felt under teksten (Tor 4.12.2026). Måler bunnen av `body` i stedet,
    /// også når brede nyhetsbrev er skalert ned med `zoom`.
    static let målJS = """
    (function () {
      var b = document.body; if (!b) return 0;
      var z = parseFloat(b.style.zoom) || 1;
      var r = b.getBoundingClientRect();
      var bunn = r.bottom + (window.scrollY || 0);
      if (z < 1 && r.width > window.innerWidth * 1.05) bunn = bunn * z;
      var marg = parseFloat(getComputedStyle(b).marginBottom) || 0;
      return Math.ceil(bunn + marg * z);
    })()
    """
}
