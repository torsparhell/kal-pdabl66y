// Skallene vakta ser etter (31.12.2026): er den tomme appen på main, og har Google bekreftet den i intern testing? Først da kan den gis bort.
// Testerlista kan ikke leses herfra (Google har ingen vei for det), så den meldes av den som huket den av (elisabeth_skall_testere).
type Skall = { nokkel: string; pakke: string; opprettet: string; kode: boolean; i_testing: boolean; testere: boolean };
type Gh = (sti: string, init?: RequestInit) => Promise<Response>;
// deno-lint-ignore no-explicit-any
type Db = any;
const MAKS_SENDINGER = 3, TIME = 3600e3;

async function fil(gh: Gh, sti: string, ref = "main"): Promise<string | null> {
  const r = await gh(`contents/${sti}?ref=${ref}`);
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`contents ${r.status}`);
  return new TextDecoder().decode(Uint8Array.from(atob(String((await r.json()).content ?? "").replace(/\s/g, "")), (c) => c.charCodeAt(0)));
}

/** Sann når koden på main er den TOMME appen for riktig pakke, og byggeoppsettet sender til den samme pakka. */
export async function tomtSkall(gh: Gh, s: Skall): Promise<boolean> {
  const [g, m, w] = await Promise.all([fil(gh, `${s.nokkel}-android/app/build.gradle.kts`), fil(gh, `${s.nokkel}-android/app/src/main/java/no/sparhell/${s.nokkel}/MainActivity.kt`), fil(gh, `.github/workflows/${s.nokkel}-android.yml`)]);
  return !!g?.includes(`applicationId = "${s.pakke}"`) && /\btomApp\s*=\s*true/.test(m ?? "") && !!w && new RegExp(`packageName: ${s.pakke.replaceAll(".", "\\.")}\\s*$`, "m").test(w);
}

type Kjoring = { id: number; status: string; conclusion: string | null; display_title: string; created_at: string; updated_at: string; head_sha: string };
/** Sendingene til Google Play etter et tidspunkt, nyeste først. */
async function sendinger(gh: Gh, nokkel: string, etter: string): Promise<Kjoring[]> {
  const r = await gh(`actions/workflows/${nokkel}-android.yml/runs?event=workflow_dispatch&per_page=10`);
  if (!r.ok) throw new Error(`runs ${r.status}`);
  return (((await r.json()).workflow_runs ?? []) as Kjoring[]).filter((x) => x.display_title?.endsWith("Google Play") && Date.parse(x.created_at) > Date.parse(etter));
}
/** Grønt er ikke nok: steget der Google selv svarer at utgaven ligger der, må være kjørt. */
async function bekreftet(gh: Gh, x: Kjoring): Promise<boolean> {
  if (x.conclusion !== "success") return false;
  const j = await gh(`actions/runs/${x.id}/jobs`);
  return j.ok && ((await j.json()).jobs ?? []).some((y: { steps?: { name: string; conclusion: string }[] }) => y.steps?.some((z) => z.name === "Se at utgaven ligger i intern testing" && z.conclusion === "success"));
}

/** «ute»: Google bekreftet den etter at skallet ble laget. «gaar»: et bygg er i gang. «nei»: ingenting ennå. */
async function sending(gh: Gh, s: Skall): Promise<"ute" | "gaar" | "nei"> {
  const runs = await sendinger(gh, s.nokkel, s.opprettet);
  if (runs.some((x) => x.status !== "completed")) return "gaar";
  for (const x of runs.filter((y) => y.conclusion === "success").slice(0, 2)) if (await bekreftet(gh, x)) return "ute";
  return "nei";
}

