// Sakspapirene til PC-en: feil nøkkel gir ingenting, og bare papirene databasen peker på, hentes fra lageret.
// balanse-ok: den ene klammen er en ødelagt JSON-tekst som testen sender
import { hent } from "./hent.ts";

const lik = (a: unknown, b: unknown, hva: string) => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${hva}: ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); };
const N = "n".repeat(48), ID = "00000000-0000-4000-8000-000000000001";

// deno-lint-ignore no-explicit-any
async function prov(body: any, o: { nokkel?: string; db?: unknown; dbStatus?: number; lager?: number; metode?: string } = {}) {
  const { behandle } = await hent("supabase/functions/sakspapirer/index.ts", []), kall: { url: string; body?: string }[] = [], ekte = globalThis.fetch;
  globalThis.fetch = ((url: string, i: RequestInit) => {
    kall.push({ url: String(url), body: i.body as string });
    if (url.includes("/storage/")) return Promise.resolve(new Response("PDF", { status: o.lager ?? 200 }));
    return Promise.resolve(Response.json(o.db ?? null, { status: o.dbStatus ?? 200 }));
  }) as typeof fetch;
  try {
    const r: Response = await behandle(new Request("https://test.invalid/sakspapirer", { method: o.metode ?? "POST", headers: { "x-nokkel": o.nokkel ?? N }, body: o.metode === "GET" ? undefined : typeof body === "string" ? body : JSON.stringify(body) }));
    return { status: r.status, tekst: await r.text(), kall };
  } finally { globalThis.fetch = ekte; }
}

Deno.test("sakspapirer: uten riktig nøkkel kommer ingenting ut", async () => {
  for (const nokkel of ["", "kort", "x".repeat(200), "n".repeat(47) + "'"]) { const r = await prov({ hva: "liste" }, { nokkel }); lik([r.status, r.kall.length], [401, 0], "form"); }
  for (const b of [{ hva: "liste" }, { hva: "fil", id: ID }]) { const r = await prov(b); lik([r.status, r.kall.length], [401, 1], "avvist av databasen"); }
  lik((await prov({ hva: "registrer", kode: "a".repeat(64) }, { db: false })).status, 401, "feil kode");
});
Deno.test("sakspapirer: liste, fil og tekst", async () => {
  lik((await prov({ hva: "liste" }, { db: [{ id: ID }] })).tekst, JSON.stringify([{ id: ID }]), "liste");
  const f = await prov({ hva: "fil", id: ID }, { db: { sti: "2026/a b/æ?.pdf", tekst: null } });
  lik([f.status, f.tekst, f.kall[1].url], [200, "PDF", "https://test.invalid/storage/v1/object/mote/2026/a%20b/%C3%A6%3F.pdf"], "fil");
  const t = await prov({ hva: "fil", id: ID }, { db: { sti: null, tekst: "Innkalling" } }); lik([t.tekst, t.kall.length], ["Innkalling", 1], "tekst");
  lik((await prov({ hva: "fil", id: ID }, { db: {} })).status, 404, "ukjent papir");
  lik((await prov({ hva: "fil", id: ID }, { db: { sti: "x" }, lager: 500 })).status, 502, "lageret er nede");
  lik((await prov({ hva: "registrer", kode: "a".repeat(64) }, { db: true })).status, 200, "registrert");
});
Deno.test("sakspapirer: alt annet avvises uten å nå databasen", async () => {
  for (const b of [{ hva: "slett", id: ID }, { hva: "fil", id: "../x" }, { hva: "fil" }, { hva: "registrer", kode: "x" }, "{", null, { hva: "liste", x: "y".repeat(2000) }]) { const r = await prov(b); if (r.status !== 400 && !(b as { x?: string })?.x) throw new Error(`${JSON.stringify(b)}: ${r.status}`); if (r.status === 400) lik(r.kall.length, 0, "kall"); }
  lik((await prov(null, { metode: "GET" })).status, 405, "GET");
  lik((await prov({ hva: "liste" }, { dbStatus: 500, db: "hemmelig" })).tekst, '{"feil":"Noe gikk galt"}', "feil sier ingenting");
});
