// Minimal Gemini REST client: one JSON-mode call, one 45 s deadline, no SDK.

const ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/models";
const TIMEOUT_MS = 45_000;

export const MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-3.8-flash";

/** Transport, HTTP, or empty-candidate failures. index.ts turns these into 502. */
export class UpstreamError extends Error {}

export interface GenerateRequest {
  system: string;
  user: string;
  schema: unknown;
  temperature: number;
}

// Structured output moved from responseMimeType/responseSchema to responseFormat. We try the
// current shape, fall back once on a 400, then remember which one this deployment speaks.
type JsonMode = "response_format" | "legacy";
let knownMode: JsonMode | null = null;

function payload(req: GenerateRequest, mode: JsonMode): unknown {
  const generationConfig: Record<string, unknown> = {
    temperature: req.temperature,
    thinkingConfig: MODEL.startsWith("gemini-3")
      ? { thinkingLevel: "low" }
      : { thinkingBudget: 0 },
  };
  if (mode === "response_format") {
    generationConfig.responseFormat = {
      text: { mimeType: "application/json", schema: req.schema },
    };
  } else {
    generationConfig.responseMimeType = "application/json";
    generationConfig.responseSchema = req.schema;
  }

  const body: Record<string, unknown> = {
    system_instruction: { parts: [{ text: req.system }] },
    contents: [{ role: "user", parts: [{ text: req.user }] }],
    generationConfig,
  };
  if (Deno.env.get("GEMINI_SEARCH") === "1") {
    body.tools = [{ google_search: {} }];
  }
  return body;
}

async function post(
  apiKey: string,
  req: GenerateRequest,
  mode: JsonMode,
): Promise<Response> {
  const abort = new AbortController();
  const timer = setTimeout(() => abort.abort(), TIMEOUT_MS);
  try {
    return await fetch(`${ENDPOINT}/${MODEL}:generateContent`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-goog-api-key": apiKey },
      body: JSON.stringify(payload(req, mode)),
      signal: abort.signal,
    });
  } catch (e) {
    const reason = e instanceof DOMException && e.name === "AbortError"
      ? "the model took too long to answer"
      : "could not reach the model";
    throw new UpstreamError(reason);
  } finally {
    clearTimeout(timer);
  }
}

/** Short, safe reason for the app. Never echoes the key or the whole upstream body. */
async function reason(res: Response): Promise<string> {
  const text = await res.text().catch(() => "");
  let message = "";
  try {
    message = String(JSON.parse(text)?.error?.message ?? "");
  } catch { /* not JSON */ }
  const clean = message.replace(/AIza[\w-]+/g, "…").trim();
  return clean ? `${res.status}: ${clean.slice(0, 160)}` : `HTTP ${res.status}`;
}

/**
 * One JSON-mode generation. Returns the parsed object, or null when the model replied with
 * something that is not JSON (the caller retries once, then answers 422).
 */
export async function generateJSON(
  apiKey: string,
  req: GenerateRequest,
): Promise<unknown> {
  const modes: JsonMode[] = knownMode
    ? [knownMode]
    : ["response_format", "legacy"];

  let res = await post(apiKey, req, modes[0]);
  if (res.status === 400 && modes.length > 1) {
    await res.body?.cancel();
    res = await post(apiKey, req, modes[1]);
    if (res.ok) knownMode = modes[1];
  } else if (res.ok) {
    knownMode = modes[0];
  }
  if (!res.ok) throw new UpstreamError(await reason(res));

  const body = await res.json().catch(() => null);
  const parts = body?.candidates?.[0]?.content?.parts;
  const text = Array.isArray(parts)
    ? parts.filter((p: { text?: unknown; thought?: boolean }) =>
      typeof p.text === "string" && !p.thought
    ).map((p: { text: string }) => p.text).join("")
    : "";
  if (!text.trim()) {
    const why = body?.candidates?.[0]?.finishReason ??
      body?.promptFeedback?.blockReason ??
      "empty response";
    throw new UpstreamError(`the model returned nothing (${why})`);
  }

  try {
    return JSON.parse(text);
  } catch {
    return null; // model ignored JSON mode; caller retries once
  }
}
