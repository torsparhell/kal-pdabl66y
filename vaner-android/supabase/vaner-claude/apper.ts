// Elisabeths tre apper henger sammen (Tor 15.12.2026: «hver app skal ikke være siloet»).
// SAMME FIL ligger i trening/supabase/trening-claude/apper.ts og vaner-android/supabase/vaner-claude/apper.ts – endre begge.
//
// Live-Claude i hver app kjenner alle tre appene. Ber hun om en endring uten å si hvilken app, gjelder den appen hun står i.
// Ber hun om en annen app eller «alle appene», legges ønsket for de andre appene i tabellen elisabeth_onsker, og
// byggejobben for den appen startes (Vaner: vaner-claude.yml, Løft/75 Hard: trening-claude.yml).
// Data deles allerede: appene bruker samme konto, så én app kan lese en annen apps tabell (f.eks. vann fra Vaner i 75 Hard).

export const APPER = ["vaner", "loft", "hard75"] as const;
export type App = typeof APPER[number];

export const NAVN: Record<App, string> = { vaner: "Vaner", loft: "Løft", hard75: "75 Hard" };
export const OM: Record<App, string> = {
  vaner: "Vaner, en vanesporer som Tor (mannen hennes) har fått laget for henne i stedet for Fabulous",
  loft: "Løft, en treningslogg for vektløfting som Tor (mannen hennes) har fått laget for henne",
  hard75: "75 Hard, en sjekkliste for 75-dagersutfordringen som Tor (mannen hennes) har fått laget for henne",
};
const BESKRIVELSE_NOKKEL: Record<App, string> = { vaner: "det_appen_har", loft: "loft:det_appen_har", hard75: "hard75:det_appen_har" };
const WORKFLOW: Record<App, string> = { vaner: "vaner-claude.yml", loft: "trening-claude.yml", hard75: "trening-claude.yml" };

// deno-lint-ignore no-explicit-any
type Db = any;

/** Beskrivelsene av de andre appene (den egne appen har sin egen, versjonssjekkede tekst i prompten). */
export async function andreBeskrivelser(admin: Db, app: App): Promise<string> {
  const andre = APPER.filter((a) => a !== app);
  const { data } = await admin.from("vaner_oppsett").select("nokkel, verdi").in("nokkel", andre.map((a) => BESKRIVELSE_NOKKEL[a]));
  return andre.map((a) => {
    const v = (data ?? []).find((d: { nokkel: string }) => d.nokkel === BESKRIVELSE_NOKKEL[a])?.verdi ?? "";
    return `- ${NAVN[a]}: ${v || "(ingen beskrivelse ennå)"}`;
  }).join("\n");
}

/** Tekst til systemprompten: hun eier tre apper og kan endre alle herfra. */
export function tvers(app: App, andre: string): string {
  return `
ELISABETHS APPER HENGER SAMMEN. Hun har tre apper som alle er hennes, med samme konto: Vaner, Løft og 75 Hard. Hun er administrator for alle tre, og fra denne chatten kan hun be om endringer i hvilken som helst av dem, eller i alle på en gang (for eksempel samme tema i alle appene).
- Sier hun ikke hvilken app, gjelder ønsket ${NAVN[app]}, appen hun står i nå.
- Nevner hun en annen app, eller «alle appene», «appene mine», «alle temaene» o.l., gjelder ønsket de appene.
- Appene kan dele data med hverandre fordi de bruker samme konto (for eksempel at vann fra Vaner vises i 75 Hard). Det bygges i appen som skal vise dataene.
- Fyll alltid ut «apper» i verktøyet med de appene ønsket gjelder når bygg er true. Si gjerne hvilke apper som blir endret, og at hun får beskjed i chatten i hver app når oppdateringen er klar der.
Det de andre appene har nå:
${andre}
`;
}

export const APPER_FELT = {
  type: "array",
  items: { type: "string", enum: [...APPER] },
  description: "Hvilke av appene endringen gjelder (vaner, loft, hard75). Tom eller utelatt = appen hun står i nå.",
};

/** Velger mål-appene fra live-svaret. Ugyldige navn ignoreres; ingen gyldige = appen hun står i. */
export function malApper(app: App, fra: unknown): App[] {
  const liste = Array.isArray(fra) ? fra.map(String).filter((a): a is App => (APPER as readonly string[]).includes(a)) : [];
  return liste.length ? [...new Set(liste)] : [app];
}

/** Legger ønsket inn for de andre appene og starter byggejobbene deres. Returnerer workflowene som ble startet. */
export async function videresend(admin: Db, uid: string, fraApp: App, mal: App[], tekst: string, oppgave: string,
  startet: Set<string>, start: (workflow: string) => Promise<void>): Promise<void> {
  for (const a of mal.filter((m) => m !== fraApp)) {
    const { error } = await admin.from("elisabeth_onsker").insert({
      user_id: uid, app: a, fra_app: fraApp, tekst: `[Fra chatten i ${NAVN[fraApp]}] ${tekst}`.slice(0, 8000),
      oppgave: oppgave ? `${oppgave} (gjelder ${NAVN[a]})` : null,
    });
    if (error) { console.error("elisabeth_onsker", error); continue; }
    if (!startet.has(WORKFLOW[a])) { startet.add(WORKFLOW[a]); await start(WORKFLOW[a]); }
  }
}

export async function dispatch(workflow: string, agent: string) {
  const t = Deno.env.get("GITHUB_DISPATCH_TOKEN");
  if (!t) { console.error("GITHUB_DISPATCH_TOKEN mangler"); return; }
  try {
    const r = await fetch(`https://api.github.com/repos/torsparhell/kal-pdabl66y/actions/workflows/${workflow}/dispatches`, {
      method: "POST",
      headers: { Authorization: `Bearer ${t}`, Accept: "application/vnd.github+json", "User-Agent": agent, "X-GitHub-Api-Version": "2022-11-28" },
      body: JSON.stringify({ ref: "main" }),
      signal: AbortSignal.timeout(15_000),
    });
    if (!r.ok) console.error("GitHub dispatch", workflow, r.status, await r.text());
  } catch (e) { console.error("GitHub dispatch", workflow, e); }
}
