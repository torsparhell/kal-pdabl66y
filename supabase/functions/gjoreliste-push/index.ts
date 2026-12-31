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

// KI-sperre (Tor 17.12.2026: «sett på noen sperrer … så du ikke raser av gårde med alle credittene mine»):
// spør databasen (ki_kvote) før hvert Claude-kall. Over grensa per time/døgn (tabellen ki_grense) blir kallet ikke
// sendt, og funksjonen får svar 429 som en vanlig feil. Svarer ikke databasen, går kallet som før.
// Logger hvert Claude-kall i ki_kall: modell, tokens, status og feil (Tor 20.12.2026: kredittvakta skal se hva ALT koster,
// og om API-et avviser kall fordi kreditten er tom eller nøkkelen trekker fra feil sted). Logging stopper aldri selve kallet.
function kiLogg(funksjon: string, init: RequestInit, svar: Response) {
  try {
    let modell: string | undefined;
    try { modell = JSON.parse(typeof init.body === "string" ? init.body : "{}").model; } catch { /* ikke JSON */ }
    const kopi = (svar.headers.get("content-type") ?? "").includes("json") ? svar.clone() : null;
    const jobb = (async () => {
      let usage: unknown = null, feil: string | null = null, feiltype: string | null = null;
      if (kopi) {
        const j = await kopi.json().catch(() => null);
        usage = j?.usage ?? null; modell = j?.model ?? modell;
        if (!svar.ok) { feil = j?.error?.message ?? null; feiltype = j?.error?.type ?? null; }
      }
      const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
      await globalThis.fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kall_logg`, {
        method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
        body: JSON.stringify({ p: { funksjon, modell, status: svar.status, usage, feil, feiltype } }), signal: AbortSignal.timeout(5000),
      });
    })().catch(() => {});
    (globalThis as any).EdgeRuntime?.waitUntil?.(jobb); // deno-lint-ignore no-explicit-any
  } catch { /* logging skal aldri stoppe noe */ }
}

async function kiFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kvote`, {
      method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_funksjon: funksjon }),
      signal: AbortSignal.timeout(5000), // svarer ikke databasen på 5 s, går KI-kallet videre (catch under)
    });
    if (r.ok && (await r.json()) === false) {
      return new Response(JSON.stringify({ type: "error", error: { type: "ki_sperre", message: `KI-sperra: ${funksjon} har brukt opp kvoten for Claude-kall (ki_grense)` } }),
        { status: 429, headers: { "Content-Type": "application/json" } });
    }
  } catch { /* sperra skal ikke stoppe alt når databasen ikke svarer */ }
  const svar = await skyggeFetch(funksjon, url, init);
  kiLogg(funksjon, init, svar);
  return svar;
}

// Kort navn til anropsskjermen (Tor 23.12.2026: «det ABSOLUTT viktigste først … Skoop før du drar»).
async function lagRingtittel(id: string): Promise<string> {
  const { data: o } = await db.from("tasks").select("t,w,src").eq("id", id).maybeSingle();
  const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
  if (!o || !nokkel) return "ingenting";
  const r = await kiFetch("gjoreliste-ringtittel", "https://api.anthropic.com/v1/messages", {
    signal: AbortSignal.timeout(30000),
    method: "POST",
    headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({
      model: "claude-haiku-5-5", max_tokens: 1000,
      system: "Du lager navnet som står på iPhone-skjermen når et gjøremål ringer. Høyst fire ord og 24 tegn, norsk. " +
        "Det viktigste først: selve tingen som skal gjøres, ikke hvem som ba om det. Står det at han skal spørre, sjekke eller " +
        "avklare noe, bruk likevel verbet for selve saken («Spør hva som skal skoopes» blir «Skoop før du drar»). " +
        "Skal det gjøres hjemme eller tas med, avslutt med «før du drar». " +
        "Navnet må aldri begynne med Spør, Sjekk, Avklar, Finn ut eller Husk. " +
        "Eksempler: «Spør Elisabeth hva som skal skoopes» → «Skoop før du drar». «Hent pakken på Kiwi Sørumsand» → " +
        "«Hent pakken på Kiwi». «Husk å ta med matboksen» → «Ta med matboksen». Svar bare med navnet.",
      messages: [{ role: "user", content: `Gjøremål: ${o.t}\nDetaljer: ${String(o.w ?? "").slice(0, 600)}\nKilde: ${JSON.stringify(o.src ?? "").slice(0, 400)}` }],
    }),
  });
  if (!r.ok) return `Claude svarte ${r.status}`;
  const j = await r.json();
  const tittel = String(j.content?.find((c: { type: string }) => c.type === "text")?.text ?? "")
    .trim().replace(/^[«"]+|[»".]+$/g, "");
  if (!tittel || tittel.length > 40) return `ubrukelig svar (${j.stop_reason}): ${tittel.slice(0, 120)}`;
  const { error } = await db.from("tasks").update({ ringtittel: tittel }).eq("id", id);
  return error ? error.message : tittel;
}

