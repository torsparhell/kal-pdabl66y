// epost-live og claude-proxy: avkryssing fra Beeper og taket på svarlengden
import assert from "node:assert/strict";
import { hent } from "./hent.ts";
const lik = assert.deepEqual;

Deno.test("Beeper: gjøremål krysses bare av når Claude peker på en melding Tor har skrevet selv", async () => {
  const { erTorsMelding } = await hent("supabase/functions/epost-live/index.ts", []);
  const fraTor = [false, true, false];
  for (const nr of [2, "2", "#2"]) lik(erTorsMelding(nr, fraTor), true, String(nr));
  for (const nr of [1, 3, 0, 4, -1, 1.5, null, undefined, "", "Tor", [2], true]) lik(erTorsMelding(nr, fraTor), false, String(nr));
  lik(erTorsMelding(1, undefined), false);
});

Deno.test("Claude-proxyen: tenkebudsjettet er alltid mindre enn svarlengden etter avkorting", async () => {
  const { kortNed } = await hent("supabase/functions/claude-proxy/index.ts", []);
  const lang = { max_tokens: 128000, thinking: { type: "enabled", budget_tokens: 127999 } };
  lik(kortNed(lang), true);
  lik(lang, { max_tokens: 64000, thinking: { type: "enabled", budget_tokens: 48000 } });
  const lite = { max_tokens: 100000, thinking: { type: "enabled", budget_tokens: 10000 } };
  kortNed(lite); lik(lite.thinking.budget_tokens, 10000);
  const uten = { max_tokens: 100000, thinking: { type: "adaptive" } };
  kortNed(uten); lik(uten, { max_tokens: 64000, thinking: { type: "adaptive" } });
  const kort = { max_tokens: 5000, thinking: { type: "enabled", budget_tokens: 4000 } };
  lik(kortNed(kort), false); lik(kort.max_tokens, 5000);
});
