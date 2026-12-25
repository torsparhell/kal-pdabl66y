// Nødbremsen (23.12.2026): hun har ingen vanlig byggegrense, men etter 30 kjøringer på et døgn venter resten til neste morgen, så en feil ikke
// går i ring. Tallet og tellingen ligger i databasen (vaner_oppsett «bygg:grense», elisabeth_bygg_start). Svarer den ikke, bygges det som før:
// et ønske skal aldri stoppe på bremsen.
// deno-lint-ignore no-explicit-any
type Db = any;

/** Er bremsen på, og når er neste morgen («i morgen tidlig», etter midnatt «senere på morgenen»)? */
export async function bremsen(admin: Db): Promise<{ venter: boolean; naar: string }> {
  const { data, error } = await admin.rpc("elisabeth_bygg_status");
  if (error) console.error("byggsperre", error.code);
  return { venter: !error && data?.fullt === true, naar: String(data?.naar ?? "i morgen tidlig") };
}
/** Ber om plass til kjøringen. false = vent til i morgen. Samme kjøring telles én gang, så en ferdig endring alltid kan leveres. */
export async function byggPlass(admin: Db, kjoring: unknown, kjede: "vaner" | "trening"): Promise<boolean> {
  const { data, error } = await admin.rpc("elisabeth_bygg_start", { p_kjoring: String(kjoring ?? ""), p_kjede: kjede });
  if (error) console.error("byggsperre", error.code);
  if (error || data !== false) return true;
  await siFra(admin, kjede);
  return false;
}
/** Ønsker som ble fanget av bremsen etter at hun fikk svar: én rolig setning i chatten hun skrev i, høyst én gang i døgnet (databasen passer på). */
export async function siFra(admin: Db, kjede: string): Promise<void> {
  const { error } = await admin.rpc("elisabeth_bygg_si_fra", { p_kjede: kjede });
  if (error) console.error("byggsperre si fra", error.code);
}
/**
 * Må det hun nettopp ba om vente, får hun vite det i det samme svaret, også når Claude glemte setningen. `bygg`: noe skal bygges i en app hun har.
 * En helt ny app eller et nytt navn gir ingen setning, for de følger ikke bremsen. Ba hun om begge deler (`ogsaaNytt`), sies det hva som venter.
 */
export function medVentebeskjed(tekst: string, bygg: boolean, s: { venter?: boolean; kjorer: boolean; naar?: string }, ogsaaNytt = false): string {
  if (!bygg || !s.venter) return tekst;
  const naar = s.naar ?? "i morgen tidlig";
  if (tekst.toLowerCase().includes(naar)) return tekst;
  const hva = ogsaaNytt ? "endringene i appene du har," : "dette";
  return `${tekst}\n\n${s.kjorer ? `Det kan hende jeg først begynner på ${hva} ${naar}.` : `Jeg begynner på ${hva} ${naar}.`}`;
}
/** Kalles når svaret er lagret, så hun ikke får den samme beskjeden én gang til. */
export async function huskSagt(admin: Db): Promise<void> {
  const { error } = await admin.rpc("elisabeth_bygg_sagt");
  if (error) console.error("byggsperre sagt", error.code);
}
