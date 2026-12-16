// brev-google-tilgang: kort Google-tilgangsnøkkel (1 time) til Gmail-kontoene i Brev for Windows (kontosynk, Tor 16.12.2026).
// Den langvarige Google-nøkkelen ligger i Vault (lagt inn av Ekte push på iPhone) og forlater aldri serveren.
// Bare Tor (is_owner()). Inn: { "konto_id": "<uuid>" }. Ut: { "access_token": "...", "expires_in": 3599 }.
import { createClient } from "npm:@supabase/supabase-js@2";

// Samme Google-klient som iPhone-appen (og brev-push): nøkkelen er laget av den, og fornyes med den
const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const serverFeil = { feil: "server_feil", melding: "Fikk ikke hentet Google-innloggingen. Prøv igjen om litt." };
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const tjeneste = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
    });
    const { data: eier } = await bruker.rpc("is_owner");
    if (eier !== true) return svar(403, { feil: "Bare for Tor" });

    const { konto_id } = await req.json().catch(() => ({}));
    if (typeof konto_id !== "string" || !/^[0-9a-f-]{36}$/i.test(konto_id)) return svar(400, { feil: "konto_id mangler" });

    const { data: refresh, error } = await tjeneste.rpc("brev_google_hemmelighet", { p_konto: konto_id });
    if (error) {
      // Rå feil bare i loggen; Windows-appen viser «melding» (feiljakt 16.12.2026)
      console.error("brev-google-tilgang: databasen", error);
      return svar(500, serverFeil);
    }
    if (!refresh) return svar(404, { feil: "ingen_innlogging", melding: "Kontoen har ingen Google-innlogging på serveren. Åpne Brev på iPhone med Ekte push på." });

    const r = await fetch("https://oauth2.googleapis.com/token", {
      signal: AbortSignal.timeout(20000),
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: refresh as string, grant_type: "refresh_token" }),
    });
    const j = await r.json().catch(() => ({}));
    if (!j.access_token) {
      const utgatt = j.error === "invalid_grant";
      return svar(utgatt ? 401 : 502, {
        feil: utgatt ? "google_utgatt" : "google_feil",
        melding: utgatt
          ? "Google-innloggingen har gått ut. Logg inn med Google på nytt for kontoen i Brev på iPhone."
          : "Google svarte med feil (" + (j.error ?? r.status) + ").",
      });
    }
    return svar(200, { access_token: j.access_token, expires_in: j.expires_in ?? 3599 });
  } catch (e) {
    console.error("brev-google-tilgang", e);
    return svar(500, serverFeil);
  }
});
