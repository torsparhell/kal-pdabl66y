// Regnskap-kilde – hvor et bilag i Fiken-innboksen kom fra (Regnskap 0.20).
// balanse-ok: parentesene i regex- og IMAP-tekstene er med vilje (TypeScript-parseren leser fila feilfritt, 21.12.2026)
// Tor 6.12.2026: «alltid vis kontekst om du kan og du tror det er nødvendig». Et innboksbilag har bare filnavn
// (f.eks. BILAG123.pdf). Her finnes e-posten det kom med i kasserer-postkassen (Gmail filename:), og appen får
// avsender, emne, dato og de første linjene («Utlegg Lokomotiv, Ola Nordmann» fra Kari Nordmann).
//
//   POST /regnskap-kilde  { bilag: [{ id, filnavn }], dato }   (Tors innlogging, samme regel som is_owner())
//   → { kilder: { "<id>": { uid, dato, fra_navn, emne, utdrag, fra_deg, til_fiken } | null } }
// IMAP-koden er den samme som i regnskap-mottak (kasserer-postkassen med Brevs Google-innlogging).
import { tokenKrav } from "../_felles/tilgang.ts";
import postgres from "npm:postgres@3.4.5";
import PostalMime from "npm:postal-mime@2.4.4";
import { postkasse } from "../_felles/postkasse.ts";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2 });
const SUPA = Deno.env.get("SUPABASE_URL")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "content-type, authorization, apikey", "Access-Control-Allow-Methods": "POST, OPTIONS" };

async function erTor(req: Request) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) return false;
  const r = await fetch(`${SUPA}/auth/v1/user`, { signal: AbortSignal.timeout(10000), headers: { Authorization: `Bearer ${jwt}`, apikey: req.headers.get("apikey") ?? SERVICE } });
  if (!r.ok) return false;
  const u = await r.json();
  return await sql.begin(async (t) => {
    await t`select set_config('request.jwt.claims', ${JSON.stringify({ ...tokenKrav(jwt), sub: u.id, app_metadata: u.app_metadata ?? {} })}, true)`;
    const [x] = await t`select public.is_owner() as ok`;
    return x?.ok === true;
  });
}


// Kasserer-postkassen: felles IMAP-kode med regnskap-mottak og -epostindeks (postkasse nr. 0 i regnskap_epost_konto).
// Før hadde kilde sin egen eldre kopi uten tidsgrense på Google-kallet (gjennomgang 21.12.2026, gk-regnskap-3-15).
async function kassererPostkasse() {
  const { imap } = await postkasse(sql, 0);
  return imap;
}

const gDato = (d: Date) => `${d.getUTCFullYear()}/${d.getUTCMonth() + 1}/${d.getUTCDate()}`;

// 0.20 (Tor 6.12.2026): se øverst.
function utdrag(tekst: string): string {
  const ut: string[] = [];
  for (const r of tekst.split(/\r?\n/)) {
    const l = r.trim();
    if (!l) continue;
    if (/^>/.test(l)) break;
    if (/^(med vennlig hilsen|vennlig hilsen|mvh\b|hilsen\b|best regards|regards\b|--\s*$|-{3,}|_{3,}|sendt fra|sent from)/i.test(l)) break;
    if (/^(on|den|man|tir|ons|tor|fre|lør|søn)\b.*(wrote|skrev)\s*:?$/i.test(l) || /(wrote|skrev):\s*$/i.test(l)) break;
    if (/^(fra|from|til|to|emne|subject|dato|date|sendt|sent|cc)\s*:/i.test(l)) continue;
    if (/^<[^>]+\.(pdf|jpe?g|png)>$/i.test(l)) continue;
    ut.push(l);
    if (ut.join(" ").length > 220 || ut.length >= 3) break;
  }
  return ut.join(" · ").slice(0, 240);
}

/** E-post Tor har videresendt: ta ut den opprinnelige avsenderen, emnet og teksten */
function videresendt(tekst: string): { navn?: string; emne?: string; tekst: string } | null {
  const m = tekst.match(/-{5,}\s*(Forwarded message|Videresendt melding|Original Message|Opprinnelig melding)\s*-{5,}([\s\S]*)$/i);
  if (!m) return null;
  const del = m[2];
  const navn = del.match(/^\s*(?:From|Fra)\s*:\s*"?([^"<\n]+?)"?\s*(?:<[^>]*>)?\s*$/im)?.[1]?.trim();
  const emne = del.match(/^\s*(?:Subject|Emne)\s*:\s*(.+)$/im)?.[1]?.trim();
  const etterHode = del.replace(/^[\s\S]*?^\s*(?:To|Til)\s*:.*$/im, "");
  return { navn, emne, tekst: etterHode };
}

