// Kjør: deno test regnskap-ios/supabase/tester/dublett_test.ts   (oppdiktede navn, nummer og beløp)
import { dublettTekst, finnDublett, finnStopp, navnHarNr, type Kjop, type NyRegning } from "../dublett.ts";

const lik = (a: unknown, b: unknown, hva: string) => { if (a !== b) throw new Error(`${hva}: fikk ${a}, ventet ${b}`); };
const kjop = (k: Partial<Kjop>): Kjop => ({ id: 1, kontakt: 10, leverandor: "Eksempel AS", nr: null, belop: 100, dato: "2026-01-15", filer: [], sha: [], betalt: false, ...k });
const ny = (n: Partial<NyRegning>): NyRegning => ({ kontakt: 10, leverandor: "Eksempel AS", nr: null, belop: 100, filer: [], sha: [], ...n });

Deno.test("samme leverandør og fakturanummer stoppes, også med annet beløp og ledende null", () => {
  lik(finnDublett(ny({ nr: "600755" }), [kjop({ nr: "600755" })])?.id, 1, "likt");
  lik(finnDublett(ny({ nr: "0600755", belop: 135 }), [kjop({ nr: "600755" })])?.id, 1, "purring med gebyr");
  lik(finnDublett(ny({ nr: "10-600 755" }), [kjop({ nr: "10600755" })])?.id, 1, "skilletegn");
});
Deno.test("samme PDF stoppes uten fakturanummer", () => {
  lik(finnDublett(ny({ sha: ["aa"] }), [kjop({ sha: ["bb", "aa"] })])?.id, 1, "samme fil");
  lik(finnDublett(ny({ sha: ["aa"], kontakt: null, leverandor: "Annet navn" }), [kjop({ sha: ["aa"] })])?.id, 1, "samme fil og beløp");
});
Deno.test("samme vedtak på kjøp til ulike leverandører stoppes ikke", () => {
  lik(finnDublett(ny({ sha: ["aa"], kontakt: 11, leverandor: "Andre AS", belop: 7 }), [kjop({ sha: ["aa"] })]), null, "vedtak");
});
Deno.test("samme honorarark til flere med likt beløp, og samme vedtak på to fakturaer, stoppes ikke", () => {
  lik(finnDublett(ny({ sha: ["aa"], kontakt: 11, leverandor: "Andre AS" }), [kjop({ sha: ["aa"] })]), null, "honorar");
  lik(finnDublett(ny({ sha: ["aa"], nr: "500021" }), [kjop({ sha: ["aa"], nr: "500059" })]), null, "to fakturaer");
});
Deno.test("purring på en faktura som er ført, finnes på nummeret i filnavnet", () => {
  lik(finnDublett(ny({ filer: ["Betalingspaminnelse-408110.pdf"] }), [kjop({ nr: "408110", betalt: true })])?.id, 1, "nytt filnavn");
  lik(finnDublett(ny({ nr: "408110" }), [kjop({ filer: ["invoice-408110.pdf"] })])?.id, 1, "gammelt filnavn");
});
Deno.test("fast leie og andre fakturaer fra samme leverandør med likt beløp går gjennom", () => {
  lik(finnDublett(ny({ nr: "77031" }), [kjop({ nr: "77010" })]), null, "ulikt nummer");
  lik(finnDublett(ny({ filer: ["leie.pdf"] }), [kjop({ filer: ["leie.pdf"] })]), null, "uten nummer");
  // Samme dato i filnavnene er ikke samme faktura
  lik(finnDublett(ny({ nr: "600754", filer: ["Faktura 600754 -20260115-1015.pdf"] }), [kjop({ filer: ["Faktura 600755 -20260115-1015.pdf"] })]), null, "samme dato");
});
Deno.test("korte nummer og årstall gir ikke falske treff", () => {
  lik(finnDublett(ny({ nr: "12", belop: 50 }), [kjop({ nr: "12" })]), null, "kort nummer, annet beløp");
  lik(finnDublett(ny({ nr: "12" }), [kjop({ nr: "12" })])?.id, 1, "kort nummer, samme beløp");
  lik(navnHarNr("faktura_2026_8800321.pdf", "2026"), false, "årstall");
  lik(navnHarNr("faktura_2026_8800321.pdf", "8800321"), true, "nummer");
  lik(navnHarNr("faktura_2026_98800321.pdf", "8800321"), false, "del av et lengre nummer");
});
Deno.test("andre leverandører med samme nummer: bare ved likt beløp og langt nummer", () => {
  lik(finnDublett(ny({ nr: "600755", kontakt: 11, leverandor: "Andre AS" }), [kjop({ nr: "600755" })])?.id, 1, "dobbel leverandør");
  lik(finnDublett(ny({ nr: "600755", kontakt: 11, leverandor: "Andre AS", belop: 9 }), [kjop({ nr: "600755" })]), null, "tilfeldig likt");
});
Deno.test("før betaling: kjøpet selv teller ikke, og et betalt kjøp nevnes først", () => {
  const to = [kjop({ id: 1, nr: "600755" }), kjop({ id: 2, nr: "600755", betalt: true }), kjop({ id: 3, nr: "600755" })];
  lik(finnDublett(ny({ nr: "600755" }), to, 1)?.id, 2, "betalt først");
  lik(finnDublett(ny({ nr: "600755" }), [to[0]], 1), null, "bare seg selv");
});
Deno.test("meldingen", () => {
  lik(dublettTekst(kjop({ id: 7, nr: "600755", belop: 1234.5, betalt: true })),
    "Regningen er allerede registrert i Fiken og betalt eller lagt til utbetaling: Eksempel AS faktura 600755, 1 234,50 kr, 15.1.2026 (kjøp 7).", "tekst");
});
Deno.test("registrer likevel: bare når det er nummeret som er likt, og bare for kjøpet Tor så", () => {
  const stopp = (n: Partial<NyRegning>, k: Partial<Kjop>[], likevel: number | null = null) => {
    const s = finnStopp(ny({ nr: "600755", dato: "2026-03-15", ...n }), k.map((x, i) => kjop({ id: i + 1, nr: "600755", ...x })), likevel);
    return s ? `${s.kjop.id}${s.likevel ? " likevel" : ""}` : "fri";
  };
  lik(stopp({}, [{}, { dato: "2026-02-15", betalt: true }]), "2 likevel", "tredje avdrag: det nyeste vises");
  lik(stopp({}, [{}, { dato: "2026-02-15" }], 2), "fri", "ett trykk holder for alle avdragene");
  lik(stopp({}, [{}, { dato: "2026-02-15" }], 1), "2 likevel", "et nyere kjøp er kommet til siden banneret");
  lik(stopp({}, [{}], 99), "1 likevel", "flagg for et annet kjøp gjelder ikke");
  lik(stopp({}, [{}, { dato: "2026-03-15" }], 1), "2", "forrige trykk ble ført, men svaret kom ikke");
  lik(stopp({}, [{ dato: "2026-03-15" }], 1), "1", "samme leverandør, beløp og dato er samme regning, også med flagg");
  lik(stopp({ sha: ["aa"] }, [{ dato: "2026-03-10", sha: ["aa"] }], 1), "1", "samme fil");
  lik(stopp({ sha: ["aa"] }, [{ dato: "2026-02-10", sha: ["aa"] }]), "1 likevel", "samme avtale-PDF måneden etter");
  lik(stopp({ kontakt: 11, leverandor: "Andre AS" }, [{ dato: "2026-03-15" }]), "1 likevel", "to leverandører");
  lik(stopp({ nr: null, filer: ["Purring-600755.pdf"] }, [{}], 1), "1", "nummeret bare i filnavnet (purring)");
  lik(stopp({ dato: undefined }, [{}], 1), "1", "uten dato");
});
