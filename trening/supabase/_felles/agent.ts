// Felles for dørene byggejobbene har inn i databasen (vaner-agent og trening-agent), 22.12.2026.
import { bestillNyApp, dispatch, kanBestille, type Utvalg, lastApper, lesNyeApper, NAVN, type NyApp, ordOmNyApp, type App } from "./apper.ts";
import { lukkForslag, sporrFraBygg } from "./ikonvalg.ts";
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
export async function leggInnSvar(admin: Db, tabell: string, hvem: { user_id: string; app?: string }, tekst: string, knapp: string | null, kjoring: string, varsel: string | null = null): Promise<boolean> {
  let q = admin.from(tabell).select("rolle, tekst, lest").eq("user_id", hvem.user_id);
  if (hvem.app) q = q.eq("app", hvem.app);
  const { data: sist, error } = await q.order("opprettet", { ascending: false }).limit(1).maybeSingle();
  if (error) throw error;
  if (sist && sist.rolle === "claude" && sist.lest === false && sist.tekst === tekst) return false;
  const id = await svarId(kjoring, hvem.user_id, hvem.app ?? "vaner", tekst);
  const { error: e } = await admin.from(tabell).insert({ id, ...hvem, rolle: "claude", tekst, knapp, status: "behandlet", ...(varsel ? { varsel } : {}) });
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

/**
 * Byggejobben fant en bestilling av en helt ny app i en melding (live-svaret feilet, eller lagringen gikk ikke). Hadde live-svaret alt bestilt
 * den, svares det med den samme appen. Teksten hentes her, så byggejobben ikke kan legge inn noe annet enn det hun skrev.
 */
export async function nyAppFraBygg(admin: Db, fraApp: App, uid: string, inn: Record<string, unknown>): Promise<{ status: number; svar: Record<string, unknown> }> {
  const [mid] = gyldigeIder([inn.id]), [ny] = lesNyeApper([inn]);
  if (!mid || !ny) return { status: 400, svar: { feil: "id (meldingen) og navn mangler" } };
  const { data: m, error } = await admin.from(tabellFor(fraApp)).select("id, tekst, oppgave, versjon").eq("id", mid).eq("user_id", uid).eq("rolle", "bruker").maybeSingle();
  if (error) throw error;
  if (!m) return { status: 404, svar: { feil: "Fant ikke meldingen. Ønsker fra en annen app er alt bestilt." } };
  if (m.oppgave) {
    const { data: gml, error: e } = await admin.from("elisabeth_onsker").select("app, meldinger").eq("user_id", uid).eq("fra_app", fraApp);
    if (e) throw e;
    const treff = (gml ?? []).find((o: { app: string; meldinger: string[] | null }) => /^e\d/.test(o.app) && o.meldinger?.includes(mid));
    if (treff) return { status: 200, svar: { ok: true, app: treff.app, fantes: true } };
  }
  const u = await lastApper(admin, uid);
  if (!kanBestille(u, fraApp, m.versjon)) return { status: 200, svar: { ok: false, av: true, feil: "Helt nye apper kan ikke bestilles fra denne chatten" } };
  // Hun skal ha valgt ikon før noe bestilles. Mangler noe, får byggejobben teksten hun skal ha, og chatten tar resten.
  let q = admin.from(tabellFor(fraApp)).select("rolle, tekst").eq("user_id", uid);
  if (fraApp !== "vaner") q = q.eq("app", fraApp);
  const { data: samtale, error: eS } = await q.order("opprettet", { ascending: false }).limit(30);
  if (eS) throw eS;
  const sporr = await sporrFraBygg(admin, uid, fraApp, ny, m.tekst, samtale ?? []);
  if (sporr) return { status: 200, svar: { ok: false, sporr } };
  const app = await bestillNyApp(admin, uid, fraApp, ny, ordOmNyApp([...(samtale ?? [])].reverse()), { meldinger: [mid], lovet: "" });
  if (app) await lukkForslag(admin, uid, fraApp);
  const lenke = app ? await sendLenker(admin, uid, fraApp, u, [app], [mid]) : false;
  return app ? { status: 200, svar: { ok: true, app, ...(lenke ? { lenke_sendt: true } : {}) } } : { status: 500, svar: { feil: "Bestillingen ble ikke lagret" } };
}

/** Lenken til den tomme appen, med varselet på telefonen («Lenken til … er klar», feltet varsel, SvarSjekk.kt). Teksten og id-en er like uansett hvem som sender (live-svaret, byggejobben eller vakta), så hun aldri får den to ganger. */
async function sendLenke(admin: Db, uid: string, fraApp: App, ny: NyApp): Promise<void> {
  const tekst = `Her er «${ny.navn}»: ${ny.lenke}\n\nÅpne lenken på telefonen, bli med som tester og installer appen derfra. Den kan se litt annerledes ut i Google Play første gang. Logg inn med den samme kontoen som i de andre appene.\n\nAppen lages nå. Når du åpner den, ser du hvor langt den er kommet, og du får varsel når den er klar.`;
  await leggInnSvar(admin, tabellFor(fraApp), fraApp === "vaner" ? { user_id: uid } : { user_id: uid, app: fraApp }, tekst, null, `lenke:${ny.nokkel}`, `Lenken til ${ny.navn} er klar. Trykk for å hente appen.`);
  // Først nå er den sendt (31.12.2026). Feilet det over, prøver vakta igjen om ti minutter.
  const { error } = await admin.from("elisabeth_apper").update({ lenke_sendt: new Date().toISOString() }).eq("nokkel", ny.nokkel).is("lenke_sendt", null);
  if (error) throw error;
}

/**
 * En tom app lå klar (23.12.2026): hun får lenken i en egen melding rett etter svaret, og byggejobben startes med en gang. `u` er lista slik den var
 * da svaret ble skrevet: lå det ingen klar da, sa svaret selv at lenken kommer senere. Tok noen den siste imens, sies det her.
 * Rett etter lenken får skallet navnet hun valgte, i Google Play og på telefonen (skall-navn.yml, Tor 31.12.2026). Lenken venter aldri på det.
 * Gikk det ikke å sende, eller venter bestillingen på et skall, sender vakta lenken (sendManglendeLenker).
 */
export async function sendLenker(admin: Db, uid: string, fraApp: App, u: Utvalg, bestilte: string[], meldinger: string[], startet = new Set<string>(["trening-claude.yml"]),
  start: (workflow: string) => Promise<void> = async () => {}): Promise<boolean> {
  if (!bestilte.length) return false;
  let sendt = false;
  try {
    const naa = await lastApper(admin, uid);
    for (const app of new Set(bestilte)) {
      const ny = naa.nye.find((n) => n.nokkel === app);
      if (!ny) continue;
      const klar = ny.klar && !!ny.lenke;
      if (klar) { if (ny.lenke_mangler) { await sendLenke(admin, uid, fraApp, ny); sendt = true; } if (ny.navn_mangler) await dispatch(admin, "skall-navn.yml", "skall-navn", { app, navn: ny.navn }); }
      else if (u.reserve) {
        await leggInnSvar(admin, tabellFor(fraApp), fraApp === "vaner" ? { user_id: uid } : { user_id: uid, app: fraApp },
          `Du får en lenke til «${ny.navn}» her når den kan installeres. Første gang tar det litt lenger enn en oppdatering, for appen må opprettes i Google Play først.`, null, `lenke:${app}:${meldinger.join(",")}`);
        sendt = true;
      }
      if (klar && !startet.has("trening-claude.yml")) { startet.add("trening-claude.yml"); await start("trening-claude.yml"); }
    }
  } catch (e) { console.error("lenke", feilTekst(e)); }
  return sendt;
}

/** Vakta: bestillinger som har fått skall, men der lenken ikke er kommet fram i chatten. Gir nøklene som nå er sendt. Venter tre minutter, så svaret hennes kommer først. */
export async function sendManglendeLenker(admin: Db): Promise<string[]> {
  const ut: string[] = [];
  for (const ny of (await lastApper(admin, null)).nye) {
    if (!ny.lenke_mangler || !ny.klar || !ny.lenke || ny.levert || ny.apnet || Date.now() - Date.parse(ny.bestilt) < 3 * 60_000) continue;
    try { await sendLenke(admin, ny.eier, ny.fra_app ?? "vaner", ny); ut.push(ny.nokkel); } catch (e) { console.error("lenke", ny.nokkel, feilTekst(e)); }
  }
  return ut;
}

/**
 * Første gang en bestilt app er ute, får hun lenken i chatten der hun ba om den – hun har jo ikke appen ennå. Gir null når det er en vanlig
 * oppdatering, ellers om beskjeden ble sendt nå. Har hun alt åpnet den tomme appen (elisabeth_app_status), kommer beskjeden i den nye appen i stedet,
 * med knappen til Google Play. Da gir telefonen varselet «Appen din er klar», som åpner Google Play (SvarSjekk). Har hun ikke åpnet den, kommer varselet fra appen hun bestilte i. Kjøringen huskes, så en ny levering av den samme kjøringen ikke gir en beskjed til.
 */
export async function forsteLevering(admin: Db, uid: string, app: App, kjoring: string): Promise<boolean | null> {
  const ny = (await lastApper(admin, uid)).nye.find((n) => n.nokkel === app);
  if (!ny || (ny.levert && ny.levert !== kjoring)) return null;
  const fra = ny.fra_app ?? "vaner";
  const sendt = ny.apnet ? await leggInnSvar(admin, "trening_meldinger", { user_id: uid, app },
    `${NAVN[app]} er klar! Hent den i Google Play, så kan du ta den i bruk. Vil du ha noe annerledes, er det bare å si det her.`, "oppdater", kjoring)
    : await leggInnSvar(admin, tabellFor(fra), fra === "vaner" ? { user_id: uid } : { user_id: uid, app: fra },
    `Den nye appen din, ${NAVN[app]}, er klar. Åpne lenken på telefonen, bli med som tester og installer den derfra: ${ny.lenke}\n\nDu logger inn med den samme kontoen som i de andre appene.`, null, kjoring, `${NAVN[app]} er klar. Trykk for å hente den.`);
  const { error } = await admin.from("elisabeth_apper").update({ levert: kjoring }).eq("nokkel", app);
  if (error) throw error;
  return sendt;
}

/** Deler av dataene hennes som ville forsvunnet: alt på toppnivå skal være med tilbake. */
export function mangledeDeler(gammel: unknown, ny: Record<string, unknown>): string[] {
  return Object.keys((gammel ?? {}) as Record<string, unknown>).filter((k) => !(k in ny));
}
export { feilTekst };
