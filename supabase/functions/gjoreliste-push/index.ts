// gjoreliste-push: morgenhilsenen fra Gjøreliste-appen (Tor 9.12.2026).
// BRIEF-kjøringen (06:41) skriver gjoreliste_morgenhilsen; triggeren kaller denne med dato.
// APNs-nøklene er de samme som for Brev og Hjem.
// Hvert varsel med tekst lagres i gjoreliste_varsler (Tor 20.12.2026), og nyttelasten får varsel_id (og task_id når den
// finnes), så et trykk på varselet åpner gjøremålet eller et infopunkt med hele teksten i appen.
import { createClient } from "npm:@supabase/supabase-js@2";

// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
const _fetch = globalThis.fetch;
// deno-lint-ignore no-explicit-any
const fetch = (inn: any, init: RequestInit = {}) => _fetch(inn, { signal: AbortSignal.timeout(60000), ...init });

// Et kall til Apple som henger eller kaster, blir et vanlig feilsvar, så de andre enhetene også får varselet
// (morgenhilsenen hadde dette fra 21.12; varsler og stille push fikk det i kontrollen 22.12.2026).
const tilApple = (token: string, init: RequestInit) =>
  fetch(`https://api.push.apple.com/3/device/${token}`, { signal: AbortSignal.timeout(15000), ...init })
    .catch((e) => new Response(`feil ${(e as Error).message}`, { status: 599 }));

const TEAM_ID = "58JTXHRBED";
const TOPIC = "no.sparhell.gjoreliste";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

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

// Lagrer et varsel med tekst og gir id-en tilbake (null hvis lagringen feilet – varselet sendes likevel).
// deno-lint-ignore no-explicit-any
async function lagreVarsel(tittel: string, tekst: string, taskId: string | null, kilde: string, detaljer: any): Promise<number | null> {
  const { data, error } = await db.from("gjoreliste_varsler")
    .insert({ tittel: tittel.slice(0, 80), tekst, task_id: taskId, kilde, detaljer }).select("id").single();
  if (error) { console.error("gjoreliste_varsler", error.message); return null; }
  return data?.id ?? null;
}

Deno.serve(async (req) => {
  const nøkkel = (req.headers.get("x-gjoreliste-push") ?? "").trim();
  const { data: ok } = await db.rpc("gjoreliste_push_sjekk", { p_nokkel: nøkkel });
  if (ok !== true) return new Response("nei", { status: 401 });
  const { dato, stille, varsel, merke, ring } = await req.json();

  // Varsel fra live-løpet (epost-live, 17.12.2026): et nytt gjøremål som må gjøres i dag eller i morgen.
  // Også planlagt_push (kreditt_vakt m.fl.), som har lagret varselet selv og sender varsel_id.
  if (varsel?.tekst) {
    const taskId = varsel.task_id ? String(varsel.task_id) : null;
    let varselId = typeof varsel.varsel_id === "number" ? varsel.varsel_id : null;
    if (varselId === null) varselId = await lagreVarsel(String(varsel.tittel ?? "Gjøreliste"), String(varsel.tekst), taskId,
      String(varsel.kilde ?? "live"), varsel.detaljer ?? null);
    const { data: enheter } = await db.from("gjoreliste_push_enheter").select("token");
    if (!enheter?.length) return new Response("ingen enheter");
    const token = await jwt();
    const resultat: string[] = [];
    for (const e of enheter) {
      const r = await tilApple(e.token, {
        method: "POST",
        headers: { authorization: `bearer ${token}`, "apns-topic": TOPIC, "apns-push-type": "alert", "apns-priority": "10" },
        body: JSON.stringify({ aps: { alert: { title: String(varsel.tittel ?? "Gjøreliste").slice(0, 80), body: String(varsel.tekst).slice(0, 300) },
          sound: "default", "thread-id": "live" }, task_id: taskId, varsel_id: varselId }),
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
        const m = await tilApple(e.token, {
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

  // Anrop (Tor 23.12.2026): anropspush (PushKit), som vekker appen også når den er lukket, og ringer med CallKit.
  if (ring === true) {
    const { data: enheter } = await db.from("gjoreliste_push_enheter").select("voip_token").not("voip_token", "is", null);
    if (!enheter?.length) return new Response("ingen ringeenheter", { status: 409 });
    const token = await jwt();
    const resultat: string[] = [];
    for (const e of enheter) {
      const r = await tilApple(e.voip_token, {
        method: "POST",
        headers: { authorization: `bearer ${token}`, "apns-topic": `${TOPIC}.voip`, "apns-push-type": "voip",
          "apns-priority": "10", "apns-expiration": "0" },
        body: JSON.stringify({ aps: {}, type: "ring" }),
      });
      resultat.push(r.ok ? "ok" : `${r.status} ${await r.text()}`);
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
      const r = await tilApple(e.token, {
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

  const varselId = await lagreVarsel(String(hilsen.tittel ?? "Gjøreliste"), String(hilsen.tekst), null, "morgenhilsen", { dato });
  const token = await jwt();
  const resultat: string[] = [];
  let levert = 0;
  for (const e of enheter) {
    // Gjennomgang 21.12.2026: én enhet som henger eller kaster skal ikke stoppe resten
    let r: Response;
    try {
    r = await fetch(`https://api.push.apple.com/3/device/${e.token}`, {
      method: "POST", signal: AbortSignal.timeout(15000),
      headers: {
        authorization: `bearer ${token}`, "apns-topic": TOPIC, "apns-push-type": "alert",
        "apns-priority": "10", "apns-collapse-id": `morgen-${dato}`,
      },
      body: JSON.stringify({
        aps: { alert: { title: hilsen.tittel, body: String(hilsen.tekst).slice(0, 400) }, sound: "default", "thread-id": "morgenhilsen" },
        type: "morgenhilsen", dato, varsel_id: varselId,
      }),
    });
    } catch (err) { resultat.push(`feil ${(err as Error).message}`); continue; }
    if (r.ok) { resultat.push("ok"); levert++; continue; }
    const t = await r.text();
    if (r.status === 410 || /BadDeviceToken|Unregistered|DeviceTokenNotForTopic/.test(t)) {
      await db.from("gjoreliste_push_enheter").delete().eq("token", e.token);
    }
    resultat.push(`${r.status} ${t}`);
  }
  // sendt_at når minst én enhet fikk den, ellers prøver neste kjøring én gang til (resultatet lagres uansett)
  await db.from("gjoreliste_morgenhilsen").update(levert > 0 || hilsen.resultat ? { sendt_at: new Date().toISOString(), resultat } : { resultat }).eq("dato", dato);
  return new Response(JSON.stringify(resultat), { headers: { "content-type": "application/json" } });
});