async function bilagKilde(inn: { bilag?: { id: number; filnavn: string }[]; dato?: string }) {
  const liste = (inn.bilag ?? []).filter((b) => b?.filnavn && b.filnavn.length >= 4).slice(0, 5);
  const d = inn.dato ? new Date(inn.dato + "T12:00:00Z") : new Date();
  const etter = gDato(new Date(d.getTime() - 240 * 864e5)), for_ = gDato(new Date(d.getTime() + 45 * 864e5));
  const ut: Record<string, unknown> = {};
  if (!liste.length) return { kilder: ut };
  const imap = await kassererPostkasse();
  // Samlet tidsgrense (gjennomgang 21.12.2026, gk-regnskap-3-17): bilag som ikke rekkes, får ingen kilde denne gangen
  const frist = Date.now() + 35_000;
  try {
    for (const b of liste) {
      if (Date.now() > frist) break;
      // Filnavnet kommer fra e-postvedlegg andre har sendt: også \ og kontrolltegn (linjeskift) vaskes bort,
      // ellers kunne resten av navnet bli en egen IMAP-kommando
      const navn = b.filnavn.replace(/["\\\u0000-\u001f\u007f]/g, " ");
      const q = `filename:"${navn}" after:${etter} before:${for_}`;
      const r = await imap.cmd(`UID SEARCH X-GM-RAW "${q.replace(/"/g, '\\"')}"`);
      const uids = r.flatMap((s) => s.tekst.match(/^\* SEARCH(.*)$/i)?.[1].trim().split(/\s+/).filter(Boolean).map(Number) ?? [])
        .sort((x, y) => x - y).slice(0, 3); // eldste først: den opprinnelige e-posten, ikke videresendingen
      let beste: Record<string, unknown> | null = null;
      for (const uid of uids) {
        const meta = await imap.cmd(`UID FETCH ${uid} (RFC822.SIZE)`);
        const str = Number(meta.map((s) => s.tekst).join(" ").match(/RFC822\.SIZE (\d+)/i)?.[1] ?? 0);
        // Over 4 MB: bare hodet – kilden trenger avsender, emne og de første linjene, ikke vedleggene
        const f = await imap.cmd(`UID FETCH ${uid} (${str > 4_000_000 ? "BODY.PEEK[HEADER]" : "BODY.PEEK[]"})`);
        const raw = f.find((s) => s.lit.length)?.lit[0];
        if (!raw) continue;
        // deno-lint-ignore no-explicit-any
        const e: any = await PostalMime.parse(raw);
        const tekst = String(e.text ?? (e.html ?? "").replace(/<br\s*\/?>|<\/(p|div|tr)>/gi, "\n").replace(/<[^>]+>/g, " "));
        const fra = String(e.from?.address ?? "").toLowerCase();
        const fraTor = fra.startsWith("kasserer" + String.fromCharCode(64));
        const til = [...(e.to ?? [])].map((t: { address?: string }) => String(t.address ?? "").toLowerCase());
        const v = fraTor ? videresendt(tekst) : null;
        const k = {
          uid, dato: e.date ?? null,
          fra_navn: (v?.navn ?? e.from?.name ?? e.from?.address ?? null),
          emne: v?.emne ?? e.subject ?? null,
          utdrag: utdrag(v?.tekst ?? tekst) || null,
          fra_deg: fraTor && !v,
          til_fiken: til.some((t) => t.includes("fiken")),
        };
        if (!fraTor || v) { beste = k; break; }
        beste ??= k;
      }
      ut[String(b.id)] = beste;
    }
    return { kilder: ut };
  } finally { await imap.ut(); }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  try {
    if (!(await erTor(req))) return Response.json({ feil: "Ikke tilgang" }, { status: 403, headers: cors });
    const inn = await req.json().catch(() => ({}));
    return Response.json(await bilagKilde(inn), { headers: cors });
  } catch (e) {
    return Response.json({ feil: (e as Error).message }, { status: 500, headers: cors });
  }
});
