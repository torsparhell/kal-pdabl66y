// Bilen styres bare fra skjermer Tor har godkjent (Tor 28.12.2026). En innlogging alene er ikke nok: hver kommando er signert
// med en nøkkel som bare finnes i brikken i skjermen (Secure Enclave), gjelder i 30 sekunder og kan ikke brukes to ganger.
// En ny skjerm godkjennes ved å holde inne en knapp på en bryter hjemme, mens vinduet på to minutter er åpent.
// Enhetene står i hjem_server. Tjenestene står her og kan ikke utvides derfra. Prøver: tester/edge/hjem_test.ts.

// deno-lint-ignore-file no-explicit-any
import type { Oppsett, Tilstand } from "./hus.ts";

export const KOMMANDOER: Record<string, { domene: string; tjeneste: string; aapner: boolean; svar: string }> = {
  laas: { domene: "lock", tjeneste: "lock", aapner: false, svar: "Låst" },
  laasOpp: { domene: "lock", tjeneste: "unlock", aapner: true, svar: "Låst opp" },
  bagasje: { domene: "cover", tjeneste: "open_cover", aapner: true, svar: "Bagasjerommet er åpnet" },
  frunk: { domene: "cover", tjeneste: "open_cover", aapner: true, svar: "Frunken er åpnet" },
  ladeport: { domene: "cover", tjeneste: "open_cover", aapner: true, svar: "Ladeporten er åpnet" },
  ladeportIgjen: { domene: "cover", tjeneste: "close_cover", aapner: false, svar: "Ladeporten er lukket" },
  vinduer: { domene: "cover", tjeneste: "open_cover", aapner: true, svar: "Vinduene er på gløtt" },
  vinduerIgjen: { domene: "cover", tjeneste: "close_cover", aapner: false, svar: "Vinduene er lukket" },
  klimaPaa: { domene: "climate", tjeneste: "turn_on", aapner: false, svar: "Bilen varmes" },
  klimaAv: { domene: "climate", tjeneste: "turn_off", aapner: false, svar: "Varmen er av" },
};
export const GYLDIG = 30_000, VINDU = 120_000, TAK_AAPNE = 10, TAK_ALT = 60, TAK_NYE = 6;

export type Skjerm = { id: string; navn: string; nokkel: string; laget?: string; sist?: string | null };
export type Venter = Skjerm & { knapp: string; startet: string };
/** Alt som rører nett og database, så prøvene kan bruke en falsk bil */
export type Dor = {
  naa: () => number;
  skjerm: (id: string) => Promise<Skjerm | null>;
  venter: () => Promise<Venter | null>;
  settVenter: (v: Omit<Venter, "startet"> | null) => Promise<void>;
  godkjenn: (v: Venter) => Promise<void>;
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
  if (!s || typeof skjerm !== "string" || s.id !== skjerm) throw new Avvist("Skjermen er ikke godkjent");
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

export async function kommando(d: Dor, inn: any, o: Oppsett): Promise<{ svar: string; tilstand: string | null; ok: boolean }> {
  const s = await sjekk(d, inn, typeof inn?.skjerm === "string" ? await d.skjerm(inn.skjerm) : null);
  const k = Object.hasOwn(KOMMANDOER, inn.handling) ? KOMMANDOER[inn.handling] : null, enhet = o.bil?.enheter[inn.handling.replace(/Igjen$/, "").replace(/^laasOpp$/, "laas").replace(/^klimaAv$/, "klimaPaa")];
  if (!k || !enhet || !new RegExp(`^${k.domene}\\.[a-z0-9_]+$`).test(enhet)) throw new Avvist("Ukjent handling", 400);
  const nei = async (t: string) => { await d.logg({ skjerm: s.id, navn: s.navn, handling: inn.handling, svar: t }); throw new Avvist(t, 429); };
  const time = d.naa() - 3_600_000;
  if (k.aapner && (await d.antall(Object.keys(KOMMANDOER).filter((x) => KOMMANDOER[x].aapner), time)) >= TAK_AAPNE) await nei("Åpnet for mange ganger den siste timen");
  if ((await d.antall(Object.keys(KOMMANDOER), time)) >= TAK_ALT) await nei("For mange kommandoer den siste timen");
  let svar = k.svar, ok = true;
  try { await d.kall(k.domene, k.tjeneste, enhet); } catch { svar = "Svarer ikke"; ok = false; }
  await d.logg({ skjerm: s.id, navn: s.navn, handling: inn.handling, svar });
  await d.sett(s.id);
  const tilstand = ok ? (await d.tilstander().catch(() => [])).find((x) => x.entity_id === enhet)?.state ?? null : null;
  return { svar, tilstand, ok };
}

/** En ny skjerm ber om å få styre bilen. Vinduet er åpent i to minutter, for én skjerm om gangen. */
export async function nySkjerm(d: Dor, inn: any, o: Oppsett, tilfeldig = (n: number) => crypto.getRandomValues(new Uint32Array(1))[0] % n) {
  const { skjerm, navn, nokkel } = inn ?? {};
  if (typeof skjerm !== "string" || typeof nokkel !== "string" || typeof navn !== "string" || !navn.trim()) throw new Avvist("Mangler nøkkel", 400);
  let id = ""; try { if (b64(nokkel).length === 64) id = await skjermId(nokkel); } catch { /* ugyldig */ }
  if (!id || id !== skjerm) throw new Avvist("Nøkkelen stemmer ikke", 400);
  if (await d.skjerm(id)) return { godkjent: true };
  if (!o.knapper?.length) throw new Avvist("Ingen knapp er satt opp hjemme", 503);
  const sto = await d.venter();
  if (sto && sto.id !== id && d.naa() - Date.parse(sto.startet) < VINDU) throw new Avvist(`«${sto.navn}» venter på godkjenning nå. Prøv igjen om to minutter`, 409);
  if ((await d.antall(["ny skjerm"], d.naa() - 86_400_000)) >= TAK_NYE) throw new Avvist("For mange forsøk i dag", 429);
  const k = o.knapper[tilfeldig(o.knapper.length)], n = tilfeldig(k.enheter.length);
  await d.settVenter({ id, navn: navn.trim().slice(0, 60), nokkel, knapp: k.enheter[n] });
  await d.logg({ skjerm: id, navn: navn.trim().slice(0, 60), handling: "ny skjerm", svar: "Venter på knappen" });
  return { godkjent: false, tekst: k.tekst.replace("#", String(n + 1)), til: d.naa() + VINDU };
}

/** Er knappen holdt inne etter at vinduet åpnet? Bare et langt trykk teller, så vanlig bruk av bryteren ikke godkjenner noe. */
export async function godkjenn(d: Dor, inn: any): Promise<{ godkjent: boolean }> {
  const v = await d.venter();
  await sjekk(d, inn, v && v.id === inn?.skjerm ? v : null);
  if (inn.handling !== "godkjenn") throw new Avvist("Ukjent handling", 400);
  const fra = Date.parse(v!.startet);
  if (!(d.naa() - fra < VINDU)) { await d.settVenter(null); throw new Avvist("Tiden er ute. Prøv igjen"); }
  const e = (await d.tilstander()).find((x) => x.entity_id === v!.knapp), t = Date.parse(e?.state ?? "");
  if (!e || isNaN(t) || t <= fra || t > d.naa() + 5000 || !/^long_/.test(String(e.attributes?.event_type ?? ""))) return { godkjent: false };
  await d.godkjenn(v!);
  await d.logg({ skjerm: v!.id, navn: v!.navn, handling: "godkjent", svar: "Skjermen kan styre bilen" });
  return { godkjent: true };
}
