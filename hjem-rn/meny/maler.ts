import { type Mal, settMaler } from './vegg';

// Ferdige vegger: rom og moduser. Hver plass har flere ønsker, og den første flisa som finnes, brukes.
const MALER: Mal[] = [
  { id: 'gang', navn: 'Gang', ikon: 'door.left.hand.open', farge: '#A85A14', under: 'Det du må ha med ut', fliser: [[['utdora'], 1, 3], [['klokke'], 1, 1], [['vaer'], 1, 2], [['jobb', 'vaktdogn'], 1, 2], [['kalender'], 1, 2], [['bilen'], 1, 1], [['beskjed'], 1, 1]] },
  { id: 'kjokken', navn: 'Kjøkken', ikon: 'fork.knife', farge: '#8F3A12', under: 'Middag, lister og timere', fliser: [[['middag'], 2, 2], [['handle'], 1, 3], [['timer'], 1, 1], [['klokke'], 1, 1], [['husarbeid', 'ukaslag'], 2, 1], [['monster'], 1, 1], [['spotify'], 1, 1]] },
  { id: 'stue', navn: 'Stue', ikon: 'sofa.fill', farge: '#1F7A4D', under: 'Bilder og musikk', fliser: [[['bilder'], 2, 3], [['spotify'], 1, 2], [['klokke'], 1, 1], [['smarthus'], 1, 1], [['ossto', 'datenight'], 1, 1], [['vaer'], 1, 1]] },
  { id: 'oss', navn: 'Oss', ikon: 'heart.fill', farge: '#8E2F63', under: 'Bare det dere deler', fliser: [[['ossto'], 1, 2], [['bilder'], 2, 2], [['handle'], 1, 2], [['ukaslag', 'middag'], 1, 1], [['beskjed'], 1, 2], [['monster'], 1, 1]] },
  { id: 'gjester', navn: 'Gjestevegg', ikon: 'hand.wave.fill', farge: '#B06A00', under: 'Velkommen, nettet og musikk', fliser: [[['gjester'], 2, 2], [['gjestenett'], 1, 2], [['klokke'], 1, 1], [['spotify'], 1, 2], [['vaer'], 1, 2], [['bilder'], 1, 1]] },
  { id: 'morgen', navn: 'Morgen', ikon: 'sunrise.fill', farge: '#A85A14', under: 'Dagen med et blikk', fliser: [[['klokke'], 2, 1], [['vaer'], 1, 2], [['jobb', 'vaktdogn'], 1, 3], [['utdora'], 1, 2], [['kalender'], 1, 2], [['strekning', 'bilen'], 1, 1]] },
  { id: 'sen', navn: 'Sen vakt', ikon: 'moon.fill', farge: '#3B3A78', under: 'Vakta stort, resten stille', fliser: [[['jobb', 'vaktdogn'], 2, 3], [['klokke'], 1, 1], [['sover'], 1, 1], [['vaer'], 1, 1], [['bilen', 'strekning'], 1, 1], [['middag', 'handle'], 2, 1]] },
  { id: 'film', navn: 'Film', ikon: 'film.fill', farge: '#3A3A3C', under: 'Lys, lyd og klokka', fliser: [[['smarthus'], 1, 2], [['spotify'], 1, 1], [['klokke'], 1, 1]] },
  { id: 'fest', navn: 'Lysshow', ikon: 'sparkles', farge: '#8E2F63', under: 'Hele veggen danser', fliser: [[['lysshow', 'spotify'], 3, 4]] },
  { id: 'ferie', navn: 'Ferie', ikon: 'airplane', farge: '#0F6E6E', under: 'Uten jobb og post', fliser: [[['ferien'], 2, 2], [['bilder'], 1, 2], [['vaer'], 1, 2], [['klokke'], 1, 1], [['ossto', 'datenight'], 1, 1], [['spotify'], 1, 1]] },
  { id: 'bortreist', navn: 'Bortreist', ikon: 'suitcase.fill', farge: '#5E5040', under: 'Bare klokka', fliser: [[['klokke'], 1, 1], [['smarthus'], 1, 1]] },
];
settMaler(MALER);
