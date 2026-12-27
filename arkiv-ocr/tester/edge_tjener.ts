// Kjører den ekte macDor() fra Edge-funksjonen mot testbasen. Alt den spør Google om, går til den falske Google-tjeneren i kjor_test.py.
import postgres from "npm:postgres@3.4.5";
import { hent } from "../../tester/edge/hent.ts";
const G = `http://127.0.0.1:${Deno.env.get("GOOGLE_PORT")}`;
const ekte = globalThis.fetch;
// deno-lint-ignore no-explicit-any
globalThis.fetch = ((u: any, v: any) => {
  const a = new URL(String(u));
  if (!/(^|\.)googleapis\.com$/.test(a.hostname)) throw new Error("uventet nettkall");
  return ekte(`${G}/edge/${a.hostname}${a.pathname}${a.search}`, v);
}) as typeof fetch;
const { macDor } = await hent("supabase/functions/arkiv-indekser/index.ts", ["macDor"], { "npm:postgres": (_: string, o: Record<string, unknown>) => postgres(Deno.env.get("PG")!, o) });
Deno.serve({ port: Number(Deno.env.get("EDGE_PORT")), hostname: "127.0.0.1", onListen: () => console.log("klar") }, async (r) => {
  if (r.headers.get("authorization") !== "Bearer bevis.arkiv-ocr") return new Response("nei", { status: 401 });
  try { return await macDor(await r.json()); } catch (e) { console.error(e); return new Response("feil", { status: 500 }); }
});
