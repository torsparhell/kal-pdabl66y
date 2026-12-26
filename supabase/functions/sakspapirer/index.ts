// Edge-funksjonen «sakspapirer» (Tor 26.12.2026): gir PC-en «visning» en lokal kopi av papirene i Møter. Kan bare lese, og bare disse.
// PC-en viser nøkkelen den laget selv (x-nokkel). Databasen har bare avtrykket, og papirer_steng() trekker den tilbake.
//   POST {"hva":"registrer","kode":…}   bytter en engangskode mot nøkkelen i x-nokkel
//   POST {"hva":"liste"}                [{id, organ, dato, filnavn, merke, bytes, tekst}]
//   POST {"hva":"fil","id":…}           innholdet i ett papir
// Loggen har aldri navn eller innhold.
const URL_ = Deno.env.get("SUPABASE_URL"), SR = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const HODER = { apikey: SR!, Authorization: `Bearer ${SR}` };
const svar = (d: unknown, status = 200) => new Response(JSON.stringify(d), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });

async function rpc(navn: string, body: unknown) {
  const r = await fetch(`${URL_}/rest/v1/rpc/${navn}`, { method: "POST", signal: AbortSignal.timeout(20000), headers: { ...HODER, "Content-Type": "application/json" }, body: JSON.stringify(body) });
  if (!r.ok) { await r.body?.cancel(); throw new Error(`${navn} svarte ${r.status}`); }
  return await r.json();
}

export async function behandle(req: Request): Promise<Response> {
  if (req.method !== "POST") return svar({ feil: "Bruk POST" }, 405);
  const p_nokkel = req.headers.get("x-nokkel") ?? "";
  if (!/^[A-Za-z0-9_-]{40,100}$/.test(p_nokkel)) return svar({ feil: "Ingen tilgang" }, 401);
  try {
    if (Number(req.headers.get("content-length") ?? 0) > 1000) return svar({ feil: "Ugyldig" }, 400);
    const d = await req.json().catch(() => null);
    if (d?.hva === "registrer" && /^[0-9a-f]{64}$/.test(String(d.kode))) return await rpc("papirer_registrer", { p_kode: d.kode, p_nokkel }) === true ? svar({ ok: true }) : svar({ feil: "Ingen tilgang" }, 401);
    if (d?.hva === "liste") { const l = await rpc("papirer_liste", { p_nokkel }); return l === null ? svar({ feil: "Ingen tilgang" }, 401) : svar(l); }
    if (d?.hva === "fil" && /^[0-9a-f-]{36}$/.test(String(d.id))) {
      const f = await rpc("papirer_fil", { p_nokkel, p_id: d.id });
      if (f === null) return svar({ feil: "Ingen tilgang" }, 401);
      const hoder = { "Content-Type": "application/octet-stream", "Cache-Control": "no-store" };
      if (typeof f.tekst === "string") return new Response(f.tekst, { headers: hoder });
      if (typeof f.sti !== "string") return svar({ feil: "Finnes ikke" }, 404);
      const r = await fetch(`${URL_}/storage/v1/object/mote/${f.sti.split("/").map(encodeURIComponent).join("/")}`, { headers: HODER, signal: AbortSignal.timeout(60000) });
      if (!r.ok) { await r.body?.cancel(); console.error(`lageret svarte ${r.status}`); return svar({ feil: "Finnes ikke" }, r.status === 404 || r.status === 400 ? 404 : 502); }
      return new Response(r.body, { headers: hoder });
    }
    return svar({ feil: "Ugyldig" }, 400);
  } catch (e) {
    console.error((e as Error).message);
    return svar({ feil: "Noe gikk galt" }, 500);
  }
}
Deno.serve(behandle);
