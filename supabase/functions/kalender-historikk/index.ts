// Engangshenting av kalenderhistorikk (Tor 7.12.2026: «bruk den som en engangsgreie for å hente og lagre historikk»).
// Leser alle Google-kalendere kontoene i Brev har tilgang til (samme innlogging som innsamleren), også skjulte,
// fra 1.12.2025 til 14 dager før i dag, og lagrer dem i public.kalender_historikk (ryddes ikke bort).
// Én kalender per kjøring (Supabase gir 2 s CPU), og hver kjøring starter neste.
//   POST /kalender-historikk { i?: number }   header x-innsamler = vault «innsamler_nokkel»
import postgres from "npm:postgres@3.4.5";

const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";
const URL_ = Deno.env.get("SUPABASE_URL")!;
const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2, idle_timeout: 20 });
const FRA = "2025-12-01T00:00:00+01:00";
// deno-lint-ignore no-explicit-any
declare const EdgeRuntime: any;

async function logg(melding: string) {
  try { await sql`insert into innsamling.logg (del, melding) values ('kalender-historikk', ${melding.slice(0, 2000)})`; } catch { /* */ }
}
async function tilgang(refresh: string): Promise<string> {
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: refresh, grant_type: "refresh_token" }),
  });
  const j = await r.json();
  if (!j.access_token) throw new Error("Google-innloggingen må fornyes i Brev");
  return j.access_token;
}
const tekst = (h: string) => h.replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]+>/g, "").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").trim();

// Alle kalendere fra alle Google-kontoene, i fast rekkefølge (uten dubletter)
async function liste() {
  const kontoer = await sql`select k.epost, s.decrypted_secret as hemmelighet from public.brev_push_kontoer k
    left join vault.decrypted_secrets s on s.id = k.hemmelighet_id where k.type = 'gmail' and s.decrypted_secret is not null order by k.epost`;
  const ut: { id: string; navn: string; konto: string; token: string }[] = [];
  const sett = new Set<string>();
  for (const k of kontoer) {
    let token: string;
    try { token = await tilgang(k.hemmelighet); } catch (e) { await logg(`${k.epost}: ${(e as Error).message}`); continue; }
    const cl = await (await fetch("https://www.googleapis.com/calendar/v3/users/me/calendarList?maxResults=250&showHidden=true",
      { headers: { authorization: `Bearer ${token}` } })).json();
    for (const c of cl.items ?? []) {
      if (sett.has(c.id)) continue;
      sett.add(c.id);
      ut.push({ id: c.id, navn: c.summaryOverride ?? c.summary, konto: k.epost, token });
    }
  }
  return ut;
}

async function en(i: number) {
  const alle = await liste();
  const c = alle[i];
  if (!c) { await logg(`ferdig: ${alle.length} kalendere`); return; }
  const til = new Date(Date.now() - 13 * 864e5).toISOString();
  // deno-lint-ignore no-explicit-any
  const rader: any[] = [];
  let side: string | undefined;
  try {
    do {
      const u = new URL(`https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(c.id)}/events`);
      u.searchParams.set("timeMin", FRA); u.searchParams.set("timeMax", til); u.searchParams.set("singleEvents", "true");
      u.searchParams.set("maxResults", "2500");
      if (side) u.searchParams.set("pageToken", side);
      const ev = await (await fetch(u, { headers: { authorization: `Bearer ${c.token}` } })).json();
      if (ev.error) throw new Error(ev.error.message);
      for (const e of ev.items ?? []) {
        if (e.status === "cancelled") continue;
        rader.push({
          id: `${c.id}|${e.id}`, kalender_id: c.id, kalender: c.navn, konto: c.konto, tittel: e.summary ?? "(uten tittel)",
          sted: e.location ?? null, beskrivelse: e.description ? tekst(e.description).slice(0, 4000) : null,
          start: e.start?.dateTime ?? (e.start?.date ? `${e.start.date}T00:00:00+01:00` : null),
          slutt: e.end?.dateTime ?? (e.end?.date ? `${e.end.date}T00:00:00+01:00` : null),
          heldag: !!e.start?.date, arrangor: e.organizer?.displayName ?? e.organizer?.email ?? null,
        });
      }
      side = ev.nextPageToken;
    } while (side);
    for (let j = 0; j < rader.length; j += 200) {
      // deno-lint-ignore no-explicit-any
      await sql`insert into public.kalender_historikk ${(sql as any)(rader.slice(j, j + 200), "id", "kalender_id", "kalender", "konto", "tittel", "sted",
        "beskrivelse", "start", "slutt", "heldag", "arrangor")}
        on conflict (id) do update set tittel = excluded.tittel, sted = excluded.sted, beskrivelse = excluded.beskrivelse,
          start = excluded.start, slutt = excluded.slutt, hentet = now()`;
    }
    await logg(`${i + 1}/${alle.length} ${c.navn}: ${rader.length}`);
  } catch (e) {
    await logg(`${i + 1}/${alle.length} ${c.navn}: FEIL ${(e as Error).message}`);
  }
  const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel'`;
  await fetch(`${URL_}/functions/v1/kalender-historikk`, {
    method: "POST", headers: { "content-type": "application/json", "x-innsamler": n.decrypted_secret }, body: JSON.stringify({ i: i + 1 }),
  }).then((r) => r.body?.cancel()).catch((e) => logg((e as Error).message));
}

Deno.serve(async (req) => {
  const [n] = await sql`select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel'`;
  if (!n || (req.headers.get("x-innsamler") ?? "") !== n.decrypted_secret) return new Response("nei", { status: 401 });
  const inn = await req.json().catch(() => ({}));
  const p = en(Number(inn.i ?? 0)).catch((e) => logg((e as Error).message));
  try { EdgeRuntime.waitUntil(p); } catch { /* */ }
  return Response.json({ ok: true }, { status: 202 });
});
