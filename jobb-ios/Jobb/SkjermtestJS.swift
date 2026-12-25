#if DEBUG
/// Oppdiktede svar til skriptene (se Skjermtest.swift). Tognumre 99xx, steder «Testdalen» og «Prøvestad», alt er funnet på.
enum SkjermtestJS {
    static let kode = #"""
    (function () {
      const N = window.__testNavn, er = (...a) => a.includes(N), pre = (p) => N.indexOf(p) === 0;
      try { if (!window.__testRyddet) { localStorage.clear(); sessionStorage.clear(); window.__testRyddet = true; } } catch (e) {}
      const M = 60000, t0 = Date.now(), iso = (m) => new Date(t0 + m * M).toISOString();
      const dag = (m) => new Date(t0 + m * M).toLocaleDateString('sv-SE', { timeZone: 'Europe/Oslo' });
      const LANG = er('dag-pagar-lang', 'dag-lang', 'dag-lang-bunn', 'dag-delt', 'tog-lang');
      const A = { k: 'ALB', n: 'Alnabru godsterminal' }, T = { k: 'TES', n: LANG ? 'Testdalen-Østbyhaugen driftsbanegård stasjon' : 'Testdalen stasjon' }, P = { k: 'PRV', n: 'Prøvestad stasjon' };
      const oppg = (type, d, d2, a, b, fra, til, ekstra) => Object.assign({ type, display: d, display2: d2, startTime: iso(a), endTime: iso(b), startStation: fra.k, startStationName: fra.n, endStation: til.k, endStationName: til.n, externalType: '' }, ekstra || {});
      const folk = (tog, fra, til, fn, ln, rolle, nr) => ({ employeeNumber: nr, trainId: tog, firstName: fn, lastName: ln, startStation: fra, endStation: til, roleOnBoard: rolle, dutyId: '91' + nr });
      const duty = (id, ts, fra) => ({ dutyId: id, startTime: ts[0].startTime, endTime: ts[ts.length - 1].endTime, startStationName: fra.n, taskAggregates: ts });
      const plan = (d, duties, x) => Object.assign({ date: d + 'T00:00:00.000Z', employeeId: '1', requiresAcknowledgement: false, note: '', dutyAggregates: duties }, x || {});
      const vakt = (o, id) => duty(id, [
        oppg('ATTENDANCE.TASK', 'Oppmøte', '', o, o + 10, A, A),
        oppg('P1.PREPARATION.TASK', 'Uttak', '[199-801 + 199-802]', o + 10, o + 40, A, A),
        oppg('DRIVING.TRAIN', '9901', '', o + 52, o + 194, A, T, { staffOnboardAggregate: [folk('9901', 'PRV', 'ALB', 'Kari', 'Testesen', 'DRIVER', '11'), folk('9901', 'ALB', 'TES', 'Bjørn Kristoffer Alexander', 'Prøvesen-Langenavnsrud', 'TRAINEE', '12'), folk('9901', 'TES', 'PRV', 'Ola', 'Eksempel', 'DRIVER', '13')] }),
        oppg('BREAK', LANG ? 'Pause og klargjøring av materiell for returkjøring med uvanlig lang oppgavetekst' : 'Pause', '', o + 194, o + 224, T, T),
        oppg('DRIVING.TRAIN', '9902', '', o + 241, o + 393, T, A),
        oppg('ATTENDANCE.TASK', 'PASS-I-BIL', '[ALB-LOD]', o + 393, o + 408, A, A),
        oppg('D2.DISPOSAL.TASK', 'Innsett', '[199-801]', o + 408, o + 440, A, A)], A);
      let start = -100;                               // midt i 9901
      if (er('dag-for', 'dag-boble', 'lpmeny', 'dag-lok-mangler', 'dag-lang')) start = -30;       // skifting og skjema før avgang
      if (er('dag-park', 'dag-park-bunn')) start = -330;            // siste tog hjem
      const D0 = dag(0);
      const P0 = er('dag-hjemtur') ? { prev: plan(dag(-1440), [duty('8999', [oppg('DRIVING.TRAIN', '9900', '', -900, -760, A, P)], A)]),
            curr: plan(D0, [duty('9001', [oppg('DRIVING.TRAIN', '9901', '', 30, 170, P, A)], P)]),
            next: plan(dag(1440), [duty('9003', [oppg('DRIVING.TRAIN', '9904', '', 1100, 1300, A, T)], A)]) }
        : er('dag-tom', 'dag-tom-sirk') ? { prev: null, curr: plan(D0, []), next: null }
        : er('dag-delt', 'dag-delt-bunn') ? { prev: null,
            curr: plan(D0, [duty('9001', [oppg('ATTENDANCE.TASK', 'Oppmøte', '', -30, -10, A, A), oppg('DRIVING.TRAIN', '9901', '', 20, 260, A, T), oppg('REST', 'Hvile på hotell', '', 260, 275, T, T)], A)]),
            next: plan(dag(1440), [duty('9002', [oppg('DRIVING.TRAIN', '9904', '', 900, 1100, T, A), oppg('D2.DISPOSAL.TASK', 'Innsett', '[199-801]', 1100, 1130, A, A)], T)], { requiresAcknowledgement: true }) }
        : { prev: !er('dag-dagen-etter') ? null : plan(dag(-1440), [duty('8999', [oppg('DRIVING.TRAIN', '9900', '', -1500, -1400, P, A)], P)]),
            curr: plan(D0, [vakt(start, '9001')], er('dag-pagar-topp', 'dag-lang') ? { requiresAcknowledgement: true, note: 'Husk ny rutine for klargjøring på gruppe 5.\nTa kontakt med vaktleder ved oppmøte (oppdiktet merknad).' } : {}),
            next: plan(dag(1440), [vakt(1440 + 60, '9003')]) };
      const ST = [['ALB', 'Alnabru godsterminal', 0, 0, false, '5'], ['GRO', 'Grorud', 9, 9, true, '1'], ['LST', 'Lillestrøm', 21, 21, true, '8'], ['PRV', 'Prøvestad', 40, 52, false, '2'], ['LNG', 'Langenavnsrud-Østbyhaugen holdeplass', 66, 66, true, '1'],
        ['HAU', 'Haugen', 78, 78, true, '2'], ['KRY', 'Krysningsspor nord', 88, 96, false, '3'], ['MOE', 'Moen', 108, 108, true, '1'], ['BRU', 'Brua', 121, 121, true, '2'], ['TES', 'Testdalen stasjon', 142, 142, false, '1']];
      function tog(id) {
        const o = start + (id === '9902' ? 241 : 52), sen = id === '9902' ? 0 : er('tog-irute') ? 0 : 7;
        const rev = id === '9902', L = rev ? ST.map((s) => [s[0], s[1], 152 - s[3], 152 - s[2], s[4], s[5]]).reverse() : ST;
        const ferdig = er('tog-framme');
        const stops = L.map((s, i) => {
          const a = o + s[2] - (ferdig ? 300 : 0), d = o + s[3] - (ferdig ? 300 : 0), forbiA = a + sen <= 0, forbiD = d + sen <= 0;
          return { stopId: s[0], stopName: s[1], justPassingThrough: s[4], plannedTrack: s[5], scheduledTrack: s[5], actualTrack: forbiD && i === 2 ? '9' : (forbiA ? s[5] : ''),
            scheduledArrivalTime: i ? iso(a) : null, scheduledDepartureTime: i < L.length - 1 ? iso(d) : null,
            actualArrivalTime: i && forbiA ? iso(a + sen) : null, actualDepartureTime: i < L.length - 1 && forbiD ? iso(d + sen) : null,
            estimatedArrivalTime: i ? iso(a + sen) : null, estimatedDepartureTime: iso(d + sen), arrivalDelay: sen, departureDelay: sen, cancelled: er('tog-lang') && i === 5 ? 'Y' : 'N' };
        });
        return { trainId: id, trainCompany: 'TEST', cancelled: 'N', delayInMinutes: sen, stops, staffOnboardAggregate: [] };
      }
      const mt = (id, delay, dir, track, position) => ({ trainId: id, delay, direction: dir, track, position, nominalDate: D0 });
      const trafikk = { stopsWithMeetingTrains: ST.map((s, i) => ({ stopName: s[1], justPassingThrough: s[4], meetingTrains: [
        ...(i % 3 === 0 ? [mt('99' + (20 + i), i, 'OPPOSITE', s[5], 'AT_STOP')] : []), ...(i === 4 ? [mt('9901', 7, 'SAME', '1', 'AT_STOP')] : []),
        ...(i % 4 === 1 ? [mt('99' + (40 + i), -2, 'OPPOSITE', '', 'AFTER_RELATIVE_TO_SELECTED_ROUTE'), mt('99' + (50 + i), 0, 'SAME', '', 'AFTER_RELATIVE_TO_SELECTED_ROUTE'), mt('99' + (60 + i), 124, 'OPPOSITE', '', 'AFTER_RELATIVE_TO_SELECTED_ROUTE')] : [])] })) };
      const sirk = Array.from({ length: 14 }, (_, i) => ({ circularId: 'T-' + (100 + i) + '/2026', isRecipient: i < 4, isFavorite: i === 1, circularAck: { isAcknowledged: !(i < 3 && er('dag-tom-sirk', 'dag-pagar-topp', 'sirk')) }, validFrom: iso(-3000), validTo: iso(90000), publication: { publishedFrom: iso(-3000 - i * 60) },
        title: i % 3 === 0 ? 'TESTBANEN\nPRØVESTAD - TESTDALEN\nARBEID I SPOR 2, KL 22:00-05:30\nTOG 9901 OG 9902 KJØRER ETTER EGEN RUTE' : i % 3 === 1 ? 'NY RUTINE FOR KLARGJØRING AV MATERIELL VED LAVE TEMPERATURER OG UVANLIG LANG TITTEL SOM MÅ BRYTES' : 'OSLO S\nSPORSTENGNING' }));
      const kj = (id, navn, tog, delay, speed, alder, at, neste, sist) => ({ locationId: id, locationName: navn, subLocationName: tog, vehicleStatus: { delayInMin: delay, speed, timestamp: t0 - alder * M, lat: 60, lng: 11, atStation: at, nextStation: neste, lastStation: sist } });
      const biler = [kj(1, '199-801', '9901', 7, 62, 1, '', 'Haugen', 'Langenavnsrud-Østbyhaugen'), kj(2, '199-802', '9901', 7, 62, 2, '', 'Haugen', 'Prøvestad'), kj(3, '199-803', '', null, 0, 40, 'Alnabru', '', ''), kj(4, '198-2101', '9920', -3, 0, 4, 'Testdalen', '', ''), kj(5, '198-2102', '', null, 0, 60 * 50, 'Prøvestad', '', '')];
      const fd = (x) => { const d = new Date(t0 + x * 864e5); return String(d.getDate()).padStart(2, '0') + '.' + String(d.getMonth() + 1).padStart(2, '0') + '.' + d.getFullYear(); };
      const R = '/sites/Testomrade/Delte dokumenter/';
      const mappe = (n, c) => ({ Name: n, ItemCount: c, ServerRelativeUrl: R + n, TimeLastModified: iso(-9000) });
      const fil = (n, m) => ({ Name: n, ServerRelativeUrl: R + 'x/' + n, TimeCreated: iso(m), TimeLastModified: iso(m), Length: 1000 });
      const d10 = dag(0);
      function sp(u) {
        u = decodeURIComponent(u);
        if (/BaseTemplate eq 101/.test(u)) return [{ Title: 'Linjebøker og et bibliotek med langt navn', ItemCount: 1204, RootFolder: { ServerRelativeUrl: R } }];
        if (/\/Files/.test(u)) {
          if (/Rutiner/.test(u)) return [fil('Sjekkliste klargjøring av materiell ved lave temperaturer og snøfall revisjon 12 endelig versjon.pdf', -9000), fil('Rutine_2026-11-03_v2_signert.docx', -4000)];
          if (er('sp-vo-tom') || !u.includes(fd(0))) return [];
          return [fil(`9901 ${d10} fra Alnabru (Laget 25.12 05.12).pdf`, -90), fil(`9901 ${d10} fra Alnabru (Laget 25.12 03.40).pdf`, -200), fil(`9902 ${d10} fra Testdalen-Østbyhaugen driftsbanegård (Laget 25.12 05.50).pdf`, -50), fil('9902_vognopptak_ny_versjon_uten_vanlig_navn_20261225.pdf', -20), fil(`9940 ${d10} fra Prøvestad (Laget 25.12 05.50).pdf`, -50)];
        }
        if (/Rutiner/.test(u)) return [mappe('Vinterdrift og andre rutiner med et langt mappenavn', 14), mappe(fd(0), 3), mappe(fd(-1), 6)];
        return [mappe('Rutiner', 48), mappe('Vognopptak test', 212), mappe('Vendingslister', 31), mappe('Operative meldinger og beredskapsplaner for vinteren 2026–2027', 7)];
      }
      const svar = (o, status) => Promise.resolve(new Response(JSON.stringify(o), { status: status || 200, headers: { 'content-type': 'application/json' } }));
      window.fetch = function (u) {
        u = String(u && u.url || u);
        if (er('dag-utennett', 'tog-feil')) { if (!/day-plan/.test(u) || window.__testAnnen) return Promise.reject(new TypeError('Load failed')); }
        if (/day-plan/.test(u)) { window.__testAnnen = true; return svar(P0); }
        if (/api\/departure/.test(u)) { const id = /trainId=([^&]+)/.exec(u)[1]; return /^99/.test(id) ? svar(tog(id)) : svar({}, 404); }
        if (/stretch-overview/.test(u)) return svar(trafikk);
        if (/api\/events/.test(u)) return svar({ operationalInformationEvents: [{ affectedTrains: [{ trainId: '9901', nominalDate: D0 }], texts: { nB: { driver: 'Nedsatt hastighet 40 km/t mellom Haugen og Moen (oppdiktet).' } } }] });
        if (/api\/circulars/.test(u)) return svar(er('sirk-tom') ? [] : sirk);
        if (/vehicle_positions/.test(u)) return svar(biler);
        if (/_api\/web/.test(u)) return er('sp-feil') ? svar({}, 403) : svar({ value: sp(u) });
        return Promise.reject(new TypeError('Load failed'));
      };
      window.XMLHttpRequest = function () { throw new Error('nei'); };
      if (er('dag-utennett')) { try { localStorage.setItem('jobb-dagsverk-cache', JSON.stringify({ plan: P0, at: t0 - 30 * 3600e3 })); window.__testAnnen = true; } catch (e) {} }
      if (er('dag-park', 'dag-park-bunn')) try { localStorage.setItem('jobb-teamleder', '00000005'); } catch (e) {}
      if (er('dag-skjemafeil')) try { localStorage.setItem('jobb-skjema', JSON.stringify({ ['9901|' + D0]: { status: 'feil', svar: 'ja', msg: 'Er du logget inn i Microsoft? Fant ikke feltet «Tognummer» i skjemaet' } })); } catch (e) {}
      const rot = () => { for (const e of document.documentElement.children) if (e.shadowRoot) return e.shadowRoot; return null; };
      const trykk = (s) => { const r = rot(), b = r && r.querySelector(s); if (b) b.click(); };
      setTimeout(() => {
        if (er('tog-trafikk')) trykk('[data-act=togfane][data-v=trafikk]');
        if (er('tog-atc-midt')) trykk('[data-act=atc]');
        if (er('tog-meny')) trykk('[data-act=togmeny]');
        if (er('tog-liste') && window.__jobbTogListe) window.__jobbTogListe(true);
        if (er('tog-ukjent') && window.__jobbShowTrain) window.__jobbShowTrain('1', D0);
        if (er('sp-vo-alle')) trykk('[data-act=vo]');
        if (er('lok-hjelp')) { const r = rot(), d = r && r.querySelector('details'); if (d) { d.open = true; } }
      }, 1700);
      const rull = () => { const r = rot(), m = r && r.querySelector('.main'); if (!m) return; const h = m.scrollHeight - m.clientHeight;
        if (/-bunn$/.test(N) || er('lok-hjelp')) m.scrollTop = h; else if (/-midt$/.test(N)) m.scrollTop = h / 2; else if (!er('dag-pagar', 'tog', 'tog-trafikk')) m.scrollTop = 0; };
      for (const ms of [2300, 3000, 3700, 4400]) setTimeout(rull, ms);
    })();
    """#

    static func lok(tom: Bool, feil: Bool) -> String {
        if feil { return "<body><main><p>x</p></main></body>" }
        func kort(_ x: Int, _ y: Int, _ no: String, _ info: String, _ farge: String, _ rot: Int = 0, _ tf: String = "#fff") -> String {
            "<div style='position:absolute;left:\(x)px;top:\(y)px;width:62px;height:40px;background:\(farge);transform:rotate(\(rot)deg);font-size:11px;color:#fff'><div>\(no)</div><div style='color:\(tf)'>\(info)</div></div>"
        }
        let spor = ["R52", "R53", "R54", "R55"].enumerated().map { "<section style='position:absolute;left:0;top:\(60 + $0.offset * 60)px;width:290px;height:50px;border:1px solid #999'><span>\($0.element)</span></section>" }.joined()
        let k = tom ? "" : kort(40, 64, "199-801", "9901-06:52", "#1f5fbf", 0, "#ffd000") + kort(110, 64, "199-802", "9901-06:52", "#1f5fbf") + kort(40, 124, "198-2101", "9920-05:10", "#0a7a52", 0, "#ff2020") + kort(110, 124, "198-2102", "9942-13:15", "#7a3fb0", 6) + kort(180, 124, "198-2103", "Verksted Prøvestad", "#555") + kort(40, 244, "199-803", "LØRDAG", "#a0522d") + kort(310, 130, "199-805", "9960-21:40", "#8a1c4a")
        return "<body style='margin:0'><main style='position:relative;height:600px'><button class='border-b'>Alnabru</button><button>Lodalen</button><button>Oppdatert 06:02</button>\(spor)<div class='absolute inset-0'>\(k)</div></main></body>"
    }

    /// Etterlikning av ruta i FIDO ut fra klassenavnene drakten bruker – ikke FIDOs egen side
    static let fido: String = {
        func rad(_ k: String, _ s: String, _ spor: String, _ ank: String, _ avg: String, _ km: String, _ opph: String = "", _ kr: String = "") -> String {
            "<tr><td class='stasjonType'>\(k)</td><td class='stasjon'>\(s)</td><td class='kvitterStatus'></td><td class='spor'>\(spor)</td><td class='ankomst'>\(ank)</td><td class='avgang'>\(avg)</td><td class='km'>\(km)</td><td>\(opph)</td><td>\(kr)</td><td></td></tr>"
        }
        return "<body><div id='wrapper'><div id='container'><div class='ruteInfo'><div class='block'><div><div class='tognavn'>9901 Alnabru – Testdalen</div></div><div class='togInfo'><div><span>Lengde</span><span>564 m</span></div><div><span>Sth</span><span>90 km/t</span></div></div></div></div><div class='tableContainer'><table class='routeTable'><tbody><tr class='togendring'><td><strong>Togslag: Gt</strong></td></tr>"
            + rad("K+", "Alnabru", "5", "", "06:52", "7,1") + rad("", "Lillestrøm", "8", "", "07:13", "21,0") + rad("K+", "Prøvestad", "2", "07:32", "07:44", "48,3", "12 min", "9920") + rad("", "Langenavnsrud-Østbyhaugen", "1", "", "07:58", "66,2") + rad("", "Testdalen", "1", "09:14", "", "142,0")
            + "</tbody></table></div><div class='bekjentgjoring'><div><img alt=''><h3>Nedsatt hastighet</h3></div><div class='block'><div class='label'>Tilleggsinformasjon</div><div>40 km/t mellom Haugen og Moen på grunn av arbeid (oppdiktet).</div></div><div class='block'><div class='label'>Strekning</div><div>Haugen–Moen</div></div><div class='block kvittering'><label><input type='checkbox'>Lest og forstått</label></div></div></div></div></body>"
    }()
}
#endif
