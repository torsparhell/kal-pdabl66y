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
import { oppdateringTekst } from "./felles.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const REPO_ID = "1439429489"; // torsparhell/kal-pdabl66y (fast selv om repoet eller kontoen bytter navn)
const WORKFLOW = "/.github/workflows/trening-claude.yml";
const APPER = ["loft", "hard75"];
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
  const { data } = await admin.from("trening_meldinger")
    .select("id, user_id, app, tekst, oppgave, skjerm, versjon, opprettet, har_bilde")
    .eq("rolle", "bruker").eq("status", "ny").in("user_id", ok).order("opprettet");
  // Ønsker fra chatten i en av hennes andre apper (Tor 15.12.2026, tabellen elisabeth_onsker). De ser ut som vanlige
  // meldinger med onske: true og fra_app; svar/behandlet med id-ene merker dem. Svaret havner i denne appens chat.
  const { data: onsker } = await admin.from("elisabeth_onsker").select("id, user_id, app, fra_app, tekst, oppgave, opprettet")
    .eq("status", "ny").in("app", APPER).in("user_id", ok).order("opprettet");
  const fra = (onsker ?? []).map((o) => ({ ...o, skjerm: null, versjon: null, har_bilde: false, onske: true }));
  return [...(data ?? []), ...fra].sort((x, y) => String(x.opprettet).localeCompare(String(y.opprettet)));
}

async function onskerBehandlet(uid: string, ids: unknown[]) {
  if (!ids.length) return;
  const { error } = await admin.from("elisabeth_onsker").update({ status: "behandlet" }).in("id", ids).eq("user_id", uid).in("app", APPER);
  if (error) console.error("elisabeth_onsker", error);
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
        ({ payload: claims } = await jwtVerify(jwt, JWKS, { issuer: "https://token.actions.githubusercontent.com", audience: "trening-agent" }));
      } catch { return svar(401, { feil: "Ugyldig OIDC-token" }); }
      const wf = String(claims.workflow_ref ?? "").split("@")[0];
      if (String(claims.repository_id) !== REPO_ID || claims.ref !== "refs/heads/main" || !wf.endsWith(WORKFLOW)) {
        return svar(403, { feil: "Feil repo, gren eller workflow" });
      }
      const nokkel = crypto.randomUUID() + crypto.randomUUID();
      await admin.from("vaner_oppsett").upsert({
        nokkel: "trening:agent_nokkel",
        verdi: JSON.stringify({ sha: await sha256(nokkel), utloper: Date.now() + GYLDIG_MS, kjoring: claims.run_id }),
        oppdatert: new Date().toISOString(),
      });
      return svar(200, { nokkel, antall: (await ventende()).length });
    }

    // 2) Alt annet krever engangsnøkkelen.
    const { data: rad } = await admin.from("vaner_oppsett").select("verdi").eq("nokkel", "trening:agent_nokkel").maybeSingle();
    const lagret = rad ? JSON.parse(rad.verdi) : null;
    const gitt = req.headers.get("x-vaner-nokkel") ?? "";
    if (!lagret || !gitt || Date.now() > lagret.utloper || (await sha256(gitt)) !== lagret.sha) {
      return svar(401, { feil: "Ugyldig eller utløpt nøkkel" });
    }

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
        return svar(200, { meldinger, traader, ctx: ctx?.tekst ?? "", det_appen_har });
      }
      case "bilde": {
        const { data } = await admin.from("trening_meldinger").select("bilde").eq("id", inn.id).in("user_id", await tillatte()).maybeSingle();
        return svar(200, { bilde: data?.bilde ?? null });
      }
      case "svar": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        const app = String(inn.app ?? "");
        if (!APPER.includes(app)) return svar(400, { feil: "app mangler (loft eller hard75)" });
        let tekst = String(inn.tekst ?? "").trim();
        let knapp: string | null = null;
        // Ny versjon bygget (Tor 03.12.2026): bare «ny oppdatering – hent den», aldri hva som er nytt.
        // Det får hun i patchnotes-boblen når versjonen er installert.
        const ny = String(inn.ny_versjon ?? "").trim();
        if (/^\d+(\.\d+)*$/.test(ny)) {
          await admin.from("vaner_oppsett").upsert({ nokkel: `${app}:siste_versjon`, verdi: ny, oppdatert: new Date().toISOString() });
          ({ tekst, knapp } = oppdateringTekst(app === "loft" ? "Løft" : "75 Hard"));
        }
        if (!tekst || tekst.length > 4000) return svar(400, { feil: "Tekst mangler eller er for lang" });
        const { error: e1 } = await admin.from("trening_meldinger").insert({ user_id: inn.user_id, app, rolle: "claude", tekst, knapp, status: "behandlet" });
        if (e1) throw e1;
        const ids = Array.isArray(inn.ids) ? inn.ids : [];
        if (ids.length) {
          await admin.from("trening_meldinger").update({ status: "behandlet" })
            .in("id", ids).eq("user_id", inn.user_id).eq("rolle", "bruker");
          await onskerBehandlet(inn.user_id, ids);
        }
        return svar(200, { ok: true });
      }
      case "behandlet": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        await admin.from("trening_meldinger").update({ status: "behandlet" })
          .in("id", Array.isArray(inn.ids) ? inn.ids : []).eq("user_id", inn.user_id).eq("rolle", "bruker");
        await onskerBehandlet(inn.user_id, Array.isArray(inn.ids) ? inn.ids : []);
        return svar(200, { ok: true });
      }
      case "ctx": {
        const linje = String(inn.linje ?? "").trim();
        if (!linje || linje.length > 600) return svar(400, { feil: "Linje mangler eller er for lang" });
        const { data } = await admin.from("ctx").select("tekst").eq("id", "p-elisabeth-trening").maybeSingle();
        if (!data) return svar(404, { feil: "Fant ikke p-elisabeth-trening" });
        await admin.from("ctx").update({ tekst: `${data.tekst}\n${linje}`, oppdatert: new Date().toISOString().slice(0, 10) }).eq("id", "p-elisabeth-trening");
        return svar(200, { ok: true });
      }
      case "godkjenning": {
        // Tor 14.12.2026: ingen oppgaver i Tors gjøreliste for Elisabeths apper. Logges bare.
        console.log("godkjenning (ikke lagt i gjørelista):", String(inn.tittel ?? "").slice(0, 200));
        return svar(200, { ok: true, logget: true });
      }
      case "data_hent": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        if (!APPER.includes(String(inn.app))) return svar(400, { feil: "app mangler" });
        const { data } = await admin.from("trening_data").select("data, oppdatert").eq("user_id", inn.user_id).eq("app", inn.app).maybeSingle();
        return svar(200, data ?? { data: null });
      }
      case "data_lagre": {
        if (!(await vanerBruker(inn.user_id))) return svar(400, { feil: "Ikke en Vaner-konto" });
        if (typeof inn.data !== "object" || inn.data === null) return svar(400, { feil: "data må være JSON" });
        if (!APPER.includes(String(inn.app))) return svar(400, { feil: "app mangler" });
        const { error } = await admin.from("trening_data").update({ data: inn.data, oppdatert: new Date().toISOString() }).eq("user_id", inn.user_id).eq("app", inn.app);
        if (error) throw error;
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
    console.error(e);
    return svar(500, { feil: "Noe gikk galt" });
  }
});
