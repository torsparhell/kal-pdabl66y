// Symbol og plass i butikken for vanlige varer. Regnes ut på skjermen, uten KI og uten nett.

export const AVDELINGER = ['Frukt og grønt', 'Brød', 'Kjøl', 'Kjøtt og fisk', 'Tørrvarer', 'Snacks', 'Drikke', 'Frys', 'Hus og bad', 'Annet'];

// [avdeling, symbol, ord]. Den første som passer, gjelder: det mest bestemte står øverst.
const REGLER: [number, string, RegExp][] = [
  [8, '🐈', /katt|pus|monster/], [7, '🍨', /iskrem|\bis\b|frossen|frys/], [7, '🍕', /pizza|grandiosa/], [8, '🧻', /dopapir|toalettpapir|tørkepapir|kjøkkenrull/],
  [8, '🧴', /sjampo|balsam|såpe|krem|deodorant|zalo|oppvask/], [8, '🪥', /tann/], [8, '🧽', /svamp|klut|vaskemid|omo|mopp|rengjør|klor/], [8, '🔋', /batteri/], [8, '🕯️', /lys\b|stearin/], [8, '🗑️', /(?<!te)pose|folie|plast|bakepapir/],
  [6, '☕', /kaffe/], [6, '🍵', /\bte\b|tepose/], [6, '🥤', /brus|cola|pepsi|solo|farris|vann\b|munkholm/], [6, '🧃', /juice|saft|smoothie/], [6, '🍺', /(^|\s)øl(\s|$)|pils/], [6, '🍷', /(^|\s|rød|hvit)vin\b/],
  [5, '🍫', /sjoko|kvikk/], [5, '🍬', /godteri|smågodt|snop/], [5, '🥔', /chips|potetgull/], [5, '🥜', /nøtt|peanøtt|mandl/], [5, '🍿', /popcorn/], [5, '🍪', /kjeks/],
  [2, '🥚', /egg\b/], [2, '🧀', /ost\b|brunost|parmesan|mozzarella|feta/], [2, '🧈', /smør|margarin/], [2, '🥛', /melk|fløte|rømme|kefir|yoghurt|kesam|skyr|crème|creme/],
  [3, '🐟', /laks|torsk|fisk|sei\b|makrell|ørret/], [3, '🦐', /reke|scampi|krabbe/], [3, '🥓', /bacon/], [3, '🍗', /kylling|kalkun/], [3, '🌭', /pølse/], [3, '🥩', /kjøtt|biff|karbonade|svin|lam|skinke|salami|pålegg|leverpostei/],
  [1, '🥐', /croissant|bolle|horn\b/], [1, '🍞', /brød|loff|rundstykk|baguett|lompe|lefse|knekkebrød|tortilla|wrap/],
  [0, '🍌', /banan/], [0, '🍎', /eple/], [0, '🍊', /appelsin|klementin|mandarin/], [0, '🍋', /sitron|lime/], [0, '🍇', /drue/], [0, '🍓', /jordbær/], [0, '🫐', /blåbær|bær\b|bringebær/], [0, '🍐', /pære/], [0, '🥑', /avokado/], [0, '🍅', /tomat(?!pur)/], [0, '🥒', /agurk|squash/], [0, '🥕', /gulrot|gulrøtter/], [0, '🥦', /brokkoli|blomkål/], [0, '🥬', /salat|kål|spinat|ruccola/], [0, '🫑', /paprika/], [0, '🌶️', /chili/], [0, '🧄', /hvitløk/], [0, '🧅', /løk/], [0, '🥔', /potet/], [0, '🍄', /sopp/], [0, '🌿', /basilikum|koriander|persille|dill|urter/], [0, '🌷', /blomst|tulipan|rose/], [0, '🍉', /melon/], [0, '🥭', /mango/], [0, '🍍', /ananas/],
  [4, '🍝', /pasta|spagetti|spaghetti|lasagne|makaroni|nudl/], [4, '🍚', /ris\b/], [4, '🌮', /taco/], [4, '🥫', /boks|hermet|bønner|tomatpur|kikert|mais/], [4, '🥣', /havre|gryn|müsli|musli|frokost/], [4, '🌾', /mel\b|gjær|bake/], [4, '🧂', /salt|pepper|krydder|sukker|buljong/], [4, '🍯', /honning|syltetøy|nugatti|sirup/], [4, '🫒', /olje|oliven|eddik|ketchup|sennep|majones|saus|dressing/],
];

const minne = new Map<string, { avdeling: number; symbol: string }>();
export function vare(tekst: string) {
  const t = tekst.toLowerCase();
  let v = minne.get(t);
  if (!v) { const r = REGLER.find(([, , ord]) => ord.test(t)); v = r ? { avdeling: r[0], symbol: r[1] } : { avdeling: 9, symbol: '🛒' }; minne.set(t, v); }
  return v;
}
