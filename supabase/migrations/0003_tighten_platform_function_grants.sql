-- Supabase-created helper; nothing in the app calls it, so keep it off the public API surface.
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