/** Én runde. `logg` er vaktas hukommelse. Gir det som ble gjort. */
export async function seEtterSkall(db: Db, gh: Gh, logg: Record<string, unknown>): Promise<string[]> {
  const gjort: string[] = [], { data, error } = await db.rpc("elisabeth_skall_status");
  if (error) throw new Error(`skall ${error.code}`);
  const alle = (data?.gjor_ferdig ?? []) as Skall[];
  for (const k of Object.keys(logg)) if (k.startsWith("skall:") && !alle.some((s) => k === `skall:${s.nokkel}`)) delete logg[k];
  for (const s of alle) {
    if (s.kode && s.i_testing) continue;
    try {
      const kode = await tomtSkall(gh, s);
      const ute = kode ? await sending(gh, s) : "nei";
      if ((kode && !s.kode) || ute === "ute") {
        const { data: st, error: e } = await db.rpc("elisabeth_skall_sett", { p_nokkel: s.nokkel, p_kode: kode, p_testing: ute === "ute" });
        if (e) throw new Error(`sett ${e.code}`);
        gjort.push(`${s.nokkel}: ${st}`);
      }
      // Den tomme appen sendes av seg selv når appen alt finnes i Google Play: et overtatt skall, eller når lenken er lagt inn.
      if (!kode || ute !== "nei" || !(s.pakke.startsWith("no.sparhell.app") || s.testere)) continue;
      const for_ = ((logg[`skall:${s.nokkel}`] as number[]) ?? []);
      if (for_.length >= MAKS_SENDINGER) { await db.rpc("elisabeth_vakt_sak", { p_sak: `sending:${s.nokkel}`, p_melding: `Den tomme appen ${s.nokkel} kom ikke til intern testing etter ${MAKS_SENDINGER} forsøk. Se kjøringene av ${s.nokkel}-android.yml.` }); continue; }
      if (for_.length && Date.now() - Math.max(...for_) < TIME) continue;
      const d = await gh(`actions/workflows/${s.nokkel}-android.yml/dispatches`, { method: "POST", body: JSON.stringify({ ref: "main", inputs: { send: "true" } }), headers: { "content-type": "application/json" } });
      if (!d.ok) throw new Error(`start ${d.status}`);
      logg[`skall:${s.nokkel}`] = [...for_, Date.now()]; gjort.push(`${s.nokkel}: sendes`);
    } catch (e) { console.error("skall", s.nokkel, e instanceof Error ? e.message : "ukjent"); }
  }
  return gjort;
}

/**
 * Skallet skal hete det hun valgte (Tor 31.12.2026). Bestillingen starter skall-navn.yml selv. Her ses det at den ble grønn, og den startes igjen når den
 * ikke ble det, når bestillingen fikk skallet senere, eller når hun har byttet navn. Navnet står i tittelen på kjøringen, så et gammelt navn aldri teller.
 */
export async function seEtterNavn(db: Db, gh: Gh, apper: { nokkel: string; navn: string; bestilt: string; navn_mangler?: boolean }[]): Promise<string[]> {
  const gjort: string[] = [], alle = apper.filter((a) => a.navn_mangler);
  if (!alle.length) return gjort;
  const r = await gh("actions/workflows/skall-navn.yml/runs?per_page=50");
  if (!r.ok) throw new Error(`navn ${r.status}`);
  const runs = ((await r.json()).workflow_runs ?? []) as { status: string; conclusion: string | null; display_title: string; created_at: string }[];
  for (const a of alle) {
    const mine = runs.filter((x) => x.display_title === `Navn ${a.nokkel}: ${a.navn}` && Date.parse(x.created_at) > Date.parse(a.bestilt)), feilet = mine.filter((x) => x.status === "completed" && x.conclusion !== "success");
    if (mine.some((x) => x.conclusion === "success")) {
      const { error } = await db.rpc("elisabeth_app_navn_byttet", { p_app: a.nokkel, p_navn: a.navn });
      if (error) throw new Error(`navn ${error.code}`);
      await db.rpc("elisabeth_vakt_sak", { p_sak: `navn:${a.nokkel}`, p_melding: null });
      gjort.push(`${a.nokkel}: navn satt`);
    } else if (mine.length > feilet.length) continue; // kjører nå
    else if (feilet.length >= MAKS_SENDINGER) await db.rpc("elisabeth_vakt_sak", { p_sak: `navn:${a.nokkel}`, p_melding: `Skallet ${a.nokkel} fikk ikke navnet hun valgte etter ${MAKS_SENDINGER} forsøk. Se kjøringene av skall-navn.yml.` });
    else {
      const d = await gh("actions/workflows/skall-navn.yml/dispatches", { method: "POST", body: JSON.stringify({ ref: "main", inputs: { app: a.nokkel, navn: a.navn } }), headers: { "content-type": "application/json" } });
      if (!d.ok) throw new Error(`navn start ${d.status}`);
      gjort.push(`${a.nokkel}: navn startet`);
    }
  }
  return gjort;
}

