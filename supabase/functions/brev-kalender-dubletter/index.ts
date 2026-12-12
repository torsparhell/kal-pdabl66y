// Midlertidig (Tor 2.12.2026): finner doble avtaler i Tors EGNE Google-kalendere og kan slette valgte.
// Kalles bare med brev_push_cron-nøkkelen (fra SQL via pg_net). Hemmelighetene forlater aldri serveren.
import { createClient } from "npm:@supabase/supabase-js@2";
const GOOGLE_CLIENT_ID = "519873067283-3ncrts506266do5o4nvgafrrvbj5a5ne.apps.googleusercontent.com";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

async function tilgang(refresh: string): Promise<string> {
  const r = await fetch("https://oauth2.googleapis.com/token", { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: GOOGLE_CLIENT_ID, refresh_token: refresh, grant_type: "refresh_token" }) });
  const j = await r.json();
  if (!j.access_token) throw new Error("token: " + (j.error ?? r.status));
  return j.access_token;
}

const norm = (s: string) => (s ?? "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^a-z0-9æøå]+/g, " ").trim();

Deno.serve(async (req) => {
  const nøkkel = (req.headers.get("x-brev-push") ?? "").trim();
  const { data, error } = await db.rpc("brev_push_hent", { p_nokkel: nøkkel });
  if (error) return new Response("nei", { status: 401 });
  const body = await req.json().catch(() => ({}));
  const kontoer = (data.kontoer as any[]).filter((k) => k.type === "gmail" && k.hemmelighet);
  const tokens: Record<string, string> = {};
  for (const k of kontoer) { try { tokens[k.konto_id] = await tilgang(k.hemmelighet); } catch (e) { /* */ } }

  if (body.slett) {
    const ut: any[] = [];
    for (const s of body.slett as { konto: string; kal: string; id: string }[]) {
      const t = tokens[s.konto];
      const r = await fetch(`https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(s.kal)}/events/${encodeURIComponent(s.id)}?sendUpdates=none`,
        { method: "DELETE", headers: { authorization: `Bearer ${t}` } });
      ut.push({ ...s, status: r.status });
    }
    return new Response(JSON.stringify({ slettet: ut }), { headers: { "content-type": "application/json" } });
  }

  const fra = new Date(Date.now() - 30 * 86400000).toISOString();
  const til = new Date(Date.now() + 550 * 86400000).toISOString();
  const alle: any[] = [];
  const kalendere: any[] = [];
  for (const k of kontoer) {
    const t = tokens[k.konto_id]; if (!t) continue;
    const cl = await (await fetch("https://www.googleapis.com/calendar/v3/users/me/calendarList?minAccessRole=owner", { headers: { authorization: `Bearer ${t}` } })).json();
    for (const c of cl.items ?? []) {
      if (c.accessRole !== "owner") continue;
      if (body.egne && !body.egne.includes(c.id)) continue;
      kalendere.push({ konto: k.etikett, kal: c.summary, id: c.id, primary: !!c.primary });
      let side: string | undefined;
      do {
        const u = new URL(`https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(c.id)}/events`);
        u.searchParams.set("timeMin", fra); u.searchParams.set("timeMax", til); u.searchParams.set("singleEvents", "true");
        u.searchParams.set("maxResults", "2500"); if (side) u.searchParams.set("pageToken", side);
        const ev = await (await fetch(u, { headers: { authorization: `Bearer ${t}` } })).json();
        for (const e of ev.items ?? []) {
          if (e.status === "cancelled") continue;
          alle.push({ konto: k.konto_id, kontoNavn: k.etikett, kal: c.id, kalNavn: c.summary, id: e.id, tittel: e.summary ?? "",
            start: e.start?.dateTime ?? e.start?.date, slutt: e.end?.dateTime ?? e.end?.date, laget: e.created,
            arrangor: e.organizer?.email ?? null, egenArr: !!e.organizer?.self, deltakere: (e.attendees ?? []).length,
            ical: e.iCalUID, gjentar: !!e.recurringEventId });
        }
        side = ev.nextPageToken;
      } while (side);
    }
  }
  if (body.egne) return new Response(JSON.stringify({ kalendere, alle }), { headers: { "content-type": "application/json" } });
  const grupper: Record<string, any[]> = {};
  for (const e of alle) {
    const key = `${new Date(e.start).getTime()}|${new Date(e.slutt).getTime()}|${norm(e.tittel)}`;
    (grupper[key] ??= []).push(e);
  }
  const dobbel = Object.values(grupper).filter((g) => g.length > 1);
  return new Response(JSON.stringify({ kalendere, antall: alle.length, dobbel }), { headers: { "content-type": "application/json" } });
});
