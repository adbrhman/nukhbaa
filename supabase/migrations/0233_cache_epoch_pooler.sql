-- ============================================================================
-- Migration 0233: the cache epoch recognises the pooler (owner decision d4,
-- 2026-12-07)
--
-- ONE FUNCTION REPLACED, NOTHING ELSE. `ops.cache_epoch_on_write()` (0194) is
-- replaced by a body that differs in one condition; the statement triggers
-- that call it, the table and `ops.bump_cache_epoch(text)` are untouched. No
-- row is written, changed or removed.
--
-- Why: 0194 moves the cache epoch for any session whose application_name is
-- not 'nukhbaa-server', so a write made in the SQL Editor reaches the
-- players within a minute. The server names its sessions 'nukhbaa-server',
-- but the pooler it connects through (Supavisor) replaces that name: the
-- server log reads `cache epoch N: <table> by Supavisor -- read caches
-- dropped` nearly every minute, and pg_stat_activity listed twelve sessions
-- named 'Supavisor' and none named 'nukhbaa-server' (2026-12-07). So every
-- write of the server (players' predictions, identity.users) moved the
-- epoch and the read caches the server holds for 6 hours were dropped about
-- once a minute.
--
-- Now a session named 'Supavisor' is treated as the server's, like
-- 'nukhbaa-server'. The SQL Editor ('supabase/dashboard-query-editor'), the
-- REST API and any other name still move the epoch. Cost: a statement made
-- by hand through the same pooler (psql from Termux) no longer moves it;
-- make such an edit in the SQL Editor, or restart the server afterwards.
--
-- Safe to re-run. Apply in the SQL Editor BEFORE pushing: migration-drift
-- fails when the live database lacks a migration the repository has.
-- ============================================================================

begin;

create or replace function ops.cache_epoch_on_write()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_app text := coalesce(current_setting('application_name', true), '');
begin
  if v_app not in ('nukhbaa-server', 'Supavisor') then
    perform ops.bump_cache_epoch(
      tg_table_schema || '.' || tg_table_name || ' by '
        || coalesce(nullif(v_app, ''), current_user)
    );
  end if;
  return null;
end
$$;

insert into ops.applied_migrations (version)
values ('0233_cache_epoch_pooler')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0233_cache_epoch_pooler';                       -- 1 row
-- select pg_get_functiondef('ops.cache_epoch_on_write()'::regprocedure);
--                                  -- the condition lists 'Supavisor'
