// Møter, gjørelista og e-postkjøringen: datoer, saker og svar fra Claude.
import assert from "node:assert/strict";
import { hent } from "./hent.ts";
const lik = assert.deepEqual;
const MOTE = "supabase/functions/mote/index.ts";

Deno.test("Møtetid i norsk tid: sommer- og vintertid", async () => {
  const { osloForskyvning } = await hent(MOTE, ["osloForskyvning"]);
  lik(["2026-12-15T10:00", "2026-07-01T10:00", "2027-03-28T10:00", "2026-10-25T10:00", "2027-01-01", "tull"].map(osloForskyvning),
    ["+01:00", "+02:00", "+02:00", "+01:00", "+01:00", "+01:00"]);
});

Deno.test("Organisasjonene holdes fra hverandre (LO er ikke «forlovede», SV er ikke «svar»)", async () => {
  const { organKat, sammeOrganisasjon } = await hent(MOTE, ["organKat", "sammeOrganisasjon"]);
  lik(["LO Oslo", "Oslo SV", "NLF landsstyret", "Osloforeningen, styret", "Forlovede venner", "Svarthavet"].map(organKat),
    ["LO", "SV", "NLF og Osloforeningen", "NLF og Osloforeningen", "Annet", "Annet"]);
  lik([sammeOrganisasjon("NLF", "Osloforeningen"), sammeOrganisasjon("LO", "SV"), sammeOrganisasjon("Borettslaget, styret", "borettslaget"), sammeOrganisasjon("A", "B")], [true, false, true, false]);
});

Deno.test("Finner der saken begynner, også med annen formatering", async () => {
  const { finnStart, htmlTilMarkdown } = await hent(MOTE, ["finnStart", "htmlTilMarkdown"]);
  const t = "Saksliste\n1/27 Regnskap\n\n**1/27 – Regnskap** for året 2026 legges fram\ntekst";
  lik(finnStart(t, "1/27 Regnskap for året 2026", 0), t.indexOf("**1/27"));
  lik(finnStart(t, "Finnes slett ikke her", 0), -1);
  lik(htmlTilMarkdown("<h2>Sak 1</h2><p>Hei <strong>du</strong></p><ul><li>a</li></ul>"), "## Sak 1\n\nHei **du**\n\n- a");
});

Deno.test("Gjørelista tåler prat rundt JSON-svaret, og avbrutt svar gir feil (ikke halvt resultat)", async () => {
  for (const fil of ["gjoreliste-si", "brev-si", "epost-live"]) {
    const { lesJson } = await hent(`supabase/functions/${fil}/index.ts`, ["lesJson"]);
    lik(lesJson('Her: {"a":{"b":1}} ferdig'), { a: { b: 1 } }, fil);
    assert.throws(() => lesJson('{"a":{"b":1}'), undefined, fil);
    assert.throws(() => lesJson("beklager"), undefined, fil);
  }
  const { forsteObjekt } = await hent("regnskap-ios/supabase/kikonto/index.ts", ["forsteObjekt"]);
  lik(forsteObjekt('x {"a":"}{\\""} {"b":1}'), '{"a":"}{\\""}');
  lik(forsteObjekt('{"a":1'), null);
});

Deno.test("E-postkjøringen: id-er og emner", async () => {
  const { slug, hode, dagMnd } = await hent("supabase/functions/epost-live/index.ts", ["slug", "hode", "dagMnd"]);
  lik(slug("Send årsmøte-innkalling til Pål!"), "send-arsmote-innkalling-til");
  lik(hode("Møte"), "=?UTF-8?B?TcO4dGU=?=");
  lik(dagMnd("2026-12-31T23:30:00Z").split(".").map(Number), [1, 1]);
  const { normEmne } = await hent("supabase/functions/brev-si/index.ts", ["normEmne"]);
  lik(normEmne("Sv: RE: Vs: Møte: ny tid"), "Møte: ny tid");
});
// balanse-ok: parentesene som mangler makker, står i tekst og mønstre med vilje

Deno.test("E-postkjøringen: ingen kvote på gjøremål, og det over vernegrensa blir aldri borte", async () => {
  const { fordelOppgaver, VERN_GJOREMAL } = await hent("supabase/functions/epost-live/index.ts", ["fordelOppgaver", "VERN_GJOREMAL"]);
  const n = (k: number) => Array.from({ length: k }, (_, i) => ({ t: `Gjør ${i}` }));
  lik(fordelOppgaver(n(12)), { lag: n(12), rest: [] });
  const mye = fordelOppgaver(n(40));
  lik([mye.lag.length, mye.rest.length, mye.rest[0].t], [VERN_GJOREMAL, 40 - VERN_GJOREMAL, `Gjør ${VERN_GJOREMAL}`]);
  lik(fordelOppgaver([{ w: "uten tittel" }, null, { t: " " }]), { lag: [], rest: [] });
  lik(fordelOppgaver("tull"), { lag: [], rest: [] });
});

Deno.test("Møter: Claude får møtetida i norsk tid, sommer og vinter, og riktig dag for heldagsmøter", async () => {
  const { norskTid } = await hent("supabase/functions/mote/index.ts", ["norskTid"]);
  lik(norskTid("2027-01-26T08:00:00+00:00"), "2027-01-26 09:00");
  lik(norskTid("2027-06-10T08:00:00+00:00"), "2027-06-10 10:00");
  lik(norskTid("2026-12-31T23:00:00+00:00", true), "2027-01-01");
  lik([norskTid(null), norskTid("tull")], ["", ""]);
});

Deno.test("To opptak av samme sak: begge referatene beholdes, og samme opptak byttes ut på sin plass", async () => {
  const { medReferat, referatListe } = await hent("supabase/functions/mote-sakreferat/index.ts", ["medReferat", "referatListe"]);
  const r = (id: string, t = "x") => ({ opptak_id: id, punkter: [{ t: 0, tekst: t }] });
  const to = medReferat(r("1"), r("2"));   // den gamle formen (ett referat) inn
  assert.deepEqual(referatListe(to).map((x: any) => x.opptak_id), ["2", "1"]);
  assert.equal(to.tidligere[0].tidligere, undefined);
  const nytt = medReferat(to, r("1", "ny"));   // første opptak fortsatte
  assert.deepEqual(referatListe(nytt).map((x: any) => [x.opptak_id, x.punkter[0].tekst]), [["2", "x"], ["1", "ny"]]);
  assert.equal("tidligere" in medReferat(null, r("1")), false);
});
