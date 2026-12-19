// reddit-sett: registeret over Reddit-innlegg Tor har sett, for Chrome-utvidelsen Tors verktøy (19.12.2026).
// Nøkkelen: utvidelsen sender Tors private nøkkel i x-tv-nokkel. Bare SHA-256 av den ligger i tabellen reddit_nokkel;
// selve nøkkelen står aldri i repoet.
// POST { handling: 'hent', etter?: iso-tid } → { rader: [{id,u,hi,lo,t}], neste?: iso-tid } (5000 om gangen)
// POST { handling: 'lagre', rader: [{id,u,hi,lo,tittel,sub,grunn,duplikat_av}] } → { lagret }
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "content-type, x-tv-nokkel, apikey, authorization",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const svar = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...CORS, "content-type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  const gitt = req.headers.get("x-tv-nokkel") || "";
  const hash = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(gitt))))
    .map((x) => x.toString(16).padStart(2, "0")).join("");
  const { data: ok } = await db.from("reddit_nokkel").select("sha256").eq("sha256", hash).maybeSingle();
  if (!gitt || !ok) return svar({ feil: "feil nøkkel" }, 401);
  let b: any;
  try { b = await req.json(); } catch { return svar({ feil: "ikke JSON" }, 400); }

  if (b.handling === "hent") {
    let q = db.from("reddit_sett").select("id,url,hi,lo,tid").order("tid").limit(5000);
    if (b.etter) q = q.gt("tid", b.etter);
    const { data, error } = await q;
    if (error) return svar({ feil: error.message }, 500);
    const rader = (data || []).map((r) => ({ id: r.id, u: r.url, hi: r.hi, lo: r.lo, t: r.tid }));
    return svar({ rader, neste: rader.length === 5000 ? rader[rader.length - 1].t : null });
  }

  if (b.handling === "lagre") {
    const rader = (Array.isArray(b.rader) ? b.rader : []).slice(0, 500).filter((r: any) => typeof r.id === "string" && /^t3_\w+$/.test(r.id))
      .map((r: any) => ({
        id: r.id, url: r.u || null,
        hi: Number.isFinite(r.hi) ? r.hi : null, lo: Number.isFinite(r.lo) ? r.lo : null,
        tittel: r.tittel ? String(r.tittel).slice(0, 300) : null, sub: r.sub ? String(r.sub).slice(0, 100) : null,
        grunn: r.grunn === "duplikat" ? "duplikat" : "sett", duplikat_av: r.duplikat_av || null,
      }));
    if (!rader.length) return svar({ lagret: 0 });
    const { error } = await db.from("reddit_sett").upsert(rader, { onConflict: "id", ignoreDuplicates: true });
    if (error) return svar({ feil: error.message }, 500);
    return svar({ lagret: rader.length });
  }
  if (b.handling === "diagnose") {
    // Midlertidig (19.12.2026): hvordan RES har bygget Reddit-siden, så Claude kan rette layouten uten å se siden.
    const { error } = await db.from("app_feil").insert({ app: "tors-verktoy", plattform: "chrome", versjon: String(b.versjon || ""),
      sted: "reddit-diagnose", melding: "reddit-diagnose", detaljer: b.info ?? null });
    return error ? svar({ feil: error.message }, 500) : svar({ ok: true });
  }
  return svar({ feil: "ukjent handling" }, 400);
});
