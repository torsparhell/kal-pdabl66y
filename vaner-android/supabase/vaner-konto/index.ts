// Edge-funksjonen «vaner-konto» i Supabase-prosjektet gjoreliste (verify_jwt = false).
// Kopi av det som er deployet. Endrer du den her, deploy på nytt med deploy_edge_function.
//
// Vaner: lager en konto med e-post og passord (e-posten bekreftes automatisk, Supabase sender ingen e-post).
// Glemt passord: Elisabeth ber Tor/Claude, som setter et midlertidig passord med user_metadata.bytt_passord = true.
// Ny konto krever invitasjonskoden fra Tor (sha256 i vaner_oppsett.invitasjonskode_sha256, Tor 01.12.2026).
import { createClient } from "npm:@supabase/supabase-js@2";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const MAKS_KONTOER = 10;
const MAKS_FEIL_PER_TIME = 5;

/** Sammenligner uten å avsløre hvor langt inn tekstene er like */
function likt(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let ulik = 0;
  for (let i = 0; i < a.length; i++) ulik |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return ulik === 0;
}

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
};
function svar(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return svar(405, { feil: "Bare POST" });
  let inn: Record<string, string>;
  try { inn = await req.json(); } catch { return svar(400, { feil: "Ugyldig forespørsel" }); }
  try {
    if (inn.handling !== "opprett") return svar(400, { feil: "Ukjent handling" });
    const epost = (inn.epost ?? "").trim().toLowerCase();
    const passord = inn.passord ?? "";
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(epost)) return svar(400, { feil: "Skriv inn en gyldig e-postadresse." });
    if (passord.length < 8) return svar(400, { feil: "Passordet må ha minst 8 tegn." });
    const kode = (inn.kode ?? "").trim().toUpperCase();
    // Sperre mot gjetting av invitasjonskoden (gjennomgangen 7.12.2026): høyst 5 forsøk per time til sammen.
    // Telleren ligger i vaner_oppsett (kode_feil = {"n": antall, "fra": tidspunkt}).
    // 12.12.2026: forsøket telles FØR koden sjekkes, med «bytt bare hvis verdien er uendret», så samtidige kall
    // ikke kan lese samme teller og slippe forbi sperren. Riktig kode trekker forsøket fra igjen.
    await admin.from("vaner_oppsett").upsert({ nokkel: "kode_feil", verdi: JSON.stringify({ n: 0, fra: Date.now() }), oppdatert: new Date().toISOString() }, { onConflict: "nokkel", ignoreDuplicates: true });
    const { data: tr } = await admin.from("vaner_oppsett").select("verdi").eq("nokkel", "kode_feil").maybeSingle();
    const gammel = tr?.verdi ?? "";
    let teller = { n: 0, fra: Date.now() };
    try { const t = JSON.parse(gammel || "{}"); if (typeof t.n === "number" && typeof t.fra === "number") teller = t; } catch { /* ny teller */ }
    if (Date.now() - teller.fra > 3600_000) teller = { n: 0, fra: Date.now() };
    if (teller.n >= MAKS_FEIL_PER_TIME) return svar(429, { feil: "For mange forsøk. Prøv igjen om en time." });
    const talt = JSON.stringify({ n: teller.n + 1, fra: teller.fra });
    const { data: tatt } = await admin.from("vaner_oppsett").update({ verdi: talt, oppdatert: new Date().toISOString() })
      .eq("nokkel", "kode_feil").eq("verdi", gammel).select("nokkel");
    if (!tatt?.length) return svar(429, { feil: "Prøv igjen om litt." });
    const { data: kr } = await admin.from("vaner_oppsett").select("verdi").eq("nokkel", "invitasjonskode_sha256").maybeSingle();
    const hash = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(kode)))].map((b) => b.toString(16).padStart(2, "0")).join("");
    if (!kr?.verdi || !kode || !likt(hash, kr.verdi)) {
      return svar(403, { feil: "Feil invitasjonskode. Spør Tor om koden." });
    }
    // Riktig kode: forsøket teller ikke (bare feil kode skal telle, som før).
    await admin.from("vaner_oppsett").update({ verdi: JSON.stringify(teller), oppdatert: new Date().toISOString() })
      .eq("nokkel", "kode_feil").eq("verdi", talt);
    const { count } = await admin.from("vaner_kontoer").select("user_id", { count: "exact", head: true });
    if ((count ?? 0) >= MAKS_KONTOER) return svar(403, { feil: "Det kan ikke lages flere kontoer i Vaner." });
    const { data, error } = await admin.auth.admin.createUser({ email: epost, password: passord, email_confirm: true, app_metadata: { vaner: true } });
    if (error || !data.user) {
      const finnes = (error?.message ?? "").toLowerCase().includes("already");
      return svar(finnes ? 409 : 400, { feil: finnes ? "Det finnes allerede en konto med denne e-postadressen. Logg inn i stedet." : "Kunne ikke lage kontoen." });
    }
    const { error: e2 } = await admin.from("vaner_kontoer").insert({ user_id: data.user.id, epost });
    if (e2) throw e2;
    return svar(200, { ok: true });
  } catch (e) {
    console.error(e);
    return svar(500, { feil: "Noe gikk galt. Prøv igjen." });
  }
});
