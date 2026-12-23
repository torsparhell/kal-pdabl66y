// Felles for live-svarene vaner-claude og trening-claude (22.12.2026): låsen, hvilke meldinger som er ubesvart, bildene,
// tolkningen av svaret og nødstarten av byggejobben. Lå før som to kopier som hadde begynt å skille seg.
import { BARE_FASTE, dispatch, lesNyeApper, lesNyttNavn, loverNoeNytt, type App, type NyBestilling, type NyttNavn, type Utvalg } from "./apper.ts";
import { type IkonOnske, lesIkonOnske } from "./ikonvalg.ts";

// deno-lint-ignore no-explicit-any
type Db = any;

/** Feil uten innhold: databasens «details» kan gjengi hele raden (hennes ord), så bare kode og melding tas med. */
export function feilTekst(e: unknown): string {
  // deno-lint-ignore no-explicit-any
  const x = e as any;
  return `${x?.code ? `${x.code}: ` : ""}${String(x?.message ?? (typeof e === "string" ? e : "ukjent feil"))}`.slice(0, 300);
}

// Lås mot doble svar (feiljakt_funn 2026-12-07-gj-b38-04): «svarer:<uid>[:app]» i vaner_oppsett tas før Claude-kallet.
// 150 s er over det lengste ett kall kan ta (60 s Claude + GitHub), så låsen ikke går ut midt i. Verdien er eierens egen,
// så et kall som har brukt for lang tid, aldri fjerner låsen til det neste.
export const LAAS_MS = 150_000;
async function taLaas(admin: Db, n: string): Promise<string | null> {
  const eier = `${Date.now() + LAAS_MS}:${crypto.randomUUID()}`;
  const rad = () => ({ nokkel: n, verdi: eier, oppdatert: new Date().toISOString() });
  const { error } = await admin.from("vaner_oppsett").insert(rad());
  if (!error) return eier;
  if (error.code !== "23505") { console.error("lås", feilTekst(error)); return eier; } // ukjent feil: ikke stopp svaret
  const { data } = await admin.from("vaner_oppsett").delete().eq("nokkel", n)
    .lt("oppdatert", new Date(Date.now() - LAAS_MS).toISOString()).select("nokkel");
  if (!data?.length) return null;
  const { error: e2 } = await admin.from("vaner_oppsett").insert(rad());
  return e2 ? null : eier;
}
/** Skrev hun to meldinger tett: vent til det første svaret er ferdig (høyst 70 s), og svar så på det som er ubesvart da. */
export async function ventPaaLaas(admin: Db, n: string, forsok = 35, pauseMs = 2000): Promise<string | null> {
  let eier = await taLaas(admin, n);
  for (let i = 0; !eier && i < forsok; i++) { await new Promise((r) => setTimeout(r, pauseMs)); eier = await taLaas(admin, n); }
  return eier;
}
export async function slippLaas(admin: Db, n: string, eier: string) {
  const { error } = await admin.from("vaner_oppsett").delete().eq("nokkel", n).eq("verdi", eier);
  if (error) console.error("slipp lås", feilTekst(error));
}

export type Melding = { id: string; rolle: string; tekst: string; oppgave?: string | null; skjerm?: string | null; har_bilde?: boolean; status: string; versjon?: string | null; opprettet: string };

/**
 * Meldingene hun ikke har fått svar på: status «ny» uten oppgave (et svar setter alltid «behandlet» eller oppgave).
 * Før gjaldt «siste melding i tråden er hennes». Skrev hun nr. 2 mens nr. 1 ble besvart, lå svaret på nr. 1 sist i tråden,
 * og nr. 2 ble aldri besvart (22.12.2026). De ubesvarte legges sist, så samtalen alltid slutter med hennes ord.
 */
export function delTraad(trad: Melding[]): { samtale: Melding[]; ubesvart: Melding[] } {
  const erUbesvart = (m: Melding) => m.rolle === "bruker" && m.status === "ny" && !m.oppgave;
  const ubesvart = trad.filter(erUbesvart);
  return { samtale: [...trad.filter((m) => !erUbesvart(m)), ...ubesvart], ubesvart };
}

