// Edge-funksjonen «vaner-agent» i Supabase-prosjektet gjoreliste (verify_jwt = false).
// Kopi av det som er deployet. Endrer du den her, deploy på nytt med deploy_edge_function.
//
// Den eneste døra byggejobben i GitHub Actions (.github/workflows/vaner-claude.yml) har inn i databasen.
// Jobben har ingen Supabase-nøkkel. Den beviser hvem den er med GitHubs OIDC-token («start»), og får da en
// engangsnøkkel som varer i 3 timer. Med den kan den bare gjøre det som står under: lese og svare i Vaner-chatten,
// lese/rette vaner_data for Vaner-kontoer, legge til en linje i ctx p-vaner, legge en godkjenningsoppgave
// i gjørelista og oppdatere beskrivelsen av appen. Ingen andre tabeller.
//
// 03.12.2026 (Tor): Når byggejobben har laget en ny versjon (ny_versjon i «svar»), får Elisabeth bare beskjed om
// at det finnes en ny oppdatering og en knapp for å hente den – aldri hva som er nytt før det er installert.
import { createClient } from "npm:@supabase/supabase-js@2";
import { createRemoteJWKSet, jwtVerify } from "npm:jose@5";
import { oppdateringTekst } from "../_felles/versjon.ts";
// Første Vaner-versjon med knappen «Hent oppdateringen» under Claude-meldinger (knapp = 'oppdater').
const KNAPP_FRA = "0.6.5";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const REPO_ID = "1439429489"; // torsparhell/kal-pdabl66y (fast selv om repoet eller kontoen bytter navn)
const WORKFLOW = "/.github/workflows/vaner-claude.yml";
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
  const { data } = await admin.from("vaner_meldinger")
    .select("id, user_id, tekst, oppgave, skjerm, versjon, opprettet, har_bilde")
    .eq("rolle", "bruker").eq("status", "ny").in("user_id", ok).order("opprettet");
  // Ønsker fra chatten i en av hennes andre apper (Tor 15.12.2026, tabellen elisabeth_onsker). De ser ut som vanlige
  // meldinger med onske: true og fra_app; svar/behandlet med id-ene merker dem. Svaret havner i denne appens chat.
  const { data: onsker } = await admin.from("elisabeth_onsker").select("id, user_id, app, fra_app, tekst, oppgave, opprettet")
    .eq("status", "ny").in("app", ["vaner"]).in("user_id", ok).order("opprettet");
  const fra = (onsker ?? []).map((o) => ({ ...o, skjerm: null, versjon: null, har_bilde: false, onske: true }));
  return [...(data ?? []), ...fra].sort((x, y) => String(x.opprettet).localeCompare(String(y.opprettet)));
}

