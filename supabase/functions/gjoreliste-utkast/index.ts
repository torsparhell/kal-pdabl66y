// gjoreliste-utkast (Tor 21.12.2026: «Her burde utkastet vært vist i menyen til høyre»): finner e-postutkastet som hører til
// et gjøremål og gir det tilbake, så Gjøreliste kan vise det i oppgaven (til, emne, teksten). Leser bare – sender og endrer
// ingenting, og bruker ingen KI. Først utkast som er knyttet til oppgaven (brev_claude_utkast.task_id), så Gmail-kladdene i
// kontoene Brev kjenner, med flest felles ord med oppgaven (og kontoen som nevnes i oppgaveteksten, f.eks. kasserer@).
// Inn { task_id }  (innlogget som Tor)   Ut { utkast: { konto, til, kopi, blindkopi, emne, tekst, id } | null }
import postgres from "npm:postgres@3.4.5";
import { createClient } from "npm:@supabase/supabase-js@2";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2, idle_timeout: 20 });
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-innsamler" };
const svar = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

async function googleToken(konto: string): Promise<string | null> {
  const [k] = await sql`select s.decrypted_secret as refresh from public.brev_push_kontoer k
    left join vault.decrypted_secrets s on s.id = k.hemmelighet_id where lower(k.epost) = lower(${konto}) and k.type = 'gmail'`;
  if (!k?.refresh) return null;
  const t = await fetch("https://oauth2.googleapis.com/token", { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com", refresh_token: k.refresh, grant_type: "refresh_token" }) });
  const tj = await t.json().catch(() => ({}));
  return tj.access_token ?? null;
}

function b64dekod(s: string): string {
  const b = atob(s.replace(/-/g, "+").replace(/_/g, "/"));
  return new TextDecoder().decode(Uint8Array.from(b, (c) => c.charCodeAt(0)));
}
// deno-lint-ignore no-explicit-any
function tekstFra(p: any): string {
  if (!p) return "";
  if (p.mimeType === "text/plain" && p.body?.data) return b64dekod(p.body.data);
  for (const del of p.parts ?? []) { const t = tekstFra(del); if (t) return t; }
  if (p.mimeType === "text/html" && p.body?.data) return b64dekod(p.body.data).replace(/<br\s*\/?>/gi, "\n").replace(/<\/p>/gi, "\n\n").replace(/<[^>]+>/g, "").replace(/&nbsp;/g, " ");
  return "";
}
// deno-lint-ignore no-explicit-any
const hode = (m: any, n: string) => (m.payload?.headers ?? []).find((h: any) => h.name.toLowerCase() === n)?.value ?? "";
const ord = (s: string) => new Set((s.toLowerCase().match(/[a-zæøå0-9]{4,}/g) ?? []).filter((w) => !["send", "sende", "e-posten", "posten", "utkast", "utkastet", "ligger", "kontoen", "denne", "dette", "eller", "skal", "kan", "med"].includes(w)));

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const bruker = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
    });
    const { data: eier } = await bruker.rpc("is_owner");
    if (eier !== true) return svar(403, { feil: "Bare for Tor" });
    const { task_id } = await req.json();
    const [t] = await sql`select id, t, w from public.tasks where id = ${String(task_id ?? "")}`;
    if (!t) return svar(404, { feil: "fant ikke oppgaven" });
    const kontoer = (await sql`select lower(epost) epost from public.brev_push_kontoer where type = 'gmail'`).map((x) => x.epost as string);
    const knyttet = await sql`select konto, emne from public.brev_claude_utkast where task_id = ${t.id} order by laget desc limit 3`.catch(() => []);
    const tekst = `${t.t} ${t.w ?? ""}`;
    const nevnt = kontoer.filter((k) => tekst.toLowerCase().includes(k.split("@")[0] + "@"));
    const rekke = [...new Set([...knyttet.map((x) => String(x.konto).toLowerCase()), ...nevnt, ...kontoer])].slice(0, 4);
    const oppOrd = ord(tekst);
    // Gjennomgang 21.12.2026: kontoene og utkastene hentes samtidig, med tidsgrense på hvert Gmail-kall,
    // så ett kall som henger ikke holder hele panelet.
    const hent = (url: string, h: Record<string, string>) =>
      fetch(url, { headers: h, signal: AbortSignal.timeout(8000) }).then((r) => r.json()).catch(() => null);
    // deno-lint-ignore no-explicit-any
    const kandidater: { poeng: number; utkast: any }[] = [];
    await Promise.all(rekke.map(async (konto) => {
      const token = await Promise.race([googleToken(konto), new Promise<null>((r) => setTimeout(() => r(null), 8000))]).catch(() => null);
      if (!token) return;
      const h = { authorization: `Bearer ${token}` };
      const l = await hent("https://gmail.googleapis.com/gmail/v1/users/me/drafts?maxResults=15", h);
      // deno-lint-ignore no-explicit-any
      await Promise.all((l?.drafts ?? []).map(async (d: any) => {
        const m = (await hent(`https://gmail.googleapis.com/gmail/v1/users/me/drafts/${d.id}?format=full`, h))?.message;
        if (!m) return;
        const emne = hode(m, "subject"), body = tekstFra(m.payload).trim();
        let poeng = 0;
        if (knyttet.some((x) => String(x.emne).toLowerCase() === emne.toLowerCase())) poeng += 100;
        const dOrd = ord(`${emne} ${body.slice(0, 3000)}`);
        for (const w of oppOrd) if (dOrd.has(w)) poeng += 1;
        if (nevnt.includes(konto)) poeng += 1;
        kandidater.push({ poeng, utkast: { id: d.id, konto, til: hode(m, "to"), kopi: hode(m, "cc"), blindkopi: hode(m, "bcc"), emne, tekst: body.slice(0, 20000) } });
      }));
    }));
    kandidater.sort((x, y) => y.poeng - x.poeng);
    const best = kandidater[0]?.utkast ?? null, bestPoeng = kandidater[0]?.poeng ?? 0;
    // Tre felles ord holdt ikke: krever nå minst 40 % av oppgavens ord (3–6 ord), eller samme emne som et knyttet utkast
    const grense = Math.max(3, Math.min(6, Math.ceil(oppOrd.size * 0.4)));
    return svar(200, { utkast: bestPoeng >= grense ? best : null });
  } catch (e) {
    return svar(500, { feil: String((e as Error)?.message ?? e).slice(0, 300) });
  }
});
