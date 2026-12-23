// Edge-funksjonen «trening-agent» (kopi av vaner-agent, 14.12.2026) for byggejobben trening-claude.yml (Løft og 75 Hard).
// Ingen godkjenningsoppgaver til Tor: det er Elisabeths apper (Tor 14.12.2026).
// Opprinnelig fra «vaner-agent» i Supabase-prosjektet gjoreliste (verify_jwt = false).
// Kopi av det som er deployet. Endrer du den her, deploy på nytt med deploy_edge_function.
//
// Den eneste døra byggejobben i GitHub Actions (.github/workflows/vaner-claude.yml) har inn i databasen.
// Jobben har ingen Supabase-nøkkel. Den beviser hvem den er med GitHubs OIDC-token («start»), og får da en
// engangsnøkkel som varer i 3 timer. Med den kan den bare gjøre det som står under: lese og svare i Vaner-chatten,
// lese/rette trening_data for kontoen, legge til en linje i ctx p-elisabeth-trening, logge en godkjenning (aldri oppgave)
// i gjørelista og oppdatere beskrivelsen av appen. Ingen andre tabeller.
//
// 03.12.2026 (Tor): Når byggejobben har laget en ny versjon (ny_versjon i «svar»), får Elisabeth bare beskjed om
// at det finnes en ny oppdatering og en knapp for å hente den – aldri hva som er nytt før det er installert.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";
import { feilTekst, forsteLevering, gyldigeIder, hentBilde, hentOnsker, leggInnSvar, mangledeDeler, nyAppFraBygg, onskerBehandlet } from "../_felles/agent.ts";
import { byggPlass } from "../_felles/bygg.ts";
import { endreHusk, huskForBygg, lesHusk } from "../_felles/husk.ts";
import { ikonLevert, valgtIkon } from "../_felles/ikonvalg.ts";
import { aktivtRepo, EIER, fraRepo, REPOER } from "../_felles/repo.ts";
import { oppdateringTekst } from "../_felles/versjon.ts";
import { BARE_FASTE, harNyeApper, lastApper, NAVN, treningApper, type App } from "../_felles/apper.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const WORKFLOW = "/.github/workflows/trening-claude.yml";
// Symptomer kom til 21.12.2026: byggejobben kan svare og bygge ønsker der også (gk 21.12.2026, funn 2-01).
// Appene hun har bestilt selv (e1, e2 …) kommer fra databasen når de er opprettet i Google Play (lastApper, 23.12.2026).
let APPER = treningApper(BARE_FASTE), EIERE: Record<string, string> = {}, NYE = false;
async function hentApper() {
  const u = await lastApper(admin, null);
  APPER = treningApper(u); NYE = harNyeApper(u); EIERE = Object.fromEntries(u.nye.map((n) => [n.nokkel, n.eier]));
}
// Helsedata i Symptomer kan byggejobben aldri lese eller rette (data_hent/data_lagre).
const DATA_APPER = ["loft", "hard75"];

/** Feil lagres også i app_feil (bare teknisk tekst, aldri hennes data), så Claude finner dem (gk 21.12.2026). */
async function loggFeil(app: string, sted: string, melding: string) {
  const a = APPER.includes(app) ? app : "loft";
  await admin.from("app_feil").insert({ app: a, plattform: "android", sted: `edge:trening-agent:${sted}`, melding: melding.slice(0, 1000) }).then(() => {}, () => {});
}
const JWKS = createRemoteJWKSet(new URL("https://token.actions.githubusercontent.com/.well-known/jwks"));
const GYLDIG_MS = 3 * 3600e3;

const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