// Navnet på anropsskjermen sendes med i pushet (Tor 24.12.2026: «navnet var fortsatt bare …»): lista på telefonen
// kan være gammel når pushet vekker appen. Ordlyden ligger i config «ring_tekster».
async function anropsnavn(): Promise<string | null> {
  const idag = new Intl.DateTimeFormat("sv-SE", { timeZone: "Europe/Oslo" }).format(new Date());
  const { data: oppgaver, error } = await db.from("tasks").select("t,ringtittel,snooze,dropped,deleg,s")
    .eq("ring", true).eq("done", false).order("updated_at", { ascending: false });
  if (error) { console.error("anropsnavn", error.message); return null; }
  const o = oppgaver?.find((r) => !r.dropped && !r.deleg && (r.snooze ?? "") <= idag && (r.s ?? "") <= idag);
  if (!o) return null;
  const { data: rad } = await db.from("config").select("tekst").eq("id", "ring_tekster").maybeSingle();
  let mal = "{tittel}";
  try { mal = JSON.parse(rad?.tekst ?? "{}").navn ?? mal; } catch { console.error("ring_tekster er ikke gyldig JSON"); }
  return mal.replace("{tittel}", o.ringtittel ?? o.t);
}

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
  const { dato, stille, varsel, merke, ring, ringtittel } = await req.json();
  if (ringtittel) return new Response(await lagRingtittel(String(ringtittel)));

  // Plakaten (Tor 24.12.2026): fridag eller ferie = ingen varsler med tekst og ikke noe tall på ikonet.
  // «Ring meg» og stille push går som før.
  const { data: plakat } = await db.rpc("gjoreliste_plakat_oppe");
  const fri = plakat === true;

  // Varsel fra live-løpet (epost-live, 17.12.2026): et nytt gjøremål som må gjøres i dag eller i morgen.
  // Også planlagt_push (kreditt_vakt m.fl.), som har lagret varselet selv og sender varsel_id.
  if (varsel?.tekst) {
    const taskId = varsel.task_id ? String(varsel.task_id) : null;
    let varselId = typeof varsel.varsel_id === "number" ? varsel.varsel_id : null;
    if (varselId === null) varselId = await lagreVarsel(String(varsel.tittel ?? "Gjøreliste"), String(varsel.tekst), taskId,
      String(varsel.kilde ?? "live"), varsel.detaljer ?? null);
    if (fri) return new Response("plakaten er oppe");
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
    const navn = await anropsnavn();
    const token = await jwt();
    const resultat: string[] = [];
    for (const e of enheter) {
      const r = await tilApple(e.voip_token, {
        method: "POST",
        headers: { authorization: `bearer ${token}`, "apns-topic": `${TOPIC}.voip`, "apns-push-type": "voip",
          "apns-priority": "10", "apns-expiration": "0" },
        body: JSON.stringify({ aps: {}, type: "ring", ...(navn ? { navn } : {}) }),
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

  if (fri) return new Response("plakaten er oppe");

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

// Skygge (Tor 31.12.2026): hvert Claude-kall kopieres til Muse på PC-en (tabellen skygge.kall). Venter aldri og stopper aldri kallet.
async function skyggeFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  const id = crypto.randomUUID(), t0 = Date.now();
  const rpc = async (navn: string, p: unknown) => {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/${navn}`, { method: "POST", signal: AbortSignal.timeout(10000),
      headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" }, body: JSON.stringify({ p }) });
    await r.body?.cancel();
  };
  // deno-lint-ignore no-explicit-any
  const bak = (j: Promise<unknown>) => (globalThis as any).EdgeRuntime?.waitUntil?.(j);
  let start: Promise<unknown> | undefined;
  try {
    if (url.endsWith("/v1/messages") && typeof init.body === "string") {
      start = rpc("skygge_start", { id, funksjon, foresporsel: JSON.parse(init.body) }).catch(() => {});
      bak(start);
    }
  } catch { /* skyggen skal aldri stoppe noe */ }
  const svar = await fetch(url, init);
  if (start) {
    try {
      const tekst = svar.clone().text(), forst = start;
      bak((async () => {
        const t = await tekst, ms = Date.now() - t0;
        await forst;
        await rpc("skygge_slutt", { id, status: svar.status, ms, svar: t });
      })().catch(() => {}));
    } catch { /* det samme */ }
  }
  return svar;
}
