// Takene i «venner-kopi» (26.12.2026, funn gj-supabase-venner-kopi-uten-tak). Funksjonen er åpen uten innlogging, så alt den tar imot
// og pakker ut, telles mens det leses – aldri etterpå, og aldri etter det avsenderen selv sier (hodet content-length kan mangle).
// Egen fil uten nett og nøkler, så tester/edge/venner_kopi_test.ts kan prøve den.
export const MAKS = 20_000_000;            // det som sendes inn (som før)
export const MAKS_UTPAKKET = 150_000_000;  // det en del får bli når den pakkes ut. En ekte del er langt under; en «bombe» blir mange GB.

/** Leser strømmen, men gir opp (null) straks den er større enn taket. */
export async function lesMedTak(strom: ReadableStream<Uint8Array> | null, tak: number): Promise<Uint8Array | null> {
  if (!strom) return new Uint8Array(0);
  const leser = strom.getReader(), biter: Uint8Array[] = [];
  let n = 0;
  for (;;) {
    const { done, value } = await leser.read();
    if (done) break;
    n += value.byteLength;
    if (n > tak) { await leser.cancel().catch(() => {}); return null; }
    biter.push(value);
  }
  const ut = new Uint8Array(n);
  let i = 0;
  for (const b of biter) { ut.set(b, i); i += b.byteLength; }
  return ut;
}

/** Pakker ut gzip til tekst, men gir opp (null) straks det utpakkede er større enn taket. */
export async function pakkUt(pakket: ArrayBuffer | Uint8Array, tak: number): Promise<string | null> {
  const ut = await lesMedTak(new Blob([pakket as BlobPart]).stream().pipeThrough(new DecompressionStream("gzip")), tak);
  return ut === null ? null : new TextDecoder().decode(ut);
}
