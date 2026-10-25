# KidneyKind

A native SwiftUI iPhone app for people living with chronic kidney disease. You type what you ate
into a notepad — "16 oz coffee and a turkey sandwich" — and a Supabase Edge Function asks Gemini
for the fluid, sodium, potassium, phosphorus and caffeine in it. The dashboard shows today against
your targets and the last seven days at a glance. The Recipes tab turns whatever is in your kitchen
into three kidney-friendly dishes.

> KidneyKind is not medical advice. Follow the targets your care team gave you.

## How it fits together

```
SwiftUI app (iOS 17+)          Supabase
┌────────────────────┐         ┌──────────────────────────────────────┐
│ Today · Log        │ ──────► │ Postgres: profiles, log_entries,     │
│ Recipes · Profile  │  JWT    │ saved_recipes — all behind RLS       │
│                    │         │                                      │
│ AppState ─ Services│ ──────► │ Edge Function `ai` ──► Gemini REST    │
└────────────────────┘         └──────────────────────────────────────┘
```

Every screen reads from a single `@Observable AppState`; only `Services` talks to Supabase.
Writing an entry inserts a `pending` row, the edge function fills in the numbers, the row flips to
`done` (or `failed`, which the Log screen lets you retry).

```
KidneyKind/
  Core/        Models, AppState, Services, Config      ← the contract everything builds against
  Design/      Theme tokens and shared components
  Features/    Dashboard · Log · Recipes · Auth · Profile
supabase/
  migrations/  schema, RLS policies, delete_account, read_secret
  functions/ai/ index.ts · gemini.ts · prompts.ts · normalize.ts (+ tests)
  seed/        seed.sql — a week of demo entries for the test account
```

## Run the app

