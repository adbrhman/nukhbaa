-- 0248_player_export_audit.sql
-- Extends `admin.audit_action` with the owner's one-player export
-- (NK429, script 428b): the read is audited BEFORE the bytes are served,
-- exactly as 0023/0042 document the pattern.

begin;

alter type admin.audit_action
  add value if not exists 'player_export_generated';

insert into ops.applied_migrations (version)
values ('0248_player_export_audit')
on conflict (version) do nothing;

commit;

-- Verification (read-only):
-- select version from ops.applied_migrations
--  where version = '0248_player_export_audit';           -- 1 row
-- Marker: NK429
