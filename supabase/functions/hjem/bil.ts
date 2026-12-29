// Bilen styres bare fra Tors egne skjermer (Tor 28.12.2026). En innlogging alene er ikke nok: hver kommando er signert med en
// nøkkel som bare finnes i brikken i skjermen (Secure Enclave), gjelder i 30 sekunder og kan ikke brukes to ganger. Skjermen
// melder seg inn selv, i bakgrunnen. Innmeldingen er bare åpen når den er slått på i hjem_server (bil.innmelding), til et
// klokkeslett og for et antall skjermer. Så en innlogging på avveie kan ikke melde inn sin egen skjerm.
// Enhetene står i hjem_server. Tjenestene står her og kan ikke utvides derfra. Prøver: tester/edge/hjem_test.ts.

// deno-lint-ignore-file no-explicit-any
import { kanLukke, type Oppsett, type Tilstand } from "./hus.ts";

export const KOMMANDOER: Record<string, { domene: string; tjeneste: string; aapner: boolean; svar: string }> = {
  laas: { domene: "lock", tjeneste: "lock", aapner: false, svar: "Låst" },
  laasOpp: { domene: "lock", tjeneste: "unlock", aapner: true, svar: "Låst opp" },
  bagasje: { domene: "cover", tjeneste: "open_cover", aapner: true, svar: "Bagasjerommet er åpnet" },
  bagasjeIgjen: { domene: "cover", tjeneste: "close_cover", aapner: false, svar: "Bagasjerommet er lukket" },
  frunk: { domene: "cover", tjeneste: "open_cover", aapner: true, svar: "Frunken er åpnet" },
  ladeport: { domene: "cover", tjeneste: "open_cover", aapner: true, svar: "Ladeporten er åpnet" },
  ladeportIgjen: { domene: "cover", tjeneste: "close_cover", aapner: false, svar: "Ladeporten er lukket" },
  vinduer: { domene: "cover", tjeneste: "open_cover", aapner: true, svar: "Vinduene er på gløtt" },
  vinduerIgjen: { domene: "cover", tjeneste: "close_cover", aapner: false, svar: "Vinduene er lukket" },
  klimaPaa: { domene: "climate", tjeneste: "turn_on", aapner: false, svar: "Bilen varmes" },
  klimaAv: { domene: "climate", tjeneste: "turn_off", aapner: false, svar: "Varmen er av" },
};
const DEL: Record<string, string> = { bagasje: "bagasjerommet", ladeport: "ladeporten", vinduer: "vinduene" };
export const GYLDIG = 30_000, TAK_AAPNE = 10, TAK_ALT = 60, TAK_NYE = 6;

export type Skjerm = { id: string; navn: string; nokkel: string; laget?: string; sist?: string | null };
/** Alt som rører nett og database, så prøvene kan bruke en falsk bil */
export type Dor = {
  naa: () => number;
  skjerm: (id: string) => Promise<Skjerm | null>;
  /** Setter inn når det er plass. false: fullt. Telling og innsetting er ett steg i databasen. */
  meldInn: (s: { id: string; navn: string; nokkel: string }, maks: number) => Promise<boolean>;
  /** false: nummeret er brukt før */
  brukNummer: (nummer: string) => Promise<boolean>;
  antall: (handlinger: string[], siden: number) => Promise<number>;
  logg: (r: { skjerm: string; navn: string; handling: string; svar: string }) => Promise<void>;
  sett: (id: string) => Promise<void>;
  tilstander: () => Promise<Tilstand[]>;
  kall: (domene: string, tjeneste: string, enhet: string) => Promise<void>;
};
export class Avvist extends Error { constructor(tekst: string, public status = 403) { super(tekst); } }

const b64 = (t: string) => Uint8Array.from(atob(t), (c) => c.charCodeAt(0));
const hex = (b: Uint8Array) => [...b].map((x) => x.toString(16).padStart(2, "0")).join("");
export async function skjermId(nokkel: string): Promise<string> { return hex(new Uint8Array(await crypto.subtle.digest("SHA-256", b64(nokkel) as BufferSource)).slice(0, 16)); }
export const melding = (skjerm: string, handling: string, tid: number, nummer: string) => `hjem-bil|${skjerm}|${handling}|${tid}|${nummer}`;

/** Riktig signatur, ny nok og ikke brukt før. Kaster ellers. */
export async function sjekk(d: Dor, inn: any, s: Skjerm | null): Promise<Skjerm> {
  const { skjerm, handling, tid, nummer, signatur } = inn ?? {};
  if (!s || typeof skjerm !== "string" || s.id !== skjerm) throw new Avvist("Skjermen er ikke meldt inn");
  if (typeof handling !== "string" || typeof tid !== "number" || !Number.isInteger(tid) || typeof signatur !== "string" || signatur.length > 200
    || typeof nummer !== "string" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(nummer)) throw new Avvist("Mangler signatur");
  let ok = false;
  try {
    const raa = b64(s.nokkel), punkt = new Uint8Array(65);
    if (raa.length !== 64) throw new Error("nøkkel");
    punkt[0] = 4; punkt.set(raa, 1);
    const n = await crypto.subtle.importKey("raw", punkt as BufferSource, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
    ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, n, b64(signatur) as BufferSource, new TextEncoder().encode(melding(skjerm, handling, tid, nummer)));
  } catch { ok = false; }
  if (!ok) throw new Avvist("Feil signatur");
  if (Math.abs(d.naa() - tid) > GYLDIG) throw new Avvist("Kommandoen er for gammel. Sjekk klokka på skjermen");
  if (!(await d.brukNummer(nummer))) throw new Avvist("Kommandoen er brukt før");
  return s;
}

