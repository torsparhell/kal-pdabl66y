// Regnereglene i «mat» uten nett og nøkler, så de kan prøves (tester/edge/mat_test.ts). 22.12.2026.

export type Per100 = Partial<Record<"kcal" | "protein" | "karbo" | "fett" | "mettet" | "fiber" | "sukker" | "tilsatt" | "salt" | "jern", number>>;
export type Vare = {
  navn: string; gram: number; mengde: string; per100: Per100;
  kilde: "matvaretabellen" | "kassalapp" | "openfoodfacts" | "pakke" | "anslag";
  kilde_id: string | null; kilde_navn: string | null; porsjoner: { navn: string; gram: number }[];
};
export const NAERING = ["kcal", "protein", "karbo", "fett", "mettet", "fiber", "sukker", "tilsatt", "salt", "jern"] as const;

const tall = (x: unknown): number | undefined => {
  if (x === null || x === undefined || x === "") return undefined;
  const n = typeof x === "number" ? x : Number(String(x).replace(",", ".").replace(/[^0-9.\-]/g, ""));
  return Number.isFinite(n) && n >= 0 ? Math.round(n * 100) / 100 : undefined;
};

/** Siste siffer i en strekkode (EAN-8/12/13/14) er et kontrollsiffer. */
export function gyldigEan(ean: string): boolean {
  if (!/^(\d{8}|\d{12,14})$/.test(ean)) return false;
  const s = [...ean].map(Number), k = s.pop()!;
  const sum = s.reverse().reduce((a, d, i) => a + d * (i % 2 === 0 ? 3 : 1), 0);
  return (10 - (sum % 10)) % 10 === k;
}

/** Bare kjente felt med lovlige tall. null når kalorier mangler eller tallene ikke kan stemme. */
export function rensPer100(inn: Record<string, unknown> | null | undefined): Per100 | null {
  const ut: Per100 = {};
  for (const k of NAERING) {
    const n = tall(inn?.[k]);
    if (n !== undefined && n <= (k === "kcal" ? 905 : k === "jern" ? 1000 : 100.5)) ut[k] = n;
  }
  if (ut.kcal === undefined) return null;
  if ((ut.protein ?? 0) + (ut.karbo ?? 0) + (ut.fett ?? 0) > 103) return null;
  // Sukkerarter er en del av karbohydratene, mettet fett en del av fettet.
  if (ut.sukker !== undefined && ut.karbo !== undefined && ut.sukker > ut.karbo + 0.5) delete ut.sukker;
  if (ut.mettet !== undefined && ut.fett !== undefined && ut.mettet > ut.fett + 0.5) delete ut.mettet;
  return ut;
}

/** Stemmer kaloriene med protein, karbo, fett og fiber? Fanger tall per porsjon som er lest som per 100 g, og kJ lest som kcal. */
export function kalorierStemmer(p: Per100): boolean {
  if (p.protein === undefined || p.karbo === undefined || p.fett === undefined || p.kcal === undefined) return false;
  const regnet = 4 * p.protein + 4 * p.karbo + 9 * p.fett + 2 * (p.fiber ?? 0);
  return Math.abs(regnet - p.kcal) <= Math.max(25, 0.25 * p.kcal);
}

export type Produkt = { navn: string; merke: string | null; per100: Per100 | null; porsjon_g: number | null; pakning_g: number | null };

/** Svaret fra Open Food Facts (api/v2/product). */
// deno-lint-ignore no-explicit-any
export function fraOpenFoodFacts(j: any): Produkt | null {
  const p = j?.product;
  if (!p || j.status === 0) return null;
  const n = p.nutriments ?? {};
  const kj = tall(n["energy-kj_100g"] ?? n["energy_100g"]);
  const navn = String(p.product_name_nb || p.product_name_no || p.product_name || "").trim();
  if (!navn) return null;
  return {
    navn: navn.slice(0, 200), merke: String(p.brands ?? "").split(",")[0].trim() || null,
    per100: rensPer100({
      kcal: n["energy-kcal_100g"] ?? (kj !== undefined ? kj / 4.184 : undefined), protein: n["proteins_100g"], karbo: n["carbohydrates_100g"], fett: n["fat_100g"],
      mettet: n["saturated-fat_100g"], fiber: n["fiber_100g"], sukker: n["sugars_100g"], salt: n["salt_100g"],
    }),
    porsjon_g: tall(p.serving_quantity) || null, pakning_g: tall(p.product_quantity) || null,
  };
}

/** Svaret fra Kassalapp (api/v1/products/ean). Næringen kommer som en liste med navn, mengde og enhet. */
// deno-lint-ignore no-explicit-any
export function fraKassalapp(j: any): Produkt | null {
  const d = j?.data;
  // deno-lint-ignore no-explicit-any
  const alle: any[] = Array.isArray(d) ? d : Array.isArray(d?.products) ? d.products : d ? [d] : [];
  // deno-lint-ignore no-explicit-any
  const naering = (p: any): any[] => (Array.isArray(p?.nutrition) && p.nutrition.length ? p.nutrition : d?.nutrition) ?? [];
  const p = alle.find((x) => naering(x).length) ?? alle[0];
  const navn = String(p?.name ?? "").trim();
  if (!navn) return null;
  const f: Record<string, unknown> = {};
  let kj: number | undefined;
  for (const n of naering(p)) {
    const t = `${n.code ?? ""} ${n.display_name ?? ""}`.toLowerCase(), e = String(n.unit ?? "").toLowerCase(), v = n.amount;
    if (/energi|kalori/.test(t)) { if (e.includes("kcal") || /kcal|kalori/.test(t)) f.kcal ??= v; else kj ??= tall(v); }
    else if (/mettet/.test(t) && !/umettet/.test(t)) f.mettet ??= v;
    else if (/umettet/.test(t)) continue;
    else if (/fett/.test(t)) f.fett ??= v;
    else if (/sukker/.test(t)) f.sukker ??= v;
    else if (/karbo/.test(t)) f.karbo ??= v;
    else if (/fiber/.test(t)) f.fiber ??= v;
    else if (/protein/.test(t)) f.protein ??= v;
    else if (/salt/.test(t)) f.salt ??= v;
  }
  if (f.kcal === undefined && kj !== undefined) f.kcal = kj / 4.184;
  const vekt = tall(p.weight), enhet = String(p.weight_unit ?? "").toLowerCase();
  const pakning = vekt ? vekt * (/^(kg|l)$/.test(enhet) ? 1000 : /^dl$/.test(enhet) ? 100 : /^(cl)$/.test(enhet) ? 10 : 1) : null;
  return { navn: navn.slice(0, 200), merke: String(p.brand ?? p.vendor ?? "").trim() || null, per100: rensPer100(f), porsjon_g: null, pakning_g: /^(g|kg|ml|cl|dl|l)$/.test(enhet) ? pakning : null };
}

export const rensGram = (g: unknown): number => Math.min(5000, Math.max(1, Math.round(tall(g) ?? 100)));
