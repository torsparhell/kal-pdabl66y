// App-ikoner som Claude tegner (Tor 23.12.2026). Claude leverer enkel SVG. Den leses strengt her: bare tillatte former, farger og tall slipper
// gjennom, og alt gjøres om til ett format som chatten, Android-ikonet og kontrollen bruker likt. Ingenting av det Claude skrev, brukes direkte.
//   lag   = fargede former i rekkefølge ({d, farge}), i Androids 108 × 108-rute med motivet innenfor den trygge sirkelen
//   mono  = silhuetten som én sti (evenOdd), regnet ut av de samme formene. Former merket hull="ja" blir åpninger i den.
// Lastes bare når det skal tegnes (ikonvalg.ts, tegnTre).
import biblioteket from "./polygon-clipping.js";
import { MAKS_FORMER, MAKS_SVG, TEMAER } from "./ikonregler.ts";

export type Ikon = { navn: string; bakgrunn: string; lag: { d: string; farge: string }[]; mono: string; tema: string | null };
export type Lest = { ikon: Ikon } | { feil: string };
type Punkt = [number, number];
type Bit = { t: "M" | "L" | "C" | "Z"; p: Punkt[] };
type Flate = Punkt[][][];

const SENTER = 54, TRYGG = 32.5; // Android viser alltid sirkelen med radius 33 i midten
const MAKS_MONO = 16_000;
// Regnetiden: høyst så mange ledd i én sti og i hele tegningen, og et tak på klokka som sjekkes mellom formene.
export const MAKS_LEDD_STI = 120, MAKS_LEDD = 300, MAKS_MS = 400;
// deno-lint-ignore no-explicit-any
const klipp = biblioteket as any as { union: (...f: never[]) => never; difference: (...f: never[]) => never };
class Feil extends Error {}
const stopp = (t: string): never => { throw new Feil(t); };

