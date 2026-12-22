// Edge-funksjonen «kjoring-sql» (Tor 20.12.2026): all SQL fra Claude i kjøringene på API-kreditten går gjennom denne.
// Den logger inn i databasen som rollen «kjoring» (ikke administrator): ingen hemmeligheter, ikke Elisabeths data, ikke
// config, ingen sletting. Se supabase/migrasjoner/2026-12-20-kjoring-rolle.sql.
// - Hver setning kjøres for seg (utvidet protokoll = nøyaktig én setning), alle i ÉN transaksjon. Feiler én, lagres ingenting.
// - Transaksjons- og sesjonskommandoer avvises, så Claude ikke kan avslutte transaksjonen selv.
// - Før transaksjonen lagres, fjernes nettkall (pg_net) til andre enn våre egne tjenester – databasen kan ikke nekte rollen
//   pg_net (den er åpen for alle roller hos Supabase), så dette er sperren mot å sende data ut.
// - Det rollen blir nektet, logges i public.kjoring_nektet.
// - 22.12.2026 (feiljakt fe-supabase-01, sik-supabase-3): hver transaksjon merkes med hvilken jobb den er (kjoring_merk,
//   med et bevis bare denne funksjonen kjenner), så databasen kan si nei per jobb – f.eks. får bare gjennomgang, retting og
//   feilmeldinger skrive i feiljakt_funn. Oppryddingen i pg_net-køen tar bare kjøringens egne kall (kjoring_rydd_nettkall).
//   pg_net-tabellene kan ikke stenges for rollen i databasen (Supabase gir dem til alle), så setninger som nevner dem,
//   eller som kjører SQL bygget som tekst, avvises her. Det er en brems, ikke en vegg.
import postgres from "npm:postgres@3.4.5";
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const EGNE = "^https://(oqdjxiokzjepznvhbvkn\\.supabase\\.co|api\\.fiken\\.no)/";
const FORBUDT = /^(begin|start|commit|end|rollback|abort|savepoint|release|prepare|deallocate|execute|set|reset|discard|listen|unlisten|notify|copy|call|lock|do|declare|fetch|move|close|create(?!\s+(?:temp|temporary)\s+table\b))\b/i;
// pg_net-køen og svarene kan inneholde nøkler fra andre jobber; query_to_xml o.l. kjører SQL bygget som tekst.
const SPERRET = /http_request_queue|_http_response|http_collect_response|_await_response|query_to_xml|table_to_xml|cursor_to_xml|schema_to_xml|database_to_xml|kjoring_merk|kjoring_passord|pg_stat_statements|pg_stat_activity|dblink/i;
// Finner slutten på en kommentar, streng, dollar-sitat eller navn i anførselstegn som starter i t[i] – null for vanlig SQL.
// Skal lese teksten akkurat som Postgres: er de uenige om hvor en streng slutter, kan SQL gjemmes for sperren under
// (feiljakt 2026-12-22-ko-edge-1: ' inne i "navn", kommentar avsluttet av \r, E-streng som fortsetter på neste linje,
// lange dollar-merker og merker eller navn med æøå).
const NAVN = /[A-Za-z0-9_$\u0080-\uffff]/;
const DOLLAR = /\$(?:[A-Za-z_\u0080-\uffff][A-Za-z0-9_\u0080-\uffff]*)?\$/y;
const FORTSETT = /(?:[ \t\f\v]|--[^\r\n]*)*[\r\n](?:\s|--[^\r\n]*[\r\n])*'/y;
function ledd(t: string, i: number): { til: number; slag: "kommentar" | "streng" | "navn" } | null {
  const n = t.length, c = t[i], d = t[i + 1];
  if (c === "-" && d === "-") { let j = i; while (j < n && t[j] !== "\n" && t[j] !== "\r") j++; return { til: Math.min(j + 1, n), slag: "kommentar" }; }
  if (c === "/" && d === "*") {
    let dybde = 1, j = i + 2;
    while (j < n && dybde) { if (t[j] === "/" && t[j + 1] === "*") { dybde++; j += 2; } else if (t[j] === "*" && t[j + 1] === "/") { dybde--; j += 2; } else j++; }
    return { til: Math.min(j, n), slag: "kommentar" };
  }
  if (c === "'") {
    const esc = i > 0 && /[eE]/.test(t[i - 1]) && !(i > 1 && NAVN.test(t[i - 2]));
    let j = i + 1;
    while (j < n) {
      if (esc && t[j] === "\\") j += 2;
      else if (t[j] !== "'") j++;
      else if (t[j + 1] === "'") j += 2;
      else {
        j++;
        FORTSETT.lastIndex = j;
        if (!esc || !FORTSETT.test(t)) break;
        j = FORTSETT.lastIndex;   // E'a' <linjeskift> 'b' er én streng, og \ virker også i den andre delen
      }
    }
    return { til: Math.min(j, n), slag: "streng" };
  }
  if (c === '"') { let j = i + 1; while (j < n) { if (t[j] !== '"') j++; else if (t[j + 1] === '"') j += 2; else { j++; break; } } return { til: j, slag: "navn" }; }
  if (c === "$" && !(i > 0 && NAVN.test(t[i - 1]))) {
    DOLLAR.lastIndex = i;
    const m = DOLLAR.exec(t);
    if (m) { const j = t.indexOf(m[0], i + m[0].length); return { til: j < 0 ? n : j + m[0].length, slag: "streng" }; }
  }
  return null;
}
// Tekst i strenger og kommentarer teller ikke (et funn i feiljakt_funn kan trygt NEVNE køen): bare selve SQL-en sjekkes.
export function utenTekst(t: string): string {
  let ut = "", i = 0;
  while (i < t.length) {
    const l = ledd(t, i);
    if (!l) { ut += t[i++]; continue; }
    ut += l.slag === "kommentar" ? " " : l.slag === "streng" ? "''" : t.slice(i, l.til);
    i = l.til;
  }
  return ut;
}
const sperret = (s: string) => { const u = utenTekst(s); return /\bu&"/i.test(u) || SPERRET.test(u.replace(/"/g, "")); };
const MAKS_SVAR = 300_000;