async function onskerBehandlet(uid: string, ids: unknown[]) {
  if (!ids.length) return;
  const { error } = await admin.from("elisabeth_onsker").update({ status: "behandlet" }).in("id", ids).eq("user_id", uid).in("app", ["vaner"]);
  if (error) console.error("elisabeth_onsker", error);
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
  let inn: Record<string, any>;
  try { inn = await req.json(); } catch { return svar(400, { feil: "Ugyldig forespørsel" }); }
  try {
    // 1) Start: bevis med GitHub OIDC, få engangsnøkkel.
    if (inn.handling === "start") {
      const jwt = req.headers.get("x-github-oidc") ?? "";
      let claims: Record<string, any>;
      try {
        ({ payload: claims } = await jwtVerify(jwt, JWKS, { issuer: "https://token.actions.githubusercontent.com", audience: "vaner-agent" }));
      } catch { return svar(401, { feil: "Ugyldig OIDC-token" }); }
      const wf = String(claims.workflow_ref ?? "").split("@")[0];
      if (String(claims.repository_id) !== REPO_ID || claims.ref !== "refs/heads/main" || !wf.endsWith(WORKFLOW)) {
        return svar(403, { feil: "Feil repo, gren eller workflow" });
      }
      const nokkel = crypto.randomUUID() + crypto.randomUUID();
      await admin.from("vaner_oppsett").upsert({
        nokkel: "agent_nokkel",
        verdi: JSON.stringify({ sha: await sha256(nokkel), utloper: Date.now() + GYLDIG_MS, kjoring: claims.run_id }),
        oppdatert: new Date().toISOString(),
      });
      return svar(200, { nokkel, antall: (await ventende()).length });
    }

    // 2) Alt annet krever engangsnøkkelen.
    const { data: rad } = await admin.from("vaner_oppsett").select("verdi").eq("nokkel", "agent_nokkel").maybeSingle();
    const lagret = rad ? JSON.parse(rad.verdi) : null;
    const gitt = req.headers.get("x-vaner-nokkel") ?? "";
    if (!lagret || !gitt || Date.now() > lagret.utloper || (await sha256(gitt)) !== lagret.sha) {
      return svar(401, { feil: "Ugyldig eller utløpt nøkkel" });
    }

    switch (inn.handling) {
      case "ventende": {
        const meldinger = await ventende();
        const traader: Record<string, unknown[]> = {};
        for (const uid of [...new Set(meldinger.map((m) => m.user_id))]) {
          const { data } = await admin.from("vaner_meldinger").select("id, rolle, tekst, oppgave, status, skjerm, har_bilde, opprettet")
            .eq("user_id", uid).order("opprettet", { ascending: false }).limit(30);
          traader[uid] = (data ?? []).reverse();
        }
        const { data: ctx } = await admin.from("ctx").select("tekst").eq("id", "p-vaner").maybeSingle();
        const { data: besk } = await admin.from("vaner_oppsett").select("verdi").eq("nokkel", "det_appen_har").maybeSingle();
        return svar(200, { meldinger, traader, ctx_p_vaner: utenGamleFeil(ctx?.tekst ?? ""), det_appen_har: besk?.verdi ?? "" });
      }
      case "bilde": {
        const { data } = await admin.from("vaner_meldinger").select("bilde").eq("id", inn.id).in("user_id", await tillatte()).maybeSingle();
        return svar(200, { bilde: data?.bilde ?? null });
      }
      case "svar": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        let tekst = String(inn.tekst ?? "").trim();
        let knapp: string | null = null;
        // Ny versjon bygget (Tor 03.12.2026): bare «ny oppdatering – hent den», aldri hva som er nytt.
        // Det får hun i patchnotes-boblen når versjonen er installert.
        const ny = String(inn.ny_versjon ?? "").trim();
        if (/^\d+(\.\d+)*$/.test(ny)) {
          await admin.from("vaner_oppsett").upsert({ nokkel: "siste_versjon", verdi: ny, oppdatert: new Date().toISOString() });
          const { data: sist } = await admin.from("vaner_meldinger").select("versjon").eq("user_id", inn.user_id)
            .eq("rolle", "bruker").not("versjon", "is", null).order("opprettet", { ascending: false }).limit(1).maybeSingle();
          ({ tekst, knapp } = oppdateringTekst("Vaner", sist?.versjon ?? null, KNAPP_FRA));
        }
        if (!tekst || tekst.length > 4000) return svar(400, { feil: "Tekst mangler eller er for lang" });
        const { error: e1 } = await admin.from("vaner_meldinger").insert({ user_id: inn.user_id, rolle: "claude", tekst, knapp, status: "behandlet" });
        if (e1) throw e1;
        const ids = Array.isArray(inn.ids) ? inn.ids : [];
        if (ids.length) {
          const { error: e2 } = await admin.from("vaner_meldinger").update({ status: "behandlet" })
            .in("id", ids).eq("user_id", inn.user_id).eq("rolle", "bruker");
          if (e2) throw e2;
          await onskerBehandlet(inn.user_id, ids);
        }
        return svar(200, { ok: true });
      }
      case "behandlet": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        await admin.from("vaner_meldinger").update({ status: "behandlet" })
          .in("id", Array.isArray(inn.ids) ? inn.ids : []).eq("user_id", inn.user_id).eq("rolle", "bruker");
        await onskerBehandlet(inn.user_id, Array.isArray(inn.ids) ? inn.ids : []);
        return svar(200, { ok: true });
      }
      case "ctx": {
        const linje = String(inn.linje ?? "").trim();
        if (!linje || linje.length > 600) return svar(400, { feil: "Linje mangler eller er for lang" });
        // Én SQL-setning med linjeskift, som trening-agent: samtidige kall overskriver ikke hverandre (22.12.2026).
        const { data: ok, error: eCtx } = await admin.rpc("ctx_legg_til", { p_id: "p-vaner", p_linje: linje });
        if (eCtx) throw eCtx;
        if (!ok) return svar(404, { feil: "Fant ikke p-vaner" });
        return svar(200, { ok: true });
      }
      case "godkjenning": {
        const kort = String(inn.kort ?? "").toLowerCase().replace(/[^a-z0-9-]/g, "-").slice(0, 40);
        const tittel = String(inn.tittel ?? "").trim().slice(0, 200);
        const hva = String(inn.hva ?? "").trim().slice(0, 2000);
        if (!kort || !tittel || !hva) return svar(400, { feil: "kort, tittel og hva må fylles ut" });
        await admin.from("tasks").upsert({
          id: `vaner-godkjenn-${kort}`, t: `Godkjenn for Vaner: ${tittel}`, w: hva, p: "meg", c: "Mobil",
          m: 5, i: 1, d: new Date().toISOString().slice(0, 10), done: false, origin: "claude",
        }, { onConflict: "id", ignoreDuplicates: true });
        return svar(200, { ok: true });
      }
      case "data_hent": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        const { data } = await admin.from("vaner_data").select("data, oppdatert").eq("user_id", inn.user_id).maybeSingle();
        return svar(200, data ?? { data: null });
      }
      case "data_lagre": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        if (typeof inn.data !== "object" || inn.data === null || Array.isArray(inn.data)) return svar(400, { feil: "data må være et JSON-objekt" });
        // Formen sjekkes, så tom eller feil JSON aldri erstatter vanene hennes (gk 21.12.2026, funn vaner-4).
        if (!Array.isArray((inn.data as any).vaner)) return svar(400, { feil: "data.vaner mangler – send hele vaner_data-objektet fra data_hent" });
        // Bare hvis kontoen ikke er endret siden data_hent (send med «oppdatert» derfra).
        // Hver melding kan bare rette data én gang (22.12.2026): stopper leveringen, kjører byggejobben på nytt, og da ble
        // den samme rettingen forsøkt om igjen hver gang (poeng 21.12). Raden er også sikkerhetskopien for akkurat denne rettingen.
        const mid = String(inn.melding_id ?? "").toLowerCase();
        if (!/^[0-9a-f-]{36}$/.test(mid)) return svar(400, { feil: "melding_id mangler – send med id-en til meldingen hun ba om rettingen i" });
        const rettetNokkel = `data_rettet:${mid}`;
        const { data: rettet } = await admin.from("vaner_oppsett").select("oppdatert, verdi").eq("nokkel", rettetNokkel).maybeSingle();
        // Samme kjøring kan rette mer (hun ba om to rettinger i én melding); bare et NYTT forsøk stoppes.
        let rettetKjoring: unknown = null;
        try { rettetKjoring = JSON.parse(rettet?.verdi ?? "{}").kjoring ?? null; } catch { /* gammel rad */ }
        const sammeKjoring = rettetKjoring != null && String(rettetKjoring) === String(lagret.kjoring);
        if (rettet && !sammeKjoring) return svar(409, { feil: `allerede rettet for denne meldingen (${rettet.oppdatert}). Ikke gjør det igjen.` });
        const forrige = String(inn.oppdatert ?? "");
        if (!forrige) return svar(400, { feil: "oppdatert mangler – send med «oppdatert» fra data_hent" });
        const { data: gammel } = await admin.from("vaner_data").select("data, oppdatert").eq("user_id", inn.user_id).maybeSingle();
        if (!gammel || gammel.oppdatert !== forrige) return svar(409, { feil: "Kontoen er endret siden data_hent. Hent på nytt og prøv igjen." });
        // Sikkerhetskopi før endringen.
        await admin.from("vaner_oppsett").upsert({ nokkel: "data_for_agent", verdi: JSON.stringify({ user_id: inn.user_id, data: gammel.data, oppdatert: gammel.oppdatert }), oppdatert: new Date().toISOString() });
        const { data: rader, error } = await admin.from("vaner_data").update({ data: inn.data, oppdatert: new Date().toISOString() })
          .eq("user_id", inn.user_id).eq("oppdatert", forrige).select("user_id");
        if (error) throw error;
        if (!rader?.length) return svar(409, { feil: "Kontoen er endret siden data_hent. Hent på nytt og prøv igjen." });
        // Første sikkerhetskopi beholdes når samme kjøring retter mer.
        const { error: eMerk } = sammeKjoring ? { error: null } : await admin.from("vaner_oppsett").upsert({ nokkel: rettetNokkel, verdi: JSON.stringify({ kjoring: lagret.kjoring, user_id: inn.user_id, data: gammel.data, oppdatert: gammel.oppdatert }), oppdatert: new Date().toISOString() });
        if (eMerk) console.error("data_rettet", eMerk);
        return svar(200, { ok: true });
      }
      case "beskrivelse": {
        const tekst = String(inn.tekst ?? "").trim();
        if (tekst.length < 50 || tekst.length > 6000) return svar(400, { feil: "Beskrivelsen må være 50–6000 tegn" });
        await admin.from("vaner_oppsett").upsert({ nokkel: "det_appen_har", verdi: tekst, oppdatert: new Date().toISOString() });
        return svar(200, { ok: true });
      }
      case "slutt": {
        await admin.from("vaner_oppsett").delete().eq("nokkel", "agent_nokkel");
        return svar(200, { ok: true });
      }
      default:
        return svar(400, { feil: "Ukjent handling" });
    }
  } catch (e) {
    console.error(e);
    return svar(500, { feil: "Noe gikk galt" });
  }
});
