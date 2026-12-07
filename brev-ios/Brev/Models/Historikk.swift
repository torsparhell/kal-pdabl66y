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
        if (slutt && slutt.nodeName === 'BR') slutt.parentNode.removeChild(slutt);
      }
    })();
    """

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
