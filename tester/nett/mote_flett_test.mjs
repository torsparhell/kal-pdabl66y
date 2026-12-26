// Prøver av køen for notater i artefakten «Møter» (mote-web/artefakt.html), uten nettleser og uten nett.
// Kjør: node --test tester/nett/mote_flett_test.mjs      (annen fil: FIL=/sti/til/artefakt.html node --test …)
// Tor 26.12.2026: «Møter skal synke. Ny tekst skal begge legges til, sletting eller endring av tekst skal synke.»
// Selve flettingen gjøres i databasen (supabase/tester/mote/flett_test.sql). Her prøves det at artefakten sender
// teksten notatet bygde på, aldri skriver rett over, og tar imot svaret uten å flytte på det han skriver.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const fil = process.env.FIL || new URL("../../mote-web/artefakt.html", import.meta.url);
const side = fs.readFileSync(fil, "utf8");
const fra = side.indexOf("const b64="), til = side.indexOf("const IKKE_SENDT=");
assert.ok(fra > 0 && til > fra, "fant ikke køen i artefakten");
const SAK = "11111111-1111-4111-8111-111111111111";

/** Køen med oppdiktet nettleser og database. `svar(sql)` gir det databasen svarer på flettingen. */
function miljo({ lager = {}, svar = () => null, fokus = false } = {}) {
  const sendt = [], felt = { md: null, vist: [] };
  const ctx = vm.createContext({
    console, TextEncoder, TextDecoder, btoa, atob, setInterval: () => 0, setTimeout, Date, Math, JSON, Object, String, Error, Promise,
    localStorage: { getItem: k => lager[k] ?? null, setItem: (k, v) => { lager[k] = v } },
    window: { addEventListener() {} },
    CSS: { escape: x => x },
    UUID: /^[0-9a-f-]{36}$/i, mcp: {}, synker: false, syncSt() {}, visFeil(...a) { ctx.feil = a }, moter: [], stilling: [], curMote: null,
    sakerCache: { m: [{ id: SAK, notater: "Felles" }] },
    finnSak: id => ctx.sakerCache.m.find(x => x.id === id),
    notatMd: el => el.md, notatSett: (el, md) => { el.md = md; el.vist?.push(md) },
    $: () => null,
    sql: async q => { sendt.push(q); return JSON.stringify([{ id: SAK }]) },
    hentJson: async q => { sendt.push(q); return svar(q) },
  });
  ctx.document = {
    addEventListener(navn, f) { if (navn === "focusin") ctx.fokusInn = f },
    createElement: () => ({}),
    querySelector: () => felt,
    get activeElement() { return fokus ? felt : null },
  };
  felt.contains = () => false;
  vm.runInContext(side.slice(fra, til) + "\n;globalThis.ko={koSett,koSend,koLagre,skrivKo:()=>skrivKo,serverV,feltBasis,fraB64};", ctx);
  return { ctx, ko: ctx.ko, sendt, felt, lager };
}
/** Tekstene i et kall til mote_flett_tekst (basis, ny) */
function lest(q, ko) { return [...q.matchAll(/decode\('([A-Za-z0-9+/=]*)','base64'\)/g)].map(m => ko.fraB64(m[1])); }
const N = "mote_saker:" + SAK + ":mine_notater";

