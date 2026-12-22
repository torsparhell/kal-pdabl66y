// Fast sikkerhetsprøve (22.12.2026): Word og Excel leses fortsatt, og et preparert Word-dokument får ikke lest filer på maskinen.
// Alt innhold er oppdiktet. Versjonene leses fra Edge-funksjonene, så prøven gjelder det som faktisk legges ut.
//   deno test --allow-read --allow-env --allow-write --allow-net=registry.npmjs.org --node-modules-dir=none --no-lock supabase/sikkerhet/dokumenter_test.ts
import { strToU8, zipSync } from "npm:fflate@0.8.4";
import { Buffer } from "node:buffer";

const ROT = new URL("../../", import.meta.url);
const kilde = (f: string) => Deno.readTextFileSync(new URL(f, ROT));
const WORD = ["supabase/functions/mote/index.ts", "supabase/functions/innsamler/index.ts", "supabase/functions/arkiv-indekser/index.ts"];
const EXCEL = ["supabase/functions/arkiv-indekser/index.ts", "regnskap-ios/supabase/index.ts"];
const pakker = (filer: string[], m: RegExp) => [...new Set(filer.map((f) => { const t = kilde(f).match(m); if (!t) throw new Error(`fant ikke biblioteket i ${f}`); return t[0]; }))];
const krev = (ok: unknown, hva: string) => { if (!ok) throw new Error(hva); };

function docx(kropp: string, rels = ""): Uint8Array {
  const x = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>', p = "http://schemas.openxmlformats.org";
  return zipSync({
    "[Content_Types].xml": strToU8(`${x}<Types xmlns="${p}/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>`),
    "_rels/.rels": strToU8(`${x}<Relationships xmlns="${p}/package/2006/relationships"><Relationship Id="r1" Type="${p}/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>`),
    "word/_rels/document.xml.rels": strToU8(`${x}<Relationships xmlns="${p}/package/2006/relationships">${rels}</Relationships>`),
    "word/document.xml": strToU8(`${x}<w:document xmlns:w="${p}/wordprocessingml/2006/main" xmlns:r="${p}/officeDocument/2006/relationships" xmlns:wp="${p}/drawingml/2006/wordprocessingDrawing" xmlns:a="${p}/drawingml/2006/main" xmlns:pic="${p}/drawingml/2006/picture"><w:body>${kropp}</w:body></w:document>`),
  });
}
const avsnitt = (t: string) => `<w:p><w:r><w:t>${t}</w:t></w:r></w:p>`;

for (const pk of pakker(WORD, /npm:mammoth@[\d.]+/)) {
  Deno.test(`${pk}: vanlig Word-dokument leses`, async () => {
    const m = (await import(pk)).default;
    const b = { buffer: Buffer.from(docx(avsnitt("Møte om blåbær på Ås") + "<w:tbl><w:tr><w:tc>" + avsnitt("Celle én") + "</w:tc></w:tr></w:tbl>")) };
    const h = (await m.convertToHtml(b)).value, r = (await m.extractRawText(b)).value;
    krev(h.includes("<p>Møte om blåbær på Ås</p>") && h.includes("<table>") && h.includes("Celle én"), "HTML-en mangler innhold");
    krev(r.includes("Møte om blåbær på Ås") && r.includes("Celle én"), "teksten mangler innhold");
  });
  Deno.test(`${pk}: lenket bilde kan ikke lese en fil på maskinen`, async () => {
    const m = (await import(pk)).default;
    const f = Deno.makeTempFileSync(), merke = "OPPDIKTET-HEMMELIGHET-4711";
    try {
      Deno.writeTextFileSync(f, merke);
      const d = docx(avsnitt("Hei") + `<w:p><w:r><w:drawing><wp:inline><wp:docPr id="1" name="b"/><a:graphic><a:graphicData><pic:pic><pic:blipFill><a:blip r:link="rX"/></pic:blipFill></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>`,
        `<Relationship Id="rX" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="file://${f}" TargetMode="External"/>`);
      const ut = (await m.convertToHtml({ buffer: Buffer.from(d) }).catch((e: Error) => ({ value: /external/i.test(e.message) ? "" : `UVENTET ${e.message}` }))).value;
      krev(!ut.startsWith("UVENTET"), ut);   // en feil som ikke handler om lenken, er ikke en sperre
      krev(!ut.includes(Buffer.from(merke).toString("base64")) && !ut.includes(merke), "dokumentet fikk lest en fil på maskinen");
    } finally { Deno.removeSync(f); }
  });
}

for (const pk of pakker(EXCEL, /npm:(?:@e965\/)?xlsx@[\d.]+/)) {
  Deno.test(`${pk}: rettet versjon, og regneark leses`, async () => {
    const [a, b] = pk.split("@").pop()!.split(".").map(Number), c = Number(pk.split(".").pop());
    krev(a > 0 || b > 20 || (b === 20 && c >= 2), "versjonen har kjente feil (rettet i 0.20.2)");
    const X = await import(pk);
    const bok = X.utils.book_new();
    X.utils.book_append_sheet(bok, X.utils.aoa_to_sheet([["Dato", "Hva", "Beløp"], [new Date(Date.UTC(2026, 0, 7)), "Bompenger blåbær", 123.5]]), "Utlegg");
    for (const type of ["xlsx", "ods", "biff8"]) {
      const bytes = new Uint8Array(X.write(bok, { type: "array", bookType: type }));
      const lest = X.read(bytes, { type: "array", cellDates: true });
      const rader = X.utils.sheet_to_json(lest.Sheets["Utlegg"], { header: 1, raw: false, blankrows: false }) as unknown[][];
      krev(rader.length === 2 && String(rader[1][1]) === "Bompenger blåbær" && String(rader[1][2]).startsWith("123.5"), `${type}: innholdet ble ikke lest riktig`);
      krev(X.utils.sheet_to_csv(lest.Sheets["Utlegg"], { blankrows: false }).includes("Bompenger blåbær,123.5"), `${type}: CSV mangler innhold`);
    }
  });
}
