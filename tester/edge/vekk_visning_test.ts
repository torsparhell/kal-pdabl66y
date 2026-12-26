// Vekking av PC-en: bare Tor slipper inn, bare vekkesignalet sendes, og ingenting fra kallet når fram til Home Assistant.
import { hent } from "./hent.ts";

const lik = (a: unknown, b: unknown, hva: string) => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${hva}: ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); };
const START = { id: 7, tid: "2026-12-26T22:00:00Z", mac: "00:00:5E:00:53:01", kringkasting: "192.0.2.255" };

// deno-lint-ignore no-explicit-any
async function prov(o: { eier?: unknown; start?: any; ha?: (number | "nede")[]; metode?: string; auth?: boolean }) {
  const { behandle } = await hent("supabase/functions/vekk-visning/index.ts", []);
  // deno-lint-ignore no-explicit-any
  const kall: { url: string; body: any }[] = [], ha = [...(o.ha ?? [200, 200])], ekte = globalThis.fetch;
  globalThis.fetch = ((url: string, i: RequestInit) => {
    kall.push({ url: String(url), body: JSON.parse(String(i.body)) });
    if (url.endsWith("/is_owner")) return Promise.resolve(Response.json(o.eier ?? true));
    if (url.endsWith("/vekk_visning_start")) return Promise.resolve(Response.json(o.start ?? START));
    if (url.endsWith("/vekk_visning_ferdig")) return Promise.resolve(new Response(null, { status: 204 }));
    const s = ha.shift()!;
    return s === "nede" ? Promise.reject(new Error("nede")) : Promise.resolve(new Response("[]", { status: s }));
  }) as typeof fetch;
  try {
    const r: Response = await behandle(new Request("https://test.invalid/vekk-visning", {
      method: o.metode ?? "POST", headers: o.auth === false ? {} : { Authorization: "Bearer x" },
      body: o.metode === "GET" ? undefined : JSON.stringify({ mac: "11:22:33:44:55:66", domene: "light" }),
    }));
    const j = await r.json();
    return { status: r.status, kode: j.kode, j, ha: kall.filter((k) => k.url.includes("/api/")), ferdig: kall.find((k) => k.url.endsWith("_ferdig"))?.body, antall: kall.length };
  } finally { globalThis.fetch = ekte; }
}

Deno.test("vekk-visning: sender bare vekkesignalet, og bare til adressen fra databasen", async () => {
  const r = await prov({});
  lik([r.status, r.j], [200, { sendt: true, tid: START.tid }], "svar");
  lik(r.ha.map((k) => k.url.split("/api/")[1]), Array(2).fill("services/wake_on_lan/send_magic_packet"), "tjeneste");
  lik(r.ha.map((k) => k.body), [{ mac: START.mac }, { mac: START.mac, broadcast_address: START.kringkasting }], "innhold");
  lik(r.ferdig, { p_id: 7, p_utfall: "sendt" }, "logg");
});

Deno.test("vekk-visning: andre enn Tor stoppes før databasen og Home Assistant", async () => {
  lik([(await prov({ auth: false })).status, (await prov({ auth: false })).antall], [403, 0], "uten innlogging");
  const r = await prov({ eier: false });
  lik([r.status, r.kode, r.antall], [403, "ikke_tilgang", 1], "annen bruker");
  lik((await prov({ metode: "GET" })).status, 405, "GET");
});

Deno.test("vekk-visning: feilkoder", async () => {
  const t = await prov({ start: { kode: "for_tett", vent_sek: 12 } });
  lik([t.status, t.kode, t.j.vent_sek, t.ha.length], [429, "for_tett", 12, 0], "for tett");
  lik((await prov({ start: { kode: "ikke_satt_opp" } })).status, 503, "mangler adresse");
  const n = await prov({ ha: ["nede", "nede"] });
  lik([n.status, n.kode, n.ferdig.p_utfall], [504, "ha_svarer_ikke", "ha_svarer_ikke"], "nede");
  lik((await prov({ ha: [400, 400] })).kode, "ha_avviste", "avvist");
  lik((await prov({ ha: [400, 200] })).status, 200, "ett av to holder");
});
