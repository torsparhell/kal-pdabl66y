// Edge-funksjonen «vekk-visning» (Tor 26.12.2026): appen Lokal KI vekker PC-en «visning» gjennom Home Assistant.
// Kan bare én ting: sende vekkesignalet (Wake-on-LAN) til den ene PC-en. Ingen parametere – alt i kallet blir oversett.
// Bare Tor slipper inn (verify_jwt = true og is_owner(), som i «hjem»). MAC-adressen ligger i Vault, ikke her.
// Databasen passer på at det går minst 20 sekunder mellom kallene og fører loggen (vekk_visning_start / _ferdig).
// Svar: { sendt: true, tid } – ellers { sendt: false, tid, kode, feil } (kodene står i KODER).
// «sendt» betyr at Home Assistant tok imot kallet, ikke at PC-en våknet.

const TIDSGRENSE = 10000;
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const KODER: Record<string, [number, string]> = {
  ikke_tilgang: [403, "Ingen tilgang"],
  bare_post: [405, "Bruk POST"],
  for_tett: [429, "Vekkesignalet ble sendt nettopp"],
  ikke_satt_opp: [503, "Vekking er ikke satt opp"],
  ha_svarer_ikke: [504, "Home Assistant svarer ikke"],
  ha_avviste: [502, "Home Assistant tok ikke imot kallet"],
  ukjent: [500, "Noe gikk galt"],
};

function svar(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}
function nei(kode: string, mer: Record<string, unknown> = {}) {
  const [status, feil] = KODER[kode];
  return svar({ sendt: false, tid: new Date().toISOString(), kode, feil, ...mer }, status);
}

async function rpc(navn: string, nokkel: string, auth: string, body: unknown) {
  const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/${navn}`, {
    method: "POST", signal: AbortSignal.timeout(TIDSGRENSE),
    headers: { apikey: nokkel, Authorization: auth, "Content-Type": "application/json" }, body: JSON.stringify(body),
  });
  if (!r.ok) throw new Error(`${navn} svarte ${r.status}`);
  const t = await r.text();
  return t ? JSON.parse(t) : null;
}

export async function behandle(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return nei("bare_post");
  const auth = req.headers.get("Authorization");
  try {
    if (!auth || (await rpc("is_owner", Deno.env.get("SUPABASE_ANON_KEY")!, auth, {}).catch(() => false)) !== true) return nei("ikke_tilgang");
    const SR = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const start = await rpc("vekk_visning_start", SR, `Bearer ${SR}`, {});
    if (start.kode) return nei(start.kode, start.vent_sek ? { vent_sek: start.vent_sek } : {});

    const kode = await send(start.mac, start.kringkasting);
    await rpc("vekk_visning_ferdig", SR, `Bearer ${SR}`, { p_id: start.id, p_utfall: kode ?? "sendt" })
      .catch((e) => console.error((e as Error).message));
    return kode ? nei(kode) : svar({ sendt: true, tid: start.tid });
  } catch (e) {
    console.error((e as Error).message);
    return nei("ukjent");
  }
}

// Sender til 255.255.255.255 (som bryteren i Home Assistant) og til husnettets egen kringkastingsadresse.
// Returnerer null når Home Assistant tok imot minst ett av de to, ellers en feilkode.
async function send(mac: string, kringkasting: string | null): Promise<string | null> {
  const url = Deno.env.get("HA_URL"), token = Deno.env.get("HA_TOKEN");
  if (!url || !token) return "ikke_satt_opp";
  const kall = [{ mac }, ...(kringkasting ? [{ mac, broadcast_address: kringkasting }] : [])];
  const utfall = await Promise.all(kall.map(async (data) => {
    try {
      const r = await fetch(`${url.replace(/\/$/, "")}/api/services/wake_on_lan/send_magic_packet`, {
        method: "POST", signal: AbortSignal.timeout(TIDSGRENSE),
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" }, body: JSON.stringify(data),
      });
      await r.body?.cancel();
      if (r.ok) return null;
      console.error(`Home Assistant svarte ${r.status}`);
      // 502–504 kommer fra Nabu Casa når Pi-en er borte
      return r.status >= 502 && r.status <= 504 ? "ha_svarer_ikke" : "ha_avviste";
    } catch { return "ha_svarer_ikke"; }
  }));
  return utfall.includes(null) ? null : utfall[0];
}

if (import.meta.main) Deno.serve(behandle);
