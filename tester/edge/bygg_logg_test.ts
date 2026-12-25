// Døra til bygg_vakt: bare byggevakt.yml på main, og bare rader som ser ut som bygg.
import { hent } from "./hent.ts";

const lik = (a: unknown, b: unknown, hva: string) => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${hva}: ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); };
const REPO = "torsparhell/kal-pdabl66y";
const OK = { repository: REPO, ref: "refs/heads/main", workflow_ref: `${REPO}/.github/workflows/byggevakt.yml@refs/heads/main` };
const RAD = { run_id: 123, app: "handle-ios", sha: "a".repeat(40), melding: "Oppdiktet", forsok: 1, status: "rodt", fra_code: true, utdrag: "feil", ferdig: "2026-12-25T10:00:00Z" };

Deno.test("bygg-logg: bare den riktige workflowen slipper inn", async () => {
  const { slipperInn } = await hent("supabase/functions/bygg-logg/index.ts", []);
  lik(slipperInn(OK), true, "riktig");
  lik(slipperInn({ ...OK, repository: "noen/andre" }), false, "annet repo");
  lik(slipperInn({ ...OK, ref: "refs/heads/prove/x" }), false, "annen gren");
  lik(slipperInn({ ...OK, workflow_ref: `${REPO}/.github/workflows/commit-logg.yml@refs/heads/main` }), false, "annen workflow");
  lik(slipperInn({}), false, "tomt");
});

Deno.test("bygg-logg: bare ekte byggerader", async () => {
  const { rader } = await hent("supabase/functions/bygg-logg/index.ts", []);
  lik(rader([RAD]), [RAD], "gyldig");
  lik(rader([{ ...RAD, tatt_av: "x", losning: "y" }]), [RAD], "kan ikke reservere eller lukke");
  lik(rader([{ ...RAD, fra_code: "ja" }])[0].fra_code, false, "fra_code må være true");
  for (const [hva, inn] of [["tom", []], ["ikke liste", {}], ["null", null], ["feil sha", [{ ...RAD, sha: "x" }]], ["feil status", [{ ...RAD, status: "ok" }]],
    ["feil app", [{ ...RAD, app: "../x" }]], ["feil tid", [{ ...RAD, ferdig: "i går" }]], ["for mange", Array(301).fill(RAD)]] as const) lik(rader(inn), null, hva);
});
