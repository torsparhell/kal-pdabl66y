// lokalki-push: varsel til Lokal KI på iPhone og Mac (Tor 1.1.2027). Kalles av PC-en med PC-nøkkelen.
// Inn: bare hendelsestype, en tilfeldig samtale-id, om den er inkognito, og ev. enheten som spurte. Teksten står HER,
// så ingenting fra en samtale kan havne hos Apple. APNs-nøklene er de samme som for Brev og Hjem.
import { createClient } from "npm:@supabase/supabase-js@2";

const TEAM_ID = "58JTXHRBED";
const TOPIC = "no.sparhell.ny1";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

// Samme nøkler som Varseltype i appen (ny1-ios/Delt/Motor/Varsler.swift)
const TEKST: Record<string, string> = {
  nett_godkjenning: "Modellen vil lese en nettside",
  nettsok_spor: "Et nettsøk venter på svar fra deg",
  forslag_klart: "Et forslag til endring er klart",
  kodejobb_trenger: "Kodejobben trenger deg",
  svar_klart: "Svaret er klart",
  bilde_klart: "Bildet er klart",
  kodejobb_ferdig: "Kodejobben er ferdig",
  nedlasting_ferdig: "Nedlastingen er ferdig",
  skrivevakt: "Skrivevakt: modellen skriver mye",
  strom: "Sunshine eller Parsec er tilkoblet",
  svar_feil: "Svaret eller lastingen feilet",
  modell_stoppet: "En modell stoppet av seg selv",
  nedlasting_stoppet: "En nedlasting stoppet",
  modell_klar: "Modellen er lastet og klar",
  modell_ut: "En modell er lastet ut",
  ny_utgave: "En ny utgave av Lokal KI er klar",
};

const b64url = (b: Uint8Array | string) =>
  btoa(typeof b === "string" ? b : String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

// Apple godtar høyst én ny token per 20 min; gjenbruk den i 40 min
let apnsJwt: { jwt: string; laget: number } | null = null;
async function jwt(): Promise<string> {
  if (apnsJwt && Date.now() - apnsJwt.laget < 40 * 60 * 1000) return apnsJwt.jwt;
  const pem = (Deno.env.get("APNS_KEY_P8") ?? "").replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const nokkel = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const hode = b64url(JSON.stringify({ alg: "ES256", kid: (Deno.env.get("APNS_KEY_ID") ?? "").trim() }));
  const krav = b64url(JSON.stringify({ iss: TEAM_ID, iat: Math.floor(Date.now() / 1000) }));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, nokkel, new TextEncoder().encode(`${hode}.${krav}`)));
  apnsJwt = { jwt: `${hode}.${krav}.${b64url(sig)}`, laget: Date.now() };
  return apnsJwt.jwt;
}

const svar = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return svar({ feil: "Bare POST" }, 405);
  const { p_nokkel, type, samtale, ink, enhet } = await req.json().catch(() => ({}));
  if (typeof p_nokkel !== "string" || p_nokkel.length < 20) return svar({ feil: "Ingen tilgang" }, 403);
  if (typeof type !== "string" || !Object.hasOwn(TEKST, type)) return svar({ feil: "Ukjent hendelse" }, 400);
  const id = typeof samtale === "string" && /^[a-z0-9-]{1,40}$/.test(samtale) ? samtale : null;
  const { data, error } = await db.rpc("lokalki_push_mottakere", {
    p_nokkel, p_type: type, p_ink: ink === true || (id?.startsWith("ink-") ?? false), p_enhet: typeof enhet === "string" ? enhet : null,
  });
  if (error) return svar({ feil: "Ingen tilgang" }, 403);
  const tokens = (data ?? []) as string[];
  if (!tokens.length) return svar({ sendt: 0 });

  const bearer = await jwt();
  let sendt = 0;
  const feil: string[] = [];
  for (const token of tokens) {
    const r = await fetch(`https://api.push.apple.com/3/device/${token}`, {
      method: "POST", signal: AbortSignal.timeout(15000),
      headers: {
        authorization: `bearer ${bearer}`, "apns-topic": TOPIC, "apns-push-type": "alert", "apns-priority": "10",
        "apns-collapse-id": `${type}-${id ?? ""}`.slice(0, 64),
      },
      body: JSON.stringify({ aps: { alert: { title: TEKST[type] }, sound: "default" }, type, ...(id ? { samtale: id } : {}) }),
    }).catch((e) => new Response(`feil ${(e as Error).name}`, { status: 599 }));
    if (r.ok) { sendt++; continue; }
    const t = await r.text();
    if (r.status === 410 || /BadDeviceToken|Unregistered|DeviceTokenNotForTopic/.test(t)) await db.rpc("lokalki_push_fjern", { p_nokkel, p_token: token });
    feil.push(`${r.status} ${t.slice(0, 100)}`);
  }
  return svar({ sendt, feil });
});