/** Bildene i de ubesvarte meldingene (de fire siste). Før ble bare bildet i den aller siste meldingen sett. */
export async function hentBilder(admin: Db, tabell: string, ubesvart: Melding[]): Promise<Map<string, string>> {
  const ids = ubesvart.filter((m) => m.har_bilde).slice(-4).map((m) => m.id);
  if (!ids.length) return new Map();
  const { data, error } = await admin.from(tabell).select("id, bilde").in("id", ids);
  if (error) console.error("bilde", feilTekst(error));
  return new Map((data ?? []).filter((b: { bilde: string | null }) => b.bilde).map((b: { id: string; bilde: string }) => [b.id, b.bilde]));
}

/** Samtalen slik API-et vil ha den: vekselvis, med bildet rett foran teksten det hører til. */
export function byggSamtale(samtale: Melding[], bilder: Map<string, string>, tid: (iso: string) => string): { role: string; content: unknown[] }[] {
  const msgs: { role: string; content: unknown[] }[] = [];
  for (const m of samtale) {
    const role = m.rolle === "claude" ? "assistant" : "user";
    // Tidspunkt på hennes meldinger (15.12.2026): uten det svarte live-Claude på timer gamle ting som om de var nye.
    const tekst = m.rolle === "bruker" ? `[${tid(m.opprettet)}]${m.skjerm ? ` [Skjerm: ${m.skjerm}]` : ""} ${m.tekst}` : m.tekst;
    const deler: unknown[] = [];
    const bilde = bilder.get(m.id);
    if (bilde) deler.push({ type: "image", source: { type: "base64", media_type: "image/jpeg", data: bilde } });
    deler.push({ type: "text", text: tekst });
    const forrige = msgs[msgs.length - 1];
    if (forrige && forrige.role === role) forrige.content.push(...deler); else msgs.push({ role, content: deler });
  }
  while (msgs.length && msgs[0].role !== "user") msgs.shift();
  return msgs;
}

export type Tolket = { svar: string; bygg: boolean; oppgave: string; apper: unknown; husk: unknown; nyeApper: NyBestilling[]; nyttNavn: NyttNavn[]; ikoner: IkonOnske | null; nyttIkon: { app: App; ikon: number }[] };
/** Leser verktøysvaret. Nye apper leses bare når hun kan bestille dem herfra. Mangler bare teksten, beholdes likevel «bygg» og oppgaven – før forsvant ønsket (22.12.2026). */
// deno-lint-ignore no-explicit-any
export function tolkSvar(j: any, u: Utvalg = BARE_FASTE, bestille = false): Tolket {
  // deno-lint-ignore no-explicit-any
  const v = (j?.content ?? []).find((c: any) => c.type === "tool_use")?.input ?? {};
  // deno-lint-ignore no-explicit-any
  let f: any = {};
  if (!v.svar) {
    // Reserve: tekst uten verktøy. Plukk ut JSON hvis den finnes, ellers bruk teksten uten kodeblokker.
    // deno-lint-ignore no-explicit-any
    const ut = (j?.content ?? []).filter((c: any) => c.type === "text").map((c: any) => c.text).join("").trim();
    const m = ut.match(/\{[\s\S]*"svar"[\s\S]*\}/);
    try { f = m ? JSON.parse(m[0]) : { svar: ut }; } catch { f = { svar: ut.replace(/```[\s\S]*?```/g, "").trim() }; }
  }
  const nyeApper = bestille ? lesNyeApper(v.nye_apper ?? f.nye_apper) : [], nyttNavn = lesNyttNavn(v.nytt_navn ?? f.nytt_navn, u);
  return {
    svar: String(v.svar || f.svar || "").trim(),
    bygg: (v.bygg ?? f.bygg) === true || nyeApper.length + nyttNavn.length > 0,
    oppgave: String(v.oppgave ?? f.oppgave ?? "").trim(),
    apper: v.apper ?? f.apper,
    husk: v.husk ?? f.husk,
    nyeApper,
    nyttNavn,
    ikoner: bestille ? lesIkonOnske(v.ikoner ?? f.ikoner) : null,
    // deno-lint-ignore no-explicit-any
    nyttIkon: bestille && Array.isArray(v.nytt_ikon) ? v.nytt_ikon.filter((x: any) => Number.isInteger(x?.ikon) && u.nye.some((n) => n.nokkel === x.app)) : [],
  };
}

