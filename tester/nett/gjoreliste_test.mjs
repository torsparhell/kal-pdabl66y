// Prøver av regnereglene i nettsiden til Gjøreliste (gjoreliste/index.html), uten nettleser og uten nett.
// Kjør: node --test tester/nett/gjoreliste_test.mjs      (annen fil: FIL=/sti/til/index.html node --test tester/nett/gjoreliste_test.mjs)
// Funksjonene klippes ut av siden ved navn og kjøres med oppdiktede oppgaver.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const fil = process.env.FIL || new URL("../../gjoreliste/index.html", import.meta.url);
const side = fs.readFileSync(fil, "utf8");

/** Linja som definerer navnet («function navn(» eller «const navn=») */
function linje(navn) {
  const m = side.match(new RegExp("^(?:function " + navn + "\\(|const " + navn + "=).*$", "m"));
  assert.ok(m, "fant ikke «" + navn + "» i nettsiden");
  return m[0];
}
function kjor(navn, miljo) {
  const ctx = vm.createContext({ ...miljo });
  vm.runInContext(navn.map(linje).join("\n"), ctx);
  return ctx;
}
const IDAG = "2026-12-26", NA = "2026-12-26T10:00:00+01:00";

test("Hjemme-ringen: fontenen teller, kjedens oppvask og vanlige gjøremål gjør ikke", () => {
  const S = {
    fontvann: { log: [IDAG] }, fontfilter: { done: true, doneAt: NA }, "tody-bad-speil": { log: [IDAG] },
    "tody-kitchen-do-the-dishes": { log: [IDAG] }, "kjede-12345678-oppvask-inn": { done: true, doneAt: NA }, vanlig: { done: true, doneAt: NA },
  };
  const c = kjor(["KJEDE_TODY", "FONTENE", "isChore", "hjemmeGjort"], {
    allTasks: () => Object.keys(S).map(id => ({ id })), st: id => S[id] || {}, lokalDag: s => (s ? s.slice(0, 10) : null),
  });
  assert.equal(vm.runInContext("hjemmeGjort('" + IDAG + "')", c), 3);
  assert.equal(vm.runInContext("hjemmeGjort('2026-12-25')", c), 0);
});

test("Plakaten: «Ring meg»-oppgaven står der hele dagen, også før «Ikke før kl.»", () => {
  const S = { a: { kl: "23:59" }, b: {}, c: { done: true }, d: { snooze: "2026-12-30" } };
  const c = kjor(["isOpenRaw", "ringer", "plakatOppgaver"], {
    TODAY: IDAG, MEET: {}, ROWS: { tasks: { a: { ring: true }, b: {}, c: { ring: true }, d: { ring: true } } },
    allTasks: () => Object.keys(S).map(id => ({ id, t: id })), st: id => S[id] || {}, stegVenter: () => false, sorter: () => 0,
  });
  assert.deepEqual(vm.runInContext("plakatOppgaver().map(t=>t.id)", c), ["a"]);
  assert.match(side.match(/^function vPlakat[\s\S]*?\n(?=function |const |\/\*)/m)[0], /plakatOppgaver\(\)/, "plakaten bruker lista");
});

test("Nettbrettvisningen har knappen som setter plakaten opp igjen", () => {
  const nb = side.match(/^function vNettbrett[\s\S]*?\n(?=function [a-zA-Z]+\()/m)[0];
  assert.match(nb, /plakatTattNed\(\)[\s\S]*Sett opp plakaten[\s\S]*settPlakat\(\{nede:""\}\)/);
});
