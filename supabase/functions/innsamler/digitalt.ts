// «(digitalt)» bak tittelen på digitale møter (Tor 7.12.2026), ett sted for alle (Tor 30.12.2026 kl. 13.08). Før gjorde hver utgave av
// Almanakk og Brev det selv, og merket kom tilbake når noen fjernet det.
//   - Bare kalenderne i config «digitalt-merking», og bare møter Tor selv står bak. Aldri andres.
//   - Hvert møte vurderes merket én gang (innsamling.digitalt). Fjerner noen merket, kommer det aldri tilbake.
//   - Av-knapp: "paa": false i config «digitalt-merking». "prov" skriver bare i loggen.
// Ren logikk uten nett: prøves i supabase/tester/innsamler/digitalt_test.ts.

export type Hendelse = {
  id: string; summary?: string; status?: string; location?: string; description?: string; hangoutLink?: string; recurringEventId?: string;
  eventType?: string; start?: { dateTime?: string; date?: string }; end?: { dateTime?: string };
  organizer?: { self?: boolean }; attendees?: { email?: string; displayName?: string; resource?: boolean }[];
  conferenceData?: { entryPoints?: { entryPointType?: string; uri?: string }[] };
};

const ORD = /(^|[^\p{L}])(digital[te]?|teams|zoom|google meet|webex|whereby|videomøte|nettmøte)(?![\p{L}])/iu;
const LENKE = /https?:\/\/([\w-]+\.)*(zoom\.us|teams\.microsoft\.com|teams\.live\.com|meet\.google\.com|whereby\.com|webex\.com)\//i;
const MERKE = "(digitalt)";

export const erMerket = (t: string) => t.toLowerCase().includes(MERKE) || ORD.test(t);

/** Digitalt: videolenke eller «Teams» i sted. Et møterom eller en adresse betyr oppmøte, også når Google har lagt til en Meet-lenke selv. */
export function erDigital(e: Hendelse): boolean {
  if ((e.attendees ?? []).some((a) => a.resource || /møterom/i.test(a.displayName ?? "") || /@resource\.calendar\.google\.com$/i.test(a.email ?? ""))) return false;
  const sted = (e.location ?? "").trim();
  if (sted) return !/møterom/i.test(sted) && (ORD.test(sted) || LENKE.test(sted + "/"));
  return !!e.hangoutLink || (e.conferenceData?.entryPoints ?? []).some((p) => p.entryPointType === "video") || LENKE.test(e.description ?? "");
}

/** nokkel = serien eller møtet. ny = tittelen som skal skrives, null når møtet alt sier at det er digitalt. */
export type Funn = { nokkel: string; for_: string; ny: string | null };

export function finn(hendelser: Hendelse[], avgjort: Set<string>, naa = Date.now()): Funn[] {
  const serier = new Map<string, Map<string, number>>();
  for (const e of hendelser) if (e.recurringEventId) {
    const m = serier.get(e.recurringEventId) ?? new Map<string, number>();
    m.set(e.summary ?? "", (m.get(e.summary ?? "") ?? 0) + 1); serier.set(e.recurringEventId, m);
  }
  const vanlig = (id: string) => [...serier.get(id)!].sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1))[0][0];
  const ut = new Map<string, Funn>();
  for (const e of hendelser) {
    const t = (e.summary ?? "").trim();
    if (!t || e.status === "cancelled" || !e.start?.dateTime || Date.parse(e.end?.dateTime ?? e.start.dateTime) <= naa) continue;
    if (e.eventType && e.eventType !== "default") continue;
    if (e.organizer?.self !== true) continue;
    // Har én forekomst egen tittel, endres bare den. Ellers endres serien én gang.
    const nokkel = e.recurringEventId && (e.summary ?? "") === vanlig(e.recurringEventId) ? e.recurringEventId : e.id;
    if (avgjort.has(nokkel) || (e.recurringEventId && avgjort.has(e.recurringEventId)) || ut.has(nokkel)) continue;
    if (erMerket(t)) ut.set(nokkel, { nokkel, for_: t, ny: null });
    else if (erDigital(e)) ut.set(nokkel, { nokkel, for_: t, ny: `${t} ${MERKE}` });
  }
  return [...ut.values()];
}
