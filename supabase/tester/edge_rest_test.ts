// Prøver av ren logikk i Edge-funksjonene (edge-1, 22.12.2026). Klipper funksjonene ut av kildefilene, som i sikkerhet/kode_test.ts.
// Ingen nett, ingen database, ingen ekte data.
//   deno test --allow-read --allow-write --allow-env --no-lock supabase/tester/edge_rest_test.ts
const ROT = new URL("../../", import.meta.url);
function klipp(f: string, fra: string, til: string): string {
  const s = Deno.readTextFileSync(new URL(f, ROT)), a = s.indexOf(fra), b = s.indexOf(til, a + 1);
  if (a < 0 || b < 0) throw new Error(`${f} er endret: fant ikke «${fra}» eller «${til}». Oppdater prøven.`);
  return s.slice(a, b);
}
async function modul(kode: string) {
  const f = Deno.makeTempFileSync({ suffix: ".ts" });
  try { Deno.writeTextFileSync(f, "// @ts-nocheck\n" + kode); return await import("file://" + f); } finally { Deno.removeSync(f); }
}
function lik(a: unknown, b: unknown, hva: string) {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${hva}: fikk ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`);
}

Deno.test("politikk-hent: publiseringsdatoen er norsk dag, også ved nyttår", async () => {
  const { norskDato } = await modul(klipp("supabase/functions/politikk-hent/index.ts", "export function norskDato", "async function hent("));
  for (const [inn, ut] of [["2026-12-31T23:30:00Z", "2027-01-01"], ["2026-06-30T22:15:00.000Z", "2026-07-01"], ["2027-01-01T00:10:00+01:00", "2027-01-01"],
    ["2026-12-22T09:00:00+0100", "2026-12-22"], ["2026-12-22", "2026-12-22"], ["2026-12-22T09:00:00", "2026-12-22"], ["2026-13-45", null], ["2026-02-30", null], ["i går", null], [null, null]] as const) {
    lik(norskDato(inn), ut, String(inn));
  }
});

Deno.test("epost-live: mottakere kan ikke smugle inn nye linjer i e-posthodet", async () => {
  const { adresser } = await modul(klipp("supabase/functions/epost-live/index.ts", "export function adresser", "async function gmailKladd("));
  lik(adresser(["Ola <ola@eksempel.invalid>\r\nBcc: fremmed@eksempel.invalid", "uten adresse", null, " a@eksempel.invalid "]),
    ["Ola <ola@eksempel.invalid> Bcc: fremmed@eksempel.invalid", "a@eksempel.invalid"], "adressene");
  lik(adresser(undefined), [], "tom");
});

Deno.test("epost-live: en lang Beeper-samtale tas i flere omganger, ingenting merkes ulest", async () => {
  const { fårPlass } = await modul(klipp("supabase/functions/epost-live/index.ts", "export function fårPlass", "async function beeperChat("));
  const l = (n: number) => ({ rad: n, tekst: "x".repeat(n) });
  lik(fårPlass([l(10), l(10), l(10)], 25).length, 2, "to får plass");
  lik(fårPlass([l(99), l(1)], 25).length, 1, "alltid minst én");
  lik(fårPlass([], 25).length, 0, "tom");
});

Deno.test("innsamler: bare nye og endrede Drive-filer teller, så kontoen kommer videre", async () => {
  const { driveNye } = await modul(klipp("supabase/functions/innsamler/index.ts", "export function driveNye", "async function drive("));
  const f = (id: string, modifiedTime: string) => ({ id, modifiedTime });
  const filer = [f("a", "2026-12-17T20:25:01.220Z"), f("b", "2026-12-18T10:00:00.000Z"), f("c", "2026-12-18T11:00:00.000Z")];
  lik(driveNye(filer, [{ id: "a", endret: new Date("2026-12-17T20:25:01.220Z") }, { id: "b", endret: new Date("2026-12-01T00:00:00Z") }]).map((x: { id: string }) => x.id), ["b", "c"], "nye");
});

Deno.test("innsamler: tegnkoder og NUL i e-posttekst", async () => {
  const { htmlTilTekst, utenNull } = await modul(klipp("supabase/functions/innsamler/index.ts", "const tegn =", "const VIKTIGE_LENKER") + "\nexport { htmlTilTekst, utenNull };");
  lik(htmlTilTekst("<p>&#229;&#xE6;&#128512;&#0;&#xD800;&#99999999;</p>"), "åæ😀", "tegnkoder");
  lik(utenNull("a\u0000b"), "ab", "NUL"); lik(utenNull(undefined), undefined, "mangler");
});
