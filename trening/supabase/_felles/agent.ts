// Felles for dørene byggejobbene har inn i databasen (vaner-agent og trening-agent), 22.12.2026.
import { feilTekst } from "./live.ts";

// deno-lint-ignore no-explicit-any
type Db = any;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

/** Bare ekte id-er: én feilskrevet id fikk før hele merkingen til å feile etter at svaret var sendt. */
export function gyldigeIder(v: unknown): string[] {
  return Array.isArray(v) ? [...new Set(v.map((x) => String(x).toLowerCase()).filter((x) => UUID.test(x)))] : [];
}

/** Fast id per kjøring og tekst, så leveringen kan kjøres på nytt uten at hun får samme beskjed én gang til. */
export async function svarId(...deler: string[]): Promise<string> {
  const b = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(deler.join("|"))))].map((x) => x.toString(16).padStart(2, "0")).join("");
  return `${b.slice(0, 8)}-${b.slice(8, 12)}-5${b.slice(13, 16)}-8${b.slice(17, 20)}-${b.slice(20, 32)}`;
}

/**
 * Legger svaret i chatten. Gir false når hun alt har det: samme kjøring sendte det før (leveringen kjørt på nytt), eller den
 * nyeste meldingen i tråden er nøyaktig den samme og ulest (en delvis levering fulgt av resten ga to like «ny oppdatering»).
 */
export async function leggInnSvar(admin: Db, tabell: string, hvem: { user_id: string; app?: string }, tekst: string, knapp: string | null, kjoring: string): Promise<boolean> {
  let q = admin.from(tabell).select("rolle, tekst, lest").eq("user_id", hvem.user_id);
  if (hvem.app) q = q.eq("app", hvem.app);
  const { data: sist, error } = await q.order("opprettet", { ascending: false }).limit(1).maybeSingle();
  if (error) throw error;
  if (sist && sist.rolle === "claude" && sist.lest === false && sist.tekst === tekst) return false;
  const id = await svarId(kjoring, hvem.user_id, hvem.app ?? "vaner", tekst);
  const { error: e } = await admin.from(tabell).insert({ id, ...hvem, rolle: "claude", tekst, knapp, status: "behandlet" });
  if (e?.code === "23505") return false;
  if (e) throw e;
  return true;
}

const tabellFor = (app: string) => app === "vaner" ? "vaner_meldinger" : "trening_meldinger";

/**
 * Ønsker fra chatten i en av de andre appene (Tor 15.12.2026). De ser ut som vanlige meldinger med onske: true og fra_app.
 * Fra 22.12.2026 følger bildene og det Claude lovet (feltet «lovet») med; før så byggejobben bare teksten.
 */
export async function hentOnsker(admin: Db, apper: string[], brukere: string[]) {
  const { data, error } = await admin.from("elisabeth_onsker").select("id, user_id, app, fra_app, tekst, oppgave, opprettet, meldinger, lovet")
    .eq("status", "ny").in("app", apper).in("user_id", brukere).order("opprettet");
  if (error) throw error;
  const ut = [];
  for (const { meldinger, ...o } of data ?? []) {
    const bilder = await bildeIder(admin, { ...o, meldinger });
    ut.push({ ...o, skjerm: null, versjon: null, har_bilde: bilder.length > 0, antall_bilder: bilder.length, onske: true });
  }
  return ut;
}

async function bildeIder(admin: Db, o: { user_id: string; fra_app: string; meldinger: string[] | null }): Promise<string[]> {
  if (!o.meldinger?.length) return [];
  const { data, error } = await admin.from(tabellFor(o.fra_app)).select("id").in("id", o.meldinger).eq("user_id", o.user_id).eq("har_bilde", true).order("opprettet");
  if (error) throw error;
  return (data ?? []).map((m: { id: string }) => m.id);
}

/** Bildet til en melding, eller bilde nr. n (0 = første) til et ønske fra en annen app. */
export async function hentBilde(admin: Db, tabell: string, id: unknown, nr: unknown, apper: string[], brukere: string[]): Promise<string | null> {
  const [uid] = gyldigeIder([id]);
  if (!uid) return null;
  const { data } = await admin.from(tabell).select("bilde").eq("id", uid).in("user_id", brukere).maybeSingle();
  if (data) return data.bilde ?? null;
  const { data: o } = await admin.from("elisabeth_onsker").select("user_id, fra_app, meldinger").eq("id", uid).in("app", apper).in("user_id", brukere).maybeSingle();
  if (!o) return null;
  const kilde = (await bildeIder(admin, o))[Number(nr) || 0];
  if (!kilde) return null;
  const { data: b } = await admin.from(tabellFor(o.fra_app)).select("bilde").eq("id", kilde).eq("user_id", o.user_id).maybeSingle();
  return b?.bilde ?? null;
}

/** Kaster ved feil: før ble den bare logget, ønsket sto som «ny», og det ble bygget og meldt én gang til. */
export async function onskerBehandlet(admin: Db, uid: string, ids: string[], apper: string[]) {
  if (!ids.length) return;
  const { error } = await admin.from("elisabeth_onsker").update({ status: "behandlet" }).in("id", ids).eq("user_id", uid).in("app", apper);
  if (error) throw error;
}

/** Deler av dataene hennes som ville forsvunnet: alt på toppnivå skal være med tilbake. */
export function mangledeDeler(gammel: unknown, ny: Record<string, unknown>): string[] {
  return Object.keys((gammel ?? {}) as Record<string, unknown>).filter((k) => !(k in ny));
}
export { feilTekst };
