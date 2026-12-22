// Prøver regnereglene i Edge-funksjonen «mat» (oppdiktede varer, ingen nett). 22.12.2026.
import { fraKassalapp, fraOpenFoodFacts, gyldigEan, kalorierStemmer, rensGram, rensPer100 } from "../../supabase/functions/mat/regler.ts";
const lik = (a: unknown, b: unknown, m = "") => { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${m} fikk ${JSON.stringify(a)}, ventet ${JSON.stringify(b)}`); };

Deno.test("mat: kontrollsifferet i strekkoden", () => {
  lik(gyldigEan("7038010000004"), false); lik(gyldigEan("4006381333931"), true); lik(gyldigEan("96385074"), true);
  lik(gyldigEan("4006381333932"), false); lik(gyldigEan("abc"), false); lik(gyldigEan("123"), false);
});
Deno.test("mat: næring renses, og umulige tall slippes ikke gjennom", () => {
  lik(rensPer100({ kcal: "239", protein: "9,3", karbo: 40.6, fett: 3.1, sukker: 2.3 }), { kcal: 239, protein: 9.3, karbo: 40.6, fett: 3.1, sukker: 2.3 });
  lik(rensPer100({ protein: 3 }), null, "uten kalorier"); lik(rensPer100({ kcal: 500, protein: 60, karbo: 60, fett: 10 }), null, "over 100 g");
  lik(rensPer100({ kcal: 100, karbo: 5, sukker: 12 }), { kcal: 100, karbo: 5 }, "mer sukker enn karbo");
});
Deno.test("mat: kJ lest som kcal, og tall per porsjon, stoppes", () => {
  lik(kalorierStemmer({ kcal: 90, protein: 4, karbo: 11, fett: 3 }), true);
  lik(kalorierStemmer({ kcal: 377, protein: 4, karbo: 11, fett: 3 }), false);
  lik(kalorierStemmer({ kcal: 90 }), false);
});
Deno.test("mat: Open Food Facts, også bare kJ og norsk navn", () => {
  const p = fraOpenFoodFacts({ status: 1, product: { product_name: "Yogurt", product_name_nb: "Yoghurt test", brands: "Meieriet, X", serving_quantity: "150", product_quantity: 600, nutriments: { "energy-kj_100g": 377, proteins_100g: 4, carbohydrates_100g: 11, fat_100g: 3, sugars_100g: 10 } } })!;
  lik([p.navn, p.merke, p.per100?.kcal, p.porsjon_g, p.pakning_g], ["Yoghurt test", "Meieriet", 90.11, 150, 600]);
  lik(fraOpenFoodFacts({ status: 0 }), null);
});
Deno.test("mat: Kassalapp, umettet fett er ikke mettet eller fett", () => {
  const p = fraKassalapp({ data: { products: [{ name: "Tom" }, { name: "Brød test", brand: "Bakeriet", weight: 0.75, weight_unit: "kg", nutrition: [
    { display_name: "Energi", amount: 1000, unit: "kJ" }, { display_name: "Kalorier", amount: 239, unit: "kcal" }, { display_name: "Enumettet fett", amount: 1, unit: "g" },
    { display_name: "Fett", amount: 3, unit: "g" }, { display_name: "Mettet fett", amount: 0.4, unit: "g" }, { display_name: "Karbohydrater", amount: 40, unit: "g" },
    { display_name: "Sukkerarter", amount: 2, unit: "g" }, { display_name: "Kostfiber", amount: 6, unit: "g" }, { display_name: "Protein", amount: 9, unit: "g" }] }] } })!;
  lik(p.navn, "Brød test"); lik(p.per100, { kcal: 239, protein: 9, karbo: 40, fett: 3, mettet: 0.4, fiber: 6, sukker: 2 }); lik(p.pakning_g, 750);
});
Deno.test("mat: gram holdes innenfor 1–5000", () => { lik([rensGram(0), rensGram("150 g"), rensGram(99999), rensGram(null)], [1, 150, 5000, 100]); });
