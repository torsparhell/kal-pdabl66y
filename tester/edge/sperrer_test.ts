// Sperrene: SQL-vakta for kjøringene, WP-kommandoene og Home Assistant. Slipper en av dem gjennom noe, er det alvorlig.
import assert from "node:assert/strict";
import { hent } from "./hent.ts";
const lik = assert.deepEqual;

Deno.test("SQL deles bare ved semikolon utenfor strenger, kommentarer og dollarsitater", async () => {
  const { del } = await hent("supabase/functions/kjoring-sql/index.ts", []);
  lik(del("select 1; select ';' ; select $$a;b$$; -- c;d\n/* x;/* y; */ z */ select 2; -- slutt"),
    ["select 1", "select ';'", "select $$a;b$$", "-- c;d\n/* x;/* y; */ z */ select 2"]);
  lik(del("select 'it''s; ok'; select e'a\\'; b'; select \"a;b\""), ["select 'it''s; ok'", "select e'a\\'; b'", 'select "a;b"']);
});

Deno.test("SQL-vakta stopper køen for nettkall og transaksjonskommandoer, men ikke tekst som nevner dem", async () => {
  const { sperret, FORBUDT, forst } = await hent("supabase/functions/kjoring-sql/index.ts", ["sperret", "FORBUDT", "forst"]);
  for (const s of ["select * from net.http_request_queue", 'select * from net."http_request_queue"', "select query_to_xml('select 1',true,true,'')", 'select U&"a"', "select/* x */ * from net._http_response"]) lik(sperret(s), true, s);
  for (const s of ["insert into feiljakt_funn(tekst) values ('http_request_queue er åpen')", "select 1 -- pg_stat_activity", "select $$dblink$$"]) lik(sperret(s), false, s);
  for (const s of ["commit", " /* a */ rollback", "-- x\nset role postgres", "(do $$ $$", "COPY t to stdout"]) lik(FORBUDT.test(forst(s)), true, s);
  for (const s of ["select 1", "update a set b = 1", "with x as (select 1) select * from x"]) lik(FORBUDT.test(forst(s)), false, s);
});

Deno.test("WP-kommandoer: bare det som er uttrykkelig lov", async () => {
  const { lovlig } = await hent("supabase/functions/wp-ko/index.ts", []);
  lik(lovlig("wp post list --post_type=post --post_status=publish"), 'post list --post_type="post" --post_status="publish" --url=oslo.lokmann.no');
  for (const k of ["post delete 5", "post list; rm -rf /", "post list --exec=phpinfo", "post list --require=/tmp/x.php", "post list --post_type=post\nuser list", "post get 5 $(id)",
    "post list --post_type=post --post_type=page", "option get admin_email", "post list --url=andre.no", "post list --fields='a'", "eval 'x'", "post create --post_title=x"]) lik(lovlig(k), null, k);
});

Deno.test("Hjem: lås, port, garasje og alarm slippes aldri gjennom", async () => {
  const { farlig, sjekkTjeneste } = await hent("supabase/functions/hjem/index.ts", ["farlig", "sjekkTjeneste"]);
  for (const v of [
    { type: "call_service", domain: "lock", service: "unlock", target: { entity_id: "all" } },
    { type: "call_service", domain: "homeassistant", service: "turn_on", target: { entity_id: "light.a" } },
    { type: "call_service", domain: "light", service: "turn_on", target: { area_id: "gang" } },
    { service: "cover.open_cover", data: { entity_id: "cover.x" } }, { a: [{ b: "Åpne port" }] }, { entity_id: "switch.garasje_1" },
    { type: "auth/long_lived_access_token" }, { sti: "/api/services/lock/unlock", body: {} }, { sti: "/api/../auth" }, { type: "supervisor/api", method: "post" },
  ]) assert(farlig(v), JSON.stringify(v));
  for (const v of [{ type: "get_states" }, { port: 8123 }, { type: "call_service", domain: "light", service: "turn_on", target: { entity_id: "light.stue" } }, { alias: "Dempe lys i stua" }]) lik(farlig(v), null, JSON.stringify(v));

  lik(sjekkTjeneste("light", "turn_on", { entity_id: "light.stue", rgb: 1 }), { entity_id: "light.stue" });
  for (const [d, t, x] of [["lock", "unlock", { entity_id: "lock.a" }], ["light", "turn_on", { entity_id: ["light.a", "lock.b"] }], ["light", "turn_on", {}], ["script", "turn_on", { entity_id: "script.annet" }]] as const) {
    lik(sjekkTjeneste(d, t, x as any), null, `${d}.${t}`);
  }
});
// balanse-ok: parentesene som mangler makker, står i tekst og mønstre med vilje
