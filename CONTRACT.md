# KidneyKind — Agent Contract

You are one of five agents building KidneyKind in parallel. This file plus the foundation source
files ARE the contract. The manager agent integrates your work, so stay inside your lane and report
precisely.

## The product in one paragraph
Native SwiftUI iPhone app (iOS 17+, Swift 5 language mode, Xcode 26) for kidney patients.
Four tabs, fixed order: **Today** (dashboard) · **Log** (notepad) · **Recipes** · **Profile**.
Users type anything into the Log ("16 oz coffee, turkey sandwich"); a Supabase Edge Function asks
Gemini for fluid / sodium / potassium / phosphorus / caffeine amounts; the dashboard shows today's
totals against daily targets plus a 7-day view. Recipes: user adds ingredient chips, Gemini returns
3 kidney-friendly recipes as cards. Auth is email + password via Supabase. Everything is per-user,
protected by Row Level Security.

## Hard rules
1. **Never edit foundation files**: `project.yml`, `KidneyKind/KidneyKindApp.swift`,
   `KidneyKind/Core/*`, `KidneyKind/Design/*`, `supabase/migrations/*`, `CONTRACT.md`.
   Need an API change? Code against the current API now and list the change under
   **Requested contract changes** in your final report. The manager applies it.
2. Only create/edit files inside your owned folders (table below).
3. Views read and act only through `AppState` (`@Environment(AppState.self)`). Never call
   `Services` or `supabase` from a view.
4. Use `Theme` tokens and `Components` primitives. No ad-hoc hex colours or fonts outside Theme.
   Every screen root uses `.screenBackground()` and `.toastOverlay()`.
5. Set the accessibility identifiers listed below. The UI test depends on them.
6. Your build must be green before you report. Fix your own compile errors. Do not "fix" foundation
   files to make your code compile — adapt your code or request a change.
7. You may ask a sibling agent a question with `ListAgents` + `SendMessage` (agents are named by
   their task: Backend, Dashboard, Log, Recipes, AuthProfile). Questions only; contract changes go
   to the manager via your report.
8. iOS 17 APIs are fine (`@Observable`, `.sensoryFeedback`, `PhaseAnimator`, `.symbolEffect`,
   `numericText`). iOS 18-only APIs (`Tab`, `.tabViewStyle(.sidebarAdaptable)`) are not.
9. Final report format (nothing else):
   **Files** · **What it does** (≤6 lines) · **Requested contract changes** (or "none") ·
   **Known gaps** · **Build**: paste the `BUILD SUCCEEDED` line.

## Ownership
| Agent       | Owns                                                                              |
|-------------|-----------------------------------------------------------------------------------|
| Backend     | `supabase/functions/ai/**`, `supabase/seed/seed.sql`, `README.md`                 |
| Dashboard   | `KidneyKind/Features/Dashboard/**`                                                |
| Log         | `KidneyKind/Features/Log/**`                                                      |
| Recipes     | `KidneyKind/Features/Recipes/**`                                                  |
| AuthProfile | `KidneyKind/Features/Auth/**`, `KidneyKind/Features/Profile/**`, `KidneyKindUITests/**` |

Placeholder files already exist at `Features/<Area>/<Area>View.swift`; overwrite them.

## Read these first — they are the source of truth
- `KidneyKind/Core/Models.swift` — `Nutrient` (5 cases: label, tag, unit, symbol, `limit(in:)`,
  `isCeiling(in:)`), `Profile` (+ `subscript(limit:)`), `LogEntry`, `LogItem`, `EntryStatus`,
  `DayTotals`, `DayGroup`, `Recipe`, `RecipeNutrition`, `SavedRecipe`, `ParseResult`, `AIError`, `AppTab`.
- `KidneyKind/Core/AppState.swift` — everything a view can read (`profile`, `entries`,
  `todayTotals`, `lastSevenDays`, `entriesByDay`, `limit(for:)`, `isCeiling`, `progress(for:)`,
  `metTarget`, `formatted(_:_:)`, `fluidString`, `displayValue`, `unitLabel`, `usesOunces`,
  `isLoading`, `toast`, `selectedTab`, `email`) and do (`signIn`, `signUp`, `signOut`, `logEntry`,
  `retry`, `delete`, `refresh`, `updateProfile`, `generateRecipes`, `save`, `unsave`,
  `savedCopy(of:)`, `deleteAccount`).
- `KidneyKind/Design/Theme.swift` — colours (`paper`, `ink`, `teal`…), `display()`/`numeral()`
  fonts, spacing/radius, `Nutrient.color` / `.tint`, `Theme.spring`, `Theme.gaugeSpring`.
- `KidneyKind/Design/Components.swift` — `ScreenBackground`, `.screenBackground()`, `.card()`,
  `Chip`, `NutrientChip`, `StatusPill`, `PrimaryButton`, `PressableButtonStyle`, `SectionHeader`,
  `EmptyState`, `.shimmer()`, `.toastOverlay()`.
- `KidneyKind/KidneyKindApp.swift` — root, tab order, tab labels ("Today", "Log", "Recipes", "Profile").

## Build (replace `<agent>` with your agent name; keeps builds from colliding)
```
xcodegen generate --quiet; xcodebuild build \
  -project KidneyKind.xcodeproj -scheme KidneyKind -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/<agent> -clonedSourcePackagesDirPath .spm -skipPackageUpdates \
  -skipMacroValidation -skipPackagePluginValidation -skipPackageSignatureValidation 2>&1 \
  | grep -E 'error:|BUILD (SUCCEEDED|FAILED)' | head -40
```
New Swift files are picked up automatically by `xcodegen generate`. If the build fails with a
project-file parse error, a sibling was regenerating the project at that moment: re-run once.
First build in a fresh DerivedData compiles supabase-swift (2–4 min); later builds are fast.

