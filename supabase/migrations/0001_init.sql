-- KidneyKind initial schema. Applied 2026-09-03 via Supabase MCP (migration name: init_schema).

create extension if not exists moddatetime with schema extensions;

-- profiles: one row per auth user, created by trigger on sign-up
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  fluid_goal_ml integer not null default 2000 check (fluid_goal_ml between 0 and 10000),
  sodium_limit_mg integer not null default 2000 check (sodium_limit_mg between 0 and 10000),
  potassium_limit_mg integer not null default 2000 check (potassium_limit_mg between 0 and 10000),
  phosphorus_limit_mg integer not null default 1000 check (phosphorus_limit_mg between 0 and 10000),
  caffeine_limit_mg integer not null default 200 check (caffeine_limit_mg between 0 and 5000),
  fluid_restricted boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
create policy "profiles_select_own" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "profiles_insert_own" on public.profiles
  for insert to authenticated with check ((select auth.uid()) = id);
create policy "profiles_update_own" on public.profiles
  for update to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
create trigger profiles_set_updated_at before update on public.profiles
  for each row execute function extensions.moddatetime(updated_at);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, new.raw_user_meta_data ->> 'display_name')
  on conflict (id) do nothing;
  return new;
end;
$$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- log_entries: one row per notepad entry; the AI fills in the numbers after insert
create table public.log_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  raw_text text not null check (char_length(raw_text) between 1 and 2000),
  logged_at timestamptz not null default now(),
  status text not null default 'pending' check (status in ('pending', 'done', 'failed')),
  fluid_ml integer not null default 0,
  sodium_mg integer not null default 0,
  potassium_mg integer not null default 0,
  phosphorus_mg integer not null default 0,
  caffeine_mg integer not null default 0,
  items jsonb not null default '[]'::jsonb,
  ai_note text,
  created_at timestamptz not null default now()
);
alter table public.log_entries enable row level security;
create policy "log_entries_own" on public.log_entries
  for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create index log_entries_user_logged_idx on public.log_entries (user_id, logged_at desc);

-- saved_recipes: full recipe JSON as returned by the AI
create table public.saved_recipes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null,
  recipe jsonb not null,
  created_at timestamptz not null default now()
);
alter table public.saved_recipes enable row level security;
create policy "saved_recipes_own" on public.saved_recipes
  for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create index saved_recipes_user_created_idx on public.saved_recipes (user_id, created_at desc);

-- Account deletion (App Store requirement). Cascades remove the user's rows.
create or replace function public.delete_account()
returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from auth.users where id = auth.uid();
end;
$$;
revoke all on function public.delete_account() from public;
grant execute on function public.delete_account() to authenticated;

-- Secret lookup for edge functions (service role only). Lets the Gemini key live in Vault.
create or replace function public.read_secret(secret_name text)
returns text language plpgsql security definer set search_path = '' as $$
declare v text;
begin
  select decrypted_secret into v from vault.decrypted_secrets where name = secret_name limit 1;
  return v;
end;
$$;
revoke all on function public.read_secret(text) from public, anon, authenticated;
grant execute on function public.read_secret(text) to service_role;
