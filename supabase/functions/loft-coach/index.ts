// Edge-funksjonen «loft-coach» i Supabase-prosjektet gjoreliste (verify_jwt = true), 15.12.2026.
// Kilden her er fasit (supabase/edge-kart.json). Bare Tor (is_owner()).
//
// Coachen i Tors Løft (loft-ios). Fem handlinger, valgt med body.handling:
//   lag_okt   – lager dagens økt ut fra dagsform, tid, utstyret på senteret, historikk og profil (Sonnet)
//   prat      – det Tor sa i AirPods under økta: tolker humør og energi, svarer kort (lest opp),
//               og gir endringer i økta (Haiku – raskt og billig, kalles bare når telefonen ikke klarte det selv)
//   apparat   – bilde av et apparat: hva det er og hvilke øvelser det gir (Sonnet, bilde)
//   oppsummer – kort fortelling om økta etterpå (Haiku)
//   ny_video  – Tor ga tommel ned på en øvelsesvideo: søker på nettet etter en ny kort YouTube-video
//               helst fra samme kanal som videoer han har likt (ellers en lignende kanal), sjekker at den finnes (oEmbed) og lagrer
//               den i loft_tor_videobytte (Haiku + nettsøk, noen få øre per gang)
// Svarene kommer som JSON via verktøyskjema, så appen aldri må tolke fritekst.
import { createClient } from "npm:@supabase/supabase-js@2";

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
      body: JSON.stringify({ p_funksjon: funksjon }), signal: AbortSignal.timeout(5000),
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


const SONNET = "claude-sonnet-5-5";
const HAIKU = "claude-haiku-5-5";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