Requirements: Xcode 26 (iOS 17 deployment target), [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`). The Xcode project is generated, not checked in.

```bash
xcodegen generate
open KidneyKind.xcodeproj      # then run on any iOS 17+ simulator
```

Command line build:

```bash
xcodebuild build -project KidneyKind.xcodeproj -scheme KidneyKind -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/main -clonedSourcePackagesDirPath .spm \
  -skipMacroValidation -skipPackageSignatureValidation
```

On a plugged-in, unlocked iPhone: `./run.sh` (generates the project, signs with team `65347K55DT` —
override with `KK_TEAM=…` — installs, launches and streams the console; Ctrl-C stops the app).

The first build fetches supabase-swift and takes a few minutes; later builds are quick.
Simulator builds are ad-hoc signed ("Sign to Run Locally", set in `project.yml`). Do not pass
`CODE_SIGNING_ALLOWED=NO`: an unsigned app cannot use the simulator Keychain, so the Supabase
session silently fails to persist and every request runs as `anon` (empty screens, no error).
`KidneyKind/Core/Config.swift` holds the project URL and the publishable key — safe to ship,
because Row Level Security is what protects the data.

## Backend

### Schema

`supabase/migrations/` is the source of truth. Apply in order with the Supabase CLI
(`supabase db push`), the SQL editor, or the Supabase MCP `apply_migration`:

| File | What it adds |
|------|--------------|
| `0001_init.sql` | `profiles`, `log_entries`, `saved_recipes`, RLS policies, the sign-up trigger, `delete_account()`, `read_secret()` |
| `0002_function_grants.sql` | tightens the default EXECUTE grants |

Three tables, all row-level-secured to `auth.uid()`. `delete_account()` is callable by the signed-in
user (App Store requirement). `read_secret()` is executable by `service_role` only — it is how the
edge function reads the Gemini key out of Supabase Vault.

### The `ai` edge function

One function, two actions. Deploy the whole folder — it has no `_shared` imports on purpose, so
`deploy_edge_function` (or `supabase functions deploy ai`) uploads everything it needs:

```bash
supabase functions deploy ai --project-ref <project-ref>
```

`verify_jwt` stays on, so the platform rejects unauthenticated calls before the function runs; the
function still resolves the caller with `auth.getUser()` and answers 401 if that fails.

| File | Job |
|------|-----|
| `index.ts` | HTTP handler: auth, input validation, key lookup, one retry, logging |
| `gemini.ts` | Gemini REST call in JSON mode, 45 s deadline, safe error messages |
| `prompts.ts` | The renal-dietitian system prompts and the response schemas |
| `normalize.ts` | Pure post-processing — integer coercion, recomputed totals, exactly three recipes |

### Secrets and settings

| Variable | Required | Default | Notes |
|----------|----------|---------|-------|
| `GEMINI_API_KEY` | yes* | — | *or store it in Vault instead, see below |
| `GEMINI_MODEL` | no | `gemini-3.8-flash` | any Gemini model id |
| `GEMINI_SEARCH` | no | off | set to `1` to add Google Search grounding |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` | — | — | injected by the platform |

Set the key as a function secret:

```bash
supabase secrets set GEMINI_API_KEY=AIza... --project-ref <project-ref>
```

…or keep it in Vault, which the function reads through `read_secret` with its service-role client:

```sql
select vault.create_secret('AIza...', 'GEMINI_API_KEY');
```

The key is looked up once per isolate and cached only after it is found, so adding the secret takes
effect without a redeploy. **Until a key exists the function answers `503 {"error":"ai_not_configured"}`,
and the app handles that gracefully** — entries save as `failed` with "AI isn't set up yet. Your note
is saved — tap to retry later." You can build, run and demo the whole app before the key is in place.

### Demo data

`supabase/seed/seed.sql` gives the test account a week worth of entries: four calm days, one
restaurant day well over sodium, one day over on fluid and caffeine, today part-way through, plus
one `failed` and one `pending` entry so those states have something to show. It is idempotent, and
it prints a notice and stops if the account does not exist yet.

```bash
psql "$SUPABASE_DB_URL" -f supabase/seed/seed.sql
```

Or paste it into the SQL editor / run it through the Supabase MCP `execute_sql`. The account it
looks for is set in one place at the top of the file (`seed_email`).

## Calling the function by hand

```bash
BASE="https://<project-ref>.supabase.co"
ANON="<publishable key from Core/Config.swift>"

JWT=$(curl -s "$BASE/auth/v1/token?grant_type=password" \
  -H "apikey: $ANON" -H 'content-type: application/json' \
  -d '{"email":"you@example.com","password":"…"}' | jq -r .access_token)

# parse-log
curl -s "$BASE/functions/v1/ai" \
  -H "Authorization: Bearer $JWT" -H "apikey: $ANON" -H 'content-type: application/json' \
  -d '{"action":"parse-log","text":"16 oz coffee and a turkey sandwich"}' | jq

# generate-recipes  (meal_type is optional: breakfast | lunch | dinner | snack)
curl -s "$BASE/functions/v1/ai" \
  -H "Authorization: Bearer $JWT" -H "apikey: $ANON" -H 'content-type: application/json' \
  -d '{"action":"generate-recipes","ingredients":["chicken","rice","bell pepper"],"meal_type":"dinner"}' | jq
```

`parse-log` returns per-item amounts, totals that always equal the sum of the items, a short note
and a confidence. `generate-recipes` returns exactly three recipes with ids `r1`, `r2`, `r3`.
Both shapes are decoded by `KidneyKind/Core/Models.swift` and specified in `CONTRACT.md`.

Errors are JSON and map straight onto `AIError` in the app:

| Status | Body | Means |
|--------|------|-------|
| 400 | `{"error":"bad_request","message":"…"}` | empty text, text over 2000 chars, bad ingredient list, unknown action |
| 401 | `{"error":"unauthorized"}` | missing or invalid JWT |
| 422 | `{"error":"unparseable"}` | the model produced nothing usable, twice |
| 502 | `{"error":"upstream","message":"…"}` | Gemini refused, timed out, or was unreachable |
| 503 | `{"error":"ai_not_configured"}` | no Gemini key in the environment or in Vault |

Each request logs one line — action, user id, model, latency, status. The diary text is never
logged.

## Tests

```bash
deno test supabase/functions/ai/          # normalization: coercion, totals, exactly-3-recipes
deno check supabase/functions/ai/index.ts # types
# UI tests sign in with an existing confirmed account; they skip if these are unset. Never commit them.
TEST_RUNNER_KK_TEST_EMAIL=you@example.com TEST_RUNNER_KK_TEST_PASSWORD='…' \
xcodebuild test -project KidneyKind.xcodeproj -scheme KidneyKind \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -only-testing:KidneyKindUITests/SmokeTests/testSignInLogAndSeeDashboard   # UI smoke test
# testScreenshotTour writes a PNG of every tab to $TEST_RUNNER_KK_SHOTS for visual review.
```

The Deno tests touch no network and need no keys or environment: everything the model returns goes
through `normalize.ts`, so that is where the guarantees the app relies on are tested — amounts are
whole numbers ≥ 0, totals are recomputed server-side rather than trusted, and a recipe list is
either exactly three valid recipes or a 422.

## Troubleshooting

- **`deno check` complains about `node_modules`** — you have a stray `package.json` in a parent
  directory (often `~`). Add `--node-modules-dir=none`.
- **Everything logs as `failed` with "AI isn't set up yet"** — that is the 503 path; set
  `GEMINI_API_KEY` or add the Vault secret.
- **`upstream` errors mentioning a 400** — usually a model id that does not exist; check
  `GEMINI_MODEL`. The function already falls back from the current structured-output format to the
  legacy `responseSchema` pair on its own.
- **Xcode can't find the project** — run `xcodegen generate`; `*.xcodeproj` is gitignored.
- **Seed prints "seed skipped"** — the test account has not signed up yet.
