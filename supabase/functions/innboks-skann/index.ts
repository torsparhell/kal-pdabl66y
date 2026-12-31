// innboks-skann (6.12.2026, Tors innboks-opprydding i Fiken). Bare lesing fra Fiken.
// modus 'innboks': laster ned innboksbilag uten skann, lagrer sha256, tekst (PDF via unpdf) og for bilder/skannede PDF-er
//   en kort beskrivelse fra Claude Haiku (ANTHROPIC_API_KEY) i fiken.innboks_skann.
// modus 'kjop': sha256 av vedlegg på kjøp fra 1.12.2025 i fiken.kjop_vedlegg_hash (for duplikatsjekk).
// Svarer bare med antall, aldri innhold.
// Logisk bilagsnavn (Tor 18.12.2026): Haiku gir også «navn», og triggeren navn_fra_skann på fiken.innboks_skann
// skriver det (eller et navn bygget av type, utsteder, beløp og dato) til regnskap_vedlegg_navn med en gang –
// før kom KI-navnene bare med KI-sjekken tirsdag/fredag, og Banh Mi-kjøpet fikk hete «17.12.2026-12:25».
// Krever headeren x-nokkel = Vault-hemmeligheten innboks_rydd (feiljakt 9.12.2026: var åpen for alle, kunne brenne API-kreditt).
import postgres from "npm:postgres@3.4.5";
import { extractText, getDocumentProxy } from "npm:unpdf@0.12.1";

// KI-sperre (Tor 17.12.2026: «sett på noen sperrer … så du ikke raser av gårde med alle credittene mine»):
// spør databasen (ki_kvote) før hvert Claude-kall. Over grensa per time/døgn (tabellen ki_grense) blir kallet ikke
// sendt, og funksjonen får svar 429 som en vanlig feil. Svarer ikke databasen, går kallet som før.
// Logger hvert Claude-kall i ki_kall: modell, tokens, status og feil (Tor 20.12.2026: kredittvakta skal se hva ALT koster,
// og om API-et avviser kall fordi kreditten er tom eller nøkkelen trekker fra feil sted). Logging stopper aldri selve kallet.
function kiLogg(funksjon: string, init: RequestInit, svar: Response) {
  try {
    let modell: string | undefined;
    try { modell = JSON.parse(typeof init.body === "string" ? init.body : "{}").model; } catch { /* ikke JSON */ }
    const kopi = (svar.headers.get("content-type") ?? "").includes("json") ? svar.clone() : null;
    const jobb = (async () => {
      let usage: unknown = null, feil: string | null = null, feiltype: string | null = null;
      if (kopi) {
        const j = await kopi.json().catch(() => null);
        usage = j?.usage ?? null; modell = j?.model ?? modell;
        if (!svar.ok) { feil = j?.error?.message ?? null; feiltype = j?.error?.type ?? null; }
      }
      const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
      await globalThis.fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kall_logg`, {
        method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
        body: JSON.stringify({ p: { funksjon, modell, status: svar.status, usage, feil, feiltype } }), signal: AbortSignal.timeout(5000),
      });
    })().catch(() => {});
    (globalThis as any).EdgeRuntime?.waitUntil?.(jobb); // deno-lint-ignore no-explicit-any
  } catch { /* logging skal aldri stoppe noe */ }
}

async function kiFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/ki_kvote`, {
      method: "POST", headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_funksjon: funksjon }),
      signal: AbortSignal.timeout(5000), // svarer ikke databasen på 5 s, går KI-kallet videre (catch under)
    });
    if (r.ok && (await r.json()) === false) {
      return new Response(JSON.stringify({ type: "error", error: { type: "ki_sperre", message: `KI-sperra: ${funksjon} har brukt opp kvoten for Claude-kall (ki_grense)` } }),
        { status: 429, headers: { "Content-Type": "application/json" } });
    }
  } catch { /* sperra skal ikke stoppe alt når databasen ikke svarer */ }
  const svar = await skyggeFetch(funksjon, url, init);
  kiLogg(funksjon, init, svar);
  return svar;
}


// Tidsgrense på alle utgående kall (feiljakt 13.12.2026): et kall som hang, holdt funksjonen til Supabase drepte den.
// Kall som setter sin egen signal, beholder den.
const _fetch = globalThis.fetch;
// deno-lint-ignore no-explicit-any
const fetch = (inn: any, init: RequestInit = {}) => _fetch(inn, { signal: AbortSignal.timeout(60000), ...init });

