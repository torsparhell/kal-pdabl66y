// Døra til «sitter Tor i møte?»: bare det felles byggeoppsettet (felles-apple.yml) på main.
import { hent } from "./hent.ts";

const lik = (a: unknown, b: unknown, hva: string) => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${hva}: ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); };
const REPO = "torsparhell/kal-pdabl66y";
const FELLES = `${REPO}/.github/workflows/felles-apple.yml@refs/heads/main`;
const OK = { repository: REPO, ref: "refs/heads/main", workflow_ref: `${REPO}/.github/workflows/hjem-ios.yml@refs/heads/main`, job_workflow_ref: FELLES };

Deno.test("mac-stille: bare det felles byggeoppsettet på main slipper inn", async () => {
  const { slipperInn } = await hent("supabase/functions/mac-stille/index.ts", []);
  lik(slipperInn(OK), true, "riktig");
  lik(slipperInn({ ...OK, workflow_ref: `${REPO}/.github/workflows/brev-mac.yml@refs/heads/main` }), true, "en annen app som kaller det felles oppsettet");
  lik(slipperInn({ ...OK, repository: "noen/andre" }), false, "annet repo");
  lik(slipperInn({ ...OK, ref: "refs/heads/prove/x" }), false, "annen gren");
  lik(slipperInn({ ...OK, job_workflow_ref: `${REPO}/.github/workflows/voidlink-ios.yml@refs/heads/main` }), false, "annen workflow");
  lik(slipperInn({ ...OK, job_workflow_ref: `${REPO}/.github/workflows/felles-apple.yml@refs/heads/prove/x` }), false, "det felles oppsettet fra en annen gren");
  lik(slipperInn({ repository: REPO, ref: "refs/heads/main", workflow_ref: FELLES }), false, "uten job_workflow_ref");
  lik(slipperInn({}), false, "tomt");
});