async function sha256(s: string) {
  const b = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

// Bare kontoene i vaner_oppsett.onske_brukere (Elisabeth) kan sende ønsker som bygges (Tor 30.11.2026).
async function tillatte(): Promise<string[]> {
  const { data } = await admin.from("vaner_oppsett").select("verdi").eq("nokkel", "onske_brukere").maybeSingle();
  try { return JSON.parse(data?.verdi ?? "[]"); } catch { return []; }
}

async function vanerBruker(id: string) {
  if (!/^[0-9a-f-]{36}$/.test(id ?? "")) return false;
  if (!(await tillatte()).includes(id)) return false;
  const { data } = await admin.auth.admin.getUserById(id);
  return !!data?.user?.app_metadata?.vaner;
}

async function ventende() {
  const ok = await tillatte();
  if (!ok.length) return [];
  const { data, error } = await admin.from("trening_meldinger")
    .select("id, user_id, app, tekst, oppgave, skjerm, versjon, opprettet, har_bilde")
    .eq("rolle", "bruker").eq("status", "ny").in("user_id", ok).order("opprettet");
  // En lesefeil skal gi rød jobb, ikke «ingenting venter».
  if (error) throw error;
  const fra = await hentOnsker(admin, APPER, ok);
  return [...(data ?? []), ...fra].sort((x, y) => String(x.opprettet).localeCompare(String(y.opprettet)));
}

/** Bare de siste BYGGFEIL-linjene sendes til byggeren (22.12.2026): notatet var blitt 12 000 tegn, mest gamle feil. */
function utenGamleFeil(t: string): string {
  const feil = [...t.matchAll(/[^\n]*BYGGFEIL[^\n]*Ønsket står som ny\.[^\n]*\n?/g)];
  let ut = t;
  for (const m of feil.slice(0, -3)) ut = ut.replace(m[0], "");
  return ut;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return svar(405, { feil: "Bare POST" });
  let inn: Record<string, any> = {};
  try { inn = await req.json(); } catch { return svar(400, { feil: "Ugyldig forespørsel" }); }
  try {
    // 1) Start: bevis med GitHub OIDC, få engangsnøkkel.
    if (inn.handling === "start") {
      const jwt = req.headers.get("x-github-oidc") ?? "";
      let claims: Record<string, any>;
      try {
        ({ payload: claims } = await jwtVerify(jwt, JWKS, { issuer: "https://token.actions.githubusercontent.com", audience: "trening-agent" }));
      } catch { return svar(401, { feil: "Ugyldig OIDC-token" }); }
      const repo = fraRepo(claims, WORKFLOW) ?? (inn.sjekk ? fraRepo(claims, "/.github/workflows/omkobling.yml") : null);
      if (!repo) return svar(403, { feil: "Feil repo, gren eller workflow" });
      // Bare repoet bryteren peker på, får bygge (22.12.2026). «sjekk» prøver veien hit uten å få nøkkel eller se noe.
      const aktivt = await aktivtRepo(admin);
      if (inn.sjekk) {
        const t = Deno.env.get("GITHUB_DISPATCH_TOKEN") ?? "", start: Record<string, number> = {};
        for (const n of Object.keys(REPOER)) {
          start[n] = await fetch(`https://api.github.com/repos/${EIER}/${n}/actions/workflows/trening-claude.yml/runs?per_page=1`, {
            headers: { Authorization: `Bearer ${t}`, Accept: "application/vnd.github+json", "User-Agent": "trening-agent" }, signal: AbortSignal.timeout(10_000),
          }).then((r) => r.status, () => 0);
        }
        return svar(200, { ok: true, repo, aktivt, start });
      }
      if (repo !== aktivt) return svar(409, { feil: `${repo} bygger ikke Elisabeths apper nå (det gjør ${aktivt})` });
      const nokkel = crypto.randomUUID() + crypto.randomUUID();
      await admin.from("vaner_oppsett").upsert({
        nokkel: "trening:agent_nokkel",
        verdi: JSON.stringify({ sha: await sha256(nokkel), utloper: Date.now() + GYLDIG_MS, kjoring: claims.run_id, repo }),
        oppdatert: new Date().toISOString(),
      });
      // Ble bryteren snudd akkurat nå? Da slippes nøkkelen, så to repoer aldri bygger det samme.
      if (await aktivtRepo(admin) !== repo) {
        await admin.from("vaner_oppsett").delete().eq("nokkel", "trening:agent_nokkel");
        return svar(409, { feil: "Byggingen ble flyttet til et annet repo" });
      }
      await hentApper();
      const antall = (await ventende()).length;
      // Nødbremsen (23.12.2026): jobben ser «ingenting venter» og avslutter grønt. Ønskene står, og vakta starter dem neste morgen.
      const plass = !antall || await byggPlass(admin, claims.run_id, "trening");
      return svar(200, { nokkel, antall: plass ? antall : 0, venter: plass ? 0 : antall, apper: APPER, nye_apper: NYE });
    }

    // Bryteren (omkobling.yml i elisabeth-apper, 22.12.2026): bytter repo i én databasekjøring, og nekter mens en byggejobb er i gang.
    if (inn.handling === "bytt_repo") {
      let c: Record<string, unknown>;
      try {
        ({ payload: c } = await jwtVerify(req.headers.get("x-github-oidc") ?? "", JWKS, { issuer: "https://token.actions.githubusercontent.com", audience: "trening-agent" }));
      } catch { return svar(401, { feil: "Ugyldig OIDC-token" }); }
      if (fraRepo(c, "/.github/workflows/omkobling.yml") !== "elisabeth-apper") return svar(403, { feil: "Feil repo, gren eller workflow" });
      const { data, error } = await admin.rpc("elisabeth_bytt_repo", { p_til: String(inn.til ?? ""), p_tving: inn.tving === true });
      if (error) throw error;
      return svar(data?.ok ? 200 : 409, data);
    }

    // 2) Alt annet krever engangsnøkkelen.
    const { data: rad } = await admin.from("vaner_oppsett").select("verdi").eq("nokkel", "trening:agent_nokkel").maybeSingle();
    const lagret = rad ? JSON.parse(rad.verdi) : null;
    const gitt = req.headers.get("x-vaner-nokkel") ?? "";
    if (!lagret || !gitt || Date.now() > lagret.utloper || (await sha256(gitt)) !== lagret.sha) {
      return svar(401, { feil: "Ugyldig eller utløpt nøkkel" });
    }

    await hentApper();
    const eier = EIERE[String(inn.app ?? "")];
    if (eier && inn.user_id && eier !== inn.user_id) return svar(400, { feil: "Appen tilhører en annen konto" });
    switch (inn.handling) {
      case "ventende": {
        const meldinger = await ventende();
        const traader: Record<string, unknown[]> = {};
        for (const k of [...new Set(meldinger.map((m) => `${m.user_id}|${m.app}`))]) {
          const [uid, app] = k.split("|");
          const { data } = await admin.from("trening_meldinger").select("id, app, rolle, tekst, oppgave, status, skjerm, har_bilde, opprettet")
            .eq("user_id", uid).eq("app", app).order("opprettet", { ascending: false }).limit(30);
          traader[k] = (data ?? []).reverse();
        }
        const { data: ctx } = await admin.from("ctx").select("tekst").eq("id", "p-elisabeth-trening").maybeSingle();
        const { data: besk } = await admin.from("vaner_oppsett").select("nokkel, verdi").in("nokkel", APPER.map((a) => `${a}:det_appen_har`));
        const det_appen_har = Object.fromEntries((besk ?? []).map((b) => [b.nokkel.split(":")[0], b.verdi]));
        return svar(200, { meldinger, traader, ctx: utenGamleFeil(ctx?.tekst ?? ""), det_appen_har,
          huskeliste: await huskForBygg(admin, Object.keys(traader).map((k) => ({ user_id: k.split("|")[0], app: k.split("|")[1] as App }))) });
      }
      case "bilde": {
        return svar(200, { bilde: await hentBilde(admin, "trening_meldinger", inn.id, inn.nr, APPER, await tillatte()) });
      }
      case "svar": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        const app = String(inn.app ?? "");
        if (!APPER.includes(app)) return svar(400, { feil: `app mangler (${APPER.join(", ")})` });
        let tekst = String(inn.tekst ?? "").trim();
        let knapp: string | null = null, forsteSendt: { sendt: boolean } | null = null;
        // Ny versjon bygget (Tor 03.12.2026): bare «ny oppdatering – hent den», aldri hva som er nytt.
        // Det får hun i patchnotes-boblen når versjonen er installert.
        const ny = String(inn.ny_versjon ?? "").trim();
        if (/^\d+(\.\d+)*$/.test(ny)) {
          const { error: eV } = await admin.from("vaner_oppsett").upsert({ nokkel: `${app}:siste_versjon`, verdi: ny, oppdatert: new Date().toISOString() });
          if (eV) throw eV;
          const forste = await forsteLevering(admin, inn.user_id, app, String(lagret.kjoring ?? gitt));
          if (/^e\d/.test(app)) await ikonLevert(admin, app, String(lagret.kjoring ?? gitt));
          if (forste !== null) forsteSendt = { sendt: forste };
          ({ tekst, knapp } = oppdateringTekst(NAVN[app as App]));
        }
        if (!tekst || tekst.length > 4000) return svar(400, { feil: "Tekst mangler eller er for lang" });
        // Kjøres leveringen på nytt, får hun ikke samme beskjed to ganger (22.12.2026).
        const sendt = forsteSendt ? forsteSendt.sendt : await leggInnSvar(admin, "trening_meldinger", { user_id: inn.user_id, app }, tekst, knapp, String(lagret.kjoring ?? gitt));
        const ids = gyldigeIder(inn.ids);
        if (ids.length) {
          // Sjekk feilen: ellers blir meldingen stående som «ny» og kan få svar to ganger (gk 21.12.2026, funn 2-06).
          const { error: e2 } = await admin.from("trening_meldinger").update({ status: "behandlet" })
            .in("id", ids).eq("user_id", inn.user_id).eq("app", app).eq("rolle", "bruker");
          if (e2) throw e2;
          await onskerBehandlet(admin, inn.user_id, ids, [app]);
          // Valg som nå er bygget inn i appen (numrene fra byggeren): de går ut først når lista er full.
          const bygget = ny && lesHusk({ bygget: inn.husk_bygget });
          if (bygget) await endreHusk(admin, inn.user_id, app as App, bygget);
        }
        return svar(200, { ok: true, sendt });
      }
      case "behandlet": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        const ids = gyldigeIder(inn.ids);
        let q = admin.from("trening_meldinger").update({ status: "behandlet" })
          .in("id", ids).eq("user_id", inn.user_id).eq("rolle", "bruker");
        if (APPER.includes(String(inn.app ?? ""))) q = q.eq("app", String(inn.app));
        const { error: e3 } = await q;
        if (e3) throw e3;
        await onskerBehandlet(admin, inn.user_id, ids, APPER.includes(String(inn.app ?? "")) ? [String(inn.app)] : APPER);
        return svar(200, { ok: true });
      }
      case "husk": {
        // Byggejobben ser lista i «ventende» og kan føre et valg live-svaret ikke rakk. Svaret er bare om det gikk.
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        if (!APPER.includes(String(inn.app ?? ""))) return svar(400, { feil: `app mangler (${APPER.join(", ")})` });
        const p = lesHusk(inn.husk);
        if (!p) return svar(400, { feil: "husk mangler (legg_til, glem, glem_alt eller bygget)" });
        return (await endreHusk(admin, inn.user_id, inn.app as App, p)) ? svar(200, { ok: true }) : svar(500, { feil: "Huskelista ble ikke endret" });
      }
      case "ny_app": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        if (!APPER.includes(String(inn.app ?? ""))) return svar(400, { feil: "app mangler (appen meldingen er skrevet i)" });
        const n = await nyAppFraBygg(admin, inn.app as App, inn.user_id, inn);
        return svar(n.status, n.svar);
      }
      case "ikon": {
        // Ikonet hun valgte da hun bestilte appen (23.12.2026). null = ikke noe å kontrollere (tegningen sviktet, eller ikonet er alt levert).
        if (!APPER.includes(String(inn.app ?? ""))) return svar(400, { feil: "app mangler" });
        return svar(200, { ikon: /^e\d/.test(String(inn.app)) ? await valgtIkon(admin, String(inn.app), String(lagret.kjoring ?? gitt)) : null });
      }
      case "steg": {
        // Hvor langt første utgave av en app hun har bestilt, er kommet. Vises i den tomme appen (elisabeth_app_status). Er den levert, endres ingenting.
        const app = String(inn.app ?? ""), steg = String(inn.steg ?? "");
        if (!/^e\d/.test(app) || !APPER.includes(app) || !["lages", "kontroll", "sendes"].includes(steg)) return svar(400, { feil: "app (e1 …) eller steg mangler" });
        const { error } = await admin.from("elisabeth_apper").update({ steg }).eq("nokkel", app).is("levert", null);
        if (error) throw error;
        return svar(200, { ok: true });
      }
      case "navn_i_play": {
        // Byggejobben har byttet navnet i Google Play (trening/ny-app/play_navn.py).
        const app = String(inn.app ?? ""), navn = String(inn.navn ?? "").trim();
        if (!/^e\d/.test(app) || !APPER.includes(app) || !navn || navn.length > 30) return svar(400, { feil: "app (e1 …) eller navn mangler" });
        const { error } = await admin.rpc("elisabeth_app_navn_byttet", { p_app: app, p_navn: navn });
        if (error) throw error;
        return svar(200, { ok: true });
      }
      case "ctx": {
        const linje = String(inn.linje ?? "").trim();
        if (!linje || linje.length > 600) return svar(400, { feil: "Linje mangler eller er for lang" });
        // Legges til i én SQL-setning (ctx_legg_til), så to samtidige kall ikke overskriver hverandre (gk 21.12.2026, funn 2-09).
        const { data: ok, error } = await admin.rpc("ctx_legg_til", { p_id: "p-elisabeth-trening", p_linje: linje });
        if (error) throw error;
        if (!ok) return svar(404, { feil: "Fant ikke p-elisabeth-trening" });
        return svar(200, { ok: true });
      }
      case "godkjenning": {
        // Tor 14.12.2026: ingen oppgaver i Tors gjøreliste for Elisabeths apper. Logges bare.
        console.log("godkjenning (ikke lagt i gjørelista)"); // aldri teksten: den kan gjengi ordene hennes
        return svar(200, { ok: true, logget: true });
      }
      case "data_hent": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        if (!DATA_APPER.includes(String(inn.app))) return svar(400, { feil: "app mangler (loft eller hard75 – helsedata i Symptomer leses aldri)" });
        const { data } = await admin.from("trening_data").select("data, oppdatert").eq("user_id", inn.user_id).eq("app", inn.app).maybeSingle();
        return svar(200, data ?? { data: null });
      }
      case "data_lagre": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        if (typeof inn.data !== "object" || inn.data === null || Array.isArray(inn.data)) return svar(400, { feil: "data må være et JSON-objekt" });
        if (!DATA_APPER.includes(String(inn.app))) return svar(400, { feil: "app mangler (loft eller hard75)" });
        // Bare hvis kontoen ikke er endret siden data_hent (send med «oppdatert» derfra), ellers kan det hun har
        // logget i mellomtiden bli overskrevet (gk 21.12.2026, funn 2-02).
        // Hver melding kan bare rette data én gang (22.12.2026): stopper leveringen, kjører byggejobben på nytt, og da ble
        // den samme rettingen forsøkt om igjen hver gang (poeng 21.12). Raden er også sikkerhetskopien for akkurat denne rettingen.
        const mid = String(inn.melding_id ?? "").toLowerCase();
        if (!/^[0-9a-f-]{36}$/.test(mid)) return svar(400, { feil: "melding_id mangler – send med id-en til meldingen hun ba om rettingen i" });
        const rettetNokkel = `${inn.app}:data_rettet:${mid}`;
        const { data: rettet } = await admin.from("vaner_oppsett").select("oppdatert, verdi").eq("nokkel", rettetNokkel).maybeSingle();
        // Samme kjøring kan rette mer (hun ba om to rettinger i én melding); bare et NYTT forsøk stoppes.
        let rettetKjoring: unknown = null;
        try { rettetKjoring = JSON.parse(rettet?.verdi ?? "{}").kjoring ?? null; } catch { /* gammel rad */ }
        const sammeKjoring = rettetKjoring != null && String(rettetKjoring) === String(lagret.kjoring);
        if (rettet && !sammeKjoring) return svar(409, { feil: `allerede rettet for denne meldingen (${rettet.oppdatert}). Ikke gjør det igjen.` });
        const forrige = String(inn.oppdatert ?? "");
        if (!forrige) return svar(400, { feil: "oppdatert mangler – send med «oppdatert» fra data_hent" });
        const { data: gammel } = await admin.from("trening_data").select("data, oppdatert").eq("user_id", inn.user_id).eq("app", inn.app).maybeSingle();
        if (!gammel || gammel.oppdatert !== forrige) return svar(409, { feil: "Kontoen er endret siden data_hent. Hent på nytt og prøv igjen." });
        const borte = mangledeDeler(gammel.data, inn.data);
        if (borte.length) return svar(400, { feil: `Deler av dataene mangler (${borte.join(", ")}) – send hele objektet fra data_hent` });
        // Sikkerhetskopi før endringen.
        const { error: eKopi } = await admin.from("vaner_oppsett").upsert({ nokkel: `${inn.app}:data_for_agent`, verdi: JSON.stringify({ user_id: inn.user_id, data: gammel.data, oppdatert: gammel.oppdatert }), oppdatert: new Date().toISOString() });
        if (eKopi) throw eKopi;
        const { data: rader, error } = await admin.from("trening_data").update({ data: inn.data, oppdatert: new Date().toISOString() })
          .eq("user_id", inn.user_id).eq("app", inn.app).eq("oppdatert", forrige).select("app");
        if (error) throw error;
        if (!rader?.length) return svar(409, { feil: "Kontoen er endret siden data_hent. Hent på nytt og prøv igjen." });
        // Første sikkerhetskopi beholdes når samme kjøring retter mer.
        const { error: eMerk } = sammeKjoring ? { error: null } : await admin.from("vaner_oppsett").upsert({ nokkel: rettetNokkel, verdi: JSON.stringify({ kjoring: lagret.kjoring, user_id: inn.user_id, data: gammel.data, oppdatert: gammel.oppdatert }), oppdatert: new Date().toISOString() });
        if (eMerk) console.error("data_rettet", feilTekst(eMerk));
        return svar(200, { ok: true });
      }
      case "beskrivelse": {
        const tekst = String(inn.tekst ?? "").trim();
        if (tekst.length < 50 || tekst.length > 6000) return svar(400, { feil: "Beskrivelsen må være 50–6000 tegn" });
        if (!APPER.includes(String(inn.app))) return svar(400, { feil: "app mangler" });
        await admin.from("vaner_oppsett").upsert({ nokkel: `${inn.app}:det_appen_har`, verdi: tekst, oppdatert: new Date().toISOString() });
        return svar(200, { ok: true });
      }
      case "slutt": {
        await admin.from("vaner_oppsett").delete().eq("nokkel", "trening:agent_nokkel");
        return svar(200, { ok: true });
      }
      default:
        return svar(400, { feil: "Ukjent handling" });
    }
  } catch (e) {
    const m = feilTekst(e);
    console.error(m);
    await loggFeil(String(inn?.app ?? ""), String(inn?.handling ?? "?"), m);
    return svar(500, { feil: `trening-agent feilet (${String(inn?.handling ?? "?")}): ${m.slice(0, 200)}` });
  }
});