// Det som sier hvem Tor er (verv og organisasjoner), ligger i databasen (config «ledetekst-privat»), ikke i denne
// offentlige koden (Tor 13.12.2026). Leses én gang når funksjonen starter. Mangler raden, brukes nøytral tekst.
const PRIVAT: Record<string, string> = await (async () => {
  try {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const r = await globalThis.fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/config?id=eq.ledetekst-privat&select=tekst`,
      { headers: { apikey: n, authorization: `Bearer ${n}` }, signal: AbortSignal.timeout(5000) });
    return JSON.parse((await r.json())?.[0]?.tekst ?? "{}");
  } catch { return {}; }
})();
const P = (k: string, ellers = "") => PRIVAT[k] ?? ellers;

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 2 });
const json = (d: unknown, s = 200) => new Response(JSON.stringify(d), { status: s, headers: { "content-type": "application/json" } });
const vent = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function hent(url: string, token: string): Promise<{ buf: Uint8Array; mime: string }> {
  for (let i = 0; i < 4; i++) {
    const r = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
    if (r.status === 429) { await vent(1500 * (i + 1)); continue; }
    if (!r.ok) throw new Error(`Fiken ${r.status}`);
    return { buf: new Uint8Array(await r.arrayBuffer()), mime: r.headers.get("content-type") ?? "" };
  }
  throw new Error("Fiken 429");
}
async function sha(buf: Uint8Array) {
  const h = await crypto.subtle.digest("SHA-256", buf);
  return [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function b64(buf: Uint8Array) {
  let s = ""; const c = 0x8000;
  for (let i = 0; i < buf.length; i += c) s += String.fromCharCode(...buf.subarray(i, i + c));
  return btoa(s);
}
function mimeAv(navn: string, mime: string, buf: Uint8Array) {
  if (buf[0] === 0x25 && buf[1] === 0x50) return "application/pdf";
  if (buf[0] === 0x89 && buf[1] === 0x50) return "image/png";
  if (buf[0] === 0xff && buf[1] === 0xd8) return "image/jpeg";
  if (buf[0] === 0x47 && buf[1] === 0x49) return "image/gif";
  if (buf[8] === 0x57 && buf[9] === 0x45) return "image/webp";
  return mime || navn;
}
const PROMPT = `Dette er et bilag fra innboksen i regnskapet til en norsk forening${P("skann_forening")}. Svar KUN med kompakt JSON: {"type":"kvittering|faktura|ordrebekreftelse|skjermbilde av bank/vipps/chat|reiseregning|oppsummering|annet","utsteder":"","dato":"ÅÅÅÅ-MM-DD eller null","totalbelop":tall eller null,"innhold":"maks 25 ord: hva er kjøpt/hva viser det","navn":"logisk bilagsnavn, maks 60 tegn: type + hvem + hva + beløp + dato, f.eks. Kvittering Bánh Mì XO lunsj 2862 kr 12.11.2026 – aldri filnavn, e-postemne eller tidsstempel","lesbar":true/false}`;

async function claude(buf: Uint8Array, mime: string): Promise<string> {
  const key = Deno.env.get("ANTHROPIC_API_KEY");
  // Feil kastes (og prøves igjen), de lagres ikke som beskrivelse av bilaget (feiljakt 13.12.2026)
  if (!key) throw new Error("AI: mangler nøkkel");
  // For stor: ingen beskrivelse (feilteksten skal ikke lagres som ai), men merkes i feil-kolonnen (gjennomgang 21.12.2026)
  if (buf.length > 4_500_000) throw Object.assign(new Error("for stor for AI"), { forStor: true });
  const blokk = mime === "application/pdf"
    ? { type: "document", source: { type: "base64", media_type: mime, data: b64(buf) } }
    : { type: "image", source: { type: "base64", media_type: mime, data: b64(buf) } };
  const r = await kiFetch("innboks-skann", "https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({ model: "claude-haiku-5-5", max_tokens: 800, thinking: { type: "disabled" }, messages: [{ role: "user", content: [blokk, { type: "text", text: PROMPT }] }] }),
  });
  if (!r.ok) throw new Error(`AI-feil ${r.status}: ${(await r.text()).slice(0, 200)}`);
  const j = await r.json();
  const t = (j.content ?? []).filter((c: any) => c.type === "text").map((c: any) => c.text ?? "").join("").trim();
  if (!t) throw new Error("AI ga tomt svar: " + JSON.stringify(j).slice(0, 300));
  return t;
}

// Når noe nytt er lest, startes regnskap-live med en gang (via pg_net, så den får sin egen tidsgrense) i stedet for å
// vente opptil 10 min på neste cron-runde (alternativ e, 21.12.2026). Feiler det, tar cron-runden det.
async function liveNa() {
  try {
    await sql`select backup.nettkall_send('regnskap-live', '', '{}'::jsonb, 150000)`;   // nøkkelen settes på av «nettkall»
  } catch { /* cron-runden tar det */ }
}

Deno.serve(async (req) => {
  const [nk] = await sql`select decrypted_secret as s from vault.decrypted_secrets where name = 'innboks_rydd'`;
  if (!nk?.s || req.headers.get("x-nokkel") !== nk.s) return new Response("nei", { status: 401 });
  const b = await req.json().catch(() => ({}));
  const modus = b.modus ?? "innboks";
  const maks = Math.min(Number(b.maks ?? 15), 80);
  const [t] = await sql`select fiken.token() as t`;
  const start = Date.now();
  let n = 0, feil = 0;
  if (modus === "kjop") {
    const rader = await sql`select k.purchase_id, a->>'uuid' uuid, a->>'filename' fil, a->>'downloadUrl' url
      from fiken.kjop k, jsonb_array_elements(k.data->'purchaseAttachments') a
      where k.dato >= '2025-12-01' and not exists (select 1 from fiken.kjop_vedlegg_hash h where h.uuid = a->>'uuid') limit ${maks}`;
    for (const r of rader) {
      if (Date.now() - start > 120_000) break;
      try {
        const { buf } = await hent(r.url, t.t);
        await sql`insert into fiken.kjop_vedlegg_hash values (${r.uuid}, ${r.purchase_id}, ${r.fil}, ${await sha(buf)}, ${buf.length}) on conflict do nothing`;
        n++;
      } catch (e) {
        // Bare når fila er borte for godt, merkes den. Før ble også «vent litt» og tidsavbrudd lagret som fingeravtrykk, og da ble
        // vedlegget aldri sammenlignet med nye bilag (feiljakt 2026-12-22-ko-edge-8).
        if (/^Fiken (400|404|410)$/.test((e as Error).message)) await sql`insert into fiken.kjop_vedlegg_hash values (${r.uuid}, ${r.purchase_id}, ${r.fil}, ${"FEIL " + (e as Error).message}, 0) on conflict do nothing`;
        feil++;
      }
    }
    const [igjen] = await sql`select count(*)::int c from fiken.kjop k, jsonb_array_elements(k.data->'purchaseAttachments') a where k.dato >= '2025-12-01' and not exists (select 1 from fiken.kjop_vedlegg_hash h where h.uuid = a->>'uuid')`;
    return json({ ok: true, n, feil, igjen: igjen.c });
  }
  // E-postvedlegg uten tekst (alternativ e, Tor 21.12.2026): skannede PDF-er og bilder i innsamling.vedlegg leses av Haiku
  // på samme måte som Fiken-innboksen. Før ble de aldri lest – live fikk bare filnavnet («Torggata 09.05.26.pdf»), og
  // Opus-sjekken kunne heller ikke åpne dem. Teksten skrives i innsamling.vedlegg.tekst, så live, reglene og appen ser den.
  // Bare vedlegg som er vurdert som bilag (hjemme), eller nye uvurderte over 30 kB. Feil prøves igjen høyst hver time i 3 døgn.
  if (modus === "epost") {
    const lager = `${Deno.env.get("SUPABASE_URL")}/storage/v1/object/innsamling/`;
    const nokkel = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const rader = await sql`select v.id, v.filnavn, v.mime, v.sti from innsamling.vedlegg v
      left join public.regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id
      where v.mime ~* 'pdf|image' and coalesce(v.storrelse, 0) <= 4500000 and v.sti is not null
        and ((length(regexp_replace(coalesce(v.tekst, ''), '<!--.*?-->', '', 'g')) < 40
              and (v.ki_lest is null or (v.ki_feil is not null and v.ki_lest <= now() - interval '1 hour' and v.laget >= now() - interval '3 days'))
              and (r.hjemme or (r.vedlegg_id is null and v.laget >= now() - interval '3 days' and coalesce(v.storrelse, 0) > 30000)))
             -- Fingeravtrykk (sha256) på bilagene, så samme fil i e-post og Fiken-innboksen telles én gang (Tor 21.12.2026:
             -- «Jeg trenger ikke duplikater i livet mitt»). Bare hashing – ingen KI når teksten finnes.
             or (v.sha256 is null and r.hjemme and (v.ki_feil is null or v.ki_lest <= now() - interval '1 day')))
      order by v.ki_lest nulls first, v.id desc limit ${maks}`;
    for (const r of rader) {
      if (Date.now() - start > 110_000) break;
      try {
        const sti = String(r.sti).split("/").map(encodeURIComponent).join("/");
        const f = await fetch(lager + sti, { headers: { apikey: nokkel, Authorization: `Bearer ${nokkel}` } });
        if (!f.ok) throw new Error(`Lager ${f.status}`);
        const buf = new Uint8Array(await f.arrayBuffer());
        const mime = mimeAv(r.filnavn ?? "", r.mime ?? "", buf);
        const hash = await sha(buf);
        let tekst: string | null = null, ai: string | null = null;
        const [harTekst] = await sql`select 1 from innsamling.vedlegg where id = ${r.id}
          and length(regexp_replace(coalesce(tekst, ''), '<!--.*?-->', '', 'g')) >= 40`;
        if (harTekst) { await sql`update innsamling.vedlegg set sha256 = ${hash} where id = ${r.id}`; n++; continue; }
        const [kjent] = await sql`update public.dokument_fakta set brukt = brukt + 1 where sha256 = ${hash} and (ai is not null or tekst is not null) returning tekst, ai`;
        if (kjent) { tekst = kjent.tekst; ai = kjent.ai; }
        else if (mime === "application/pdf") {
          try {
            const pdf = await getDocumentProxy(buf.slice());
            const { text } = await extractText(pdf, { mergePages: true });
            tekst = String(text).replace(/\s+/g, " ").trim().slice(0, 2500);
          } catch { tekst = null; }
          if (!tekst || tekst.length < 40) ai = await claude(buf, mime);
        } else if (mime.startsWith("image/")) {
          ai = await claude(buf, mime);
        }
        const dato = new Date().toISOString().slice(0, 10);
        const ny = ai ? `<!-- side 1, lest av Claude Haiku (skannet) ${dato} -->\n${ai}` : (tekst && tekst.length >= 40 ? tekst : null);
        await sql`update innsamling.vedlegg set ki_lest = now(), ki_feil = null, sha256 = ${hash}, tekst = coalesce(${ny}, tekst) where id = ${r.id}`;
        if (ai) await sql`insert into public.regnskap_vedlegg_navn (nokkel, navn, opprinnelig, kilde)
          select ${"epost:" + r.id}, n, ${r.filnavn}, 'ki' from (select public.regnskap_navn_fra_skann(${ai}) n) x where n is not null
          on conflict do nothing`;
        if (!kjent && (tekst || ai)) await sql`insert into public.dokument_fakta (sha256, tekst, ai, kilde) values (${hash}, ${tekst}, ${ai}, 'innboks-skann') on conflict do nothing`;
        n++;
      } catch (e) {
        const forStor = (e as { forStor?: boolean }).forStor;
        await sql`update innsamling.vedlegg set ki_lest = now(), ki_feil = ${forStor ? null : String((e as Error).message).slice(0, 300)} where id = ${r.id}`;
        if (!forStor) feil++;
      }
    }
    if (n > 0) await liveNa();
    return json({ ok: true, modus, n, feil });
  }
  // Et bilag som feilet, prøves igjen høyst én gang i timen (sist_forsokt), i tre døgn fra første feil (skannet) – før ble
  // det aldri skannet. Feiljakt 16.12.2026: feil-oppdateringen satte ikke tidspunktet, så bilaget ble prøvd (med betalt
  // KI-kall) ved hver kjøring, og utvalget «order by document_id» lot 15 slike stenge nye bilag ute. Nå går nye bilag først.
  const rader = await sql`select i.document_id, i.filnavn, i.data->>'documentUrl' url
    from fiken.innboks i left join fiken.innboks_skann s on s.document_id = i.document_id
    where i.borte_siden is null
      and (s.document_id is null
        or (s.feil is not null and s.feil <> 'for stor for AI' and coalesce(s.sist_forsokt, s.skannet) <= now() - interval '1 hour'
            and s.skannet >= now() - interval '3 days'))
    order by (s.document_id is not null), coalesce(s.sist_forsokt, s.skannet), i.document_id limit ${maks}`;
  for (const r of rader) {
    if (Date.now() - start > 110_000) break;
    try {
      const { buf, mime: m0 } = await hent(r.url, t.t);
      const mime = mimeAv(r.filnavn ?? "", m0, buf);
      let tekst: string | null = null, ai: string | null = null;
      // Dokumentfakta (Tor 18.12.2026): er fila alt lest (samme sha256, f.eks. fra e-posten), brukes den lesingen – intet nytt KI-kall
      const hash = await sha(buf);
      const [kjent] = await sql`update public.dokument_fakta set brukt = brukt + 1 where sha256 = ${hash} and (ai is not null or tekst is not null) returning tekst, ai`;
      if (kjent) { tekst = kjent.tekst; ai = kjent.ai; }
      else if (mime === "application/pdf") {
        try {
          const pdf = await getDocumentProxy(buf.slice());
          const { text } = await extractText(pdf, { mergePages: true });
          tekst = String(text).replace(/\s+/g, " ").trim().slice(0, 2500);
        } catch { tekst = null; }
        if (!tekst || tekst.length < 40) ai = await claude(buf, mime);
      } else if (mime.startsWith("image/")) {
        ai = await claude(buf, mime);
      }
      await sql`insert into fiken.innboks_skann (document_id, sha256, bytes, mime, tekst, ai) values (${r.document_id}, ${hash}, ${buf.length}, ${mime}, ${tekst}, ${ai}) on conflict (document_id) do update set sha256 = excluded.sha256, tekst = excluded.tekst, ai = excluded.ai, feil = null, skannet = now()`;
      if (!kjent && (tekst || ai)) await sql`insert into public.dokument_fakta (sha256, tekst, ai, kilde) values (${hash}, ${tekst}, ${ai}, 'innboks-skann') on conflict do nothing`;
      n++;
    } catch (e) {
      if ((e as { forStor?: boolean }).forStor) {
        // Ikke prøv igjen hver runde: lagre raden som skannet, uten ai, med forklaring i feil
        await sql`insert into fiken.innboks_skann (document_id, feil, skannet) values (${r.document_id}, ${"for stor for AI"}, now()) on conflict (document_id) do update set feil = excluded.feil, ai = null, skannet = now()`;
        continue;
      }
      await sql`insert into fiken.innboks_skann (document_id, feil, sist_forsokt) values (${r.document_id}, ${(e as Error).message}, now()) on conflict (document_id) do update set feil = excluded.feil, sist_forsokt = now()`;
      feil++;
    }
  }
  if (n > 0) await liveNa();
  const [igjen] = await sql`select count(*)::int c from fiken.innboks i where borte_siden is null and not exists (select 1 from fiken.innboks_skann s where s.document_id = i.document_id)`;
  return json({ ok: true, n, feil, igjen: igjen.c });
});

// Skygge (Tor 31.12.2026): hvert Claude-kall kopieres til Muse på PC-en (tabellen skygge.kall). Venter aldri og stopper aldri kallet.
async function skyggeFetch(funksjon: string, url: string, init: RequestInit): Promise<Response> {
  const id = crypto.randomUUID(), t0 = Date.now();
  const rpc = async (navn: string, p: unknown) => {
    const n = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/${navn}`, { method: "POST", signal: AbortSignal.timeout(10000),
      headers: { apikey: n, Authorization: `Bearer ${n}`, "Content-Type": "application/json" }, body: JSON.stringify({ p }) });
    await r.body?.cancel();
  };
  // deno-lint-ignore no-explicit-any
  const bak = (j: Promise<unknown>) => (globalThis as any).EdgeRuntime?.waitUntil?.(j);
  let start: Promise<unknown> | undefined;
  try {
    if (url.endsWith("/v1/messages") && typeof init.body === "string") {
      start = rpc("skygge_start", { id, funksjon, foresporsel: JSON.parse(init.body) }).catch(() => {});
      bak(start);
    }
  } catch { /* skyggen skal aldri stoppe noe */ }
  const svar = await fetch(url, init);
  if (start) {
    try {
      const tekst = svar.clone().text(), forst = start;
      bak((async () => {
        const t = await tekst, ms = Date.now() - t0;
        await forst;
        await rpc("skygge_slutt", { id, status: svar.status, ms, svar: t });
      })().catch(() => {}));
    } catch { /* det samme */ }
  }
  return svar;
}
