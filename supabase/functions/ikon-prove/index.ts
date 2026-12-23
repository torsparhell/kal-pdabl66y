// MIDLERTIDIG (23.12.2026): prøver den ekte ikontegningen med oppdiktede apper. Slettes rett etter prøven. Leser og skriver ingen data,
// og bestillingene står her, så den kan ikke brukes til noe annet. Samme tegnekode, ledetekst, modell og kvote som chatten.
import { type IkonOnske, tegnTre } from "../_felles/ikonvalg.ts";
const SHA = "ab8709febc5b3f7a03045b49d8a56aa0e151f28739e8f9bffd45685a62e153f7";
const o = (f: string, onske = "", juster: number | null = null): IkonOnske => ({ for: f, onske, juster });
// [bestilling, henger det første kallet?]
const RUNDER: [IkonOnske, boolean][] = [
  [o("Fuglebrettet: noterer fuglene som kommer til fuglebrettet"), false],
  [o("Skapet: oversikt over klær og hva som passer sammen", "lys og pastell, gjerne lyseblått"), false],
  [o("Puslespillet: hvor mange brikker man har lagt"), true],
  [o("Teboka: noterer teer man har smakt", "koselig og litt magisk"), true],
  [o("Nattlampa: loggfører hvor godt man har sovet", "lys pastell"), false],
];
Deno.serve(async (req) => {
  const b = await req.json().catch(() => ({}));
  const sha = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(String(b.k ?? ""))))].map((x) => x.toString(16).padStart(2, "0")).join("");
  if (sha !== SHA) return new Response("nei", { status: 401 });
  const runde = RUNDER[Number(b.n)];
  if (!runde) return new Response("ukjent", { status: 400 });
  const kall: unknown[] = [], ekte = globalThis.fetch;
  globalThis.fetch = (async (u: string, i: RequestInit) => {
    if (!String(u).includes("anthropic")) return ekte(u, i);
    const t = Date.now(), sendt = JSON.parse(String(i.body));
    if (runde[1] && !kall.length) { kall.push({ henger: true }); return await new Promise<Response>((_, nei) => i.signal!.addEventListener("abort", () => { kall[0] = { henger: true, ms: Date.now() - t }; nei(new Error("avbrutt")); })); }
    try {
      const r = await ekte(u, i), j = await r.clone().json().catch(() => null);
      kall.push({ ms: Date.now() - t, status: r.status, modell: j?.model, stopp: j?.stop_reason, bruk: j?.usage, feil: j?.error?.message, rettes: sendt.messages.length > 1 ? sendt.messages.at(-1).content?.[0]?.content : undefined, levert: j?.content?.find((c: { type: string }) => c.type === "tool_use")?.input?.forslag });
      return r;
    } catch (e) { kall.push({ ms: Date.now() - t, avbrutt: String(e) }); throw e; }
  }) as typeof fetch;
  const start = Date.now();
  try { const tre = await tegnTre(runde[0], null, start + 70_000, "claude-sonnet-5-5"); return Response.json({ n: b.n, bestilling: runde[0], ms: Date.now() - start, tre, kall }); }
  finally { globalThis.fetch = ekte; }
});