type Bestilt = { nokkel: string; eier: string; bestilt: string; levert: string | null; lenke: string | null; lenke_mangler?: boolean; innhold_sendt?: string | null; ny_flyt?: boolean };
/** Utgaven med innhold som ligger i Google Play, eller null. Ser på koden den ble bygget av, ikke på main slik den er nå. */
export async function innholdUte(gh: Gh, a: { nokkel: string; bestilt: string }): Promise<{ id: number; ferdig: number; versjon: string } | null> {
  for (const x of (await sendinger(gh, a.nokkel, a.bestilt)).filter((y) => y.conclusion === "success").slice(0, 3)) {
    const m = await fil(gh, `${a.nokkel}-android/app/src/main/java/no/sparhell/${a.nokkel}/MainActivity.kt`, x.head_sha);
    if (!m || /\btomApp\s*=\s*true/.test(m) || !await bekreftet(gh, x)) continue;
    const v = (await fil(gh, `${a.nokkel}-android/app/build.gradle.kts`, x.head_sha))?.match(/versionName = "([0-9.]+)"/)?.[1] ?? "";
    return { id: x.id, ferdig: Date.parse(x.updated_at), versjon: v };
  }
  return null;
}

/**
 * Innholdet kom fra en chat, ikke fra byggejobben (Tor 31.12.2026): hun skal ha samme melding og varsel. Er det meldt (elisabeth_innhold_klart), går den med en
 * gang Google har utgaven. Glemte chatten å si fra, går den en halvtime etter: da er byggejobben for lengst ferdig med å si fra om sine egne.
 */
export async function seEtterInnhold(db: Db, gh: Gh, apper: Bestilt[], lever: (uid: string, app: string, kjoring: string) => Promise<unknown>): Promise<string[]> {
  const gjort: string[] = [];
  for (const a of apper) {
    if (a.levert || !a.lenke || !(a.innhold_sendt || a.ny_flyt)) continue;
    try {
      const u = await innholdUte(gh, a);
      if (!u || (!a.innhold_sendt && Date.now() - u.ferdig < 30 * 60_000)) continue;
      if (u.versjon) { const { error } = await db.from("vaner_oppsett").upsert({ nokkel: `${a.nokkel}:siste_versjon`, verdi: u.versjon, oppdatert: new Date().toISOString() }); if (error) throw error; }
      // Ønskene chatten har laget, lukkes før appen åpnes for byggejobben, så ingenting bygges en gang til. Nyere ønsker blir stående.
      if (a.innhold_sendt) { const { error } = await db.from("elisabeth_onsker").update({ status: "behandlet" }).eq("app", a.nokkel).eq("status", "ny").lt("opprettet", a.innhold_sendt); if (error) throw error; }
      await lever(a.eier, a.nokkel, `sendt:${u.id}`);
      const { error } = await db.from("elisabeth_apper").update({ klar: new Date().toISOString() }).eq("nokkel", a.nokkel).is("klar", null);
      if (error) throw error;
      gjort.push(`${a.nokkel}: innhold meldt`);
    } catch (e) { console.error("innhold", a.nokkel, e instanceof Error ? e.message : "ukjent"); }
  }
  return gjort;
}
