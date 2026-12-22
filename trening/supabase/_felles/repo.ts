// Hvilket repo som bygger Elisabeths apper akkurat nå (22.12.2026). Raden «bygg:repo» i vaner_oppsett er den eneste bryteren:
// live-svarene, vakta og dørene til byggejobbene leser den, så omkoblingen skjer i ett steg og kan angres på samme måte
// (elisabeth_bytt_repo, kjøres av omkobling/koble.sh i elisabeth-apper). Mangler raden, gjelder det gamle repoet.
// deno-lint-ignore no-explicit-any
type Db = any;
export const EIER = "torsparhell";
/** Navn → GitHubs faste id (står i OIDC-beviset, uendret selv om repoet bytter navn). */
export const REPOER: Record<string, string> = { "kal-pdabl66y": "1439429489", "elisabeth-apper": "1506935444" };
export const GAMMELT = "kal-pdabl66y";

export async function aktivtRepo(admin: Db): Promise<string> {
  const { data, error } = await admin.from("vaner_oppsett").select("verdi").eq("nokkel", "bygg:repo").maybeSingle();
  if (error) throw error; // aldri gjett: feil repo kunne gitt to bygg av samme ønske
  return data?.verdi && data.verdi in REPOER ? data.verdi : GAMMELT;
}
/** «https://api.github.com/repos/<eier>/<aktivt repo>» */
export async function apiAdresse(admin: Db): Promise<string> { return `https://api.github.com/repos/${EIER}/${await aktivtRepo(admin)}`; }
/** Er OIDC-beviset fra et av våre repoer, main og riktig workflow? Gir navnet på repoet, ellers null. */
export function fraRepo(claims: Record<string, unknown>, workflow: string): string | null {
  const wf = String(claims.workflow_ref ?? "").split("@")[0];
  if (claims.ref !== "refs/heads/main" || !wf.endsWith(workflow)) return null;
  return Object.keys(REPOER).find((n) => REPOER[n] === String(claims.repository_id)) ?? null;
}