export async function kommando(d: Dor, inn: any, o: Oppsett): Promise<{ svar: string; tilstand: string | null; ok: boolean; ukjent?: boolean }> {
  const s = await sjekk(d, inn, typeof inn?.skjerm === "string" ? await d.skjerm(inn.skjerm) : null);
  const k = Object.hasOwn(KOMMANDOER, inn.handling) ? KOMMANDOER[inn.handling] : null, enhet = o.bil?.enheter[inn.handling.replace(/Igjen$/, "").replace(/^laasOpp$/, "laas").replace(/^klimaAv$/, "klimaPaa")];
  if (!k || !enhet || !new RegExp(`^${k.domene}\\.[a-z0-9_]+$`).test(enhet)) throw new Avvist("Ukjent handling", 400);
  if (o.bil?.bareVarme?.includes(s.id) && k.domene !== "climate") throw new Avvist("Denne skjermen kan bare styre varmen i bilen");
  const nei = async (t: string) => { await d.logg({ skjerm: s.id, navn: s.navn, handling: inn.handling, svar: t }); throw new Avvist(t, 429); };
  const time = d.naa() - 3_600_000;
  if (k.aapner && (await d.antall(Object.keys(KOMMANDOER).filter((x) => KOMMANDOER[x].aapner), time)) >= TAK_AAPNE) await nei("Åpnet for mange ganger den siste timen");
  if ((await d.antall(Object.keys(KOMMANDOER), time)) >= TAK_ALT) await nei("For mange kommandoer den siste timen");
  if (inn.handling.endsWith("Igjen")) {
    const navn = inn.handling.slice(0, -5), st = await d.tilstander().catch(() => null);
    if (st && !kanLukke(navn, st.find((x) => x.entity_id === enhet), o)) throw new Avvist(`Bilen kan ikke lukke ${DEL[navn] ?? "dette"} selv`, 409);
  }
  let svar = k.svar, ok = true, ukjent = false;
  // Kom det ikke noe svar i tide, kan bilen likevel ha gjort det
  try { await d.kall(k.domene, k.tjeneste, enhet); } catch (e) { ok = false; ukjent = ["TimeoutError", "AbortError"].includes((e as Error)?.name); svar = ukjent ? "Vet ikke om bilen svarte" : "Svarer ikke"; }
  await d.logg({ skjerm: s.id, navn: s.navn, handling: inn.handling, svar });
  await d.sett(s.id);
  const tilstand = ok ? (await d.tilstander().catch(() => [])).find((x) => x.entity_id === enhet)?.state ?? null : null;
  return { svar, tilstand, ok, ...(ukjent ? { ukjent } : {}) };
}

/** Skjermen melder seg inn. Er den kjent fra før, er svaret ja uten at noe endres. */
export async function meldInn(d: Dor, inn: any, o: Oppsett): Promise<{ kjent: boolean }> {
  const { skjerm, navn, nokkel } = inn ?? {};
  if (typeof skjerm !== "string" || typeof nokkel !== "string" || typeof navn !== "string" || !navn.trim()) throw new Avvist("Mangler nøkkel", 400);
  let id = ""; try { if (b64(nokkel).length === 64) id = await skjermId(nokkel); } catch { /* ugyldig */ }
  if (!id || id !== skjerm) throw new Avvist("Nøkkelen stemmer ikke", 400);
  if (await d.skjerm(id)) return { kjent: true };
  if (inn.handling !== "meldInn") throw new Avvist("Ukjent handling", 400);
  const ny = { id, navn: navn.trim().slice(0, 60), nokkel };
  // Lukket: ingenting telles eller logges, så en skjerm som prøver igjen og igjen, aldri stenger seg selv ute
  const v = o.bil?.innmelding, til = Date.parse(v?.til ?? ""), maks = Number(v?.maks);
  const nei = () => new Avvist("Denne skjermen kan ikke styre bilen ennå. Si fra i chatten, så ordnes det");
  if (!(d.naa() < til) || !(maks > 0)) throw nei();
  // Den må ha nøkkelen, ikke bare kjenne den
  await sjekk(d, inn, ny);
  if ((await d.antall(["ny skjerm"], d.naa() - 86_400_000)) >= TAK_NYE) throw new Avvist("For mange forsøk i dag", 429);
  if (!(await d.meldInn(ny, maks))) {
    await d.logg({ skjerm: id, navn: ny.navn, handling: "ny skjerm", svar: "Avvist: alle plassene er brukt" });
    throw nei();
  }
  await d.logg({ skjerm: id, navn: ny.navn, handling: "ny skjerm", svar: "Meldt inn" });
  return { kjent: true };
}
