// node --experimental-strip-types supabase/tester/venner_plasser_test.ts
import assert from "node:assert/strict";
import { antallNye, ledigePlasser, plass, signer, sjekkBillett } from "../functions/venner-start/plasser.ts";
assert.deepEqual(["Venneapper → Claude · plass 3", "Venneapper → Claude (iPhone) · plass 1", "Venneapper → Claude", ""].map(plass), [3, 1, 1, 1]);
assert.deepEqual(ledigePlasser(4, [1, 3]), [2, 4]); assert.deepEqual(ledigePlasser(1, [1]), []); assert.deepEqual(ledigePlasser(4, []), [1, 2, 3, 4]); assert.equal(ledigePlasser(99, []).length, 8);
const n = (venter: number, i_gang: number, samtidig: number, aktive: number) => antallNye({ venter, i_gang, samtidig }, aktive);
assert.equal(n(4, 0, 4, 0), 4); assert.equal(n(9, 0, 4, 0), 4); assert.equal(n(1, 3, 4, 3), 1); assert.equal(n(3, 4, 4, 4), 0); assert.equal(n(1, 0, 4, 0), 1);
assert.equal(n(3, 1, 4, 3), 1); // to er startet og har ikke hentet ennå
assert.equal(n(2, 3, 4, 1), 2); assert.equal(n(0, 0, 4, 0), 0); assert.equal(n(2, 0, 1, 0), 1); assert.equal(n(2, 1, 1, 1), 0);
const naa = 1798050000000, t = await signer("h", "51421478770", naa + 1000);
assert.equal(await sjekkBillett("h", t, naa), "51421478770"); assert.equal(await sjekkBillett("h", t, naa + 1001), null); assert.equal(await sjekkBillett("x", t, naa), null);
assert.equal(await sjekkBillett("h", t.replace("51421478770", "51421478771"), naa), null); assert.equal(await sjekkBillett("h", t.replace(String(naa + 1000), String(naa + 9000)), naa), null); for (const f of ["", "a.b.c", t + "0", "1.2.3"]) assert.equal(await sjekkBillett("h", f, naa), null);
console.log("venner_plasser: alt stemmer");
