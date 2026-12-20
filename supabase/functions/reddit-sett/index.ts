// reddit-sett: registeret over Reddit-innlegg Tor har sett, for Chrome-utvidelsen Tors verktøy (19.12.2026).
// Nøkkelen: utvidelsen sender Tors private nøkkel i x-tv-nokkel. Bare SHA-256 av den ligger i tabellen reddit_nokkel;
// selve nøkkelen står aldri i repoet.
// POST { handling: 'hent', etter?: iso-tid } → { rader: [{id,u,hi,lo,t}], neste?: iso-tid } (1000 om gangen, fra og med «etter»)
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
    // Supabase gir høyst 1000 rader per spørring, så siden er 1000 (før: limit(5000) ga aldri «neste»). Neste side
    // hentes fra og med tiden til siste rad (gte): rader lagret i samme kall har lik tid og ble før hoppet over med gt.
    // Klienten (chrome/moduler/reddit-sett.js) fjerner dublettene selv og bruker tiden til siste rad som markør.
    const SIDE = 1000;
    const hent = (f: (q: any) => any) => f(db.from("reddit_sett").select("id,url,hi,lo,tid")).order("tid").order("id");
    const { data, error } = await hent((q) => b.etter ? q.gte("tid", b.etter) : q).limit(SIDE);
    if (error) return svar({ feil: error.message }, 500);
    let alle = data || [];
    let neste = alle.length === SIDE;
    // En hel side med samme tid ville gitt samme side om igjen for alltid: ta da med resten av den tiden og første
    // side etter den, så markøren hos klienten går videre.
    if (neste && alle[0].tid === alle[SIDE - 1].tid) {
      const tid = alle[0].tid;
      for (let fra = SIDE; fra < 50 * SIDE; fra += SIDE) {
        const { data: mer, error: e2 } = await hent((q) => q.eq("tid", tid)).range(fra, fra + SIDE - 1);
        if (e2) return svar({ feil: e2.message }, 500);
        alle = alle.concat(mer || []);
        if ((mer || []).length < SIDE) break;
      }
      const { data: etter, error: e3 } = await hent((q) => q.gt("tid", tid)).limit(SIDE);
      if (e3) return svar({ feil: e3.message }, 500);
      alle = alle.concat(etter || []);
      neste = (etter || []).length === SIDE;
    }
    const rader = alle.map((r: any) => ({ id: r.id, u: r.url, hi: r.hi, lo: r.lo, t: r.tid }));
    return svar({ rader, neste: neste ? rader[rader.length - 1].t : null });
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
