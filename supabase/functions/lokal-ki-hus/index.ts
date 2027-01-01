// Lokal KI på visning: BARE LESING av status i Home Assistant (Tor 1.1.2027). Nøkkelen til huset blir her.
// Ett eneste kall til Home Assistant: GET /api/states. Ingenting modellen skriver sendes videre dit.
// Kalleren må ha PC-nøkkelen til Lokal KI (samme kontroll som instruksene, rpc lokal_ki_les).
const svar = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return svar({ feil: "Bare POST" }, 405);
  const { p_nokkel, sok } = await req.json().catch(() => ({}));
  if (typeof p_nokkel !== "string" || p_nokkel.length < 20) return svar({ feil: "Ingen tilgang" }, 403);
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const k = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/lokal_ki_les`, {
    method: "POST", signal: AbortSignal.timeout(10000),
    headers: { apikey: anon, Authorization: `Bearer ${anon}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_nokkel, p_hva: "en", p_verdi: "config/lokal-ki-regler" }),
  });
  await k.body?.cancel();
  if (!k.ok) return svar({ feil: "Ingen tilgang" }, 403);
  const url = Deno.env.get("HA_URL"), token = Deno.env.get("HA_TOKEN");
  if (!url || !token) return svar({ feil: "Home Assistant er ikke satt opp" }, 503);
  const r = await fetch(url.replace(/\/$/, "") + "/api/states", { headers: { Authorization: `Bearer ${token}` }, signal: AbortSignal.timeout(15000) }).catch(() => null);
  if (!r?.ok) return svar({ feil: `Fikk ikke svar fra Home Assistant${r ? ` (${r.status})` : ""}` }, 502);
  const ord = String(sok ?? "").toLowerCase().split(/\s+/).filter(Boolean).slice(0, 6);
  const alle = (await r.json()) as any[];
  const treff = alle.map((s) => ({ id: s.entity_id, navn: s.attributes?.friendly_name ?? s.entity_id, status: String(s.state).slice(0, 200), enhet: s.attributes?.unit_of_measurement, endret: s.last_changed }))
    .filter((s) => !ord.length || ord.some((o) => `${s.id} ${s.navn}`.toLowerCase().includes(o)));
  return svar({ antall: treff.length, enheter: treff.slice(0, 150) });
});
