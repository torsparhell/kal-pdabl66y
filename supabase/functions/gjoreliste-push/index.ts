// gjoreliste-push: morgenhilsenen fra Gjøreliste-appen (Tor 9.12.2026).
// BRIEF-kjøringen (06:41) skriver gjoreliste_morgenhilsen; triggeren kaller denne med dato.
// APNs-nøklene er de samme som for Brev og Hjem.
import { createClient } from "npm:@supabase/supabase-js@2";

// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
const _fetch = globalThis.fetch;
// deno-lint-ignore no-explicit-any
const fetch = (inn: any, init: RequestInit = {}) => _fetch(inn, { signal: AbortSignal.timeout(60000), ...init });

const TEAM_ID = "58JTXHRBED";
const TOPIC = "no.sparhell.gjoreliste";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

const b64url = (b: Uint8Array | string) =>
  btoa(typeof b === "string" ? b : String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

async function jwt(): Promise<string> {
  const pem = (Deno.env.get("APNS_KEY_P8") ?? "").replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const nøkkel = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const hode = b64url(JSON.stringify({ alg: "ES256", kid: (Deno.env.get("APNS_KEY_ID") ?? "").trim() }));
  const krav = b64url(JSON.stringify({ iss: TEAM_ID, iat: Math.floor(Date.now() / 1000) }));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, nøkkel, new TextEncoder().encode(`${hode}.${krav}`)));
  return `${hode}.${krav}.${b64url(sig)}`;
}

Deno.serve(async (req) => {
  const nøkkel = (req.headers.get("x-gjoreliste-push") ?? "").trim();
  const { data: ok } = await db.rpc("gjoreliste_push_sjekk", { p_nokkel: nøkkel });
  if (ok !== true) return new Response("nei", { status: 401 });
  const { dato, stille, varsel, merke } = await req.json();

  // Varsel fra live-løpet (epost-live, 17.12.2026): et nytt gjøremål som må gjøres i dag eller i morgen.
  if (varsel?.tekst) {
    const { data: enheter } = await db.from("gjoreliste_push_enheter").select("token");
    if (!enheter?.length) return new Response("ingen enheter");
    const token = await jwt();
    const resultat: string[] = [];
    for (const e of enheter) {
      const r = await fetch(`https://api.push.apple.com/3/device/${e.token}`, {
        method: "POST",
        headers: { authorization: `bearer ${token}`, "apns-topic": TOPIC, "apns-push-type": "alert", "apns-priority": "10" },
        body: JSON.stringify({ aps: { alert: { title: String(varsel.tittel ?? "Gjøreliste").slice(0, 80), body: String(varsel.tekst).slice(0, 300) },
          sound: "default", "thread-id": "live" }, task_id: varsel.task_id ?? null }),
      });
      if (r.ok) resultat.push("ok");
      else {
        const t = await r.text();
        if (r.status === 410 || /BadDeviceToken|Unregistered|DeviceTokenNotForTopic/.test(t)) {
          await db.from("gjoreliste_push_enheter").delete().eq("token", e.token);
          continue;
        }
        resultat.push(`${r.status} ${t}`);
      }
      // Tallet på ikonet rett fra serveren (Tor 17.12.2026): iOS vekker ikke alltid appen på stille push
      // (appen sveipet bort, strømsparing), men et rent merke-varsel – uten tekst og lyd – settes alltid.
      if (typeof merke === "number") {
        const m = await fetch(`https://api.push.apple.com/3/device/${e.token}`, {
          method: "POST",
          headers: {
            authorization: `bearer ${token}`, "apns-topic": TOPIC, "apns-push-type": "alert",
            "apns-priority": "5", "apns-collapse-id": "merke",
          },
          body: JSON.stringify({ aps: { badge: Math.max(0, Math.round(merke)) } }),
        });
        resultat.push(m.ok ? `merke ${merke}` : `merke ${m.status} ${await m.text()}`);
      }
    }
    return new Response(JSON.stringify(resultat), { headers: { "content-type": "application/json" } });
  }

  // Stille push (17.12.2026): ingen tekst, bare et vekk-signal så appen henter lista og skriver hjemskjerm-widgeten.
  // Kalles av cron-jobben gjoreliste-stille-push når oppgaver er endret.
  if (stille === true) {
    const { data: enheter } = await db.from("gjoreliste_push_enheter").select("token");
    if (!enheter?.length) return new Response("ingen enheter");
    const token = await jwt();
    const resultat: string[] = [];
    for (const e of enheter) {
      const r = await fetch(`https://api.push.apple.com/3/device/${e.token}`, {
        method: "POST",
        headers: {
          authorization: `bearer ${token}`, "apns-topic": TOPIC, "apns-push-type": "background",
          "apns-priority": "5", "apns-collapse-id": "widget",
        },
        body: JSON.stringify({ aps: { "content-available": 1 }, type: "widget" }),
      });
      if (r.ok) { resultat.push("ok"); continue; }
      const t = await r.text();
      if (r.status === 410 || /BadDeviceToken|Unregistered|DeviceTokenNotForTopic/.test(t)) {
        await db.from("gjoreliste_push_enheter").delete().eq("token", e.token);
      }
      resultat.push(`${r.status} ${t}`);
    }
    return new Response(JSON.stringify(resultat), { headers: { "content-type": "application/json" } });
  }

  const { data: hilsen } = await db.from("gjoreliste_morgenhilsen").select("*").eq("dato", dato).maybeSingle();
  if (!hilsen || hilsen.sendt_at) return new Response("ingenting å sende");
  const { data: enheter } = await db.from("gjoreliste_push_enheter").select("token");
  if (!enheter?.length) return new Response("ingen enheter");

  const token = await jwt();
  const resultat: string[] = [];
  for (const e of enheter) {
    const r = await fetch(`https://api.push.apple.com/3/device/${e.token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${token}`, "apns-topic": TOPIC, "apns-push-type": "alert",
        "apns-priority": "10", "apns-collapse-id": `morgen-${dato}`,
      },
      body: JSON.stringify({
        aps: { alert: { title: hilsen.tittel, body: String(hilsen.tekst).slice(0, 400) }, sound: "default", "thread-id": "morgenhilsen" },
        type: "morgenhilsen", dato,
      }),
    });
    if (r.ok) { resultat.push("ok"); continue; }
    const t = await r.text();
    if (r.status === 410 || /BadDeviceToken|Unregistered|DeviceTokenNotForTopic/.test(t)) {
      await db.from("gjoreliste_push_enheter").delete().eq("token", e.token);
    }
    resultat.push(`${r.status} ${t}`);
  }
  await db.from("gjoreliste_morgenhilsen").update({ sendt_at: new Date().toISOString(), resultat }).eq("dato", dato);
  return new Response(JSON.stringify(resultat), { headers: { "content-type": "application/json" } });
});
