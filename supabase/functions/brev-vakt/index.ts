// brev-vakt: kjøres hvert 5. minutt av pg_cron (jobben brev-vakt). Sier fra med et varsel når Brev-lytteren
// hjemme (Home Assistant-tillegget) er nede eller ikke lytter på alle innboksene, og når den er tilbake
// (Tor 2.12.2026). E-post kommer uansett: brev-push hvert minutt er reserven.
import { createClient } from "npm:@supabase/supabase-js@2";

// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
const _fetch = globalThis.fetch;
// deno-lint-ignore no-explicit-any
const fetch = (inn: any, init: RequestInit = {}) => _fetch(inn, { signal: AbortSignal.timeout(60000), ...init });

const TEAM_ID = "58JTXHRBED";
const TOPIC = "no.sparhell.brev";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

const b64url = (b: Uint8Array | string) =>
  btoa(typeof b === "string" ? b : String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

// Apple godtar høyst én ny token per 20 min; gjenbruk den i 40 min (som brev-push, gjennomgang 21.12.2026)
let apnsJwt: { jwt: string; laget: number } | null = null;
async function jwt(): Promise<string> {
  if (apnsJwt && Date.now() - apnsJwt.laget < 40 * 60 * 1000) return apnsJwt.jwt;
  const pem = (Deno.env.get("APNS_KEY_P8") ?? "").replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const nøkkel = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const hode = b64url(JSON.stringify({ alg: "ES256", kid: (Deno.env.get("APNS_KEY_ID") ?? "").trim() }));
  const krav = b64url(JSON.stringify({ iss: TEAM_ID, iat: Math.floor(Date.now() / 1000) }));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, nøkkel, new TextEncoder().encode(`${hode}.${krav}`)));
  apnsJwt = { jwt: `${hode}.${krav}.${b64url(sig)}`, laget: Date.now() };
  return apnsJwt.jwt;
}

Deno.serve(async (req) => {
  const nøkkel = (req.headers.get("x-brev-push") ?? "").trim();
  const { data, error } = await db.rpc("brev_vakt_sjekk", { p_nokkel: nøkkel });
  if (error) return new Response("nei", { status: 401 });
  const m = data?.melding;
  if (!m) return new Response(JSON.stringify({ ok: true }), { headers: { "content-type": "application/json" } });
  const token = await jwt();
  const svar: string[] = [];
  for (const enhet of (data.enheter ?? []) as string[]) {
    // Varselet sendes bare denne ene gangen (brev_vakt_sjekk har alt notert det som sagt fra): et nettglipp eller
    // 5xx fra Apple prøves derfor to ganger til, og én enhet som feiler stopper ikke de andre (feiljakt 13.12.2026)
    let r: Response | null = null;
    for (let forsok = 0; forsok < 3 && (!r || r.status >= 500); forsok++) {
      if (forsok) await new Promise((f) => setTimeout(f, 1500));
      try {
        r = await fetch(`https://api.push.apple.com/3/device/${enhet}`, {
          method: "POST",
          headers: { authorization: `bearer ${token}`, "apns-topic": TOPIC, "apns-push-type": "alert", "apns-priority": "10",
            "apns-collapse-id": "brev-vakt" },
          body: JSON.stringify({ aps: { alert: { title: m.tittel, body: m.tekst }, sound: "default", "thread-id": "brev" } }),
          signal: AbortSignal.timeout(15000),
        });
      } catch (e) { console.error("brev-vakt APNs", (e as Error).message); }
    }
    if (!r) { svar.push("ingen kontakt med Apple"); continue; }
    // Utdatert token (410 / BadDeviceToken): fjern enheten, som brev-push gjør (feiljakt b36-09)
    const tekst = r.ok ? "" : await r.text().catch(() => "");
    if (r.status === 410 || /BadDeviceToken|Unregistered|DeviceTokenNotForTopic/.test(tekst)) {
      await db.rpc("brev_push_fjern_enhet", { p_nokkel: nøkkel, p_token: enhet });
    }
    svar.push(`${r.status}${tekst ? " " + tekst.slice(0, 100) : ""}`);
  }
  return new Response(JSON.stringify({ sendt: m.tittel, svar }), { headers: { "content-type": "application/json" } });
});
