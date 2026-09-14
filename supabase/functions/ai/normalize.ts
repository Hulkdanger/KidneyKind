// Pure post-processing for whatever Gemini hands back. No network, no Deno APIs — so it is
// cheap to test (see normalize_test.ts) and it is the only place that decides what the app sees.
//
// Rule of thumb: coerce what is salvageable, drop what is not, and return null when the whole
// payload is unusable so index.ts can retry once and then answer 422.

export interface LogItem {
  name: string;
  quantity: string;
  fluid_ml: number;
  sodium_mg: number;
  potassium_mg: number;
  phosphorus_mg: number;
  caffeine_mg: number;
}

export interface ParseResult {
  items: LogItem[];
  fluid_ml: number;
  sodium_mg: number;
  potassium_mg: number;
  phosphorus_mg: number;
  caffeine_mg: number;
  note: string;
  confidence: "high" | "medium" | "low";
}

export interface RecipeNutrition {
  sodium_mg: number;
  potassium_mg: number;
  phosphorus_mg: number;
  calories: number;
  protein_g: number;
}

export interface Recipe {
  id: string;
  title: string;
  tagline: string;
  emoji: string;
  time_minutes: number;
  servings: number;
  difficulty: "easy" | "medium" | "hard";
  uses: string[];
  adds: string[];
  per_serving: RecipeNutrition;
  why_kidney_friendly: string;
  ingredients: { item: string; amount: string }[];
  steps: string[];
  swaps: string[];
}

const NUTRIENTS = [
  "fluid_ml",
  "sodium_mg",
  "potassium_mg",
  "phosphorus_mg",
  "caffeine_mg",
] as const;

const MAX_AMOUNT = 1_000_000; // a sane ceiling; nothing edible gets near it

function asObject(v: unknown): Record<string, unknown> | null {
  return typeof v === "object" && v !== null && !Array.isArray(v)
    ? v as Record<string, unknown>
    : null;
}

/** Whole number >= 0. Accepts floats, numeric strings ("473 ml", "1,100"), rejects the rest. */
export function toInt(v: unknown): number {
  const n = typeof v === "number"
    ? v
    : typeof v === "string"
    ? Number(v.replace(/[^0-9.-]/g, ""))
    : NaN;
  if (!Number.isFinite(n) || n <= 0) return 0;
  return Math.min(Math.round(n), MAX_AMOUNT);
}

/** Like toInt but keeps one decimal (protein_g is the only non-integer in the contract). */
export function toNum(v: unknown): number {
  const n = typeof v === "number"
    ? v
    : typeof v === "string"
    ? Number(v.replace(/[^0-9.-]/g, ""))
    : NaN;
  if (!Number.isFinite(n) || n <= 0) return 0;
  return Math.round(Math.min(n, MAX_AMOUNT) * 10) / 10;
}

function clip(s: string, max: number): string {
  return s.length <= max ? s : s.slice(0, max - 1).trimEnd() + "…";
}

function str(v: unknown, max: number): string {
  return typeof v === "string" ? clip(v.trim(), max) : "";
}

function strArray(v: unknown, maxItems: number, maxLen: number): string[] {
  if (!Array.isArray(v)) return [];
  const out: string[] = [];
  for (const raw of v) {
    const s = str(raw, maxLen);
    if (s) out.push(s);
    if (out.length === maxItems) break;
  }
  return out;
}

function clampInt(
  v: unknown,
  min: number,
  max: number,
  fallback: number,
): number {
  const n = toInt(v);
  return n < min || n > max ? fallback : n;
}

function oneOf<T extends string>(
  v: unknown,
  allowed: readonly T[],
  fallback: T,
): T {
  const s = typeof v === "string" ? v.trim().toLowerCase() : "";
  return (allowed as readonly string[]).includes(s) ? s as T : fallback;
}

/** First grapheme, as long as it is not plain ASCII. Keeps flags and ZWJ sequences intact. */
function firstEmoji(v: unknown): string {
  const s = typeof v === "string" ? v.trim() : "";
  if (!s) return "\u{1F37D}\uFE0F";
  const g = [...new Intl.Segmenter().segment(s)][0]?.segment ?? "";
  // deno-lint-ignore no-control-regex
  return g && !/^[\x00-\x7F]+$/.test(g) ? g : "\u{1F37D}\uFE0F";
}

// MARK: parse-log