// deno-lint-ignore no-explicit-any
let sql: any = null;
let bevis = "";
async function kobling() {
  if (sql) return sql;
  const { data: pw, error } = await db.rpc("kjoring_passord");
  if (error || !pw) throw new Error("fant ikke passordet til kjoring");
  const u = new URL(Deno.env.get("SUPABASE_DB_URL")!);
  const ref = u.username.split(".")[1];
  u.username = ref ? `kjoring.${ref}` : "kjoring";
  u.password = pw;
  bevis = String(pw);
  sql = postgres(u.toString(), { max: 2, idle_timeout: 20, connect_timeout: 15, onnotice: () => {},
    // Datoer og tider sendes videre som Postgres skriver dem. Før ble de gjort om til UTC («…Z»), og møtene fikk feil time i gjøremålene (22.12.2026)
    types: { date: { to: 1184, from: [1082, 1114, 1184], serialize: (x: unknown) => x as string, parse: (x: string) => x } } });
  return sql;
}

// Deler en SQL-tekst i setninger ved semikolon utenfor strenger, navn i anførselstegn, dollar-sitater og kommentarer.
export function del(tekst: string): string[] {
  const ut: string[] = []; let start = 0, i = 0;
  while (i < tekst.length) {
    const l = ledd(tekst, i);
    if (l) i = l.til;
    else if (tekst[i] === ";") { ut.push(tekst.slice(start, i)); start = ++i; }
    else i++;
  }
  ut.push(tekst.slice(start));
  return ut.map((s) => s.trim()).filter((s) => utenTekst(s).trim() !== "");
}
// Kommentarer kan ligge inni hverandre i Postgres; utenTekst håndterer det (sikkerhetsprøvene 22.12.2026: et kall med nøstet
// kommentar foran slapp forbi FORBUDT). Funksjoner («create function») er stengt fordi kroppen er tekst sperren ikke ser.
const forst = (s: string) => utenTekst(s).replace(/^[\s(]+/, "");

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
    if (sperret(s)) {
      await nektet(jobb, "sperret", "Køen for nettkall, svarene og SQL bygget som tekst er stengt for kjøringene", s);
      return svar({ feil: "Ikke lov i kjøringene: køen for nettkall (pg_net) og SQL bygget som tekst er stengt. Ikke prøv andre veier: hopp over, og skriv det i ikke_sjekket eller rapporten. Ingenting i dette kallet ble lagret.", kode: "42501" });
    }
  }
  try {
    const q = await kobling();
    // deno-lint-ignore no-explicit-any
    let siste: any = [];
    let fjernet = 0;
    // deno-lint-ignore no-explicit-any
    await q.begin(async (tx: any) => {
      await tx.unsafe("set local timezone = 'Europe/Oslo'");
      await tx.unsafe("select public.kjoring_merk($1, $2)", [jobb, bevis], { prepare: true });
      for (const s of setninger) siste = await tx.unsafe(s, [], { prepare: true });
      const f = await tx.unsafe("select public.kjoring_rydd_nettkall($1) as n", [EGNE], { prepare: true });
      fjernet = Number(f?.[0]?.n ?? 0);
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
