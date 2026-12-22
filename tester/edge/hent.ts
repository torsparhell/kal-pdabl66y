// Henter enkeltfunksjoner ut av en Edge-funksjon uten å starte den. Kilden leses som den er; bare pakkene (npm:/jsr:) og
// Deno.serve byttes med etterligninger, så ingenting når databasen, Fiken, Google eller e-post. Testene kjøres dessuten
// uten --allow-net, så et ekte nettkall stopper testen.
const ROT = new URL("../../", import.meta.url);

/** Svarer på alt: kan kalles, leses og gås gjennom, men inneholder ingenting. */
// deno-lint-ignore no-explicit-any
export const tomt: any = new Proxy(function () {}, {
  get: (_, k) => k === "then" ? undefined : k === Symbol.iterator ? function* () {} : k === Symbol.toPrimitive ? () => "" : tomt,
  apply: () => tomt,
  construct: () => tomt,
});

// deno-lint-ignore no-explicit-any
const g = globalThis as any;
g.__pakker = {};

let nr = 0;
// Hver testfil kjører for seg og teller fra null: uten et eget merke fikk kopiene fra to testfiler samme navn, og Deno
// brukte da den gamle kopien (sluttkontroll 22.12.2026)
const merke = crypto.randomUUID().slice(0, 8);
/** `pakker`: egne etterligninger, f.eks. { "npm:postgres": () => minSql } */
// deno-lint-ignore no-explicit-any
export async function hent(fil: string, navn: string[], pakker: Record<string, unknown> = {}): Promise<any> {
  const id = `p${merke}x${nr++}`;
  g.__pakker[id] = (spes: string) => Object.entries(pakker).find(([k]) => spes.startsWith(k))?.[1] ?? tomt;
  return await import(await skriv(new URL(fil, ROT), id, navn));
}

/** Skriver en kopi av kilden (og filene den henter fra samme mappe) med pakkene byttet ut. Svarer adressen til kopien. */
async function skriv(url: URL, id: string, navn: string[]): Promise<string> {
  const ut = `${Deno.env.get("TESTER_TMP")}/${id}-${nr++}.ts`;
  let t = await Deno.readTextFile(url);
  const andre = new Map<string, string>();
  for (const m of t.matchAll(/^import\s+[^"';]+?\s+from\s+["'](\.[^"']+)["']/gm)) andre.set(m[1], await skriv(new URL(m[1], url), id, []));
  t = t.replace(/^import\s+(type\s+)?([^"';]+?)\s+from\s+["']([^"']+)["'];?/gm, (_hel, type, hva: string, fra: string) => {
    if (type) return "";
    if (fra.startsWith(".")) return `import ${hva} from "${andre.get(fra)}";`;
    if (fra.startsWith("node:")) return _hel;
    const [std, navngitt] = [hva.replace(/\{[^}]*\}/, "").replace(/[,\s]/g, ""), hva.match(/\{([^}]*)\}/)?.[1]];
    const p = `__pakker.${id}(${JSON.stringify(fra)})`;
    const alt = hva.match(/^\*\s+as\s+(\w+)$/)?.[1];
    if (alt) return `const ${alt}: any = ${p};`;
    // Navnet er også en type i kilden (SupabaseClient), derfor begge deler
    return [...(std ? [std] : []), ...(navngitt ?? "").split(",").map((n) => n.trim()).filter(Boolean)].map((n) => {
      const [orig, lokal] = n.replace(/^type\s+/, "").split(/\s+as\s+/);
      const l = lokal ?? orig;
      return `const ${l}: any = ${n === std ? p : `(${p})[${JSON.stringify(orig)}] ?? ${p}`}; type ${l} = any;`;
    }).join(" ");
  });
  const eksportert = new Set([...t.matchAll(/^export (?:async )?(?:function|const) ([\p{L}\w]+)/gmu)].map((m) => m[1]));
  const mangler = navn.filter((n) => !eksportert.has(n));
  t = `// deno-lint-ignore-file\nconst __pakker: any = (globalThis as any).__pakker;\n` +
    `const Deno: any = { ...(globalThis as any).Deno, serve: () => {}, env: { get: (k: string) => k.endsWith("URL") ? "https://test.invalid" : "test" } };\n` +
    t + (mangler.length ? `\nexport { ${mangler.join(", ")} };\n` : "\n");
  await Deno.writeTextFile(ut, t);
  return `file://${ut}`;
}
// balanse-ok: parentesene som mangler makker, står i tekst og mønstre med vilje
