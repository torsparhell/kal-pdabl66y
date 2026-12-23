// Den romslige sperren (23.12.2026): etter et visst antall byggekjøringer på et døgn venter resten til neste morgen. Tallet og tellingen ligger
// i databasen (vaner_oppsett «bygg:grense», elisabeth_bygg_start). Svarer den ikke, bygges det som før – et ønske skal aldri stoppe på sperren.
// deno-lint-ignore no-explicit-any
type Db = any;

/** Er dagens bygg brukt opp? */
export async function byggFullt(admin: Db): Promise<boolean> {
  const { data, error } = await admin.rpc("elisabeth_bygg_fullt");
  if (error) console.error("byggsperre", error.code);
  return !error && data === true;
}
/** Ber om plass til kjøringen. false = vent til i morgen. Samme kjøring telles én gang, så en ferdig endring alltid kan leveres. */
export async function byggPlass(admin: Db, kjoring: unknown, kjede: "vaner" | "trening"): Promise<boolean> {
  const { data, error } = await admin.rpc("elisabeth_bygg_start", { p_kjoring: String(kjoring ?? ""), p_kjede: kjede });
  if (error) console.error("byggsperre", error.code);
  return !!error || data !== false;
}