// deno-lint-ignore no-explicit-any
const verktoysvar = (j: any): boolean => (j?.content ?? []).some((c: any) => c.type === "tool_use" && typeof c.input?.svar === "string" && c.input.svar.trim());
const PAA_VERKTOY = "(Fra systemet, ikke fra Elisabeth:) Svaret kom ikke fram. Gi det en gang til med verktøyet «svar», og sett «bygg» riktig.";
const PAA_LOFTE = "(Fra systemet, ikke fra Elisabeth:) Svaret er ikke vist ennå. Det høres ut som et løfte om å lage eller endre noe, men «bygg» er ikke true, og da blir ingenting laget. Gi hele svaret en gang til med verktøyet «svar». Ba hun om noe nytt som er klart nok, sett bygg=true og fyll ut «oppgave» og «apper». Handler det bare om noe som alt står i kø eller bygges, eller skal det ikke lages, la «bygg» være false og si det uten å love noe nytt.";

/**
 * Svaret må komme gjennom verktøyet, for bare der står det om noe skal bygges, og et løfte uten bygg=true blir aldri noe av (23.12.2026). Er noe av det
 * galt, spørres Claude én gang til, innenfor tiden appen venter. `kall` sender samtalen og gir svaret, eller null når det gikk galt.
 * null tilbake = vanlig tekst som lover noe, også andre gang: svaret skal ikke vises, og byggejobben tar meldingen.
 */
// deno-lint-ignore no-explicit-any
export async function dobbeltsjekk(j: any, msgs: { role: string; content: unknown[] }[], u: Utvalg, bestille: boolean, frist: number, kall: (m: unknown[], vent: number) => Promise<any | null>): Promise<Tolket | null> {
  const forste = tolkSvar(j, u, bestille), ok = verktoysvar(j);
  const lover = (t: Tolket) => !t.bygg && !t.ikoner && !t.nyttIkon.length && loverNoeNytt(t.svar);
  if (ok && !lover(forste)) return forste;
  const rest = frist - Date.now();
  let andre: Tolket | null = null, okAndre = false;
  if (rest > 8_000) {
    const paa = ok ? PAA_LOFTE : PAA_VERKTOY;
    // deno-lint-ignore no-explicit-any
    const bruk = (j?.content ?? []).filter((c: any) => c.type === "tool_use");
    // deno-lint-ignore no-explicit-any
    const svar = bruk.length ? bruk.map((c: any, i: number) => ({ type: "tool_result", tool_use_id: c.id, content: i ? "" : paa })) : [{ type: "text", text: paa }];
    const igjen = j?.content?.length ? [...msgs, { role: "assistant", content: j.content }, { role: "user", content: svar }]
      : [...msgs.slice(0, -1), { ...msgs[msgs.length - 1], content: [...(msgs[msgs.length - 1]?.content ?? []), ...svar] }];
    const j2 = await kall(igjen, rest).catch(() => null);
    okAndre = !!j2 && verktoysvar(j2);
    if (okAndre) andre = tolkSvar(j2, u, bestille);
  }
  if (andre) return andre;
  return !ok && lover(forste) ? null : forste;
}

/** Når live-svaret feiler: start byggejobben høyst én gang per 10 minutter, ikke for hver feil (gk 21.12.2026, funn vaner-10). */
export async function startByggVedFeil(admin: Db, jobb: "vaner" | "trening") {
  const nokkel = `${jobb}:sist_nodbygg`;
  const { data } = await admin.from("vaner_oppsett").select("oppdatert").eq("nokkel", nokkel).maybeSingle();
  if (data && Date.now() - Date.parse(data.oppdatert) < 10 * 60_000) return;
  await admin.from("vaner_oppsett").upsert({ nokkel, verdi: "", oppdatert: new Date().toISOString() });
  await dispatch(admin, `${jobb}-claude.yml`, `${jobb}-claude`);
}

/** Merker de ubesvarte: med oppgave (skal bygges) eller «behandlet». Ett nytt forsøk, så et ønske ikke blir hengende halvveis. */
export async function merk(admin: Db, tabell: string, ids: string[], felt: { oppgave: string } | { status: "behandlet" }) {
  if (!ids.length) return;
  for (let i = 0; i < 2; i++) {
    // Ønsker i kø (med oppgave) røres ikke – ellers forsvinner de før byggejobben henter dem.
    const { error } = await admin.from(tabell).update(felt).in("id", ids).is("oppgave", null);
    if (!error) return;
    console.error("merk", feilTekst(error));
  }
}
export type { App };
