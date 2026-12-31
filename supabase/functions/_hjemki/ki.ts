// Felles for hjem-flis og hjem-regi: KI-sperra, loggen, og ett kall til Claude med reserve (feltet «delt» i supabase/edge-kart.json).
// Modellen velger Tor i Innstillinger på veggen. Svarer den ikke, tar Haiku over.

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


// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
const _fetch = globalThis.fetch;
// deno-lint-ignore no-explicit-any
const fetch = (inn: any, init: RequestInit = {}) => _fetch(inn, { signal: AbortSignal.timeout(60000), ...init });

export const HAIKU = "claude-haiku-5-5";
export class Avvist extends Error { constructor(public status: number, hva: string) { super(hva); } }
// deno-lint-ignore no-explicit-any
type Alt = any;
export type Valg = { modell: string; /** Modellen tåler at verktøyet er påkrevd (Haiku). Sonnet og Opus 5.6 avviser det med 400 og tenker alltid før de svarer: de får verktøyet som et ønske, lav innsats og plass til tenkingen. */ tving: boolean };
export type Svar = { inn: unknown; id: string; innhold: Alt; brukt: string };

/** JSON i teksten, når modellen svarte uten å bruke verktøyet */
export function lesTekst(innhold: Alt): unknown {
  const t = (Array.isArray(innhold) ? innhold : []).filter((b: Alt) => b?.type === "text").map((b: Alt) => b.text).join("");
  try { return JSON.parse(t.slice(t.indexOf("{"), t.lastIndexOf("}") + 1)); } catch { return undefined; }
}
export async function spor(o: { funksjon: string; nokkel: string; valg: Valg; system: string; verktoy: { name: string }; messages: Alt[]; /** Plass til selve svaret */ maks: number; ms?: number }): Promise<Svar> {
  const ett = async (v: Valg): Promise<Svar> => {
    const r = await kiFetch(o.funksjon, "https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "x-api-key": o.nokkel, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({ model: v.modell, max_tokens: v.tving ? o.maks : o.maks + 8000, ...(v.tving ? {} : { output_config: { effort: "low" } }), system: `${o.system}\nSvar alltid med verktøyet «${o.verktoy.name}».`, tools: [o.verktoy], tool_choice: v.tving ? { type: "tool", name: o.verktoy.name } : { type: "auto" }, messages: o.messages }),
      signal: AbortSignal.timeout(o.ms ?? 45000),
    });
    const j = await r.json().catch(() => null);
    if (r.status === 429 && j?.error?.type === "ki_sperre") throw new Avvist(429, "Dagens kvote er brukt opp");
    if (!r.ok) throw new Avvist(502, `Claude svarte ${r.status}`);
    const b = (j?.content ?? []).find((c: Alt) => c.type === "tool_use" && c.name === o.verktoy.name);
    // Tenkte den opp hele plassen, er svaret kuttet: da tar Haiku over
    if (!b && j?.stop_reason === "max_tokens") throw new Avvist(502, "Claude ble ikke ferdig");
    return { inn: b ? b.input : lesTekst(j?.content), id: String(b?.id ?? ""), innhold: j?.content ?? [], brukt: v.modell };
  };
  try { return await ett(o.valg); } catch (e) {
    if (o.valg.modell === HAIKU || (e instanceof Avvist && e.status === 429)) throw e;
    return await ett({ modell: HAIKU, tving: true });
  }
}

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
