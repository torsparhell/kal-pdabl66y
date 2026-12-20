// Edge-funksjonen «kjoring-sql» (Tor 20.12.2026): all SQL fra Claude i kjøringene på API-kreditten går gjennom denne.
// Den logger inn i databasen som rollen «kjoring» (ikke administrator): ingen hemmeligheter, ikke Elisabeths data, ikke
// config, ingen sletting. Se supabase/migrasjoner/2026-12-20-kjoring-rolle.sql.
// - Hver setning kjøres for seg (utvidet protokoll = nøyaktig én setning), alle i ÉN transaksjon. Feiler én, lagres ingenting.
// - Transaksjons- og sesjonskommandoer avvises, så Claude ikke kan avslutte transaksjonen selv.
// - Før transaksjonen lagres, fjernes nettkall (pg_net) til andre enn våre egne tjenester – databasen kan ikke nekte rollen
//   pg_net (den er åpen for alle roller hos Supabase), så dette er sperren mot å sende data ut.
// - Det rollen blir nektet, logges i public.kjoring_nektet.
import postgres from "npm:postgres@3.4.5";
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const EGNE = "^https://(oqdjxiokzjepznvhbvkn\\.supabase\\.co|api\\.fiken\\.no)/";
const FORBUDT = /^(begin|start|commit|end|rollback|abort|savepoint|release|prepare|deallocate|execute|set|reset|discard|listen|unlisten|notify|copy|call|lock)\b/i;
const MAKS_SVAR = 300_000;

// deno-lint-ignore no-explicit-any
let sql: any = null;
async function kobling() {
  if (sql) return sql;
  const { data: pw, error } = await db.rpc("kjoring_passord");
  if (error || !pw) throw new Error("fant ikke passordet til kjoring");
  const u = new URL(Deno.env.get("SUPABASE_DB_URL")!);
  const ref = u.username.split(".")[1];
  u.username = ref ? `kjoring.${ref}` : "kjoring";
  u.password = pw;
  sql = postgres(u.toString(), { max: 2, idle_timeout: 20, connect_timeout: 15, onnotice: () => {} });
  return sql;
}

// Deler en SQL-tekst i setninger ved semikolon utenfor strenger, navn i anførselstegn, dollar-sitater og kommentarer.
export function del(tekst: string): string[] {
  const ut: string[] = []; let start = 0, i = 0; const n = tekst.length;
  while (i < n) {
    const c = tekst[i], d = tekst[i + 1];
    if (c === "-" && d === "-") { const j = tekst.indexOf("\n", i); i = j < 0 ? n : j + 1; }
    else if (c === "/" && d === "*") { let dybde = 1; i += 2; while (i < n && dybde) { if (tekst[i] === "/" && tekst[i + 1] === "*") { dybde++; i += 2; } else if (tekst[i] === "*" && tekst[i + 1] === "/") { dybde--; i += 2; } else i++; } }
    else if (c === "'") { const esc = i > 0 && /[eE]/.test(tekst[i - 1]) && !(i > 1 && /[A-Za-z0-9_]/.test(tekst[i - 2])); i++; while (i < n) { if (esc && tekst[i] === "\\") i += 2; else if (tekst[i] === "'") { if (tekst[i + 1] === "'") i += 2; else { i++; break; } } else i++; } }
    else if (c === '"') { i++; while (i < n) { if (tekst[i] === '"') { if (tekst[i + 1] === '"') i += 2; else { i++; break; } } else i++; } }
    else if (c === "$") { const m = /^\$([A-Za-z_][A-Za-z0-9_]*)?\$/.exec(tekst.slice(i, i + 70)); if (m && !(i > 0 && /[A-Za-z0-9_]/.test(tekst[i - 1]))) { const j = tekst.indexOf(m[0], i + m[0].length); i = j < 0 ? n : j + m[0].length; } else i++; }
    else if (c === ";") { ut.push(tekst.slice(start, i)); start = ++i; }
    else i++;
  }
  ut.push(tekst.slice(start));
  return ut.map((s) => s.trim()).filter((s) => s.replace(/--[^\n]*|\/\*[\s\S]*?\*\//g, "").trim() !== "");
}
const forst = (s: string) => s.replace(/^(\s|--[^\n]*\n?|\/\*[\s\S]*?\*\/)+/, "").replace(/^\(+\s*/, "");

const svar = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });
async function nektet(jobb: string, kode: string, melding: string, sporring: string) {
  await db.from("kjoring_nektet").insert({ jobb, kode, melding: melding.slice(0, 500), sporring: sporring.slice(0, 2000) }).then(() => {}, () => {});
}

Deno.serve(async (req) => {
  const { data: ok } = await db.rpc("claude_proxy_sjekk", { p_nokkel: (req.headers.get("x-planlagt") ?? "").trim() });
  if (ok !== true) return svar({ feil: "nei" }, 401);
  const b = await req.json().catch(() => ({}));
  const jobb = String(b.jobb ?? "?").slice(0, 40), tekst = String(b.query ?? "");
  const setninger = del(tekst);
  if (!setninger.length) return svar({ feil: "tom spørring" }, 400);
  for (const s of setninger) {
    if (FORBUDT.test(forst(s))) {
      await nektet(jobb, "forbudt", "Transaksjons- eller sesjonskommando", s);
      return svar({ feil: `Ikke lov i kjøringene: «${forst(s).slice(0, 30)}». Bruk vanlige select/insert/update. Ingenting i dette kallet ble lagret.` });
    }
  }
  try {
    const q = await kobling();
    // deno-lint-ignore no-explicit-any
    let siste: any = [];
    let fjernet = 0;
    // deno-lint-ignore no-explicit-any
    await q.begin(async (tx: any) => {
      for (const s of setninger) siste = await tx.unsafe(s, [], { prepare: true });
      const f = await tx.unsafe("delete from net.http_request_queue where url !~ $1 returning id", [EGNE], { prepare: true });
      fjernet = f.length;
    });
    if (fjernet) await nektet(jobb, "nettkall", `${fjernet} nettkall ut av databasen ble stoppet`, tekst);
    const rader = Array.from(siste ?? []);
    let ut = JSON.stringify(rader);
    let kuttet = false;
    if (ut.length > MAKS_SVAR) { ut = ut.slice(0, MAKS_SVAR); kuttet = true; }
    return svar({ kommando: siste?.command ?? null, antall: siste?.count ?? rader.length, rader: ut, kuttet, setninger: setninger.length });
  } catch (e) {
    // deno-lint-ignore no-explicit-any
    const x = e as any;
    const kode = String(x.code ?? "");
    const melding = String(x.message ?? e).slice(0, 600);
    if (kode === "42501" || kode === "28P01" || kode === "28000") await nektet(jobb, kode, melding, tekst);
    if (/^(08|57P|28)/.test(kode) || /CONNECT|ECONN|timeout/i.test(String(x.code ?? x.name ?? ""))) { try { await sql?.end({ timeout: 1 }); } catch { /* */ } sql = null; }
    const tillegg = kode === "42501"
      ? " Kjøringene har ikke tilgang til dette (egen databasebruker fra 20.12.2026). Ikke prøv andre veier: hopp over, og skriv det i ikke_sjekket eller rapporten."
      : "";
    return svar({ feil: `${melding}${tillegg} Ingenting i dette kallet ble lagret.`, kode });
  }
});