export function normalizeParse(raw: unknown): ParseResult | null {
  const o = asObject(raw);
  if (!o || !Array.isArray(o.items)) return null;

  const items: LogItem[] = [];
  for (const entry of o.items) {
    const i = asObject(entry);
    if (!i) continue;
    const name = str(i.name, 60);
    if (!name) continue; // an item with no name is noise
    items.push({
      name,
      quantity: str(i.quantity, 40) || "1",
      fluid_ml: toInt(i.fluid_ml),
      sodium_mg: toInt(i.sodium_mg),
      potassium_mg: toInt(i.potassium_mg),
      phosphorus_mg: toInt(i.phosphorus_mg),
      caffeine_mg: toInt(i.caffeine_mg),
    });
    if (items.length === 40) break;
  }

  // Totals are always ours, never the model's — the dashboard has to add up.
  const totals = {} as Record<typeof NUTRIENTS[number], number>;
  for (const k of NUTRIENTS) {
    totals[k] = items.reduce((sum, i) => sum + i[k], 0);
  }

  const note = str(o.note, 200) ||
    (items.length ? "" : "Nothing in that note counted as food or drink.");

  return {
    items,
    ...totals,
    note,
    confidence: oneOf(
      o.confidence,
      ["high", "medium", "low"] as const,
      items.length ? "medium" : "high",
    ),
  };
}

// MARK: generate-recipes

const canon = (s: string) =>
  s.toLowerCase().replace(/[^a-z0-9 ]+/g, " ").replace(/\s+/g, " ").trim();

/** Echo back the user's own spelling for anything the model claims to use. */
function matchUses(v: unknown, ingredients: string[]): string[] {
  const claimed = strArray(v, 30, 40);
  const out: string[] = [];
  for (const c of claimed) {
    const key = canon(c);
    if (!key) continue;
    const hit = ingredients.find((i) => canon(i) === key) ??
      ingredients.find((i) => canon(i).includes(key) || key.includes(canon(i)));
    if (hit && !out.includes(hit)) out.push(hit);
  }
  return out;
}

function ingredientList(v: unknown): { item: string; amount: string }[] {
  if (!Array.isArray(v)) return [];
  const out: { item: string; amount: string }[] = [];
  for (const raw of v) {
    if (typeof raw === "string") {
      const item = str(raw, 80);
      if (item) out.push({ item, amount: "" });
    } else {
      const o = asObject(raw);
      const item = str(o?.item, 80);
      if (item) out.push({ item, amount: str(o?.amount, 40) });
    }
    if (out.length === 30) break;
  }
  return out;
}

function oneRecipe(raw: unknown, ingredients: string[]): Recipe | null {
  const o = asObject(raw);
  if (!o) return null;

  // Required: without these the card has nothing to show.
  const title = str(o.title, 80);
  const steps = strArray(o.steps, 10, 400);
  const ingredientsList = ingredientList(o.ingredients);
  const ps = asObject(o.per_serving);
  if (!title || steps.length < 2 || !ingredientsList.length || !ps) return null;

  return {
    id: "r1", // reassigned by the caller
    title,
    tagline: str(o.tagline, 80),
    emoji: firstEmoji(o.emoji),
    time_minutes: clampInt(o.time_minutes, 1, 600, 30),
    servings: clampInt(o.servings, 1, 12, 2),
    difficulty: oneOf(
      o.difficulty,
      ["easy", "medium", "hard"] as const,
      "easy",
    ),
    uses: matchUses(o.uses, ingredients),
    adds: strArray(o.adds, 8, 40),
    per_serving: {
      sodium_mg: toInt(ps.sodium_mg),
      potassium_mg: toInt(ps.potassium_mg),
      phosphorus_mg: toInt(ps.phosphorus_mg),
      calories: toInt(ps.calories),
      protein_g: toNum(ps.protein_g),
    },
    why_kidney_friendly: str(o.why_kidney_friendly, 240),
    ingredients: ingredientsList,
    steps,
    swaps: strArray(o.swaps, 4, 160),
  };
}

/** Exactly three or nothing: extras are dropped, ids are ours. */
export function normalizeRecipes(
  raw: unknown,
  ingredients: string[] = [],
): Recipe[] | null {
  const o = asObject(raw);
  const list = Array.isArray(raw)
    ? raw
    : Array.isArray(o?.recipes)
    ? o.recipes
    : null;
  if (!list) return null;

  const out: Recipe[] = [];
  for (const entry of list) {
    const recipe = oneRecipe(entry, ingredients);
    if (recipe) out.push({ ...recipe, id: `r${out.length + 1}` });
    if (out.length === 3) break;
  }
  return out.length === 3 ? out : null;
}
