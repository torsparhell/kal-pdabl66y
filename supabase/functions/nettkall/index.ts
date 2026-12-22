// Edge-funksjonen «nettkall» (22.12.2026, feiljakt fe-supabase-01): sender nettkall databasen har bestilt, med nøkkelen på.
// Hvorfor: alt pg_net sender, ligger først i net.http_request_queue med hodene i klartekst, og den tabellen kan alle roller
// i databasen lese (Supabase eier den, den kan ikke stenges). Derfor legger databasen bare en engangs-ID i køen
// (backup.nettkall_send). Denne funksjonen henter bestillingen med ID-en (public.nettkall_hent, bare service_role),
// og adresse og nøkkel finnes bare her i minnet – aldri i køen og aldri i svaret.
// Sperren er ID-en: tilfeldig uuid, virker én gang, og kan bare utløse kallet databasen allerede har bestilt.
// Svaret (status, innhold, fiken-api-*-hodene) sendes uendret tilbake, så net._http_response ser ut som før.
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

Deno.serve(async (req) => {
  const { id } = await req.json().catch(() => ({}));
  if (typeof id !== "string" || !UUID.test(id)) return new Response("nei", { status: 400 });
  const { data: k, error } = await db.rpc("nettkall_hent", { p_id: id });
  if (error) { console.error("nettkall_hent", error.message); return new Response("fikk ikke hentet bestillingen", { status: 503 }); }
  if (!k) return new Response("ukjent eller brukt bestilling", { status: 404 });
  try {
    const r = await fetch(k.url, {
      method: k.metode,
      headers: { ...(k.body === null ? {} : { "content-type": "application/json" }), [k.hode]: k.verdi },
      body: k.body === null ? undefined : JSON.stringify(k.body),
      redirect: "manual",   // nøkkelen skal aldri følge med til en annen adresse
      signal: AbortSignal.timeout(k.tidsgrense),
    });
    const hoder = new Headers({ "content-type": r.headers.get("content-type") ?? "text/plain" });
    r.headers.forEach((v, n) => { if (n.startsWith("fiken-api-")) hoder.set(n, v); });
    return new Response([204, 304].includes(r.status) ? null : await r.text(), { status: r.status, headers: hoder });
  } catch (e) {
    // Bare feiltypen: meldingen kunne inneholdt adressen eller hodet
    const type = (e as Error)?.name ?? "feil";
    console.error("nettkall", k.tjeneste, type);
    return new Response(`fikk ikke svar fra ${k.tjeneste}: ${type}`, { status: 504 });
  }
});
