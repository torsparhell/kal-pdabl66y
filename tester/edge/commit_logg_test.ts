// Døra til git_commits: bare commit-logg.yml på main, og bare rader som ser ut som commits.
import { hent } from "./hent.ts";

const lik = (a: unknown, b: unknown, hva: string) => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${hva}: ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); };
const REPO = "torsparhell/kal-pdabl66y";
const OK = { repository: REPO, ref: "refs/heads/main", workflow_ref: `${REPO}/.github/workflows/commit-logg.yml@refs/heads/main` };
const RAD = { sha: "a".repeat(40), tid: "2026-12-22T10:00:00+01:00", forfatter: "Claude", melding: "Oppdiktet" };

Deno.test("commit-logg: bare den riktige workflowen slipper inn", async () => {
  const { slipperInn } = await hent("supabase/functions/commit-logg/index.ts", []);
  lik(slipperInn(OK), true, "riktig");
  lik(slipperInn({ ...OK, repository: "noen/andre" }), false, "annet repo");
  lik(slipperInn({ ...OK, ref: "refs/heads/prove/x" }), false, "annen gren");
  lik(slipperInn({ ...OK, workflow_ref: `${REPO}/.github/workflows/voidlink-ios.yml@refs/heads/main` }), false, "annen workflow");
  lik(slipperInn({}), false, "tomt");
});

Deno.test("commit-logg: bare ekte commit-rader", async () => {
  const { rader } = await hent("supabase/functions/commit-logg/index.ts", []);
  lik(rader([RAD]), [RAD], "gyldig");
  lik(rader([{ ...RAD, gren: "x", lagt_inn: "2020-01-01" }]), [RAD], "andre kolonner tas ikke med");
  for (const [hva, inn] of [["tom", []], ["ikke liste", {}], ["null", null], ["feil sha", [{ ...RAD, sha: "x" }]], ["feil tid", [{ ...RAD, tid: "i går" }]], ["for mange", Array(201).fill(RAD)]] as const) lik(rader(inn), null, hva);
});
