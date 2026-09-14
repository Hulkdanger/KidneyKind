-- Supabase default privileges grant EXECUTE to anon/authenticated directly; tighten.
-- delete_account stays executable by authenticated on purpose (users delete their own account).
revoke execute on function public.delete_account() from anon;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
