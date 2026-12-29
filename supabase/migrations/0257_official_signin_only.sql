-- ============================================================================
-- Migration 0257: a NEW account is created only through Google
-- (script sgn01a, docs/handoff/official-signin-plan.md)
--
-- Why: registration checks only the shape of the e-mail and the name, so an
-- account with a made-up address is accepted.
--
-- How: a "Before User Created" Auth hook. GoTrue calls it before it creates a
-- user, the public GoTrue /signup included. It is NOT called when an existing
-- account signs in, so players who registered with e-mail keep signing in.
--
-- This migration only creates the function. It takes effect when the owner
-- enables it: Authentication -> Hooks -> Before User Created. Turning that
-- hook off undoes it. Safe to re-run.
-- ============================================================================

begin;

create or replace function public.before_user_created_official_only(event jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  -- app_metadata is written by GoTrue alone; user_metadata comes from the
  -- client and is never trusted here.
  meta jsonb := event -> 'user' -> 'app_metadata';
begin
  if coalesce(meta ->> 'provider', '') = 'google'
     or coalesce(meta -> 'providers' ? 'google', false) then
    return '{}'::jsonb;
  end if;
  -- Arabic on purpose: the server passes it through and the app shows it.
  return jsonb_build_object(
    'error', jsonb_build_object(
      'http_code', 403,
      'message', 'التسجيل الجديد بحساب Google فقط. اضغط «المتابعة بحساب Google».'
    )
  );
end
$$;

comment on function public.before_user_created_official_only(jsonb) is
  'Before User Created Auth hook: refuses a new account that does not come '
  'from Google (0257).';

revoke all on function public.before_user_created_official_only(jsonb)
  from public, anon, authenticated;

do $$
begin
  -- The role GoTrue calls hooks with; a plain Postgres (db-tests) lacks it.
  if exists (select 1 from pg_roles where rolname = 'supabase_auth_admin') then
    grant usage on schema public to supabase_auth_admin;
    grant execute on function public.before_user_created_official_only(jsonb)
      to supabase_auth_admin;
  end if;
end
$$;

insert into ops.applied_migrations (version)
values ('0257_official_signin_only')
on conflict (version) do nothing;

commit;
