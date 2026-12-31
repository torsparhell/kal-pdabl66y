import { hentSide, jpeg, MAKS_TEGN, type Nett, privatIp, sett, sideTekst, tryggUrl, varer } from "../../supabase/functions/handle-les/regler.ts";

function lik(a: unknown, b: unknown) {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${JSON.stringify(a)} != ${JSON.stringify(b)}`);
}
async function feiler(f: () => unknown, del: string) {
  try { await f(); } catch (e) {
    if (String((e as Error).message).includes(del)) return;
    throw e;
  }
  throw new Error(`ventet feilen «${del}»`);
}
const nett = (ip: Record<string, string>, svar: Record<string, () => Response>, kalt: string[] = []): Nett => ({
  slaaOpp: (n, t) => Promise.resolve(t === "A" && ip[n] ? [ip[n]] : []),
  hent: (u) => { kalt.push(u.href); return Promise.resolve(svar[u.href]()); },
});
const html = (t: string) => () => new Response(t, { headers: { "content-type": "text/html; charset=utf-8" } });
const videre = (til: string) => () => new Response(null, { status: 302, headers: { location: til } });
const IP = { "mat.no": "93.184.216.34", "lure.no": "10.0.0.5" };

Deno.test("handle-les: private og lokale adresser nektes", () => {
  for (const ip of ["127.0.0.1", "10.1.2.3", "172.20.0.1", "192.168.1.1", "169.254.169.254", "100.64.0.1", "0.0.0.0", "::1", "::", "fd00::1", "fe80::1", "::ffff:127.0.0.1", "64:ff9b::a00:1", "2002:a00:1::"]) lik([ip, privatIp(ip)], [ip, true]);
  for (const ip of ["93.184.216.34", "2a00:1450:400f::200e"]) lik([ip, privatIp(ip)], [ip, false]);
  for (const u of ["file:///etc/passwd", "ftp://mat.no", "http://localhost", "http://localhost./", "http://127.0.0.1", "http://2130706433", "http://[::1]/", "http://ruter.lan", "http://mat.no:8080", "http://a:b@mat.no"]) lik([u, tryggUrl(new URL(u))], [u, false]);
  lik(tryggUrl(new URL("https://www.mat.no/oppskrift?id=1")), true);
});

Deno.test("handle-les: videresending og DNS til intern adresse stoppes før kallet", async () => {
  const kalt: string[] = [];
  const n = nett(IP, { "https://mat.no/a": videre("http://127.0.0.1/admin"), "https://mat.no/b": videre("https://lure.no/") }, kalt);
  await feiler(() => hentSide("https://mat.no/a", n), "ikke tillatt");
  await feiler(() => hentSide("https://mat.no/b", n), "ikke tillatt");
  await feiler(() => hentSide("https://lure.no/", n), "ikke tillatt");
  await feiler(() => hentSide("ikke en lenke", n), "ikke gyldig");
  lik(kalt, ["https://mat.no/a", "https://mat.no/b"]);
});

Deno.test("handle-les: henter siden, med grenser for hopp, type og størrelse", async () => {
  const n = nett(IP, {
    "https://mat.no/": videre("/ok"),
    "https://mat.no/ok": html("<p>2 egg</p>"),
    "https://mat.no/rundt": videre("/rundt"),
    "https://mat.no/pdf": () => new Response("x", { headers: { "content-type": "application/pdf" } }),
    "https://mat.no/stor": html("a".repeat(5_000_000)),
  });
  lik(await hentSide("https://mat.no/", n), "2 egg");
  await feiler(() => hentSide("https://mat.no/rundt", n), "videresendinger");
  await feiler(() => hentSide("https://mat.no/pdf", n), "ikke en nettside");
  lik((await hentSide("https://mat.no/stor", n)).length, MAKS_TEGN);
});

Deno.test("handle-les: tekst fra HTML, ingrediensene først", () => {
  const t = sideTekst('<script type="application/ld+json">{"@graph":[{"recipeIngredient":["1 l melk","2 egg"]}]}</script><style>p{}</style><nav>Meny</nav><p>Vafler &amp; r&oslash;mme</p><script>alert(1)</script>');
  lik(t, "Ingredienser:\n1 l melk\n2 egg\nVafler & rømme");
});

Deno.test("handle-les: bare JPEG", async () => {
  lik(jpeg("data:image/jpeg;base64,/9j/4AAQ"), "/9j/4AAQ");
  await feiler(() => jpeg("iVBORw0KGgo="), "JPEG");
  await feiler(() => jpeg("/9j/" + "a".repeat(6_000_000)), "for stort");
});

Deno.test("handle-les: svaret ryddes", () => {
  lik(varer([{ tekst: " melk ", trolig_hjemme: false }, { tekst: "Melk" }, { tekst: "" }, { tekst: 3 }, { tekst: "salt", trolig_hjemme: true }, null]),
    [{ tekst: "Melk", trolig_hjemme: false }, { tekst: "Salt", trolig_hjemme: true }]);
  lik(varer("tull"), []);
});

Deno.test("handle-les: kjøleskapet gir bare varer som står på lista", () => {
  const liste = [{ id: "a", tekst: "Melk" }, { id: "b", tekst: "Ost" }];
  lik(sett(liste, [{ nr: 2, sikker: true }, { nr: 2, sikker: false }, { nr: 9 }, { nr: "x" }, null, { nr: 1, sikker: "ja" }]),
    [{ id: "b", tekst: "Ost", sikker: true }, { id: "a", tekst: "Melk", sikker: false }]);
  lik(sett(liste, "tull"), []);
});
