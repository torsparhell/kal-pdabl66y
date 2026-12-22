// Brev og innsamleren: regler på serveren, varseltekst, spam og avsender. Alle adresser er oppdiktede.
import assert from "node:assert/strict";
import { hent } from "./hent.ts";
const lik = assert.deepEqual;
const PUSH = "supabase/functions/brev-push/index.ts", SPAM = "supabase/functions/brev-spam/index.ts";

const post = { fraNavn: "Butikken", fraAdresse: "nytt@butikk.test", emne: "Tilbud i dag", mottakere: ["meg@test.no"] };
const regel = (r: any) => ({ enabled: true, match: "all", action: "archive", conditions: [{ field: "from", op: "contains", value: "butikk" }], ...r });

Deno.test("Reglene på serveren: samme rekkefølge som appen, og aldri forbi en regel som trenger teksten", async () => {
  const { førsteRegel, stille } = await hent(PUSH, ["førsteRegel", "stille"]);
  const a = regel({}), tekst = regel({ conditions: [{ field: "any", op: "contains", value: "faktura" }], action: "markRead" });
  lik(førsteRegel([a], "K", post), a);
  lik(førsteRegel([tekst, a], "K", post), null);
  lik(førsteRegel([regel({ enabled: false }), a], "K", post), a);
  lik(førsteRegel([regel({ accountID: "annen" })], "K", post), null);
  lik(førsteRegel([regel({ accountID: "k" })], "K", post)?.action, "archive");
  lik(førsteRegel([regel({ conditions: [{ field: "from", op: "contains", value: " " }] })], "K", post), null, "tom betingelse treffer ikke alt");
  lik(stille([a], "K", post), true);
  lik(stille([regel({ hasAttachment: true })], "K", post), false);
  lik(stille([regel({ action: "move" })], "K", post), false, "flytt uten mappe");
  lik(førsteRegel([regel({ conditions: [{ field: "any", op: "notContains", value: "x" }] })], "K", post), null);
});

Deno.test("Planlagt e-post sendes bare via kontoens egen tjener", async () => {
  const { smtpTjener, rfc2822, q } = await hent(PUSH, ["smtpTjener", "rfc2822", "q"]);
  lik(smtpTjener({ type: "gmail" }), { host: "smtp.gmail.com", port: 465 });
  lik(smtpTjener({ type: "imap", smtp_host: "smtp.test.no", smtp_port: 587 }), { host: "smtp.test.no", port: 587 });
  assert.throws(() => smtpTjener({ type: "imap" }));
  lik(rfc2822(new Date("2027-01-01T00:05:09Z")), "Fri, 01 Jan 2027 00:05:09 +0000");
  lik(q('a"b\\c\r\nLOGOUT'), '"a\\"b\\\\c  LOGOUT"');
});

Deno.test("Emne og tekst i varselet: tegnsett, HTML, sitat og usynlige tegn", async () => {
  for (const fil of [PUSH, SPAM]) {
    const { dekodOrd } = await hent(fil, ["dekodOrd"]);
    lik(dekodOrd("=?UTF-8?B?w4Vyc23DuHRl?= =?iso-8859-1?Q?_p=E5_l=F8rdag?="), "Årsmøte på lørdag", fil);
    lik(dekodOrd("Vanlig = tekst?"), "Vanlig = tekst?");
  }
  const { forhandsvisning, overskrifter } = await hent(PUSH, ["forhandsvisning", "overskrifter"]);
  lik(forhandsvisning("Hei p=C3=A5 deg!\n\nTir. 1. des. skrev Ola:\n> gammelt", "text/plain; charset=utf-8", "quoted-printable"), "Hei på deg!");
  lik(forhandsvisning("<head><style>p{color:red}</style></head><p>Hei&amp;zwnj; &aring;</p>", "text/html", ""), "Hei å");
  lik(forhandsvisning("<style>@font-face{x:y", "text/html", ""), "");
  const mp = "--X\r\nContent-Type: text/html\r\n\r\n<b>html</b>\r\n--X\r\nContent-Type: text/plain\r\n\r\nren tekst\r\n--X--";
  lik(forhandsvisning(mp, 'multipart/alternative; boundary="X"', ""), "ren tekst");
  lik(overskrifter("Subject: a\r\n  b\r\nFrom: =?utf-8?Q?A=0D=0AB?= <a@b.no>").subject, "a b");
  assert.doesNotMatch(overskrifter("From: =?utf-8?Q?A=0D=0AB?= <a@b.no>").from, /[\r\n]/);
});

