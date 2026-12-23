// Hvor mange kjøringer som skal startes, og billetten jobbene på Macen spør med. Uten nett, så det kan prøves lokalt:
// node --experimental-strip-types supabase/tester/venner_plasser_test.ts
export const plass = (tittel: string) => Number(/plass (\d)$/.exec(tittel ?? "")?.[1] ?? 1); // de fra før plassene fantes, bruker den første
export const ledigePlasser = (antall: number, opptatt: number[]) => Array.from({ length: Math.min(Math.max(antall, 1), 8) }, (_, i) => i + 1).filter((p) => !opptatt.includes(p));
// Kjøringer som er startet, men ikke har hentet noen app ennå, tar hver sin av de som venter
export const antallNye = (k: { venter: number; i_gang: number; samtidig: number }, aktive: number) => Math.max(0, Math.min(k.samtidig - aktive, k.venter - Math.max(0, aktive - k.i_gang)));

const hex = (b: ArrayBuffer) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
const nokkel = (h: string) => crypto.subtle.importKey("raw", new TextEncoder().encode(`venner-billett:${h}`), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);
export async function signer(hemmelig: string, run: string, til: number): Promise<string> {
  const t = `${run}.${til}`;
  return `${t}.${hex(await crypto.subtle.sign("HMAC", await nokkel(hemmelig), new TextEncoder().encode(t)))}`;
}
/** Kjøringen billetten gjelder, eller null når den er falsk eller for gammel. */
export async function sjekkBillett(hemmelig: string, billett: string, naa: number): Promise<string | null> {
  const m = /^(\d{1,15})\.(\d{13})\.([0-9a-f]{64})$/.exec(billett);
  if (!m || Number(m[2]) < naa) return null;
  const sig = Uint8Array.from(m[3].match(/../g)!.map((x) => parseInt(x, 16)));
  return await crypto.subtle.verify("HMAC", await nokkel(hemmelig), sig, new TextEncoder().encode(`${m[1]}.${m[2]}`)) ? m[1] : null;
}
