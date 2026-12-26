// Takene i venner-kopi (26.12.2026, funn gj-supabase-venner-kopi-uten-tak): en liten pakke som blir enorm, og en kropp uten oppgitt lengde.
import { lesMedTak, MAKS, MAKS_UTPAKKET, pakkUt } from "../../supabase/functions/venner-kopi/grenser.ts";
const krev = (ok: unknown, hva: string) => { if (!ok) throw new Error(hva); };
const gzip = async (b: Uint8Array) => new Uint8Array(await new Response(new Blob([b]).stream().pipeThrough(new CompressionStream("gzip"))).arrayBuffer());
const biter = (antall: number, storrelse: number) => { let i = 0; return new ReadableStream<Uint8Array>({ pull(c) { i++ < antall ? c.enqueue(new Uint8Array(storrelse)) : c.close(); } }); };

Deno.test("venner-kopi: en vanlig del leses og pakkes ut som før", async () => {
  const tekst = JSON.stringify({ utgave: 2, del: "data", rader: [{ a: "æøå" }] });
  krev(await pakkUt(await gzip(new TextEncoder().encode(tekst)), MAKS_UTPAKKET) === tekst, "en vanlig del kom ikke hel ut");
  const lest = await lesMedTak(biter(3, 1000), MAKS);
  krev(lest?.byteLength === 3000, "en vanlig kropp ble ikke lest hel");
  krev((await lesMedTak(null, MAKS))?.byteLength === 0, "tom kropp");
});

Deno.test("venner-kopi: en liten pakke som blir enorm, stoppes mens den pakkes ut", async () => {
  const bombe = await gzip(new Uint8Array(30_000_000));   // 30 MB nuller blir ca. 30 kB
  krev(bombe.byteLength < 100_000, "prøven er feil: pakken er ikke liten");
  krev(await pakkUt(bombe, 5_000_000) === null, "30 MB slapp gjennom et tak på 5 MB");
  krev((await pakkUt(bombe, 40_000_000))?.length === 30_000_000, "under taket skal den komme hel ut");
});

Deno.test("venner-kopi: en kropp uten oppgitt lengde stoppes ved taket, uten å lese resten", async () => {
  let hentet = 0;
  const evig = new ReadableStream<Uint8Array>({ pull(c) { hentet++; c.enqueue(new Uint8Array(1_000_000)); } });
  krev(await lesMedTak(evig, 3_000_000) === null, "en kropp uten ende ble ikke stoppet");
  krev(hentet <= 6, `leste ${hentet} MB forbi et tak på 3 MB`);
});

Deno.test("venner-kopi: funksjonen bruker takene, og leser aldri kroppen uten", () => {
  const s = Deno.readTextFileSync(new URL("../../supabase/functions/venner-kopi/index.ts", import.meta.url));
  krev(!/req\.json\(\)|req\.text\(\)|req\.arrayBuffer\(\)/.test(s), "kroppen leses uten tak");
  krev(/lesMedTak\(req\.body, MAKS\)/.test(s) && /pakkUt\(pakket, MAKS_UTPAKKET\)/.test(s), "takene er ikke i bruk");
  krev(!/new DecompressionStream/.test(s), "noe pakkes ut uten tak");
});
