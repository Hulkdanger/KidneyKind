import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { generateJSON, MODEL, UpstreamError } from "./gemini.ts";
import {
  PARSE_SCHEMA,
  PARSE_SYSTEM,
  RECIPES_SCHEMA,
  RECIPES_SYSTEM,
  recipesUser,
  RETRY_NUDGE,
} from "./prompts.ts";
import { normalizeParse, normalizeRecipes } from "./normalize.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "content-type": "application/json" },
  });

const badRequest = (message: string) =>
  json(400, { error: "bad_request", message });

const MEAL_TYPES = ["breakfast", "lunch", "dinner", "snack"];

// MARK: Gemini key — env var first, then Vault via the service-role-only read_secret RPC.

let cachedKey: string | null = null;

async function geminiKey(): Promise<string | null> {
  if (cachedKey) return cachedKey;

  const fromEnv = Deno.env.get("GEMINI_API_KEY")?.trim();
  if (fromEnv) return (cachedKey = fromEnv);

  if (!SUPABASE_URL || !SERVICE_KEY) return null;
  try {
    const { data, error } = await createClient(SUPABASE_URL, SERVICE_KEY)
      .rpc("read_secret", { secret_name: "GEMINI_API_KEY" });
    if (error) {
      console.error(`read_secret failed: ${error.message}`);
      return null;
    }
    const secret = typeof data === "string" ? data.trim() : "";
    return secret ? (cachedKey = secret) : null;
  } catch (e) {
    console.error(
      `read_secret threw: ${e instanceof Error ? e.message : "unknown"}`,
    );
    return null;
  }
}

// MARK: One generation with a single retry on unusable output.

async function generate<T>(
  apiKey: string,
  req: { system: string; user: string; schema: unknown; temperature: number },
  normalize: (raw: unknown) => T | null,
): Promise<T | null> {
  const first = await generateJSON(apiKey, req);
  const usable = first === null ? null : normalize(first);
  if (usable) return usable;

  const second = await generateJSON(apiKey, {
    ...req,
    user: req.user + RETRY_NUDGE,
  });
  return second === null ? null : normalize(second);
}

// MARK: Handler

interface Ctx {
  action: string;
  uid: string;
}

async function handle(req: Request, ctx: Ctx): Promise<Response> {
  if (req.method !== "POST") return badRequest("use POST");

  const authorization = req.headers.get("Authorization");
  if (!authorization) return json(401, { error: "unauthorized" });

  const supabase = createClient(SUPABASE_URL, ANON_KEY, {
    global: { headers: { Authorization: authorization } },
  });
  const { data: { user }, error: authError } = await supabase.auth.getUser();
  if (authError || !user) return json(401, { error: "unauthorized" });
  ctx.uid = user.id;

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return badRequest("body must be JSON");
  }
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return badRequest("body must be a JSON object");
  }
  const input = body as Record<string, unknown>;
  const action = typeof input.action === "string" ? input.action : "";
  ctx.action = action || "unknown";

  if (action === "parse-log") {
    const text = typeof input.text === "string" ? input.text.trim() : "";
    if (!text) return badRequest("text is required");
    if (text.length > 2000) {
      return badRequest("text must be 2000 characters or fewer");
    }

    const apiKey = await geminiKey();
    if (!apiKey) return json(503, { error: "ai_not_configured" });

    const result = await generate(
      apiKey,
      {
        system: PARSE_SYSTEM,
        user: text,
        schema: PARSE_SCHEMA,
        temperature: 0.2,
      },
      normalizeParse,
    );
    return result ? json(200, result) : json(422, { error: "unparseable" });
  }

  if (action === "generate-recipes") {
    if (!Array.isArray(input.ingredients)) {
      return badRequest("ingredients must be an array");
    }
    const ingredients = input.ingredients
      .map((i) => (typeof i === "string" ? i.trim() : ""))
      .filter(Boolean);
    if (!ingredients.length) {
      return badRequest("at least one ingredient is required");
    }
    if (ingredients.length > 30) return badRequest("30 ingredients at most");
    if (ingredients.some((i) => i.length > 40)) {
      return badRequest("each ingredient must be 40 characters or fewer");
    }

    const mealType = input.meal_type;
    if (mealType !== undefined && mealType !== null) {
      if (typeof mealType !== "string" || !MEAL_TYPES.includes(mealType)) {
        return badRequest(`meal_type must be one of ${MEAL_TYPES.join(", ")}`);
      }
    }

    const apiKey = await geminiKey();
    if (!apiKey) return json(503, { error: "ai_not_configured" });

    const recipes = await generate(
      apiKey,
      {
        system: RECIPES_SYSTEM,
        user: recipesUser(ingredients, mealType as string | undefined),
        schema: RECIPES_SCHEMA,
        temperature: 0.8,
      },
      (raw) => normalizeRecipes(raw, ingredients),
    );
    return recipes
      ? json(200, { recipes })
      : json(422, { error: "unparseable" });
  }

  return badRequest(`unknown action ${JSON.stringify(action).slice(0, 40)}`);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });

  const started = Date.now();
  const ctx: Ctx = { action: "unknown", uid: "-" };
  let response: Response;
  try {
    response = await handle(req, ctx);
  } catch (e) {
    if (e instanceof UpstreamError) {
      response = json(502, { error: "upstream", message: e.message });
    } else {
      console.error(e instanceof Error ? `${e.name}: ${e.message}` : String(e));
      response = json(502, { error: "upstream", message: "internal error" });
    }
  }
  // No request text here on purpose — diary entries are private.
  console.log(
    `ai action=${ctx.action} user=${ctx.uid} model=${MODEL} ms=${
      Date.now() - started
    } status=${response.status}`,
  );
  return response;
});
