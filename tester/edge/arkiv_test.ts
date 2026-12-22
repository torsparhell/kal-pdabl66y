// Arkivet leser bare diskene som står i arkiv.oppsett. Mangler kartet, skal alt stoppe – ikke slette dokumenter.
import assert from "node:assert/strict";
import { hent } from "./hent.ts";

Deno.test("Arkivdiskene: gyldig kart leses, alt annet stopper", async () => {
  const { lesDisker } = await hent("supabase/functions/arkiv-indekser/index.ts", []);
  assert.deepEqual(lesDisker('{"disk-1":"Prøvearkivet"}'), { "disk-1": "Prøvearkivet" });
  for (const v of [undefined, null, "", "{}", "[]", "tull", '["a"]', '{"disk-1":""}', '{"disk-1":3}']) assert.throws(() => lesDisker(v), String(v));
});
