// Edge-funksjonen «venner-kopi» (23.12.2026): holder nøkkelen til sikkerhetskopiene av vennenes database, og prøver hver ny kopi.
// Vennenes prosjekt krypterer med den offentlige nøkkelen og kan ikke lese sine egne kopier. Den private ligger i Vault her, i Tors prosjekt.
//   GET   den offentlige nøkkelen (lages første gang)        POST  en del av en kopi: låser den opp og svarer bare om den er hel,
//                                                                hvor mange rader den har, og hvor mye av plassen den bruker (MAKS)
// Åpen uten innlogging: den offentlige nøkkelen er ikke hemmelig, og innholdet i en kopi sendes aldri ut.
// Tak (26.12.2026, grenser.ts): det som sendes inn og det som pakkes ut, telles mens det leses, og nøkkelen hentes fra hvelvet én gang
// per oppstart – ikke for hvert kall. Åpent punkt: POST kan kreve vennenes nøkkel (x-venner) når avsenderen hos vennene sender den.
import { createClient } from "npm:@supabase/supabase-js@2";
import { lesMedTak, MAKS, MAKS_UTPAKKET, pakkUt } from "./grenser.ts";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const RSA = { name: "RSA-OAEP", hash: "SHA-256" };
const ut = (b: unknown, k = 200) => new Response(JSON.stringify(b), { status: k, headers: { "Content-Type": "application/json" } });
const fra64 = (s: string) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
let husket: Promise<JsonWebKey> | null = null;   // i minnet til funksjonen sovner; feiler hentingen, prøves det igjen ved neste kall
const privat = () => (husket ??= hentPrivat().catch((e) => { husket = null; throw e; }));
async function hentPrivat(): Promise<JsonWebKey> {
  const les = async (ny?: string) => { const { data, error } = await db.rpc("venner_kopi_nokkel", ny ? { p_ny: ny } : {}); if (error) throw error; return data as string | null; };
  let n = await les();
  if (!n) {
    const par = await crypto.subtle.generateKey({ ...RSA, modulusLength: 3072, publicExponent: new Uint8Array([1, 0, 1]) }, true, ["encrypt", "decrypt"]) as CryptoKeyPair;
    n = await les(JSON.stringify(await crypto.subtle.exportKey("jwk", par.privateKey)));
  }
  return JSON.parse(n!);
}
Deno.serve(async (req) => {
  try {
    const p = await privat();
    if (req.method === "GET") return ut({ kty: p.kty, n: p.n, e: p.e, alg: p.alg, ext: true, key_ops: ["encrypt"] });
    if (req.method !== "POST" || Number(req.headers.get("content-length") ?? 0) > MAKS) return ut({ hel: false }, 400);
    const kropp = await lesMedTak(req.body, MAKS);   // også når content-length mangler eller lyver
    if (kropp === null) return ut({ hel: false }, 413);
    const k = JSON.parse(new TextDecoder().decode(kropp));
    const aes = await crypto.subtle.importKey("raw", await crypto.subtle.decrypt(RSA, await crypto.subtle.importKey("jwk", p, RSA, false, ["decrypt"]), fra64(k.nokkel)), "AES-GCM", false, ["decrypt"]);
    const pakket = await crypto.subtle.decrypt({ name: "AES-GCM", iv: fra64(k.iv) }, aes, fra64(k.data));
    const tekst = await pakkUt(pakket, MAKS_UTPAKKET);
    if (tekst === null) return ut({ hel: false }, 413);
    const d = JSON.parse(tekst);
    const prosent = Math.ceil(100 * kropp.byteLength / MAKS);
    if (d.utgave === 2 && d.del !== "grunn") { // data, melding, data_kopi og bilder kommer i biter
      const hel = ["data", "melding", "data_kopi", "bilder"].includes(d.del) && Array.isArray(d.rader) && d.rader.every((x: unknown) => x && typeof x === "object") && (d.neste ?? null) === (k.neste ?? null);
      return ut({ hel, del: d.del, tid: d.tid, rader: Array.isArray(d.rader) ? d.rader.length : 0, prosent });
    }
    const rader = Object.values(d.tabeller as Record<string, unknown[]>).reduce((s, x) => s + x.length, 0);
    return ut({ hel: [1, 2].includes(d.utgave) && Array.isArray(d.skjema) && d.skjema.length > 0 && Array.isArray(d.brukere) && Array.isArray(d.identiteter), tid: d.tid, tabeller: Object.keys(d.tabeller).length, rader, brukere: d.brukere.length, del: d.del ?? "alt", prosent });
  } catch { return ut({ hel: false }, 400); }
});
