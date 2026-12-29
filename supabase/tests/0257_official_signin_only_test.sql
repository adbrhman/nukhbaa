-- Migration 0257 (script sgn01a): the Before User Created hook lets a Google
-- account through and refuses every other new account. Rolled back at the end.
\set ON_ERROR_STOP on
begin;

create function pg_temp.check(ok boolean, label text) returns void
language plpgsql as $$
begin
  if ok is not true then
    raise exception 'FAILED: %', label;
  end if;
  raise notice 'ok - %', label;
end $$;

create function pg_temp.hook(u jsonb) returns jsonb
language sql as $$
  select public.before_user_created_official_only(
    jsonb_build_object('user', u))
$$;

select pg_temp.check(
  pg_temp.hook('{"app_metadata":{"provider":"google","providers":["google"]}}')
    = '{}'::jsonb,
  'a Google account is created');

select pg_temp.check(
  pg_temp.hook('{"app_metadata":{"providers":["google"]}}') = '{}'::jsonb,
  'Google named in providers alone is enough');

select pg_temp.check(
  (pg_temp.hook('{"app_metadata":{"provider":"email","providers":["email"]}}')
    #>> '{error,http_code}') = '403',
  'an e-mail account is refused');

select pg_temp.check(
  pg_temp.hook('{"app_metadata":{"provider":"phone","providers":["phone"]}}')
    ? 'error',
  'a phone account is refused');

select pg_temp.check(
  pg_temp.hook('{"app_metadata":{},"is_anonymous":true}') ? 'error',
  'an anonymous account is refused');

select pg_temp.check(
  pg_temp.hook('{"app_metadata":{"provider":"email"},"user_metadata":{"provider":"google"}}')
    ? 'error',
  'the client cannot claim Google through user_metadata');

select pg_temp.check(
  public.before_user_created_official_only('{}') ? 'error',
  'an empty event is refused');

select pg_temp.check(
  not has_function_privilege(
    'anon', 'public.before_user_created_official_only(jsonb)', 'execute')
  and not has_function_privilege(
    'authenticated', 'public.before_user_created_official_only(jsonb)',
    'execute'),
  'the API roles cannot call the hook');

rollback;
