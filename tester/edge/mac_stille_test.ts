// Døra til «sitter Tor i møte?»: bare det felles byggeoppsettet (felles-apple.yml) på main, og skjermbildene.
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

Deno.test("mac-stille: skjermbildene slipper inn fra main og grenene sine", async () => {
  const { slipperInn } = await hent("supabase/functions/mac-stille/index.ts", []);
  const bilder = (ref: string, fil = "skjermbilder-ios.yml", fra = ref) => slipperInn({ repository: REPO, ref, job_workflow_ref: `${REPO}/.github/workflows/${fil}@${fra}` });
  lik(bilder("refs/heads/skjermbilder/hjem-ios"), true, "egen gren");
  lik(bilder("refs/heads/main"), true, "main");
  lik(bilder("refs/heads/prove/x"), false, "annen gren");
  lik(bilder("refs/tags/skjermbilder/x"), false, "merke");
  lik(bilder("refs/heads/skjermbilder/x", "provebygg.yml"), false, "annen workflow på grenen");
  lik(bilder("refs/heads/skjermbilder/x", "skjermbilder-ios.yml", "refs/heads/prove/x"), false, "workflowen fra en annen gren");
});

Deno.test("mac-stille: prøvebygget slipper inn fra grenene prove/… (møter i prøveuka, 2.1.2027)", async () => {
  const { slipperInn } = await hent("supabase/functions/mac-stille/index.ts", []);
  const prove = (ref: string, fil = "provebygg.yml", fra = ref) => slipperInn({ repository: REPO, ref, job_workflow_ref: `${REPO}/.github/workflows/${fil}@${fra}` });
  lik(prove("refs/heads/prove/abc1234567"), true, "prøvegren");
  lik(prove("refs/heads/main"), false, "prøvebygget fra main");
  lik(prove("refs/heads/veggprove/hjem"), false, "annen gren");
  lik(prove("refs/tags/prove/x"), false, "merke");
  lik(prove("refs/heads/prove/x", "voidlink-ios.yml"), false, "annen workflow på prøvegrenen");
  lik(prove("refs/heads/prove/x", "provebygg.yml", "refs/heads/main"), false, "workflowen fra en annen gren");
  lik(slipperInn({ repository: "noen/andre", ref: "refs/heads/prove/x", job_workflow_ref: "noen/andre/.github/workflows/provebygg.yml@refs/heads/prove/x" }), false, "annet repo");
});
