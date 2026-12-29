// Hvilket motiv som passer til en avtale eller et gjøremål (Tor 29.12.2026). Rene regler på enheten: titlene sendes ingen steder.
// REPOET ER OFFENTLIG: her står bare vanlige ord. Navn, steder og andre private ord ligger i databasen, raden smart.motivord.

/** Et ord treffer fra starten av et ord i tittelen. «*møte» treffer også inne i ord, «=vin» bare hele ordet. Den første linja som treffer, gjelder. */
export const ORD: [motiv: string, ord: string[]][] = [
  ['nyttaar', ['nyttår', '=nyttårsaften']],
  ['bursdag', ['*bursdag', 'fødselsdag', 'gebursdag', '*årsdag', '*årsfeiring', '*års feiring', '*år feiring', '*jubileum']],
  ['bryllup', ['*bryllup', 'vielse', 'forlovelse']],
  ['jul', ['=jul', 'julaften', 'julefest', 'juleav', 'julemiddag', 'juleselskap', 'julehandel', 'julekort', 'juletre', 'juleverk', 'juledag', 'romjul', '*julebord', 'pepperkake', 'adventsfest']],
  ['advent', ['advent', '*søndag i advent']],
  ['lusse', ['lucia', 'lusse']],
  ['paaske', ['påske', 'skjærtorsdag', 'langfredag', 'palmesøndag']],
  ['mai17', ['17. mai', '17.mai', '17 mai', 'grunnlovsdag']],
  ['fane', ['1. mai', 'fane', 'demonstrasjon', 'markering', 'streik', 'fakkeltog']],
  ['halloween', ['halloween']],
  ['baal', ['sankthans', 'bål', 'grill', 'st. hans']],
  ['date', ['date', 'datenight', 'valentin', 'kjæreste', 'bryllupsdag', 'romantisk']],
  ['tatovering', ['tatover', 'tattov', 'tattoo']],
  ['tann', ['tannlege', 'tannpleier', 'tannkontroll', 'tannrens']],
  ['frisor', ['frisør', 'klippe', 'klipp', 'barber', 'hårklipp']],
  ['dyr', ['dyrlege', 'veterinær', 'katte', '=katt', 'hunde', '=hund']],
  ['baking', ['bake', 'baking', '*baking', 'bolle', 'kake']],
  ['levering', ['levering', 'leverings', 'hello fresh', '*levering', 'pakke', 'hentepakke', 'posten']],
  ['fly', ['=fly', 'flytur', 'flyreise', 'flybill', '=flight', 'gardermoen', 'flesland', 'utenlands', 'syden']],
  ['strand', ['strand', 'badetur', '=bade', 'sommerferie', 'svømme', 'badeland']],
  ['hytte', ['hytte', 'fjellet', 'påskefjell', 'vinterferie']],
  ['ski', ['=ski', 'skitur', 'skidag', 'slalåm', 'alpint', 'langrenn', 'aking']],
  ['baat', ['båt', 'ferge', 'ferje', 'cruise', 'seil', 'fiske']],
  ['bil', ['*verksted', 'eu-kontroll', 'dekkskift', 'biltur', 'roadtrip', 'bilvask', 'service bil', 'tesla', 'bilen']],
  ['reise', ['reise', 'togtur', 'avreise', 'hjemreise', 'ferie', 'langhelg', 'tur til', 'weekend', 'interrail']],
  ['konsert', ['konsert', 'symfoni', 'festival', 'opera', '=kor', 'korps', 'musikal', 'spille i band']],
  ['kino', ['kino', 'film', 'premiere', 'serie']],
  ['teater', ['teater', 'revy', 'forestilling', 'standup', 'stand-up', 'show']],
  ['quiz', ['quiz', 'pubquiz']],
  ['spill', ['spill', 'gaming', 'brettspill', '=lan', 'playstation']],
  ['loping', ['=løp', '=løpe', 'løpetur', 'jogg', 'intervall', 'maraton', 'halvmaraton', 'parkrun']],
  ['trening', ['=tren', '=trene', 'trening', 'styrketren', 'gym', '=pt', 'yoga', 'crossfit', 'vekter']],
  ['fotball', ['fotball', '=kamp', 'cup', 'håndball', 'landskamp']],
  ['tur', ['gåtur', '=tur', 'fottur', 'skogstur', 'spaser', 'topptur']],
  ['ol', ['øl', 'pub', 'pils', 'afterwork', 'after work', 'lønningspils']],
  ['kaffe', ['kaffe', 'kafé', 'kafe', 'frokost', 'brunsj', 'brunch', 'lunsj', 'lunch']],
  ['middag', ['middag', '*middag', 'restaurant', 'taco', 'pizza', 'spise ute', 'bordreservasjon', 'spareribs']],
  ['fest', ['fest', '*fest', 'party', 'feiring', '*feiring', 'innflytting', 'vors']],
  ['besok', ['besøk', '*besøk', 'kommer på', 'overnatting', 'gjester', 'kosedag', 'hos ']],
  ['klubbe', ['landsmøte', 'årsmøte', 'representantskap', 'kongress', 'landsstyre', 'nominasjon', 'stiftelsesmøte', 'generalforsamling']],
  ['kurs', ['kurs', '*kurs', '*skolen', 'foredrag', 'konferanse', '*konferanse', 'seminar', 'workshop', 'opplæring', '*samling', 'webinar', 'holde tale', 'eksamen']],
  ['skjerm', ['digital', '*digitalt', 'teams', 'zoom', '*zoom', 'videomøte', 'nettmøte']],
  ['tog', ['kjøre tog', 'kjører tog', '*togkonferanse', 'simulator']],
  ['mote', ['*møte', 'møte', 'samtale', '*samtale', 'intervju', 'forhandling', 'drøfting', 'valgkom', 'utvalg', '*utvalg', '1:1', 'prat']],
  ['frist', ['frist', '(frist', 'deadline', 'innlevering', 'siste dag', 'husk å']],
  ['kontor', ['kontordag', '*kontordag', 'hjemmekontor', 'papirarbeid', 'rapport']],
  ['penger', ['regnskap', 'budsjett', 'lønn', 'faktura', 'skatt', 'bank', 'betal', 'refusjon', 'forsikring', 'norgespris', 'strømavtale']],
  ['telefon', ['=ring', '=ringe', '=telefon', 'telefonsamtale']],
  ['selg', ['selg', 'finn.no', 'legg ut', 'annonse']],
  ['verktoy', ['fiks', 'reparer', 'skru', 'monter', 'bygg', 'mal ', 'maling', 'platting', 'snekker', 'håndverker', 'elektriker', 'rørlegger']],
  ['stovsug', ['støvsug', 'gulv', 'moppe', 'robotstøvsuger']],
  ['klar', ['klesvask', 'klær', 'sett på vask', 'heng opp', 'brett', 'tørketrommel', 'sengetøy', 'skift på seng', 'stryk']],
  ['oppvask', ['oppvask', 'kjøkken', 'benk', 'komfyr', 'ovn', 'kjøleskap']],
  ['soppel', ['søppel', 'avfall', 'pant', 'gjenvinning', '=papp', 'pappesk', 'kast']],
  ['vask', ['vask', 'rydd', 'tørk', 'puss', 'rengjør', '=do', 'badet', 'dusj', 'støv']],
  ['handle', ['handle', 'butikk', 'kjøp', 'bestill', 'matvarer', 'shopping', 'ikea', 'apotek']],
  ['plante', ['plante', 'vann ', 'vanne', 'blomst', 'hage', 'plen', 'klipp plen', 'ute i hagen']],
  ['brevkort', ['send', 'svar', 'e-post', 'epost', 'skriv til', 'brev', 'kort til', 'post ']],
  ['skriv', ['skriv', 'les ', 'artikkel', 'notat', 'tekst', 'forbered', 'les gjennom', 'planlegg']],
];
/** Her skal det aldri være en morsom tegning, uansett hva ellers som står i tittelen */
const NEI = ['begrav', 'bisett', 'minnestund', 'gravferd', 'urnened', '*sykehus', 'syke', 'sykm', '*sykmeld', '*sykemeld', 'operasjon', 'legevakt', 'legetime', '=lege', 'kreft', 'behandling', 'psykolog', 'terapi', 'skilsmisse', 'rettssak', 'advokat', 'avhør', 'ulykke', 'vold', '*vold', 'selvmord', 'død', 'krise', 'oppsigelse', 'nedbemanning', 'varsling'];