// Det som sier noe personlig om Tor (helse, hva som stresser ham), ligger i databasen (config «ledetekst-privat»,
// nøkkel coach_om_tor), ikke i denne offentlige koden (gjennomgang 21.12.2026). Mangler raden, brukes nøytral tekst.
const PRIVAT: Record<string, string> = await (async () => {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const r = await globalThis.fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/config?id=eq.ledetekst-privat&select=tekst`,
      { headers: { apikey: n, authorization: `Bearer ${n}` }, signal: AbortSignal.timeout(5000) });
    const rad = (await r.json())?.[0];
    return rad?.tekst ? JSON.parse(rad.tekst) : {};
  } catch { return {}; }
})();

const COACH = `Du er Tors personlige styrketrener og coach i appen Løft. Du snakker norsk (bokmål), kort og varmt, som en god venn som kan trening.
${PRIVAT["coach_om_tor"] ?? "Bygg selvtillit: vis til ting han har klart før, gjør oppgaven liten og konkret, aldri skam eller press. Hjelp ham å holde jevn intensitet (ca. RPE 7–8, 1–3 reps i reserve) og passe pauser."}
Gi aldri medisinske diagnoser. Ved smerte (ikke vanlig stølhet): foreslå å stoppe den øvelsen og bytte til noe som ikke gjør vondt.`;

type Verktoy = { name: string; description: string; input_schema: Record<string, unknown> };

const OVELSE = {
  type: "object",
  properties: {
    navn: { type: "string" },
    utstyr: { type: "string", description: "Apparatet eller utstyret, slik det heter i Tors senterliste" },
    muskler: { type: "array", items: { type: "string", enum: ["bryst", "rygg", "skuldre", "biceps", "triceps", "mage", "lår", "hamstrings", "sete", "legger"] } },
    sett: { type: "integer" },
    reps: { type: "integer" },
    kg: { type: "number", description: "Forslag til vekt. 0 for kroppsvekt." },
    hvile_sek: { type: "integer" },
    tips: { type: "string", description: "Én kort ting å tenke på, maks 10 ord" },
    gruppe: { type: "string", description: "Supersett: samme bokstav (A, B …) på øvelser som tas annenhver gang uten hvile. Utelat ellers. Øvelser i samme supersett skal stå etter hverandre." },
  },
  required: ["navn", "muskler", "sett", "reps", "kg", "hvile_sek"],
};

const PLAN: Verktoy = {
  name: "dagens_okt",
  description: "Dagens økt for Tor",
  input_schema: {
    type: "object",
    properties: {
      navn: { type: "string", description: "Kort navn, f.eks. «Push», «Overkropp rolig»" },
      minutter: { type: "integer" },
      hvorfor: { type: "string", description: "Én setning om hvorfor akkurat denne økta i dag" },
      ovelser: { type: "array", items: OVELSE },
      apning: { type: "string", description: "Det coachen sier i øret når økta starter, maks 25 ord" },
    },
    required: ["navn", "minutter", "hvorfor", "ovelser", "apning"],
  },
};

const PRAT: Verktoy = {
  name: "coach_svar",
  description: "Coachens svar på det Tor sa, og endringer i økta",
  input_schema: {
    type: "object",
    properties: {
      si: { type: "string", description: "Det som leses opp i øret. Kort: maks 30 ord. Tom streng hvis ingenting trengs (f.eks. bare småprat med andre)." },
      til_meg: { type: "boolean", description: "Var dette rettet til coachen/appen? false hvis det høres ut som han snakker med noen andre." },
      humor: {
        type: "object",
        properties: {
          energi: { type: "integer", minimum: 1, maximum: 5 },
          stemning: { type: "integer", minimum: 1, maximum: 5 },
          trygghet: { type: "integer", minimum: 1, maximum: 5, description: "Hvor trygg/usikker han virker" },
          ord: { type: "string", description: "Ett-tre ord, f.eks. «sliten men gira»" },
        },
      },
      logg: {
        type: "array",
        description: "Sett han sa han har gjort",
        items: { type: "object", properties: { ovelse: { type: "string" }, kg: { type: "number" }, reps: { type: "integer" } }, required: ["reps"] },
      },
      endringer: {
        type: "array",
        description: "Endringer i resten av økta",
        items: {
          type: "object",
          properties: {
            type: { type: "string", enum: ["vekt", "reps", "sett", "hvile", "bytt", "fjern", "legg_til", "supersett", "ferdig"] },
            ovelse: { type: "string", description: "Navnet på øvelsen det gjelder" },
            verdi: { type: "number" },
            ny: OVELSE,
            med: { type: "string", description: "Ved supersett: navnet på øvelsen som skal tas sammen med «ovelse»" },
            hvorfor: { type: "string" },
          },
          required: ["type"],
        },
      },
    },
    required: ["si", "til_meg"],
  },
};

const APPARAT: Verktoy = {
  name: "apparat",
  description: "Hva apparatet på bildet er",
  input_schema: {
    type: "object",
    properties: {
      gjenkjent: { type: "boolean" },
      navn: { type: "string", description: "Norsk navn, f.eks. «Kabelkryss, dobbel»" },
      merke: { type: "string" },
      type: { type: "string", enum: ["maskin", "kabel", "frivekt", "stativ", "benk", "kondisjon", "annet"] },
      ovelser: { type: "array", items: { type: "string" }, description: "Øvelser Tor kan gjøre på det, de vanligste først" },
      bruk: { type: "string", description: "Hvordan stille det inn, maks 3 korte punkter adskilt med linjeskift" },
    },
    required: ["gjenkjent", "navn", "type", "ovelser"],
  },
};

const OPPSUMMER: Verktoy = {
  name: "oppsummering",
  description: "Kort fortelling om økta",
  input_schema: {
    type: "object",
    properties: {
      tekst: { type: "string", description: "2–3 setninger om hva han fikk til og én konkret ting til neste gang. Varmt, ikke overdrevet." },
      neste: { type: "string", description: "Én kort ting til neste gang" },
    },
    required: ["tekst"],
  },
};

async function claude(modell: string, system: string, innhold: unknown[], verktoy: Verktoy, maks = 2000) {
  const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
  if (!nokkel) throw new Error("ANTHROPIC_API_KEY mangler");
  const r = await kiFetch("loft-coach", "https://api.anthropic.com/v1/messages", {
    method: "POST",
    signal: AbortSignal.timeout(55_000),
    headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({
      // Sonnet 5.5 avviser tvunget verktøyvalg med 400 (som i mote og brev-spam): den får «auto» og beskjed i
      // systemteksten. Haiku tvinges som før (feiljakt fe-supabase-09).
      model: modell, max_tokens: maks,
      system: modell === HAIKU ? system : system + `\n\nSvar alltid ved å bruke verktøyet «${verktoy.name}», aldri som vanlig tekst.`,
      tools: [verktoy], tool_choice: modell === HAIKU ? { type: "tool", name: verktoy.name } : { type: "auto" },
      messages: [{ role: "user", content: innhold }],
    }),
  });
  if (!r.ok) throw new Error(`Anthropic ${r.status}: ${(await r.text()).slice(0, 300)}`);
  const j = await r.json();
  // Kuttet svar: skjemaet kan mangle øvelser eller felt, og ville sett ut som en ferdig økt (feiljakt 2026-12-22-ko-edge-7)
  if (j.stop_reason === "max_tokens") throw new Error("Svaret fra Claude ble for langt og ble kuttet. Prøv igjen.");
  const bruk = (j.content ?? []).find((c: any) => c.type === "tool_use");
  if (!bruk) throw new Error("Claude ga ikke svar i skjemaet");
  return bruk.input;
}

async function ytInfo(id: string): Promise<{ tittel: string; kanal: string } | null> {
  try {
    const r = await fetch(`https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=${id}`,
      { signal: AbortSignal.timeout(8000) });
    if (!r.ok) return null;
    const j = await r.json();
    return { tittel: String(j.title ?? ""), kanal: String(j.author_name ?? "") };
  } catch { return null; }
}
const ytTittel = async (id: string) => { const i = await ytInfo(id); return i ? `${i.tittel} (${i.kanal})` : null; };

/// Kanaler sortert etter hvor mange tomler de har fått.
function kanaler(info: ({ kanal: string } | null)[]) {
  const n = new Map<string, number>();
  for (const i of info) if (i?.kanal) n.set(i.kanal, (n.get(i.kanal) ?? 0) + 1);
  return [...n.entries()].sort((a, b) => b[1] - a[1]).map(([k, c]) => `${k} (${c})`);
}

/// Nettsøk + svar i skjema. Claude søker selv (web_search kjøres hos Anthropic) og svarer så med verktøyet «video».
async function finnVideo(tekst: string) {
  const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
  if (!nokkel) throw new Error("ANTHROPIC_API_KEY mangler");
  const verktoy = {
    name: "video",
    description: "Den beste videoen du fant",
    input_schema: {
      type: "object",
      properties: {
        video_id: { type: "string", description: "YouTube-ID (11 tegn), ikke hele lenken" },
        hvorfor: { type: "string", description: "Én kort setning" },
      },
      required: ["video_id"],
    },
  };
  const meldinger: unknown[] = [{ role: "user", content: tekst }];
  for (let runde = 0; runde < 3; runde++) {
    const r = await kiFetch("loft-coach", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      signal: AbortSignal.timeout(55_000),
      headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({
        model: HAIKU, max_tokens: 1500,
        tools: [{ type: "web_search_20250305", name: "web_search", max_uses: 3 }, verktoy],
        messages: meldinger,
      }),
    });
    if (!r.ok) throw new Error(`Anthropic ${r.status}: ${(await r.text()).slice(0, 300)}`);
    const j = await r.json();
    const bruk = (j.content ?? []).find((c: any) => c.type === "tool_use" && c.name === "video");
    if (bruk) return bruk.input as { video_id: string; hvorfor?: string };
    const fritekst = (j.content ?? []).map((c: any) => c.text ?? "").join(" ");
    const treff = fritekst.match(/(?:v=|youtu\.be\/|shorts\/)([A-Za-z0-9_-]{11})/);
    if (treff) return { video_id: treff[1] };
    if (j.stop_reason !== "pause_turn") break;
    meldinger.push({ role: "assistant", content: j.content });
  }
  throw new Error("Fant ingen ny video");
}

const kort = (x: unknown, n: number) => JSON.stringify(x ?? null).slice(0, n);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return svar(405, { feil: "Bare POST" });
  try {
    const auth = req.headers.get("Authorization") ?? "";
    const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: auth } }, auth: { persistSession: false },
    });
    const { data: eier } = await bruker.rpc("is_owner");
    if (eier !== true) return svar(403, { feil: "Bare for Tor" });

    const inn = await req.json();
    const handling = String(inn.handling ?? "");

    if (handling === "lag_okt") {
      const tekst = `Lag dagens økt.
Nå: ${new Date().toLocaleString("nb-NO", { timeZone: "Europe/Oslo" })}
Dagsform: ${kort(inn.dagsform, 800)}
Det han sa om dagen (kan være tomt): ${String(inn.sagt ?? "").slice(0, 600)}
Utstyr på senteret (bruk bare dette; er lista tom, bruk vanlig utstyr på et vanlig senter): ${kort(inn.utstyr, 4000)}
Siste økter (nyeste først, med sett/kg/reps og humør): ${kort(inn.historikk, 9000)}
Hvor uthvilt hver muskel er (0–100): ${kort(inn.restitusjon, 600)}
Fra Apple Helse (søvn, HRV og hvilepuls mot snittet siste 14 dager, vekt, siste økter i Helse – også løping o.l.): ${kort(inn.helse, 1500)}
Program PT-en har foreslått (et alternativ, ikke et krav): ${String(inn.pt ?? "").slice(0, 2500) || "ingen"}
Hvordan han vil bruke PT-programmet i dag: ${String(inn.dagsform?.pt ?? "Ta hensyn")} (Følg det = bygg økta på PT-programmet, justert for formen; Ta hensyn = bruk det som inspirasjon og hold retningen; Ikke i dag = se bort fra det).
Apples readiness i dag, slik Tor leste den av (Hvil/Rolig/Klar/Kjør på, kan mangle): ${String(inn.dagsform?.apple ?? "ikke oppgitt")}
Det du har lært om ham: ${kort(inn.profil, 2500)}
Regler: Apples readiness veier tyngst for hvor hardt det skal være (Hvil = rolig/teknikk/mobilitet, Rolig = lettere enn vanlig, Klar = normal progresjon, Kjør på = gjerne rekordforsøk). Lav HRV, høy hvilepuls eller lite søvn trekker ned. Har han løpt eller trent bein nylig (se Helse), unngå tunge bein. Hold deg innenfor tiden. Velg muskler som er uthvilt. Bygg videre på forrige vekt (progresjon: +reps til toppen av intervallet, så +2,5 kg). Er energien lav eller trygghet lav: kjente øvelser, litt lettere, færre valg. Er senteret fullt: unngå utstyr som pleier å være opptatt, ha alternativer. Har han dårlig tid: bruk supersett (to øvelser for ulike muskler, f.eks. bryst + rygg) for å spare tid.`;
      return svar(200, await claude(SONNET, COACH, [{ type: "text", text: tekst }], PLAN, 3000));
    }

    if (handling === "prat") {
      const tekst = `Tor sa nettopp (talegjenkjenning, kan ha feil): «${String(inn.sagt ?? "").slice(0, 800)}»
Økta nå (øvelse han er på, sett gjort, plan videre): ${kort(inn.okt, 6000)}
Puls nå (kan mangle): ${inn.puls ?? "ukjent"}. Minutter siden start: ${inn.minutter ?? "?"}. Minutter igjen han har: ${inn.igjen ?? "?"}
Humør tidligere i økta: ${kort(inn.humorlogg, 800)}
Det du har lært om ham: ${kort(inn.profil, 1500)}
Tolk humøret og energien hans. Juster resten av økta live når det trengs (sliten → færre sett eller lettere; gira og det går lett → litt tyngre; usikker → kjent øvelse, ro og én konkret ting; smerte → bytt øvelse; dårlig tid → kutt eller lag supersett; ber han om supersett → type supersett). Svar kort, motiverende og konkret. Er det tydelig at han snakker med noen andre: til_meg=false og tom si.`;
      return svar(200, await claude(HAIKU, COACH, [{ type: "text", text: tekst }], PRAT, 1200));
    }

    if (handling === "apparat") {
      const b64 = String(inn.bilde ?? "");
      if (!b64 || b64.length > 2_500_000) return svar(400, { feil: "Bildet mangler eller er for stort" });
      const innhold = [
        { type: "image", source: { type: "base64", media_type: "image/jpeg", data: b64 } },
        { type: "text", text: `Hva er dette treningsapparatet? Senter: ${String(inn.senter ?? "").slice(0, 80)}. Utstyr han allerede har registrert: ${kort(inn.utstyr, 1500)}` },
      ];
      return svar(200, await claude(SONNET, COACH, innhold, APPARAT, 1200));
    }

    if (handling === "oppsummer") {
      const tekst = `Økta er ferdig. Data: ${kort(inn.okt, 8000)}
Forrige lignende økt: ${kort(inn.forrige, 3000)}
Humør gjennom økta: ${kort(inn.humorlogg, 800)}`;
      return svar(200, await claude(HAIKU, COACH, [{ type: "text", text: tekst }], OPPSUMMER, 600));
    }

    if (handling === "ny_video") {
      const ovelse = String(inn.ovelse ?? "").slice(0, 80);
      const nokkelNavn = String(inn.nokkel ?? "").slice(0, 80);
      if (!ovelse || !nokkelNavn) return svar(400, { feil: "Mangler øvelse" });
      const { data: vurd } = await bruker.from("loft_tor_videovurdering").select("video_id,tommel").order("opprettet", { ascending: false }).limit(200);
      const likte = (vurd ?? []).filter((v: any) => v.tommel === 1).map((v: any) => v.video_id).slice(0, 6);
      const darlige = new Set<string>((vurd ?? []).filter((v: any) => v.tommel === -1).map((v: any) => v.video_id));
      if (inn.gammel) darlige.add(String(inn.gammel));
      const likteInfo = await Promise.all(likte.map(ytInfo));
      const darligeInfo = await Promise.all([...darlige].slice(0, 10).map(ytInfo));
      const likteKanaler = kanaler(likteInfo);
      const likteNavn = new Set(likteInfo.map((i) => i?.kanal).filter(Boolean));
      const darligeKanaler = kanaler(darligeInfo).filter((k) => !likteNavn.has(k.replace(/ \(\d+\)$/, "")));
      const tekst = `Finn én kort YouTube-video som viser treningsøvelsen «${ovelse}» (norsk navn – søk på det engelske navnet).
Den skal vise bare denne øvelsen og gå rett på sak (helst under 2 minutter), med tydelig teknikk.
Det viktigste er HVEM som har laget den. Kanaler Tor har gitt tommel opp (antall i parentes): ${likteKanaler.join(", ") || "ingen ennå"}.
1) Søk først etter øvelsen hos disse kanalene, den med flest tomler først (f.eks. «<kanal> ${ovelse} på engelsk»).
2) Finnes den ikke der: finn en kanal som ligner dem – samme type skaper (stil, format, lengde, hvordan de forklarer) – og ta videoen derfra.
${likteKanaler.length ? "" : "Han har ikke likt noe ennå: velg korte, rolige instruksjonsvideoer fra kjente trenere/fysioterapeuter.\n"}Kanaler han ikke liker (unngå): ${darligeKanaler.join(", ") || "ingen"}.
Videoer han har likt: ${likteInfo.filter(Boolean).map((i) => i!.tittel).join(" | ") || "ingen"}
Ikke velg disse ID-ene: ${[...darlige].join(", ")}
Svar med verktøyet «video».`;
      let funnet: { video_id: string; hvorfor?: string } | null = null;
      let tittel: string | null = null;
      for (let forsok = 0; forsok < 2 && !tittel; forsok++) {
        funnet = await finnVideo(forsok === 0 ? tekst : tekst + `\nForrige forslag (${funnet?.video_id}) fantes ikke eller var på lista – finn en annen.`);
        if (!/^[A-Za-z0-9_-]{11}$/.test(funnet.video_id) || darlige.has(funnet.video_id)) continue;
        tittel = await ytTittel(funnet.video_id);
      }
      if (!funnet || !tittel) return svar(404, { feil: "Fant ingen ny video som virker" });
      const { error: lagreFeil } = await bruker.from("loft_tor_videobytte").upsert({ nokkel: nokkelNavn, video_id: funnet.video_id, tittel, oppdatert: new Date().toISOString() });
      if (lagreFeil) throw new Error(`Fant en ny video, men den ble ikke lagret (${lagreFeil.code ?? "ukjent feil"})`);
      await bruker.from("loft_tor_videovurdering").update({ behandlet: true }).eq("video_id", String(inn.gammel ?? ""));
      return svar(200, { video_id: funnet.video_id, tittel });
    }

    return svar(400, { feil: "Ukjent handling" });
  } catch (e) {
    console.error(e);
    return svar(502, { feil: String((e as Error).message ?? e).slice(0, 300) });
  }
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
