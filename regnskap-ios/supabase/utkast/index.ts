// regnskap-utkast – påbegynte utkast i Fiken (salg og kjøp) med samme beløp som en banklinje.
// Et feilet forsøk på å registrere en banklinje kan ha flyttet bilaget inn i et utkast. Appen viser
// utkastet på banklinja og kan legge bilaget tilbake i innboksen (via Fikens nettside, med Tors innlogging).
// Bare lesing her. Nøkkelen ligger i Vault (fiken.token()).
import { tokenKrav } from "../_felles/tilgang.ts";
import postgres from "npm:postgres@3.4.5";
import { fikenFeiltekst } from "../_felles/fiken-feil.ts";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2 });
const SUPA = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const FIKEN = "https://api.fiken.no/api/v2/companies/lokomotivpersonalets-forening-oslo";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "content-type, authorization, apikey",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (d: unknown, status = 200) =>
  new Response(JSON.stringify(d), { status, headers: { ...cors, "content-type": "application/json; charset=utf-8" } });

// Ytelse 2026-12-22-yt-regnskap-07: forarbeidet i appen spør én gang per banklinje, og hvert kall hentet ALLE utkast fra
// Fiken på nytt (100 linjer = over 200 Fiken-kall for samme liste) pluss full tilgangssjekk. Nå huskes utkastlistene i
// 60 sekunder og et ja på tilgangssjekken i 5 minutter per innlogging (som regnskap/index.ts). Bare lesing, som før.
const eierHusk = new Map<string, number>();
// deno-lint-ignore no-explicit-any
let utkastHusk: { tid: number; lister: Record<string, any[]> } | null = null;

async function eier(req: Request) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) return false;
  if ((eierHusk.get(jwt) ?? 0) > Date.now()) return true;
  const ok = await eierSjekk(req, jwt);
  if (ok) {
    if (eierHusk.size > 20) eierHusk.clear();
    eierHusk.set(jwt, Date.now() + 5 * 60_000);
  }
  return ok;
}

async function eierSjekk(req: Request, jwt: string) {
  const r = await fetch(`${SUPA}/auth/v1/user`, { signal: AbortSignal.timeout(10000), headers: { Authorization: `Bearer ${jwt}`, apikey: req.headers.get("apikey") ?? SERVICE } });
  if (!r.ok) return false;
  const u = await r.json();
  return await sql.begin(async (t) => {
    await t`select set_config('request.jwt.claims', ${JSON.stringify({ ...tokenKrav(jwt), sub: u.id, app_metadata: u.app_metadata ?? {} })}, true)`;
    const [x] = await t`select public.is_owner() as ok`;
    return x?.ok === true;
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  try {
    if (!(await eier(req))) return json({ feil: "Ikke tilgang" }, 403);
    const b = await req.json().catch(() => ({}));
    const belop = Math.round(Math.abs(Number(b.belop)) * 100);
    if (!belop) return json({ feil: "Mangler beløp" }, 400);
    const ut: unknown[] = [];
    // maks_alder: sekunder siden appen sist førte noe eller endret et utkast. En liste hentet før det brukes ikke, så et
    // utkast som er ført eller slettet, aldri vises som ugjort.
    const maks = b.maks_alder == null ? 60_000 : Math.min(60_000, Math.max(0, Number(b.maks_alder) || 0) * 1000);
    const fersk = utkastHusk && Date.now() - utkastHusk.tid < maks ? utkastHusk.lister : null;
    const hentetFra = Date.now();
    // deno-lint-ignore no-explicit-any
    const lister: Record<string, any[]> = {};
    const t = fersk ? null : (await sql`select fiken.token() as t`)[0];
    for (const type of ["sales", "purchases"]) {
      // Side for side (feiljakt 12.12): med over 100 utkast ble de eldre aldri sjekket. Tidsgrense 20 s per side.
      const alle: any[] = fersk ? fersk[type] ?? [] : [];
      for (let side = 0; !fersk && side < 50; side++) {
        const r = await fetch(`${FIKEN}/${type}/drafts?pageSize=100&page=${side}`,
          { headers: { Authorization: `Bearer ${t!.t}` }, signal: AbortSignal.timeout(20000) });
        if (!r.ok) return json({ feil: fikenFeiltekst(r.status, await r.text(), "regnskap-utkast") }, 502);
        const del = (await r.json()) as any[];
        alle.push(...del);
        const sider = Number(r.headers.get("Fiken-Api-Page-Count") ?? NaN);
        if (del.length < 100 || (isFinite(sider) && side + 1 >= sider)) break;
      }
      lister[type] = alle;
      for (const d of alle) {
        const sum = (d.lines ?? []).reduce((a: number, l: any) => a + Number(l.gross ?? 0), 0);
        if (Math.abs(sum - belop) > 1) continue;
        ut.push({
          uuid: d.uuid, type: type === "sales" ? "SALG" : "KJOP",
          tekst: (d.lines ?? []).map((l: any) => l.text ?? l.description ?? "").filter(Boolean).join(", "),
          konto: d.lines?.[0]?.incomeAccount ?? d.lines?.[0]?.account ?? null,
          bilag: (d.attachments ?? []).map((a: any) => ({ navn: a.filename, url: a.downloadUrlWithFikenNormalUserCredentials })),
        });
      }
    }
    // Huskes bare når begge listene ble hentet hele (en feil over returnerer før hit)
    if (!fersk) utkastHusk = { tid: hentetFra, lister };
    return json({ ok: true, utkast: ut });
  } catch (e) {
    if ((e as Error)?.name === "TimeoutError") return json({ feil: "Fiken svarte ikke innen 20 sekunder" }, 504);
    return json({ feil: (e as Error).message ?? "Ukjent feil" }, 500);
  }
});