const bokstav = /[\p{L}\p{N}]/u;
function treff(t: string, ord: string): boolean {
  const hel = ord[0] === '=', inni = ord[0] === '*', o = (hel || inni ? ord.slice(1) : ord).toLowerCase();
  for (let i = t.indexOf(o); i >= 0; i = t.indexOf(o, i + 1)) {
    if (inni) return true;
    if (i > 0 && bokstav.test(t[i - 1]) && bokstav.test(o[0])) continue;
    if (!hel || i + o.length >= t.length || !bokstav.test(t[i + o.length])) return true;
  }
  return false;
}
/** `egne` er de private ordene fra databasen: { ord: motiv }. De går foran, men aldri foran NEI. */
export function motivFor(tittel: string, egne?: Record<string, string>): string | null {
  const t = ` ${tittel.toLowerCase()} `;
  if (NEI.some((o) => treff(t, o))) return null;
  for (const [o, m] of Object.entries(egne ?? {})) if (o && typeof m === 'string' && treff(t, o)) return m || null;
  return ORD.find(([, l]) => l.some((o) => treff(t, o)))?.[0] ?? null;
}
/** Disse gleder han seg til, så de telles ned */
export const NEDTELLING = new Set(['nyttaar', 'bursdag', 'bryllup', 'jul', 'paaske', 'mai17', 'halloween', 'fest', 'date', 'fly', 'strand', 'hytte', 'ski', 'reise', 'konsert', 'baat']);
export function nedtelling(timer: number): string {
  const m = Math.max(1, Math.round(timer * 60)), d = Math.floor(m / 1440), t = Math.floor((m % 1440) / 60);
  return d ? `${d} d ${t} t` : t ? `${t} t ${m % 60} min` : `${m} min`;
}
/** Yr sine navn på været */
export function vaermotiv(symbol: string | undefined, naa: number): string {
  const s = symbol ?? '', time = new Date(naa).getHours(), natt = /_night/.test(s) || (!/_day/.test(s) && (time < 7 || time >= 20));
  if (/thunder/.test(s)) return 'torden';
  if (/snow/.test(s)) return 'sno';
  if (/rain|sleet/.test(s)) return 'regn';
  if (/fog/.test(s)) return 'taake';
  if (/clearsky|fair/.test(s)) return natt ? 'maane' : 'sol';
  return 'skyer';
}