test("notatet sendes med teksten det bygde på, og skrives aldri rett over", async () => {
  const m = miljo({ svar: () => "Felles\nFra iPhone\nMin æøå" });
  m.ko.feltBasis[N] = "Felles";
  m.ko.koSett("mote_saker", SAK, "mine_notater", "Felles\nMin");
  assert.equal(await m.ko.koLagre("mote_saker", SAK, "mine_notater", "Felles\nMin æøå"), true);
  assert.equal(m.sendt.length, 1);
  assert.match(m.sendt[0], /mote_flett_tekst\('mote_saker','11111111-1111-4111-8111-111111111111','mine_notater'/);
  assert.doesNotMatch(m.sendt[0], /update mote_saker/);
  assert.deepEqual(lest(m.sendt[0], m.ko), ["Felles", "Felles\nMin æøå"], "basis er teksten før han begynte, ikke forrige tastetrykk");
  assert.equal(m.ctx.sakerCache.m[0].notater, "Felles\nFra iPhone\nMin æøå", "det flettede svaret vises");
  assert.deepEqual(m.felt.vist, ["Felles\nFra iPhone\nMin æøå"]);
});

test("står markøren i feltet, byttes ikke teksten ut under ham", async () => {
  const m = miljo({ svar: () => "Felles\nFra iPhone\nMin", fokus: true });
  m.ko.feltBasis[N] = "Felles";
  await m.ko.koLagre("mote_saker", SAK, "mine_notater", "Felles\nMin");
  assert.deepEqual(m.felt.vist, []);
  // det neste han skriver, bygger på det som ble sendt – så «Fra iPhone» ikke slettes av neste lagring
  await m.ko.koLagre("mote_saker", SAK, "mine_notater", "Felles\nMin\nMer");
  assert.deepEqual(lest(m.sendt[1], m.ko), ["Felles\nMin", "Felles\nMin\nMer"]);
});

test("et usendt utkast fra en tidligere åpning flettes inn i stedet for å forkastes", async () => {
  const gammel = { [N]: { tabell: "mote_saker", id: SAK, felt: "mine_notater", verdi: "Felles\nSkrevet uten nett", okt: "gammel", base: "Felles" } };
  const m = miljo({ lager: { "mote-skrivko": JSON.stringify(gammel) }, svar: () => "Felles\nEndret i appen\nSkrevet uten nett" });
  await m.ko.koSend();
  assert.deepEqual(lest(m.sendt[0], m.ko), ["Felles", "Felles\nSkrevet uten nett"]);
  assert.deepEqual(Object.keys(m.ko.skrivKo()), []);
  assert.equal(m.lager["mote-skrivko-avvist"], undefined, "ingenting er lagt til side");
});

test("skriver han mer mens det sendes, bygger neste sending på det som ble sendt", async () => {
  let m; let forste = true;
  m = miljo({ svar: () => { if (forste) { forste = false; m.ko.koSett("mote_saker", SAK, "mine_notater", "A\nMin og mer"); return "A\nFra Mac\nMin"; } return "A\nFra Mac\nMin og mer"; } });
  m.ctx.sakerCache.m[0].notater = "A"; m.ko.feltBasis[N] = "A";
  await m.ko.koLagre("mote_saker", SAK, "mine_notater", "A\nMin");
  assert.deepEqual(m.sendt.map(q => lest(q, m.ko)), [["A", "A\nMin"], ["A\nMin", "A\nMin og mer"]]);
  assert.deepEqual(m.felt.vist, ["A\nFra Mac\nMin og mer"], "det første svaret byttet ikke ut det han skrev imens");
});

test("er raden borte, legges notatet til side og vises i banneret", async () => {
  const m = miljo({ svar: () => [] });
  m.ko.feltBasis[N] = "Felles";
  await m.ko.koLagre("mote_saker", SAK, "mine_notater", "Felles\nMin");
  assert.ok(m.lager["mote-skrivko-avvist"].includes("Felles\\nMin"));
  assert.ok(m.ctx.feil);
});

test("feltet husker hva det viste da han begynte å skrive", () => {
  const m = miljo();
  const el = { md: "Felles", closest: s => (s === "[data-notat]" ? el : null), dataset: { notat: SAK } };
  m.ctx.fokusInn({ target: el });
  assert.equal(m.ko.feltBasis[N], "Felles");
  m.ko.serverV[N] = "Noe nyere fra serveren som feltet ikke viser";
  m.ko.koSett("mote_saker", SAK, "mine_notater", "Felles\nMin");
  assert.equal(m.ko.skrivKo()[N].base, "Felles", "ellers hadde lagringen slettet det nye fra den andre enheten");
});
