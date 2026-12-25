// Beeper-lytteren mot oppdiktet Beeper og database, uten nett: en melding som dukker opp sent, lagres,
// og det som alt er sendt, sendes ikke igjen. node tester/chrome/beeper.mjs
import http from "node:http";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";

const HER = path.dirname(new URL(import.meta.url).pathname);
const hjem = fs.mkdtempSync(path.join(os.tmpdir(), "beeper-"));
const meldinger = [{ id: "1", timestamp: new Date().toISOString(), text: "oppdiktet ny", senderName: "Test" }];
const sendt = [];
const t = http.createServer((q, s) => {
  s.setHeader("content-type", "application/json");
  if (q.url.startsWith("/v1/chats/")) return s.end(JSON.stringify({ items: meldinger, hasMore: false }));
  s.end(JSON.stringify({ items: [{ id: "c", title: "Testrom", lastActivity: new Date().toISOString() }], hasMore: false }));
});
await new Promise((ok) => t.listen(0, "127.0.0.1", ok));
// Databasen byttes ut ved å fange kallene i lytteren sin egen prosess.
const stubb = path.join(hjem, "stubb.mjs");
fs.writeFileSync(stubb, `const ekte = globalThis.fetch;
globalThis.fetch = async (u, o) => {
  if (!String(u).includes("supabase.co")) return ekte(u, o);
  if (String(u).endsWith("beeper_inn")) process.stdout.write("INN " + JSON.stringify(JSON.parse(o.body).p_meldinger.map((m) => m.id)) + "\\n");
  return new Response("0");
};`);
const lytter = spawn("node", ["--import", stubb, path.join(HER, "../../beeper-lytter/beeper.mjs")], {
  env: { PATH: process.env.PATH, HOME: hjem, BEEPER_URL: `http://127.0.0.1:${t.address().port}`, BEEPER_TOKEN: "x", BEEPER_LYTTER_NOKKEL: "x", BEEPER_MINUTTER: "0.01" },
});
lytter.stdout.on("data", (d) => { for (const l of String(d).split("\n")) if (l.startsWith("INN ")) sendt.push(...JSON.parse(l.slice(4))); });
await new Promise((ok) => setTimeout(ok, 1200));
meldinger.push({ id: "2", timestamp: new Date(Date.now() - 3 * 3600_000).toISOString(), text: "oppdiktet sen", senderName: "Test" });
await new Promise((ok) => setTimeout(ok, 2000));
lytter.kill(); t.close(); fs.rmSync(hjem, { recursive: true, force: true });
const riktig = JSON.stringify(sendt) === JSON.stringify(["1", "2"]);
console.log(riktig ? "ok: sen melding lagret, ingen sendt to ganger" : "FEIL: sendt " + JSON.stringify(sendt));
process.exit(riktig ? 0 : 1);