Deno.test("Ikke spam-lista: bare bekreftede avsendere, og domenet må stemme helt", async () => {
  const m = await hent(SPAM, ["erHvit", "ekteAvsender", "forfalsket", "regel", "avsender"]);
  const liste = [{ adresse: "etat.test", type: "domene" }, { adresse: "ola@test.no", type: "adresse" }];
  lik(["Etat <a@post.etat.test>", "ola@test.no", "OLA@TEST.NO"].map((f) => m.erHvit(f, liste)), [true, true, true]);
  lik(["a@falsketat.test", "kari@test.no", "Ola@test.no <x@evil.test>"].map((f) => m.erHvit(f, liste)), [false, false, false]);
  const ar = (s: string) => `Authentication-Results: mx.test; ${s}\r\nAuthentication-Results: evil; dmarc=pass header.from=test.no`;
  lik(m.ekteAvsender(ar("dmarc=pass (p=none) header.from=test.no"), "a@test.no"), true);
  lik(m.ekteAvsender(ar("dkim=pass header.d=evil.test"), "a@test.no"), false, "linja avsenderen selv skrev, teller ikke");
  lik(m.ekteAvsender("Subject: x", "a@test.no"), false);
  lik([m.forfalsket(ar("dmarc=fail (p=reject)")), m.forfalsket(ar("dmarc=fail (p=none)"))], [true, false]);
  lik([m.regel("x@oslo.kommune.no"), m.regel("x@kommune.no.evil.test")], [{ adresse: "kommune.no", type: "domene" }, { adresse: "x@kommune.no.evil.test", type: "adresse" }]);
});

Deno.test("Innsamleren: norsk tid for heldagshendelser, tekst og lenker", async () => {
  const { osloForskyvning, htmlTilTekst, motelenke, lenker } = await hent("supabase/functions/innsamler/index.ts", ["osloForskyvning", "htmlTilTekst", "motelenke", "lenker"]);
  lik(["2026-12-31", "2027-03-28", "2027-03-29", "2026-10-25", "2026-10-26"].map(osloForskyvning), ["+01:00", "+01:00", "+02:00", "+02:00", "+01:00"]);
  lik(htmlTilTekst('<style>x</style><p>Hei &amp; h&#229;</p><a href="https://a.test/x">Les mer</a>'), "Hei & hå\nLes mer (https://a.test/x)");
  lik(motelenke({ description: "Bli med: https://us02web.zoom.us/j/123 kl 9" }), "https://us02web.zoom.us/j/123");
  lik(motelenke({ location: "Rom 4" }), null);
  lik(lenker("se https://docs.google.com/d/1 og https://annet.test/", ""), ["https://docs.google.com/d/1"]);
});
// balanse-ok: parentesene som mangler makker, står i tekst og mønstre med vilje

// ---------- Send senere fra serveren: forbindelsen (etterligning av Deno.Conn, ingen nett) ----------
/** Tar imot som Deno over TLS: høyst 64 kB per skriving (målt mot en lokal TLS-tjener 22.12.2026). `les` gir svarene. */
function falskConn(les: (skrevet: string) => Promise<string | null>) {
  const dec = new TextDecoder(), enc = new TextEncoder();
  const c = { skrevet: "", lukket: false,
    write(b: Uint8Array) { const n = Math.min(b.length, 65536); c.skrevet += dec.decode(b.subarray(0, n), { stream: true }); return Promise.resolve(n); },
    async read(p: Uint8Array) { const s = await les(c.skrevet); if (s === null) return null; const b = enc.encode(s); p.set(b); return b.length; },
    close() { c.lukket = true; } };
  return c;
}
/** En SMTP-tjener som svarer riktig, og gjør `slutt` når hele meldingen med punktum er mottatt */
function smtpSvar(slutt: () => Promise<string | null>) {
  let svart = 0;
  return (skrevet: string): Promise<string | null> => {
    const linjer = skrevet.split("\r\n");
    if (skrevet.endsWith("\r\n.\r\n")) return slutt();
    const data = linjer.indexOf("DATA");
    if (data >= 0 && svart > data) return new Promise(() => {});   // venter på resten av meldingen, som en ekte tjener
    svart = linjer.length - 1;
    return Promise.resolve(linjer[svart - 1] === "DATA" ? "354 send\r\n" : "250 ok\r\n");
  };
}

