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
