-- KidneyKind demo data ------------------------------------------------------------------------
--
-- Fills the test account with a realistic week of log entries so the dashboard, the 7-day view
-- and the Log screen all have something to show (including one failed and one pending entry).
--
-- Idempotent: it deletes the test user's existing log_entries first, so running it twice is fine.
-- If the account does not exist yet it prints a notice and changes nothing — create the user
-- first (sign up in the app, or Supabase Studio > Authentication > Users), then re-run.
--
-- Run it with any of:
--   psql "$SUPABASE_DB_URL" -f supabase/seed/seed.sql
--   Supabase Studio > SQL Editor > paste > Run
--   Supabase MCP: execute_sql with the contents of this file
--
-- Times are anchored to local midnight today (seed_tz), so the week always looks "current".
-- Per-entry totals are computed from the items JSON below, so they can never drift apart.

do $$
declare
  -- The one thing to change if you seed a different account:
  seed_email constant text := 'kidneykind.tester@gmail.com';

  -- Local zone of the person looking at the app, so entries land on the intended local day.
  seed_tz constant text := 'America/Los_Angeles';

  uid uuid;
  d0  timestamptz := date_trunc('day', now() at time zone seed_tz) at time zone seed_tz;
begin
  select id into uid from auth.users where email = seed_email;

  if uid is null then
    raise notice 'KidneyKind seed skipped: no auth user with email %. Create the account first, then re-run.', seed_email;
    return;
  end if;

  delete from public.log_entries where user_id = uid;

  -- Finished entries. The week reads: four calm days, one restaurant day well over sodium,
  -- one day over fluid and caffeine, and today only part-way through (about 900 ml, 650 mg sodium).
  insert into public.log_entries
    (user_id, raw_text, logged_at, status, items, ai_note,
     fluid_ml, sodium_mg, potassium_mg, phosphorus_mg, caffeine_mg)
  select uid, s.raw_text, s.logged_at, 'done', s.items, s.ai_note,
         t.fluid_ml, t.sodium_mg, t.potassium_mg, t.phosphorus_mg, t.caffeine_mg
  from (values

    -- ---- six days ago: calm day -------------------------------------------------------------
    (d0 - interval '6 days' + interval '7 hours 15 minutes',
     'Bowl of oatmeal with strawberries and a 12 oz coffee',
     'Oats with berries is a low-potassium start — a good way to open the day.',
     '[{"name":"Oatmeal","quantity":"1 cup cooked","fluid_ml":0,"sodium_mg":9,"potassium_mg":164,"phosphorus_mg":180,"caffeine_mg":0},
       {"name":"Strawberries","quantity":"1/2 cup","fluid_ml":0,"sodium_mg":1,"potassium_mg":127,"phosphorus_mg":18,"caffeine_mg":0},
       {"name":"Coffee","quantity":"12 oz","fluid_ml":355,"sodium_mg":7,"potassium_mg":174,"phosphorus_mg":10,"caffeine_mg":142}]'::jsonb),

    (d0 - interval '6 days' + interval '12 hours 30 minutes',
     'Grilled chicken breast with white rice and green beans, 16 oz water',
     'No salt added, and rice instead of potato keeps the potassium down.',
     '[{"name":"Chicken breast","quantity":"3 oz cooked","fluid_ml":0,"sodium_mg":56,"potassium_mg":330,"phosphorus_mg":195,"caffeine_mg":0},
       {"name":"White rice","quantity":"1 cup cooked","fluid_ml":0,"sodium_mg":2,"potassium_mg":55,"phosphorus_mg":68,"caffeine_mg":0},
       {"name":"Green beans","quantity":"1 cup","fluid_ml":0,"sodium_mg":1,"potassium_mg":183,"phosphorus_mg":36,"caffeine_mg":0},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    (d0 - interval '6 days' + interval '18 hours 45 minutes',
     'Baked cod, couscous, roasted cauliflower and herbal tea after',
     'Cauliflower is one of the lower-potassium vegetables — a solid stand-in for potato.',
     '[{"name":"Cod","quantity":"4 oz baked","fluid_ml":0,"sodium_mg":78,"potassium_mg":480,"phosphorus_mg":250,"caffeine_mg":0},
       {"name":"Couscous","quantity":"1 cup cooked","fluid_ml":0,"sodium_mg":8,"potassium_mg":91,"phosphorus_mg":54,"caffeine_mg":0},
       {"name":"Roasted cauliflower","quantity":"1 cup","fluid_ml":0,"sodium_mg":24,"potassium_mg":176,"phosphorus_mg":47,"caffeine_mg":0},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0},
       {"name":"Herbal tea","quantity":"8 oz","fluid_ml":237,"sodium_mg":2,"potassium_mg":21,"phosphorus_mg":0,"caffeine_mg":0}]'),

    -- ---- five days ago: calm day, fluid goal met ---------------------------------------------
    (d0 - interval '5 days' + interval '8 hours',
     'Two scrambled eggs, sourdough toast, 8 oz coffee and a bottle of water',
     'Most of the sodium here is the bread, not the eggs — bread adds up across a day.',
     '[{"name":"Scrambled eggs","quantity":"2 large","fluid_ml":0,"sodium_mg":124,"potassium_mg":138,"phosphorus_mg":200,"caffeine_mg":0},
       {"name":"Sourdough toast","quantity":"1 slice","fluid_ml":0,"sodium_mg":208,"potassium_mg":48,"phosphorus_mg":42,"caffeine_mg":0},
       {"name":"Coffee","quantity":"8 oz","fluid_ml":237,"sodium_mg":5,"potassium_mg":116,"phosphorus_mg":7,"caffeine_mg":95},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    (d0 - interval '5 days' + interval '13 hours',
     'Leftover roast chicken with pasta salad and a big water',
     'Home-roasted chicken carries about a tenth of the sodium of the deli version.',
     '[{"name":"Roast chicken","quantity":"3 oz","fluid_ml":0,"sodium_mg":70,"potassium_mg":300,"phosphorus_mg":180,"caffeine_mg":0},
       {"name":"Pasta salad","quantity":"1 cup","fluid_ml":0,"sodium_mg":210,"potassium_mg":180,"phosphorus_mg":90,"caffeine_mg":0},
       {"name":"Water","quantity":"24 oz","fluid_ml":710,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    (d0 - interval '5 days' + interval '19 hours 10 minutes',
     'Shrimp stir fry with peppers and rice, green tea, water',
     'Ginger, garlic and lime do the seasoning here — no soy sauce, no salt.',
     '[{"name":"Shrimp","quantity":"4 oz","fluid_ml":0,"sodium_mg":190,"potassium_mg":250,"phosphorus_mg":250,"caffeine_mg":0},
       {"name":"Bell peppers and onion","quantity":"1 cup","fluid_ml":0,"sodium_mg":4,"potassium_mg":250,"phosphorus_mg":30,"caffeine_mg":0},
       {"name":"White rice","quantity":"1 cup cooked","fluid_ml":0,"sodium_mg":2,"potassium_mg":55,"phosphorus_mg":68,"caffeine_mg":0},
       {"name":"Green tea","quantity":"8 oz","fluid_ml":237,"sodium_mg":2,"potassium_mg":21,"phosphorus_mg":0,"caffeine_mg":28},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    -- ---- four days ago: eating out, well over sodium ------------------------------------------
    (d0 - interval '4 days' + interval '7 hours 40 minutes',
     'Big coffee on the way out the door',
     'Coffee counts as fluid — that mug is about 355 ml of the day.',
     '[{"name":"Coffee","quantity":"12 oz","fluid_ml":355,"sodium_mg":7,"potassium_mg":174,"phosphorus_mg":10,"caffeine_mg":142}]'),

    (d0 - interval '4 days' + interval '12 hours 15 minutes',
     'Deli turkey sandwich, chips and a diet cola',
     'Deli meat plus chips is over half a day of sodium. Home-roasted turkey cuts it by about 70%.',
     '[{"name":"Turkey sandwich","quantity":"1 deli","fluid_ml":0,"sodium_mg":1100,"potassium_mg":400,"phosphorus_mg":250,"caffeine_mg":0},
       {"name":"Potato chips","quantity":"1 oz","fluid_ml":0,"sodium_mg":170,"potassium_mg":350,"phosphorus_mg":50,"caffeine_mg":0},
       {"name":"Diet cola","quantity":"12 oz","fluid_ml":355,"sodium_mg":40,"potassium_mg":15,"phosphorus_mg":30,"caffeine_mg":46}]'),

    (d0 - interval '4 days' + interval '19 hours 30 minutes',
     'Dinner out — chicken parmesan, spaghetti, side salad, two waters',
     'Restaurant portions are salted heavily. Sauce on the side is the easiest win next time.',
     '[{"name":"Chicken parmesan","quantity":"1 restaurant portion","fluid_ml":0,"sodium_mg":1500,"potassium_mg":600,"phosphorus_mg":450,"caffeine_mg":0},
       {"name":"Spaghetti with marinara","quantity":"1 1/2 cups","fluid_ml":0,"sodium_mg":520,"potassium_mg":380,"phosphorus_mg":110,"caffeine_mg":0},
       {"name":"Side salad with vinaigrette","quantity":"1","fluid_ml":0,"sodium_mg":180,"potassium_mg":200,"phosphorus_mg":50,"caffeine_mg":0},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    -- ---- three days ago: calm day --------------------------------------------------------------
    (d0 - interval '3 days' + interval '8 hours 20 minutes',
     'Greek yogurt with blueberries and a mug of black tea',
     'Yogurt is the phosphorus in this one — 6 oz is a sensible size for it.',
     '[{"name":"Greek yogurt","quantity":"6 oz","fluid_ml":0,"sodium_mg":65,"potassium_mg":240,"phosphorus_mg":200,"caffeine_mg":0},
       {"name":"Blueberries","quantity":"1/2 cup","fluid_ml":0,"sodium_mg":1,"potassium_mg":57,"phosphorus_mg":9,"caffeine_mg":0},
       {"name":"Black tea","quantity":"12 oz","fluid_ml":355,"sodium_mg":11,"potassium_mg":132,"phosphorus_mg":4,"caffeine_mg":70},
       {"name":"Water","quantity":"12 oz","fluid_ml":355,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    (d0 - interval '3 days' + interval '12 hours 45 minutes',
     'Egg salad on white bread, an apple and 16 oz water',
     'Apples are one of the lowest-potassium fruits — an easy swap for a banana.',
     '[{"name":"Egg salad","quantity":"1/2 cup","fluid_ml":0,"sodium_mg":360,"potassium_mg":140,"phosphorus_mg":180,"caffeine_mg":0},
       {"name":"White bread","quantity":"2 slices","fluid_ml":0,"sodium_mg":300,"potassium_mg":74,"phosphorus_mg":58,"caffeine_mg":0},
       {"name":"Apple","quantity":"1 medium","fluid_ml":0,"sodium_mg":2,"potassium_mg":195,"phosphorus_mg":20,"caffeine_mg":0},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    (d0 - interval '3 days' + interval '18 hours 30 minutes',
     'Pork tenderloin, mashed potatoes I boiled twice, carrots, big water',
     'Double-boiling drains a good share of the potato potassium — that trick works.',
     '[{"name":"Pork tenderloin","quantity":"3 oz","fluid_ml":0,"sodium_mg":48,"potassium_mg":360,"phosphorus_mg":230,"caffeine_mg":0},
       {"name":"Mashed potatoes","quantity":"1 cup, double-boiled","fluid_ml":0,"sodium_mg":12,"potassium_mg":330,"phosphorus_mg":70,"caffeine_mg":0},
       {"name":"Steamed carrots","quantity":"1/2 cup","fluid_ml":0,"sodium_mg":44,"potassium_mg":185,"phosphorus_mg":23,"caffeine_mg":0},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    -- ---- two days ago: over on fluid and caffeine ---------------------------------------------
    (d0 - interval '2 days' + interval '6 hours 50 minutes',
     'Two coffees before my shift',
     'Two coffees is about 285 mg of caffeine — worth spacing them out or sizing one down.',
     '[{"name":"Coffee","quantity":"16 oz","fluid_ml":473,"sodium_mg":9,"potassium_mg":232,"phosphorus_mg":14,"caffeine_mg":190},
       {"name":"Coffee","quantity":"8 oz","fluid_ml":237,"sodium_mg":5,"potassium_mg":116,"phosphorus_mg":7,"caffeine_mg":95}]'),

    (d0 - interval '2 days' + interval '12 hours 30 minutes',
     'Canned chicken noodle soup with saltines and a big iced tea',
     'A cup of canned soup carries about 890 mg sodium. The low-sodium version is roughly a third.',
     '[{"name":"Chicken noodle soup","quantity":"1 cup canned","fluid_ml":240,"sodium_mg":890,"potassium_mg":90,"phosphorus_mg":40,"caffeine_mg":0},
       {"name":"Saltine crackers","quantity":"5","fluid_ml":0,"sodium_mg":160,"potassium_mg":18,"phosphorus_mg":16,"caffeine_mg":0},
       {"name":"Iced tea","quantity":"24 oz","fluid_ml":710,"sodium_mg":21,"potassium_mg":264,"phosphorus_mg":9,"caffeine_mg":105}]'),

    (d0 - interval '2 days' + interval '19 hours 15 minutes',
     'Grilled salmon, quinoa, cucumber salad, kept refilling my water',
     'Quinoa is high in phosphorus — white rice or couscous is gentler most nights.',
     '[{"name":"Salmon","quantity":"4 oz grilled","fluid_ml":0,"sodium_mg":75,"potassium_mg":534,"phosphorus_mg":289,"caffeine_mg":0},
       {"name":"Quinoa","quantity":"1 cup cooked","fluid_ml":0,"sodium_mg":13,"potassium_mg":318,"phosphorus_mg":281,"caffeine_mg":0},
       {"name":"Cucumber salad","quantity":"1 cup","fluid_ml":0,"sodium_mg":4,"potassium_mg":150,"phosphorus_mg":24,"caffeine_mg":0},
       {"name":"Water","quantity":"48 oz","fluid_ml":1420,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    -- ---- yesterday: calm day -------------------------------------------------------------------
    (d0 - interval '1 day' + interval '8 hours 15 minutes',
     'Cream of wheat, 12 oz coffee, glass of water',
     'A calm start — nothing here pushes any of the numbers.',
     '[{"name":"Cream of wheat","quantity":"1 cup cooked","fluid_ml":0,"sodium_mg":5,"potassium_mg":60,"phosphorus_mg":40,"caffeine_mg":0},
       {"name":"Coffee","quantity":"12 oz","fluid_ml":355,"sodium_mg":7,"potassium_mg":174,"phosphorus_mg":10,"caffeine_mg":142},
       {"name":"Water","quantity":"12 oz","fluid_ml":355,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    (d0 - interval '1 day' + interval '12 hours 20 minutes',
     'Chicken salad sandwich on white with grapes and 16 oz water',
     'Grapes are a low-potassium fruit, so this lunch stays easy on potassium.',
     '[{"name":"Chicken salad","quantity":"1/2 cup","fluid_ml":0,"sodium_mg":290,"potassium_mg":220,"phosphorus_mg":130,"caffeine_mg":0},
       {"name":"White bread","quantity":"2 slices","fluid_ml":0,"sodium_mg":300,"potassium_mg":74,"phosphorus_mg":58,"caffeine_mg":0},
       {"name":"Grapes","quantity":"1 cup","fluid_ml":0,"sodium_mg":3,"potassium_mg":288,"phosphorus_mg":30,"caffeine_mg":0},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    (d0 - interval '1 day' + interval '18 hours 40 minutes',
     'Turkey meatballs with spaghetti, garden salad, two glasses of water',
     'Jarred marinara is the salty part — a no-salt-added jar would drop this by about 300 mg.',
     '[{"name":"Turkey meatballs","quantity":"4 homemade","fluid_ml":0,"sodium_mg":180,"potassium_mg":320,"phosphorus_mg":200,"caffeine_mg":0},
       {"name":"Spaghetti with marinara","quantity":"1 cup","fluid_ml":0,"sodium_mg":420,"potassium_mg":380,"phosphorus_mg":90,"caffeine_mg":0},
       {"name":"Garden salad with oil and vinegar","quantity":"1","fluid_ml":0,"sodium_mg":20,"potassium_mg":260,"phosphorus_mg":40,"caffeine_mg":0},
       {"name":"Water","quantity":"16 oz","fluid_ml":473,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]'),

    -- ---- today: part-way through (about 900 ml fluid, 650 mg sodium) --------------------------
    (d0 + interval '7 hours 30 minutes',
     'Oatmeal with blueberries and a 12 oz coffee',
     'The same steady start as most of the week.',
     '[{"name":"Oatmeal","quantity":"1 cup cooked","fluid_ml":0,"sodium_mg":9,"potassium_mg":164,"phosphorus_mg":180,"caffeine_mg":0},
       {"name":"Blueberries","quantity":"1/2 cup","fluid_ml":0,"sodium_mg":1,"potassium_mg":57,"phosphorus_mg":9,"caffeine_mg":0},
       {"name":"Coffee","quantity":"12 oz","fluid_ml":355,"sodium_mg":7,"potassium_mg":174,"phosphorus_mg":10,"caffeine_mg":142}]'),

    (d0 + interval '11 hours 45 minutes',
     'Chicken salad wrap and 18 oz of water',
     'The tortilla carries most of the sodium here — about 460 mg on its own.',
     '[{"name":"Chicken","quantity":"3 oz","fluid_ml":0,"sodium_mg":56,"potassium_mg":330,"phosphorus_mg":195,"caffeine_mg":0},
       {"name":"Flour tortilla","quantity":"1 large","fluid_ml":0,"sodium_mg":460,"potassium_mg":100,"phosphorus_mg":90,"caffeine_mg":0},
       {"name":"Mayonnaise and celery","quantity":"2 tbsp","fluid_ml":0,"sodium_mg":120,"potassium_mg":50,"phosphorus_mg":10,"caffeine_mg":0},
       {"name":"Water","quantity":"18 oz","fluid_ml":532,"sodium_mg":0,"potassium_mg":0,"phosphorus_mg":0,"caffeine_mg":0}]')

  ) as s(logged_at, raw_text, ai_note, items)
  cross join lateral (
    select coalesce(sum((i ->> 'fluid_ml')::int), 0)      as fluid_ml,
           coalesce(sum((i ->> 'sodium_mg')::int), 0)     as sodium_mg,
           coalesce(sum((i ->> 'potassium_mg')::int), 0)  as potassium_mg,
           coalesce(sum((i ->> 'phosphorus_mg')::int), 0) as phosphorus_mg,
           coalesce(sum((i ->> 'caffeine_mg')::int), 0)   as caffeine_mg
    from jsonb_array_elements(s.items) as i
  ) as t;

  -- One entry the AI could not handle, so the "tap to retry" path has something to show.
  insert into public.log_entries (user_id, raw_text, logged_at, status, ai_note)
  values (uid,
          'Leftover lentil soup with a piece of cornbread',
          d0 - interval '1 day' + interval '20 hours 10 minutes',
          'failed',
          'AI isn''t set up yet. Your note is saved — tap to retry later.');

  -- One entry still waiting on the AI, so the pending shimmer has something to show.
  insert into public.log_entries (user_id, raw_text, logged_at, status)
  values (uid,
          'Handful of almonds and a seltzer',
          d0 + interval '13 hours 5 minutes',
          'pending');

  raise notice 'KidneyKind seed: % entries for %',
    (select count(*) from public.log_entries where user_id = uid), seed_email;
end $$;
