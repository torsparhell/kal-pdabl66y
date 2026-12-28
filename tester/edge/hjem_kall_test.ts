// balanse-ok: parentesene som mangler makker, står i mønstre og tekst som leter i Swift-koden
// Hjemme sier til koden over nett hvilke handlinger appen kan (RNHandlinger.kall). Lista må være lik koden, ellers vises en
// knapp som ikke virker, eller en som virker, skjules.
import assert from "node:assert/strict";

Deno.test("Hjemme: lista over handlinger er lik dem appen faktisk tar imot", async () => {
  const t = await Deno.readTextFile(new URL("../../hjem-ios/Hjem/RNBroMer.swift", import.meta.url));
  const liste = t.slice(t.indexOf("static let kall: [String] = ["), t.indexOf("static func utfor("));
  const navn = (s: string) => [...s.matchAll(/"([a-zA-Z]+(?:\.[a-zA-Z]+)?)"/g)].map((x) => x[1]);
  const kode = t.slice(t.indexOf("static func utfor("), t.indexOf('default: throw Feil("Denne versjonen'));
  const tar = [...kode.matchAll(/^\s+case ("[^:]*?"):/gm)].flatMap((x) => navn(x[1]));
  assert(tar.length > 50);
  assert.deepEqual(navn(liste.slice(0, liste.indexOf("]\n"))).sort(), [...new Set(tar)].sort());
});

Deno.test("Hjemme: Angre sier alltid hva den gjelder, og svarer aldri ja når det er for sent", async () => {
  const t = await Deno.readTextFile(new URL("../../hjem-ios/Hjem/RNBroMer.swift", import.meta.url));
  const tomme = [...t.matchAll(/angre\("([a-zA-Z.]+)", \[:\]/g)].map((x) => x[1]).filter((x) => !x.startsWith("gjoremal.plakat"));
  assert.deepEqual(tomme, []);
  for (const n of ["gjoremal.angre", "gjoremal.angreSteg", "handle.angre", "hendelse.angreSlett", "hendelse.angreFlytt"]) {
    const i = t.indexOf(`case "${n}":`);
    assert(i > 0 && t.slice(i, i + 260).includes("throw forSent"), n);
  }
});
