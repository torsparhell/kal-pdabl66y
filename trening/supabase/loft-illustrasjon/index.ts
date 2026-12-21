// Edge-funksjonen «loft-illustrasjon» i Supabase-prosjektet gjoreliste (verify_jwt = true), 14.12.2026.
// Kilden her er fasit (supabase/edge-kart.json).
//
// Løft (Elisabeths treningslogg): nye øvelser lages bare med tekst. Appen viser illustrasjonen fra
//   <SUPABASE_URL>/storage/v1/object/public/trening/loft/ovelser/<slug>.svg
// Mangler den, kaller appen denne funksjonen én gang. Claude tegner en enkel, flat SVG, den renses og legges i
// den offentlige bøtta «trening». Ingen persondata – bare øvelsesnavnet. Da trengs ingen ny app-versjon.
// Body: {"navn": "Hip thrust", "utstyr": "stang"}. Svar: {"url": "…", "ny": true|false}.
import { createClient } from "npm:@supabase/supabase-js@2";

// KI-sperre (Tor 17.12.2026: «sett på noen sperrer … så du ikke raser av gårde med alle credittene mine»):
// spør databasen (ki_kvote) før hvert Claude-kall. Over grensa per time/døgn (tabellen ki_grense) blir kallet ikke
// sendt, og funksjonen får svar 429 som en vanlig feil. Svarer ikke databasen, går kallet som før.
async function kiFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kvote`, {
      method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_funksjon: funksjon }),
    });
    if (r.ok && (await r.json()) === false) {
      return new Response(JSON.stringify({ type: "error", error: { type: "ki_sperre", message: `KI-sperra: ${funksjon} har brukt opp kvoten for Claude-kall (ki_grense)` } }),
        { status: 429, headers: { "Content-Type": "application/json" } });
    }
  } catch { /* sperra skal ikke stoppe alt når databasen ikke svarer */ }
  return fetch(url, init);
}


const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const MODELL = "claude-sonnet-5-5";
const MAKS_PER_DOGN = 30;
const BOTTE = "trening";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
const svar = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

/** Samme regel som i appen: lowercase, æ→ae ø→o å→a, alt annet enn a-z0-9 blir «-», trimmet. */
export function slug(navn: string): string {
  return navn.toLowerCase().replace(/æ/g, "ae").replace(/ø/g, "o").replace(/å/g, "a")
    .replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
}

const TILLATT = new Set(["svg", "g", "path", "circle", "rect", "ellipse", "line", "polyline", "polygon"]);
const ATTR = new Set([
  "xmlns", "viewbox", "width", "height", "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin",
  "d", "cx", "cy", "r", "rx", "ry", "x", "y", "x1", "y1", "x2", "y2", "points", "transform", "opacity",
  "fill-opacity", "stroke-opacity", "fill-rule",
]);

/** Bygger SVG-en på nytt med bare tillatte elementer og attributter. Alt annet (script, foreignObject, on*, href, style, tekst) faller bort. */
export function rens(raa: string): string | null {
  const start = raa.indexOf("<svg"); const slutt = raa.lastIndexOf("</svg>");
  if (start < 0 || slutt < 0) return null;
  const kropp = raa.slice(start, slutt + 6).replace(/<!--[\s\S]*?-->/g, "");
  const ut: string[] = [];
  const stabel: string[] = [];
  const re = /<\s*(\/)?\s*([a-zA-Z][\w:-]*)([^>]*?)(\/)?\s*>/g;
  let m: RegExpExecArray | null;
  let hopp = 0; // dybde inne i et ikke-tillatt element: alt der inne kastes
  while ((m = re.exec(kropp))) {
    const [, lukk, navnRaa, attrs, selv] = m;
    const navn = navnRaa.toLowerCase();
    const ok = TILLATT.has(navn);
    if (lukk) {
      if (hopp > 0) { if (!ok) hopp--; continue; }
      if (ok && stabel[stabel.length - 1] === navn) { stabel.pop(); ut.push(`</${navn}>`); }
      continue;
    }
    if (hopp > 0 || !ok) { if (!selv && !ok) hopp++; continue; }
    const deler: string[] = [];
    const ar = /([a-zA-Z_:][\w:.-]*)\s*=\s*("([^"]*)"|'([^']*)')/g;
    let a: RegExpExecArray | null;
    while ((a = ar.exec(attrs))) {
      const an = a[1].toLowerCase(); const v = a[3] ?? a[4] ?? "";
      if (!ATTR.has(an) || an.startsWith("on") || /url\(|javascript:|data:|&/i.test(v) || v.length > 4000) continue;
      deler.push(`${an === "viewbox" ? "viewBox" : an}="${v.replace(/[<>"]/g, "")}"`);
    }
    if (navn === "svg") {
      if (stabel.length) continue;
      if (!deler.some((d) => d.startsWith("xmlns="))) deler.push('xmlns="http://www.w3.org/2000/svg"');
      if (!deler.some((d) => d.startsWith("viewBox="))) deler.push('viewBox="0 0 200 140"');
    }
    ut.push(`<${navn}${deler.length ? " " + deler.join(" ") : ""}${selv ? "/" : ""}>`);
    if (!selv) stabel.push(navn);
  }
  while (stabel.length) ut.push(`</${stabel.pop()}>`);
  const s = ut.join("");
  return s.startsWith("<svg") && s.length > 60 && s.length < 60_000 ? s : null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return svar(405, { feil: "Bare POST" });
  try {
    const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: u, error } = await admin.auth.getUser(token);
    if (error || !u.user) return svar(401, { feil: "Ikke logget inn" });
    if (!u.user.app_metadata?.vaner) return svar(403, { feil: "Ikke en Vaner-konto" });

    let inn: Record<string, unknown> = {};
    try { inn = await req.json(); } catch { /* tom */ }
    const navn = String(inn.navn ?? "").trim().slice(0, 80);
    const utstyr = String(inn.utstyr ?? "").trim().slice(0, 40);
    const s = slug(navn);
    if (!s) return svar(400, { feil: "navn mangler" });
    const sti = `loft/ovelser/${s}.svg`;
    const url = `${Deno.env.get("SUPABASE_URL")}/storage/v1/object/public/${BOTTE}/${sti}`;

    const { data: finnes } = await admin.storage.from(BOTTE).list("loft/ovelser", { search: `${s}.svg`, limit: 5 });
    if ((finnes ?? []).some((f) => f.name === `${s}.svg`)) return svar(200, { url, ny: false });

    // Grense per bruker og døgn (teller filer laget av denne brukeren siste døgn, lagret i metadata-tabellen).
    const dogn = new Date(Date.now() - 864e5).toISOString();
    const { count } = await admin.from("vaner_oppsett").select("nokkel", { count: "exact", head: true })
      .like("nokkel", `loft:illustrasjon:${u.user.id}:%`).gte("oppdatert", dogn);
    if ((count ?? 0) >= MAKS_PER_DOGN) return svar(429, { feil: "For mange nye illustrasjoner i dag" });

    const nokkel = Deno.env.get("ANTHROPIC_API_KEY");
    if (!nokkel) return svar(503, { feil: "Illustrasjoner er ikke satt opp" });
    // Reserver plassen FØR Claude-kallet, så samtidige kall telles med i grensa og samme øvelse ikke tegnes to ganger
    // (gk 21.12.2026, funn 2-10). Feiler tegningen, fjernes reservasjonen igjen.
    const reservasjon = `loft:illustrasjon:${u.user.id}:${s}`;
    const { error: eRes } = await admin.from("vaner_oppsett").insert({ nokkel: reservasjon, verdi: `(tegnes) ${navn}`, oppdatert: new Date().toISOString() });
    if (eRes?.code === "23505") {
      const { data: gml } = await admin.from("vaner_oppsett").select("oppdatert").eq("nokkel", reservasjon).maybeSingle();
      if (gml && Date.now() - Date.parse(gml.oppdatert) < 120_000) return svar(202, { url, ny: false, tegnes: true });
      await admin.from("vaner_oppsett").update({ oppdatert: new Date().toISOString() }).eq("nokkel", reservasjon);
    }
    const { count: etter } = await admin.from("vaner_oppsett").select("nokkel", { count: "exact", head: true })
      .like("nokkel", `loft:illustrasjon:${u.user.id}:%`).gte("oppdatert", dogn);
    if ((etter ?? 0) > MAKS_PER_DOGN) { await admin.from("vaner_oppsett").delete().eq("nokkel", reservasjon); return svar(429, { feil: "For mange nye illustrasjoner i dag" }); }
    const slippReservasjon = () => admin.from("vaner_oppsett").delete().eq("nokkel", reservasjon).then(() => {}, () => {});
    const prompt = `Tegn en enkel, flat SVG-illustrasjon av treningsøvelsen «${navn}»${utstyr ? ` med ${utstyr}` : ""}.
Krav: viewBox="0 0 200 140". En stilisert person (enkle former: sirkel for hodet, tykke avrundede streker for kropp, armer og bein) midt i øvelsen, sett fra siden, med utstyret hvis det finnes. 2–3 farger: #0F6E56, #5DCAA5 og #085041. Ingen tekst, ingen bakgrunn, ingen gradienter, ingen style-, script- eller image-elementer – bare svg, g, path, circle, rect, ellipse, line, polyline og polygon.
Svar bare med SVG-koden, ingenting annet.`;
    const r = await kiFetch("loft-illustrasjon", "https://api.anthropic.com/v1/messages", {
      method: "POST",
      signal: AbortSignal.timeout(60_000),
      headers: { "x-api-key": nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({ model: MODELL, max_tokens: 4000, messages: [{ role: "user", content: prompt }] }),
    });
    if (!r.ok) { console.error("Anthropic", r.status, await r.text()); await slippReservasjon(); return svar(502, { feil: `Claude svarte ikke (feil ${r.status})` }); }
    const j = await r.json();
    const tekst = (j.content ?? []).filter((c: any) => c.type === "text").map((c: any) => c.text).join("");
    const ren = rens(tekst);
    if (!ren) { await slippReservasjon(); return svar(502, { feil: "Fikk ikke en gyldig tegning" }); }

    const { error: e2 } = await admin.storage.from(BOTTE).upload(sti, new Blob([ren], { type: "image/svg+xml" }), {
      contentType: "image/svg+xml", upsert: false, cacheControl: "604800",
    });
    if (e2 && !/exists/i.test(e2.message)) throw e2;
    await admin.from("vaner_oppsett").upsert({ nokkel: `loft:illustrasjon:${u.user.id}:${s}`, verdi: navn, oppdatert: new Date().toISOString() });
    return svar(200, { url, ny: true });
  } catch (e) {
    console.error(e);
    return svar(500, { feil: "Noe gikk galt" });
  }
});