Deno.test("Send senere: en e-post med vedlegg (over 64 kB) sendes hel, med avslutningen", async () => {
  const { Smtp, Imap } = await hent(PUSH, ["Smtp", "Imap"]);
  const stor = "Subject: Vedlegg\r\n\r\n" + ("A".repeat(74) + "\r\n").repeat(4000);   // ca. 300 kB
  const smtp = new Smtp(), conn = falskConn(smtpSvar(() => Promise.resolve("250 mottatt\r\n")));
  smtp.conn = conn;
  await Promise.race([smtp.send("meg@test.no", ["ola@test.no"], stor), new Promise((_, nei) => setTimeout(() => nei(new Error("meldingen kom aldri hel fram")), 500))]);
  assert.ok(conn.skrevet.endsWith("AAAA\r\n.\r\n"));
  lik(conn.skrevet.length, "MAIL FROM:<meg@test.no>\r\nRCPT TO:<ola@test.no>\r\nDATA\r\n".length + stor.length + 3);
  // Kopien i Sendt: hele e-posten, ikke bare de første 64 kB
  const imap = new Imap();
  const ic = falskConn((s) => Promise.resolve(s.endsWith("}\r\n") ? "+ klar\r\n" : s.length > stor.length ? "A1 OK lagret\r\n" : null));
  imap.conn = ic;
  await imap.append("Sent", "\\Seen", stor);
  lik(ic.skrevet.length, `A1 APPEND "Sent" (\\Seen) {${stor.length}}\r\n`.length + stor.length + 2);
});

Deno.test("Send senere: faller forbindelsen etter at hele e-posten er overført, er det uvisst – aldri nytt forsøk", async () => {
  const { Smtp } = await hent(PUSH, ["Smtp"]);
  const forsok = async (slutt: () => Promise<string | null>) => {
    const smtp = new Smtp(); smtp.conn = falskConn(smtpSvar(slutt));
    try { await smtp.send("meg@test.no", ["ola@test.no"], "Subject: x\r\n\r\nHei"); return "sendt"; }
    catch (e) { return (e as { uvisst?: boolean }).uvisst ? "uvisst" : "ikke sendt"; }
  };
  // Det Deno faktisk kaster når tjeneren (eller nettet) forsvinner uten TLS-avslutning – målt mot en lokal TLS-tjener
  lik(await forsok(() => Promise.reject(new Deno.errors.UnexpectedEof("peer closed connection without sending TLS close_notify"))), "uvisst");
  lik(await forsok(() => Promise.reject(new Deno.errors.ConnectionReset("Connection reset by peer (os error 104)"))), "uvisst");
  lik(await forsok(() => Promise.resolve(null)), "uvisst");
  // Tjeneren sa nei: da er den bevist ikke sendt, og kan prøves igjen
  lik(await forsok(() => Promise.resolve("552 5.3.4 for stor\r\n")), "ikke sendt");
  lik(await forsok(() => Promise.resolve("250 ok\r\n")), "sendt");
});

Deno.test("Kopi fra sparhell til Gmail: en e-post over 64 kB lastes opp hel", async () => {
  const { Imap } = await hent(SPAM, ["Imap"]);
  const data = new TextEncoder().encode("Subject: Bilde\r\n\r\n" + "B".repeat(200000));
  const imap = new Imap();
  const c = falskConn((s) => Promise.resolve(s.endsWith("}\r\n") ? "+ klar\r\n" : s.length > data.length ? "A1 OK lagret\r\n" : null));
  imap.conn = c;
  await imap.append("INBOX", data);
  lik(c.skrevet.length, `A1 APPEND "INBOX" {${data.length}}\r\n`.length + data.length + 2);
});
