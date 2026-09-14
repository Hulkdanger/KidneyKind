// deno test supabase/functions/ai/    — no network, no env, no Gemini.
import { assertEquals } from "jsr:@std/assert@1";
import { normalizeParse, normalizeRecipes, toInt } from "./normalize.ts";

// MARK: integer coercion

Deno.test("toInt coerces floats, strings and junk", () => {
  assertEquals(toInt(473.6), 474);
  assertEquals(toInt("1,100"), 1100);
  assertEquals(toInt("473 ml"), 473);
  assertEquals(toInt("25 minutes"), 25); // letters stripped, including e/E
  assertEquals(toInt(-5), 0);
  assertEquals(toInt("-12 mg"), 0);
  assertEquals(toInt(null), 0);
  assertEquals(toInt(undefined), 0);
  assertEquals(toInt("about a cup"), 0);
  assertEquals(toInt(NaN), 0);
});

// MARK: parse-log

const coffeeAndSandwich = {
  items: [
    {
      name: "Coffee",
      quantity: "16 oz",
      fluid_ml: "473.4",
      sodium_mg: 7,
      potassium_mg: 230.6,
      phosphorus_mg: 14,
      caffeine_mg: 190,
    },
    {
      name: "Turkey sandwich",
      quantity: "1",
      fluid_ml: 0,
      sodium_mg: 1100,
      potassium_mg: 400,
      phosphorus_mg: 250,
      caffeine_mg: -3,
    },
  ],
  // Deliberately wrong: the model's totals are never trusted.
  fluid_ml: 9999,
  sodium_mg: 1,
  potassium_mg: 1,
  phosphorus_mg: 1,
  caffeine_mg: 1,
  note: "Deli turkey is very high in sodium.",
  confidence: "medium",
};

Deno.test("parse: totals are recomputed from the items", () => {
  const r = normalizeParse(coffeeAndSandwich)!;
  assertEquals(r.fluid_ml, 473);
  assertEquals(r.sodium_mg, 1107);
  assertEquals(r.potassium_mg, 631);
  assertEquals(r.phosphorus_mg, 264);
  assertEquals(r.caffeine_mg, 190); // negative item clamped to 0
  assertEquals(r.confidence, "medium");
});

Deno.test("parse: unnamed items dropped, quantity defaulted", () => {
  const r = normalizeParse({
    items: [{ sodium_mg: 500 }, { name: "Apple", potassium_mg: 195 }],
    note: 42,
  })!;
  assertEquals(r.items.length, 1);
  assertEquals(r.items[0], {
    name: "Apple",
    quantity: "1",
    fluid_ml: 0,
    sodium_mg: 0,
    potassium_mg: 195,
    phosphorus_mg: 0,
    caffeine_mg: 0,
  });
  assertEquals(r.sodium_mg, 0); // the unnamed 500 mg never counts
  assertEquals(r.note, ""); // non-string note dropped
});

Deno.test("parse: non-food gives zeros, a note and high confidence", () => {
  const r = normalizeParse({ items: [] })!;
  assertEquals(r.items, []);
  assertEquals(
    r.fluid_ml + r.sodium_mg + r.potassium_mg + r.phosphorus_mg + r.caffeine_mg,
    0,
  );
  assertEquals(r.confidence, "high");
  assertEquals(r.note.length > 0, true);
});

Deno.test("parse: note clipped to 200 characters", () => {
  const r = normalizeParse({ items: [], note: "x".repeat(400) })!;
  assertEquals(r.note.length, 200);
});

Deno.test("parse: unusable payloads rejected", () => {
  assertEquals(normalizeParse(null), null);
  assertEquals(normalizeParse("nope"), null);
  assertEquals(normalizeParse({}), null); // no items array
  assertEquals(normalizeParse({ items: "coffee" }), null);
});

// MARK: generate-recipes

function recipe(overrides: Record<string, unknown> = {}) {
  return {
    id: "whatever",
    title: "Lemon Herb Chicken Rice",
    tagline: "Bright, no-salt weeknight bowl",
    emoji: "🍋 and more text",
    time_minutes: "25 minutes",
    servings: 2,
    difficulty: "EASY",
    uses: ["Chicken", "rice"],
    adds: ["olive oil", "lemon", ""],
    per_serving: {
      sodium_mg: 210.4,
      potassium_mg: 350,
      phosphorus_mg: 180,
      calories: 420,
      protein_g: "28.5",
    },
    why_kidney_friendly: "About 210 mg sodium per serving.",
    ingredients: [{ item: "chicken breast", amount: "200 g" }],
    steps: [
      "Heat the pan.",
      "Sear the chicken.",
      "Add rice.",
      "Rest and serve.",
    ],
    swaps: ["Use lime instead of lemon."],
    ...overrides,
  };
}

Deno.test("recipes: exactly 3, extras truncated, ids reassigned", () => {
  const out = normalizeRecipes(
    { recipes: [recipe(), recipe(), recipe(), recipe()] },
    ["chicken", "rice", "bell pepper"],
  )!;
  assertEquals(out.length, 3);
  assertEquals(out.map((r) => r.id), ["r1", "r2", "r3"]);
});

Deno.test("recipes: fields coerced and clamped", () => {
  const [r] = normalizeRecipes({ recipes: [recipe(), recipe(), recipe()] }, [
    "chicken",
    "rice",
  ])!;
  assertEquals(r.time_minutes, 25);
  assertEquals(r.difficulty, "easy");
  assertEquals(r.emoji, "🍋");
  assertEquals(r.per_serving.sodium_mg, 210);
  assertEquals(r.per_serving.protein_g, 28.5); // the only non-integer in the contract
  assertEquals(r.adds, ["olive oil", "lemon"]); // empty string dropped
});

Deno.test("recipes: uses echoes the user's own spelling", () => {
  const [r] = normalizeRecipes(
    {
      recipes: [
        recipe({ uses: ["chicken breast", "Rice", "saffron"] }),
        recipe(),
        recipe(),
      ],
    },
    ["Chicken Breast", "rice", "bell pepper"],
  )!;
  assertEquals(r.uses, ["Chicken Breast", "rice"]); // "saffron" was never on the list
});

Deno.test("recipes: missing required fields reject the recipe", () => {
  const bad = [
    recipe({ title: "" }),
    recipe({ steps: ["Only one step."] }),
    recipe({ per_serving: undefined }),
    recipe({ ingredients: [] }),
  ];
  for (const b of bad) {
    assertEquals(normalizeRecipes({ recipes: [b, recipe(), recipe()] }), null);
  }
  // ...but a valid fourth fills the gap.
  assertEquals(
    normalizeRecipes({ recipes: [bad[0], recipe(), recipe(), recipe()] })!
      .length,
    3,
  );
});

Deno.test("recipes: fewer than 3 valid is unusable", () => {
  assertEquals(normalizeRecipes({ recipes: [recipe(), recipe()] }), null);
  assertEquals(normalizeRecipes({ recipes: [] }), null);
  assertEquals(normalizeRecipes({}), null);
  assertEquals(normalizeRecipes("nope"), null);
});

Deno.test("recipes: a bare array is accepted too", () => {
  assertEquals(normalizeRecipes([recipe(), recipe(), recipe()])!.length, 3);
});
