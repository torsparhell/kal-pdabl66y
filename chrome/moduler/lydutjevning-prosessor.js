// Lydutjevning – lydbehandlingen (AudioWorklet). Kjører i Chromes lydtråd.
// Null forsinkelse (Tor 11.12.2026): ingen framsyn. Hver prøve ut beregnes bare fra prøver som alt er spilt.
// Tre trinn, alle styrt av «styrke» (0–1):
//   1. Utjevning over noen sekunder: løfter lav lyd og senker høy mot et fast nivå.
//      Stillhet (under porten) dras ikke opp – da holdes forsterkningen der den var.
//   2. Rask toppdemper: tar smell på et par millisekunder.
//   3. Fast tak: ingenting går over taket, uansett.

const DB = (x) => 20 * Math.log10(x + 1e-12);
const LIN = (db) => Math.pow(10, db / 20);

class Lydutjevning extends AudioWorkletProcessor {
  static get parameterDescriptors() {
    return [
      { name: 'styrke', defaultValue: 0.7, minValue: 0, maxValue: 1, automationRate: 'k-rate' },
      { name: 'paa', defaultValue: 0, minValue: 0, maxValue: 1, automationRate: 'k-rate' },
    ];
  }

  constructor() {
    super();
    const k = (sek) => Math.exp(-1 / (sek * sampleRate));
    this.kNivaa = k(0.4);       // hvor fort nivåmåleren følger lyden
    this.kOpp = k(1.0);         // utjevningen løfter rolig
    this.kNed = k(0.8);         // og senker rolig (korte smell tas av trinn 2 og 3)
    this.kToppInn = k(0.002);   // toppdemperen griper på ca. 2 ms
    this.kToppUt = k(0.15);
    this.kTakUt = k(0.08);      // taket slipper på ca. 80 ms
    this.nullstill();
  }

  nullstill() {
    this.nivaa = 1e-4;   // middelkvadrat
    this.utjevnDb = 0;
    this.topp = 0;
    this.tak = 1;
  }

  process(inn, ut, p) {
    const i = inn[0], o = ut[0];
    if (!i || i.length === 0) return true;
    const paa = p.paa[0] >= 0.5;
    const s = p.styrke[0];
    const n = i[0].length;

    if (!paa || s <= 0) {
      for (let c = 0; c < o.length; c++) o[c].set(i[Math.min(c, i.length - 1)]);
      this.nullstill();
      return true;
    }

    const maal = -20;                 // ønsket nivå, dBFS (middel)
    const port = -50;                 // under dette regnes det som stillhet
    const andel = Math.min(1, s * 1.25); // hvor mye av avstanden til målet som rettes (fullt fra 80 %)
    const maksOpp = 24 * s;           // høyst så mye løft
    const maksNed = -24 * s;
    const terskel = -8 - 14 * s;      // toppdemperen begynner her
    const forhold = 1 + 9 * s;
    const takNiva = 0.71;             // ca. −3 dBFS

    for (let j = 0; j < n; j++) {
      let x = 0;
      for (let c = 0; c < i.length; c++) { const v = Math.abs(i[c][j]); if (v > x) x = v; }

      // 1. Utjevning
      this.nivaa = this.kNivaa * this.nivaa + (1 - this.kNivaa) * x * x;
      const nivaaDb = 10 * Math.log10(this.nivaa + 1e-12);
      if (nivaaDb > port) {
        let onsket = (maal - nivaaDb) * andel;
        if (onsket > maksOpp) onsket = maksOpp;
        if (onsket < maksNed) onsket = maksNed;
        const k = onsket < this.utjevnDb ? this.kNed : this.kOpp;
        this.utjevnDb = k * this.utjevnDb + (1 - k) * onsket;
      }
      const g1 = LIN(this.utjevnDb);

      // 2. Toppdemper
      const x1 = x * g1;
      const k2 = x1 > this.topp ? this.kToppInn : this.kToppUt;
      this.topp = k2 * this.topp + (1 - k2) * x1;
      const over = DB(this.topp) - terskel;
      const g2 = over > 0 ? LIN(-over * (1 - 1 / forhold)) : 1;

      // 3. Fast tak (griper på samme prøve, slipper sakte)
      const x2 = x1 * g2;
      const trengs = x2 > takNiva ? takNiva / x2 : 1;
      this.tak = this.tak + (1 - this.tak) * (1 - this.kTakUt);
      if (trengs < this.tak) this.tak = trengs;

      const g = g1 * g2 * this.tak;
      for (let c = 0; c < o.length; c++) o[c][j] = i[Math.min(c, i.length - 1)][j] * g;
    }
    return true;
  }
}

registerProcessor('lydutjevning', Lydutjevning);
