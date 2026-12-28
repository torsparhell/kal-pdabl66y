import type { Beskrivelse } from './skjema/skjema';

// Ferdige fliser uten KI. Prøves mot skjemaet i prove/prove.ts.

const m = (navn: string, symbol: string, farge: string, d: Partial<Beskrivelse> & Pick<Beskrivelse, 'liten' | 'stor'>): Beskrivelse => ({ v: 1, navn, symbol, farge, tellere: [], regler: [], vis: [], ...d });

export const MALER: Beskrivelse[] = [
  m('Fontenen til Monster', 'dråpe', 'turkis', {
    tellere: [{ id: 'vask', navn: 'Fontenen vasket' }],
    liten: [{ kloss: 'tall', verdi: { slag: 'teller', teller: 'vask', hva: 'dagerSiden' } }, { kloss: 'knapp', tekst: 'Vasket nå', symbol: 'hake', handling: { gjor: 'tell', teller: 'vask', antall: 1 } }],
    stor: [{ kloss: 'tall', verdi: { slag: 'teller', teller: 'vask', hva: 'dagerSiden' } }, { kloss: 'knapp', tekst: 'Vasket nå', symbol: 'hake', handling: { gjor: 'tell', teller: 'vask', antall: 1 } }, { kloss: 'graf', teller: 'vask', per: 'maaned', antall: 6 }, { kloss: 'historikk', teller: 'vask' }],
    regler: [{ naar: [{ verdi: { slag: 'teller', teller: 'vask', hva: 'dagerSiden' }, er: 'minst', tall: 7 }], farge: 'gul', tekst: 'Klar for en vask' }],
  }),
  m('Vann i dag', 'dråpe', 'blå', {
    tellere: [{ id: 'glass', navn: 'Glass vann' }],
    liten: [{ kloss: 'ring', verdi: { slag: 'teller', teller: 'glass', hva: 'antall', periode: 'idag' }, mal: 8, enhet: 'glass' }, { kloss: 'knapp', tekst: 'Et glass', symbol: 'dråpe', handling: { gjor: 'tell', teller: 'glass', antall: 1 } }],
    stor: [{ kloss: 'ring', verdi: { slag: 'teller', teller: 'glass', hva: 'antall', periode: 'idag' }, mal: 8, enhet: 'glass' }, { kloss: 'knapp', tekst: 'Et glass', symbol: 'dråpe', handling: { gjor: 'tell', teller: 'glass', antall: 1 } }, { kloss: 'graf', teller: 'glass', per: 'dag', antall: 14 }, { kloss: 'historikk', teller: 'glass' }],
    regler: [{ naar: [{ verdi: { slag: 'teller', teller: 'glass', hva: 'antall', periode: 'idag' }, er: 'minst', tall: 8 }], farge: 'grønn', tekst: 'Målet er nådd' }],
  }),
  m('Kaffe denne uka', 'kopp', 'rust', {
    tellere: [{ id: 'kaffe', navn: 'Kopper kaffe' }],
    liten: [{ kloss: 'tall', verdi: { slag: 'teller', teller: 'kaffe', hva: 'antall', periode: 'uke' }, enhet: 'kopper' }, { kloss: 'knapp', tekst: 'En kopp', symbol: 'kopp', handling: { gjor: 'tell', teller: 'kaffe', antall: 1 } }, { kloss: 'graf', teller: 'kaffe', per: 'dag', antall: 7 }],
    stor: [{ kloss: 'tall', verdi: { slag: 'teller', teller: 'kaffe', hva: 'antall', periode: 'uke' }, enhet: 'kopper' }, { kloss: 'knapp', tekst: 'En kopp', symbol: 'kopp', handling: { gjor: 'tell', teller: 'kaffe', antall: 1 } }, { kloss: 'graf', teller: 'kaffe', per: 'dag', antall: 14 }, { kloss: 'graf', teller: 'kaffe', per: 'uke', antall: 8 }],
  }),
  m('Før vi går', 'nøkkel', 'lilla', {
    liten: [{ kloss: 'avkryssing', nullstill: 'dag', punkter: [{ id: 'lys', tekst: 'Lysene er av' }, { id: 'mat', tekst: 'Monster har mat' }, { id: 'vindu', tekst: 'Vinduene er lukket' }] }],
    stor: [{ kloss: 'avkryssing', nullstill: 'dag', punkter: [{ id: 'lys', tekst: 'Lysene er av' }, { id: 'mat', tekst: 'Monster har mat' }, { id: 'vindu', tekst: 'Vinduene er lukket' }] }, { kloss: 'tekst', tekst: 'Neste avtale', str: 'liten' }, { kloss: 'liste', kilde: 'kalender', hvor: [{ felt: 'start', er: 'idag' }], under: 'start' }],
  }),
  m('Husarbeid igjen', 'vask', 'grønn', {
    liten: [{ kloss: 'tall', verdi: { slag: 'kilde', kilde: 'gjoremal', hva: 'antall', hvor: [{ felt: 'husarbeid', er: 'lik', verdi: true }, { felt: 'gjort', er: 'lik', verdi: false }] }, enhet: 'igjen' }, { kloss: 'liste', kilde: 'gjoremal', under: 'rom', hvor: [{ felt: 'husarbeid', er: 'lik', verdi: true }, { felt: 'gjort', er: 'lik', verdi: false }] }],
    stor: [{ kloss: 'tall', verdi: { slag: 'kilde', kilde: 'gjoremal', hva: 'antall', hvor: [{ felt: 'husarbeid', er: 'lik', verdi: true }, { felt: 'gjort', er: 'lik', verdi: false }] }, enhet: 'igjen' }, { kloss: 'tekst', tekst: 'Poeng i dag:', verdi: { slag: 'kilde', kilde: 'gjoremal', hva: 'sum', felt: 'poeng', hvor: [{ felt: 'gjortTid', er: 'idag' }] } }, { kloss: 'liste', kilde: 'gjoremal', under: 'rom', hvor: [{ felt: 'husarbeid', er: 'lik', verdi: true }, { felt: 'gjort', er: 'lik', verdi: false }] }],
  }),
  m('Ute nå', 'termometer', 'blå', {
    liten: [{ kloss: 'tall', verdi: { slag: 'kilde', kilde: 'vaer', hva: 'forste', felt: 'temp' }, enhet: 'grader' }, { kloss: 'graf', kilde: 'vaer', felt: 'temp', antall: 12 }],
    stor: [{ kloss: 'tall', verdi: { slag: 'kilde', kilde: 'vaer', hva: 'forste', felt: 'temp' }, enhet: 'grader' }, { kloss: 'graf', kilde: 'vaer', felt: 'temp', antall: 24 }, { kloss: 'liste', kilde: 'vaerdager', under: 'maks' }],
    regler: [{ naar: [{ verdi: { slag: 'kilde', kilde: 'vaer', hva: 'forste', felt: 'temp' }, er: 'hoyst', tall: 0 }], farge: 'lilla', symbol: 'snø', tekst: 'Det kan være glatt' }, { naar: [{ verdi: { slag: 'kilde', kilde: 'vaer', hva: 'forste', felt: 'temp' }, er: 'minst', tall: 20 }], farge: 'gul', symbol: 'sol' }],
  }),
  m('Neste vakt', 'tog', 'lilla', {
    liten: [{ kloss: 'tekst', verdi: { slag: 'kilde', kilde: 'vakter', hva: 'forste', felt: 'start', hvor: [{ felt: 'start', er: 'fremover' }] }, str: 'stor' }, { kloss: 'tekst', verdi: { slag: 'kilde', kilde: 'vakter', hva: 'forste', felt: 'tittel', hvor: [{ felt: 'start', er: 'fremover' }] } }],
    stor: [{ kloss: 'liste', kilde: 'vakter', under: 'start', maks: 10 }, { kloss: 'knapp', tekst: 'Åpne Jobb', symbol: 'tog', handling: { gjor: 'aapne', app: 'jobb' } }],
  }),
  m('Til sommeren', 'sol', 'gul', {
    liten: [{ kloss: 'tall', verdi: { slag: 'dato', dato: '2027-06-21', hva: 'til' } }],
    stor: [{ kloss: 'tall', verdi: { slag: 'dato', dato: '2027-06-21', hva: 'til' } }, { kloss: 'bilde', hvilket: 'dagens' }],
  }),
  m('Lys som står på', 'lyn', 'gul', {
    liten: [{ kloss: 'tall', verdi: { slag: 'kilde', kilde: 'hus', hva: 'antall', hvor: [{ felt: 'slag', er: 'lik', verdi: 'lys' }, { felt: 'tilstand', er: 'lik', verdi: 'on' }] }, enhet: 'lys er på' }, { kloss: 'liste', kilde: 'hus', under: 'rom', hvor: [{ felt: 'slag', er: 'lik', verdi: 'lys' }, { felt: 'tilstand', er: 'lik', verdi: 'on' }] }],
    stor: [{ kloss: 'tall', verdi: { slag: 'kilde', kilde: 'hus', hva: 'antall', hvor: [{ felt: 'slag', er: 'lik', verdi: 'lys' }, { felt: 'tilstand', er: 'lik', verdi: 'on' }] }, enhet: 'lys er på' }, { kloss: 'liste', kilde: 'hus', under: 'rom', hvor: [{ felt: 'slag', er: 'lik', verdi: 'lys' }, { felt: 'tilstand', er: 'lik', verdi: 'on' }] }],
  }),
  m('Tomt for noe?', 'kurv', 'grønn', {
    liten: [{ kloss: 'knapp', tekst: 'Melk', handling: { gjor: 'vare', tekst: 'Melk' } }, { kloss: 'knapp', tekst: 'Kaffe', handling: { gjor: 'vare', tekst: 'Kaffe' } }, { kloss: 'knapp', tekst: 'Kattemat', handling: { gjor: 'vare', tekst: 'Kattemat' } }],
    stor: [{ kloss: 'knapp', tekst: 'Melk', handling: { gjor: 'vare', tekst: 'Melk' } }, { kloss: 'knapp', tekst: 'Kaffe', handling: { gjor: 'vare', tekst: 'Kaffe' } }, { kloss: 'knapp', tekst: 'Kattemat', handling: { gjor: 'vare', tekst: 'Kattemat' } }, { kloss: 'liste', kilde: 'handleliste', hvor: [{ felt: 'ferdig', er: 'lik', verdi: false }] }],
  }),
];