## Data flow (do not invent a parallel path)
Log composer → `await state.logEntry(text)` → row inserted as `pending` and prepended to
`state.entries` → edge function fills numbers → row becomes `done` (or `failed` with `aiNote`)
→ `state.entries` mutates → Dashboard recomputes from `state.todayTotals` / `state.lastSevenDays`.
Pull-to-refresh anywhere = `await state.refresh()`.

## Edge function `ai` ↔ app JSON (Backend implements, app already decodes — see Models.swift)
Request `POST /functions/v1/ai` with the user's JWT (supabase-swift sends it).

**`{"action":"parse-log","text":"16 oz coffee and a turkey sandwich"}`** →
```json
{ "items": [
    { "name": "Coffee", "quantity": "16 oz", "fluid_ml": 473, "sodium_mg": 7, "potassium_mg": 230, "phosphorus_mg": 14, "caffeine_mg": 190 },
    { "name": "Turkey sandwich", "quantity": "1", "fluid_ml": 0, "sodium_mg": 1100, "potassium_mg": 400, "phosphorus_mg": 250, "caffeine_mg": 0 } ],
  "fluid_ml": 473, "sodium_mg": 1107, "potassium_mg": 630, "phosphorus_mg": 264, "caffeine_mg": 190,
  "note": "Deli turkey is very high in sodium; fresh roasted turkey cuts it by about 70%.",
  "confidence": "medium" }
```
Non-food text → `items: []`, all zeros, `note` explains ("That's not food or drink, so nothing was
counted."), `confidence: "high"`. Totals must equal the sum of items. All amounts are integers ≥ 0.

**`{"action":"generate-recipes","ingredients":["chicken","rice","bell pepper"],"meal_type":"dinner"}`**
(`meal_type` optional: breakfast | lunch | dinner | snack) →
```json
{ "recipes": [ {
    "id": "r1", "title": "Lemon Herb Chicken Rice", "tagline": "Bright, no-salt weeknight bowl",
    "emoji": "🍋", "time_minutes": 25, "servings": 2, "difficulty": "easy",
    "uses": ["chicken", "rice", "bell pepper"], "adds": ["olive oil", "lemon", "garlic"],
    "per_serving": { "sodium_mg": 210, "potassium_mg": 350, "phosphorus_mg": 180, "calories": 420, "protein_g": 28 },
    "why_kidney_friendly": "…", "ingredients": [ { "item": "chicken breast", "amount": "200 g" } ],
    "steps": ["…"], "swaps": ["…"] } ] }
```
Exactly 3 recipes. `id` = "r1"/"r2"/"r3". All numbers integers except `protein_g` (number).
Sodium ≤ 600 mg per serving. Never suggest salt substitutes (potassium chloride). Prefer
low-potassium / low-phosphorus prep: leaching potatoes, no processed meats, no dairy-heavy dishes,
no dark colas.

**Errors** (JSON body, the app maps these to `AIError`):
`503 {"error":"ai_not_configured"}` · `422 {"error":"unparseable"}` · `401 {"error":"unauthorized"}`
· `400 {"error":"bad_request","message":"…"}` · `502 {"error":"upstream","message":"…"}`.

## Accessibility identifiers (set them exactly)
| Screen    | Identifier                                   | On                                    |
|-----------|----------------------------------------------|---------------------------------------|
| Auth      | `auth.email`, `auth.password`, `auth.submit`, `auth.toggleMode` | fields, primary button, sign-in/create toggle |
| Log       | `log.composer`, `log.send`, `log.entry.<uuid>` | text field, send button, each entry card |
| Dashboard | `dashboard.total.<nutrient rawValue>`        | the text showing today's total per nutrient |
| Recipes   | `recipes.ingredientField`, `recipes.add`, `recipes.generate`, `recipes.card.<id>` | field, add, generate, each card |
| Profile   | `profile.signOut`, `profile.deleteAccount`   | buttons                               |
Tabs are found by label: `app.tabBars.buttons["Today"]` etc.

## Design direction — "refined clinical journal"
Warm paper background, deep teal ink, one accent per nutrient (`Nutrient.color`). Display type is
New York serif (`Theme.display`), live numbers are SF Rounded monospaced (`Theme.numeral`).
Generous spacing, white cards with soft shadows, hairline dividers. Calm, premium, legible for
older eyes (body text ≥ 15pt, tap targets ≥ 44pt). No purple gradients, no emoji-as-icons in chrome
(emoji are fine inside recipe cards). One hero moment per screen, animated once, with restraint:
- Today: fluid hero with liquid wave; four ring gauges; numbers use `.contentTransition(.numericText())`.
- Log: entries slide in; pending entries shimmer; chips pop with a light haptic (`.sensoryFeedback`).
- Recipes: staggered loading phases, then cards reveal with staggered offsets.
- Auth/Profile: clean forms, inline validation, no spinners longer than needed.
Respect `state.usesOunces` everywhere fluid is shown (use `state.formatted(value, .fluid)`).
Medical disclaimer text (Auth footer + Profile About): "KidneyKind is not medical advice.
Follow the targets your care team gave you."