const TALL = "[+-]?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][+-]?\\d+)?";
function tall(v: string | undefined, hva: string, std?: number): number {
  if (v === undefined) return std ?? stopp(`${hva} mangler`);
  if (!new RegExp(`^${TALL}$`).test(v.trim())) stopp(`${hva} er ikke et tall`);
  const n = Number(v);
  return Math.abs(n) <= 400 ? n : stopp(`${hva} er for stort`);
}
function farge(v: string | undefined): string {
  const m = (v ?? "").trim().match(/^#([0-9a-f]{3}|[0-9a-f]{6})$/i);
  if (!m) return stopp("fargen må være skrevet som #RRGGBB");
  const h = m[1].toUpperCase();
  return "#" + (h.length === 3 ? [...h].map((c) => c + c).join("") : h);
}

const K = 0.5522847498;
function ellipse(x: number, y: number, rx: number, ry: number): Bit[] {
  if (!(rx > 0 && ry > 0)) stopp("en sirkel eller ellipse mangler størrelse");
  return [{ t: "M", p: [[x + rx, y]] },
    { t: "C", p: [[x + rx, y + ry * K], [x + rx * K, y + ry], [x, y + ry]] }, { t: "C", p: [[x - rx * K, y + ry], [x - rx, y + ry * K], [x - rx, y]] },
    { t: "C", p: [[x - rx, y - ry * K], [x - rx * K, y - ry], [x, y - ry]] }, { t: "C", p: [[x + rx * K, y - ry], [x + rx, y - ry * K], [x + rx, y]] }, { t: "Z", p: [] }];
}
function rekt(x: number, y: number, b: number, h: number, r: number): Bit[] {
  if (!(b > 0 && h > 0) || r < 0) stopp("et rektangel mangler størrelse");
  r = Math.min(r, b / 2, h / 2);
  if (!r) return mange([[x, y], [x + b, y], [x + b, y + h], [x, y + h]]);
  const k = r * (1 - K), X = x + b, Y = y + h;
  return [{ t: "M", p: [[x + r, y]] }, { t: "L", p: [[X - r, y]] }, { t: "C", p: [[X - k, y], [X, y + k], [X, y + r]] }, { t: "L", p: [[X, Y - r]] },
    { t: "C", p: [[X, Y - k], [X - k, Y], [X - r, Y]] }, { t: "L", p: [[x + r, Y]] }, { t: "C", p: [[x + k, Y], [x, Y - k], [x, Y - r]] },
    { t: "L", p: [[x, y + r]] }, { t: "C", p: [[x, y + k], [x + k, y], [x + r, y]] }, { t: "Z", p: [] }];
}
function mange(p: Punkt[]): Bit[] {
  if (p.length > MAKS_LEDD_STI) stopp("en mangekant har for mange punkter");
  if (p.length < 3) stopp("en mangekant trenger minst tre punkter");
  return [...p.map((x, i): Bit => ({ t: i ? "L" : "M", p: [x] })), { t: "Z", p: [] }];
}
/** En strek med runde ender, som fylt form. */
function strek(x1: number, y1: number, x2: number, y2: number, b: number): Bit[] {
  if (!(b > 0)) stopp("en strek mangler tykkelse");
  const l = Math.hypot(x2 - x1, y2 - y1);
  return drei(rekt(x1 - b / 2, y1 - b / 2, l + b, b, b / 2), Math.atan2(y2 - y1, x2 - x1), x1, y1);
}
const flytt = (b: Bit[], f: (p: Punkt) => Punkt): Bit[] => b.map((x) => ({ t: x.t, p: x.p.map(f) }));
function drei(b: Bit[], v: number, cx: number, cy: number): Bit[] {
  const c = Math.cos(v), s = Math.sin(v);
  return flytt(b, ([x, y]) => [cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c]);
}

/** Buen i «A» som kubiske kurver (SVG 1.1, F.6). */
function bue(a: Punkt, rx: number, ry: number, grader: number, stor: number, retning: number, b: Punkt): Bit[] {
  rx = Math.abs(rx); ry = Math.abs(ry);
  if (!rx || !ry || (a[0] === b[0] && a[1] === b[1])) return [{ t: "L", p: [b] }];
  const f = grader * Math.PI / 180, c = Math.cos(f), s = Math.sin(f), dx = (a[0] - b[0]) / 2, dy = (a[1] - b[1]) / 2;
  const x = c * dx + s * dy, y = -s * dx + c * dy, l = Math.sqrt((x / rx) ** 2 + (y / ry) ** 2);
  if (l > 1) { rx *= l; ry *= l; }
  const n = (rx * y) ** 2 + (ry * x) ** 2, q = (stor === retning ? -1 : 1) * Math.sqrt(Math.max(0, ((rx * ry) ** 2 - n) / n));
  const cx = q * rx * y / ry, cy = -q * ry * x / rx;
  const v1 = Math.atan2((y - cy) / ry, (x - cx) / rx); let d = Math.atan2((-y - cy) / ry, (-x - cx) / rx) - v1;
  if (retning && d < 0) d += 2 * Math.PI; if (!retning && d > 0) d -= 2 * Math.PI;
  const deler = Math.max(1, Math.ceil(Math.abs(d) / (Math.PI / 2) - 1e-9)), e = d / deler, k = 4 / 3 * Math.tan(e / 4);
  const pkt = (u: number, w: number): Punkt => { const X = rx * u, Y = ry * w; return [c * X - s * Y + c * cx - s * cy + (a[0] + b[0]) / 2, s * X + c * Y + s * cx + c * cy + (a[1] + b[1]) / 2]; };
  return Array.from({ length: deler }, (_, i): Bit => {
    const p = v1 + i * e, r = p + e, slutt = i === deler - 1;
    return { t: "C", p: [pkt(Math.cos(p) - k * Math.sin(p), Math.sin(p) + k * Math.cos(p)), pkt(Math.cos(r) + k * Math.sin(r), Math.sin(r) - k * Math.cos(r)), slutt ? b : pkt(Math.cos(r), Math.sin(r))] };
  });
}
const ANTALL: Record<string, number> = { M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, T: 2, A: 7, Z: 0 };
export function lesSti(d: string): Bit[] {
  const ut: Bit[] = []; let i = 0, her: Punkt = [0, 0], start: Punkt = [0, 0], kontroll: Punkt | null = null, forrige = "";
  const neste = (r: RegExp) => { r.lastIndex = i; const m = r.exec(d); if (m) i = r.lastIndex; return m; };
  const lesTall = (): number => { const m = neste(new RegExp(`[\\s,]*(${TALL})`, "y")); return m ? tall(m[1], "et tall i stien") : stopp("stien er skrevet feil"); };
  const lesFlagg = (): number => { const m = neste(/[\s,]*([01])/y); return m ? Number(m[1]) : stopp("stien er skrevet feil"); };
  while (neste(/[\s,]*(?=\S)/y) && i < d.length) {
    const m = neste(/[MLHVCSQTAZ]/iy);
    let k = m ? m[0] : forrige === "M" ? "L" : forrige === "m" ? "l" : forrige;
    if (!k || (!m && /z/i.test(k))) stopp("stien er skrevet feil");
    if (!ut.length && !/m/i.test(k)) stopp("stien må begynne med M");
    const K0 = k.toUpperCase(), rel = k !== K0, o: Punkt = rel ? her : [0, 0];
    const n: number[] = []; for (let j = 0; j < ANTALL[K0]; j++) n.push(K0 === "A" && (j === 3 || j === 4) ? lesFlagg() : lesTall());
    const P = (j: number): Punkt => [n[j] + o[0], n[j + 1] + o[1]];
    // Etter Z begynner en ny figur der den forrige begynte
    if (K0 !== "M" && K0 !== "Z" && ut.at(-1)?.t === "Z") ut.push({ t: "M", p: [her] });
    let ny: Punkt = her, kt: Punkt | null = null;
    const speil = (b: RegExp): Punkt => kontroll && b.test(forrige) ? [2 * her[0] - kontroll[0], 2 * her[1] - kontroll[1]] : her;
    const kvadrat = (q: Punkt, e: Punkt) => ut.push({ t: "C", p: [[her[0] + 2 / 3 * (q[0] - her[0]), her[1] + 2 / 3 * (q[1] - her[1])], [e[0] + 2 / 3 * (q[0] - e[0]), e[1] + 2 / 3 * (q[1] - e[1])], e] });
    if (K0 === "M") { ny = P(0); start = ny; ut.push({ t: "M", p: [ny] }); }
    else if (K0 === "L") { ny = P(0); ut.push({ t: "L", p: [ny] }); }
    else if (K0 === "H") { ny = [n[0] + o[0], her[1]]; ut.push({ t: "L", p: [ny] }); }
    else if (K0 === "V") { ny = [her[0], n[0] + o[1]]; ut.push({ t: "L", p: [ny] }); }
    else if (K0 === "C") { kt = P(2); ny = P(4); ut.push({ t: "C", p: [P(0), kt, ny] }); }
    else if (K0 === "S") { kt = P(0); ny = P(2); ut.push({ t: "C", p: [speil(/[cs]/i), kt, ny] }); }
    else if (K0 === "Q") { kt = P(0); ny = P(2); kvadrat(kt, ny); }
    else if (K0 === "T") { kt = speil(/[qt]/i); ny = P(0); kvadrat(kt, ny); }
    else if (K0 === "A") { ny = P(5); ut.push(...bue(her, n[0], n[1], n[2], n[3], n[4], ny)); }
    else { ny = start; if (ut.at(-1)?.t !== "Z") ut.push({ t: "Z", p: [] }); }
    her = ny; kontroll = kt; forrige = k;
    if (ut.length > MAKS_LEDD_STI) stopp("en sti har for mange punkter");
  }
  return ut.length > 1 ? ut : stopp("en sti er tom");
}

/** Kurvene som rette biter, én ring per figur. */
function ringer(b: Bit[]): Punkt[][] {
  const ut: Punkt[][] = []; let her: Punkt = [0, 0];
  for (const x of b) {
    if (x.t === "M") ut.push([x.p[0]]);
    else if (x.t === "L") ut.at(-1)!.push(x.p[0]);
    else if (x.t === "C") {
      const [p, q, e] = x.p, l = Math.hypot(p[0] - her[0], p[1] - her[1]) + Math.hypot(q[0] - p[0], q[1] - p[1]) + Math.hypot(e[0] - q[0], e[1] - q[1]);
      const n = Math.min(24, Math.max(3, Math.ceil(l / 2.2)));
      for (let i = 1; i <= n; i++) { const t = i / n, u = 1 - t, a = u * u * u, c = 3 * u * u * t, d = 3 * u * t * t, f = t * t * t; ut.at(-1)!.push([a * her[0] + c * p[0] + d * q[0] + f * e[0], a * her[1] + c * p[1] + d * q[1] + f * e[1]]); }
    }
    if (x.p.length) her = x.p.at(-1)!;
  }
  return ut;
}
const rund = (n: number, d = 100) => Math.round(n * d) / d + 0;
const areal = (r: Punkt[]) => { let a = 0; for (let i = 0; i < r.length; i++) { const p = r[i], q = r[(i + 1) % r.length]; a += p[0] * q[1] - q[0] * p[1]; } return a / 2; };
/** Flaten slik en telefon fyller den (nonZero): figurer som går samme vei, legges sammen, og en som går motsatt vei, blir et hull. */
function flate(b: Bit[]): Flate {
  const r = ringer(b).map((x) => x.map(([a, c]): Punkt => [rund(a), rund(c)])).filter((x) => x.length >= 3 && Math.abs(areal(x)) > 0.05);
  if (!r.length) return [];
  const vei = Math.sign(areal(r.reduce((a, x) => Math.abs(areal(x)) > Math.abs(areal(a)) ? x : a)));
  const pos = r.filter((x) => Math.sign(areal(x)) === vei).map((x) => [x]), neg = r.filter((x) => Math.sign(areal(x)) !== vei).map((x) => [x]);
  const hel = klipp.union(pos[0] as never, ...pos.slice(1) as never[]);
  return (neg.length ? klipp.difference(hel, ...neg as never[]) : hel) as Flate;
}
const flateAreal = (f: Flate) => f.reduce((s, p) => s + p.reduce((t, r, i) => t + (i ? -1 : 1) * Math.abs(areal(r)), 0), 0);
const stiAv = (b: Bit[]) => b.map((x) => x.t + x.p.map((p) => `${rund(p[0])},${rund(p[1])}`).join(" ")).join("");
const lys = (f: string) => [1, 3, 5].map((i) => parseInt(f.slice(i, i + 2), 16) / 255).map((c) => c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4).reduce((s, c, i) => s + c * [0.2126, 0.7152, 0.0722][i], 0);
export const kontrast = (a: string, b: string) => { const [x, y] = [lys(a), lys(b)].sort((p, q) => q - p); return (x + 0.05) / (y + 0.05); };

const LOV: Record<string, string[]> = { circle: ["cx", "cy", "r"], ellipse: ["cx", "cy", "rx", "ry"], rect: ["x", "y", "width", "height", "rx", "ry"], polygon: ["points"], path: ["d"], line: ["x1", "y1", "x2", "y2", "stroke", "stroke-width"] };
function former(svg: string): { bit: Bit[]; farge: string; hull: boolean }[] {
  if (svg.length > MAKS_SVG) stopp("tegningen er for lang");
  const inni = svg.trim().replace(/^<svg(?:\s+[a-zA-Z:]+=(?:"[^"<>]*"|'[^'<>]*'))*\s*>/, "").replace(/<\/svg>$/, "").trim();
  const ut: { bit: Bit[]; farge: string; hull: boolean }[] = []; const r = /\s*<([a-zA-Z]+)((?:\s+[a-zA-Z][a-zA-Z0-9-]*\s*=\s*(?:"[^"<>&]*"|'[^'<>&]*'))*)\s*(?:\/>|><\/\1>)\s*/y;
  while (r.lastIndex < inni.length) {
    const fra = r.lastIndex, m = r.exec(inni);
    if (!m) return stopp(`noe annet enn enkle former i tegningen (ved tegn ${fra})`);
    const [, navn, rest] = m;
    if (!Object.hasOwn(LOV, navn)) stopp(`formen «${navn.slice(0, 20)}» er ikke tillatt`);
    const a: Record<string, string> = {};
    for (const [, k, v1, v2] of rest.matchAll(/([a-zA-Z][a-zA-Z0-9-]*)\s*=\s*(?:"([^"]*)"|'([^']*)')/g)) {
      if (![...LOV[navn], "hull", "transform", ...(navn === "line" ? [] : ["fill"])].includes(k)) stopp(`«${k.slice(0, 20)}» er ikke tillatt på ${navn}`);
      a[k] = v1 ?? v2 ?? "";
    }
    const t = (k: string, std?: number) => tall(a[k], k, std);
    let bit = navn === "circle" ? ellipse(t("cx"), t("cy"), t("r"), t("r")) : navn === "ellipse" ? ellipse(t("cx"), t("cy"), t("rx"), t("ry"))
      : navn === "rect" ? rekt(t("x", 0), t("y", 0), t("width"), t("height"), a.rx !== undefined ? t("rx") : t("ry", 0))
      : navn === "line" ? strek(t("x1"), t("y1"), t("x2"), t("y2"), t("stroke-width"))
      : navn === "path" ? lesSti(a.d ?? "") : mange(((v) => v.length % 2 ? stopp("points er skrevet feil") : Array.from({ length: v.length / 2 }, (_, i): Punkt => [v[2 * i], v[2 * i + 1]]))((a.points ?? "").trim().split(/[\s,]+/).map((x) => tall(x, "points"))));
    if (a.transform !== undefined) {
      const v = a.transform.trim().match(new RegExp(`^rotate\\(\\s*(${TALL})[\\s,]+(${TALL})[\\s,]+(${TALL})\\s*\\)$`));
      if (!v) return stopp("transform kan bare være rotate(vinkel x y)");
      bit = drei(bit, Number(v[1]) * Math.PI / 180, tall(v[2], "rotate"), tall(v[3], "rotate"));
    }
    if (a.hull !== undefined && !["ja", "nei"].includes(a.hull)) stopp("hull må være ja eller nei");
    ut.push({ bit, farge: farge(navn === "line" ? a.stroke : a.fill), hull: a.hull === "ja" });
    if (ut.length > MAKS_FORMER) stopp(`mer enn ${MAKS_FORMER} former`);
  }
  return ut.length ? ut : stopp("tegningen er tom");
}

/** Leser ett forslag fra Claude. Feilteksten er vår egen, og sier hva som må rettes. */
// deno-lint-ignore no-explicit-any
export function lesIkon(v: any): Lest {
  const start = performance.now(), tid = () => { if (performance.now() - start > MAKS_MS) stopp("tegningen er for innviklet"); };
  try {
    const navn = String(typeof v?.navn === "string" ? v.navn : "").replace(/[\p{C}<>&"\\«»]+/gu, " ").replace(/\s+/g, " ").trim().slice(0, 24).trim();
    if (!navn) stopp("navn mangler");
    if (typeof v?.svg !== "string") stopp("svg mangler");
    const bakgrunn = farge(typeof v.bakgrunn === "string" ? v.bakgrunn : undefined), f = former(v.svg);
    if (f.reduce((n, x) => n + x.bit.length, 0) > MAKS_LEDD) stopp("tegningen har for mange punkter");
    // Motivet flyttes og skaleres, så hele tegningen alltid ligger innenfor det telefonen viser.
    const pkt = f.flatMap((x) => ringer(x.bit).flat()), xs = pkt.map((p) => p[0]), ys = pkt.map((p) => p[1]);
    const mx = (Math.min(...xs) + Math.max(...xs)) / 2, my = (Math.min(...ys) + Math.max(...ys)) / 2, r = Math.max(...pkt.map((p) => Math.hypot(p[0] - mx, p[1] - my)));
    if (!(r > 1)) stopp("tegningen er for liten");
    const s = TRYGG / r, passet = f.map((x) => ({ ...x, bit: flytt(x.bit, ([a, b]) => [SENTER + (a - mx) * s, SENTER + (b - my) * s]) }));
    let mono: Flate = [];
    const flater: { fl: Flate; farge: string; hull: boolean }[] = [];
    for (const x of passet) {
      tid();
      const fl = flate(x.bit); if (!fl.length) continue;
      mono = x.hull ? (mono.length ? klipp.difference(mono as never, fl as never) as Flate : mono) : (mono.length ? klipp.union(mono as never, fl as never) as Flate : fl);
      flater.push({ fl, farge: x.farge, hull: x.hull });
    }
    // Kontrasten gjelder det som faktisk synes mest: hver farge måles uten det som ligger oppå den, og hullene regnes ikke som motiv.
    // To omtrent like store halvdeler, der bare den ene er tydelig, er greit (0,8).
    let over: Flate = []; const synes = new Map<string, number>();
    for (const x of flater.reverse()) {
      tid();
      if (!x.hull) synes.set(x.farge, (synes.get(x.farge) ?? 0) + flateAreal(over.length ? klipp.difference(x.fl as never, over as never) as Flate : x.fl));
      over = over.length ? klipp.union(over as never, x.fl as never) as Flate : x.fl;
    }
    const storst = Math.max(0, ...synes.values()), tydelig = Math.max(0, ...[...synes].filter(([f]) => kontrast(f, bakgrunn) >= 1.8).map(([, a]) => a));
    if (tydelig < 120 || tydelig < storst * 0.8) stopp("motivet skiller seg nesten ikke fra bakgrunnen: gjør den største formen klart mørkere eller lysere enn den");
    const sirkel = Math.PI * 33 * 33, andel = flateAreal(mono) / sirkel;
    if (andel < 0.1) stopp("silhuetten blir for tynn og liten når ikonet er ensfarget");
    if (andel > 0.88) stopp("silhuetten blir bare en hel skive når ikonet er ensfarget: ta bort bakgrunnsformen, eller merk detaljene med hull=\"ja\"");
    const d = mono.flatMap((p) => p.map((ring) => { const q = ring.slice(0, -1).map(([x, y]) => `${rund(x, 10)},${rund(y, 10)}`).filter((x, i, a) => x !== a[(i + a.length - 1) % a.length]); return q.length >= 3 ? `M${q.join("L")}Z` : ""; })).join("");
    if (!d || d.length > MAKS_MONO) stopp("tegningen har for mange detaljer");
    return { ikon: { navn, bakgrunn, lag: passet.map((x) => ({ d: stiAv(x.bit), farge: x.farge })), mono: d, tema: TEMAER.includes(v.tema) ? v.tema : null } };
  } catch (e) {
    return { feil: e instanceof Feil ? e.message : "formene lot seg ikke regne om" }; // aldri mer: tegningen kan ha navnet hennes i seg
  }
}

/** Hvor like silhuettene er: 1 = helt like, 0 = ingenting felles (målt i et rutenett). */
export function likhet(a: Ikon, b: Ikon): number {
  const nett = (d: string) => {
    const r = d.split("M").filter(Boolean).map((x) => x.replace("Z", "").split("L").map((p) => p.split(",").map(Number))), ut: boolean[] = [];
    for (let y = 21.7; y < 87; y += 1.5) for (let x = 21.7; x < 87; x += 1.5) {
      let inne = false;
      for (const q of r) for (let i = 0, j = q.length - 1; i < q.length; j = i++) if ((q[i][1] > y) !== (q[j][1] > y) && x < (q[j][0] - q[i][0]) * (y - q[i][1]) / (q[j][1] - q[i][1]) + q[i][0]) inne = !inne;
      ut.push(inne);
    }
    return ut;
  };
  const p = nett(a.mono), q = nett(b.mono); let begge = 0, en = 0;
  for (let i = 0; i < p.length; i++) { if (p[i] && q[i]) begge++; if (p[i] || q[i]) en++; }
  return en ? begge / en : 1;
}

export type Tegnet = { ikon: Ikon; svg: string; bakgrunn: string };
export const LIKT = 0.8;
/** Sorterer det Claude leverte: gyldige og ulike forslag beholdes, resten gir en forklaring Claude får rette etter. */
// deno-lint-ignore no-explicit-any
export function sorter(forslag: any, har: Tegnet[], justering: boolean): { ok: Tegnet[]; feil: string[] } {
  const ok = [...har], feil: string[] = [];
  for (const [i, f] of (Array.isArray(forslag) ? forslag : []).slice(0, 6).entries()) {
    if (ok.length === 3) break;
    const l = lesIkon(f);
    if ("feil" in l) { feil.push(`Forslag ${i + 1}: ${l.feil}.`); continue; }
    const likt = ok.some((o) => justering ? o.ikon.mono === l.ikon.mono && o.ikon.bakgrunn === l.ikon.bakgrunn && JSON.stringify(o.ikon.lag) === JSON.stringify(l.ikon.lag) : likhet(o.ikon, l.ikon) > LIKT);
    if (likt) { feil.push(`Forslag ${i + 1}: ${justering ? "er helt likt et av de andre" : "har nesten samme omriss som et av de andre"}.`); continue; }
    if (!justering && ok.length === 2 && ok.every((o) => o.ikon.bakgrunn === l.ikon.bakgrunn)) { feil.push(`Forslag ${i + 1}: alle tre har samme bakgrunnsfarge.`); continue; }
    ok.push({ ikon: l.ikon, svg: String(f.svg), bakgrunn: l.ikon.bakgrunn });
  }
  return { ok, feil };
}
