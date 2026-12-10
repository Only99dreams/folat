-- =============================================================================
-- FOLAT: copy the entire OLD Supabase database into the NEW project.
-- Run this in the NEW project's SQL Editor (dashboard), in 4 separate runs.
-- It uses postgres_fdw so no pg_dump/psql is needed.
--
-- BEFORE RUNNING PART 1, edit the three variables at the top of its DO block:
--   OLD_HOST   = host from OLD project's Connect panel, Session pooler
--                (e.g. aws-0-us-east-1.pooler.supabase.com)
--                Direct connection alternative:
--                db.uhqzfhufqvrjmjdkrbhk.supabase.co
--   OLD_USER   = user from that same connection string:
--                postgres.uhqzfhufqvrjmjdkrbhk (Session pooler), or
--                postgres (Direct connection)
--   OLD_PASS   = OLD project database password
-- Leaving any placeholder unchanged raises an explicit error instead of
-- trying to resolve the literal text "OLD_HOST" as a hostname.
--
-- Also run these repo files in the NEW project SQL Editor FIRST (in order):
--   1. supabase/profiles-setup.sql
--   2. supabase/schema.sql
--   3. supabase/functions.sql   (enable pg_cron extension first)
-- Do NOT run the seed-*.sql files — the data comes from the old project.
-- =============================================================================


-- =============================================================================
-- PART 1 — Connect the new database to the old one (run once)
-- =============================================================================
create extension if not exists postgres_fdw;

do $$
declare
  v_host text := 'OLD_HOST';
  v_user text := 'OLD_USER';
  v_pass text := 'OLD_PASS';
begin
  if v_host = 'OLD_HOST' or v_user = 'OLD_USER' or v_pass = 'OLD_PASS' then
    raise exception 'EDIT PART 1 FIRST: replace OLD_HOST, OLD_USER and OLD_PASS';
  end if;

  drop schema if exists old_public cascade;
  drop schema if exists old_auth cascade;
  drop schema if exists old_storage cascade;
  drop server if exists old_supabase cascade;

  execute format(
    'create server old_supabase foreign data wrapper postgres_fdw '
    || 'options (host %L, port ''5432'', dbname ''postgres'', sslmode ''require'')',
    v_host
  );

  execute format(
    'create user mapping for current_user server old_supabase '
    || 'options (user %L, password %L)',
    v_user, v_pass
  );
end $$;

create schema old_public;
create schema old_auth;
create schema old_storage;

import foreign schema public
  from server old_supabase into old_public;

import foreign schema auth
  limit to (
    instances, users, identities, sessions, refresh_tokens, one_time_tokens,
    mfa_factors, mfa_challenges, mfa_recovery_codes,
    sso_providers, sso_domains, saml_providers, saml_relay_states,
    flow_state, oauth_clients
  )
  from server old_supabase into old_auth;

import foreign schema storage
  limit to (buckets, objects)
  from server old_supabase into old_storage;

-- Quick check: these should return rows from the OLD project.
select count(*) as old_users from old_auth.users;
select count(*) as old_members from old_public.members;


-- =============================================================================
-- PART 2 — Copy helper (run once). Copies only columns that exist on both sides
-- and preserves UUIDs / identity values and password hashes.
-- =============================================================================
create or replace function public._copy_from_old(
  p_local text,
  p_table text,
  p_remote text,
  p_conflict text default null
) returns text
language plpgsql
as $$
declare
  v_cols text;
  v_identity boolean := false;
  v_sql text;
begin
  if not exists (
    select 1 from information_schema.tables
    where table_schema = p_local and table_name = p_table
  ) or not exists (
    select 1 from information_schema.tables
    where table_schema = p_remote and table_name = p_table
  ) then
    return 'skipped ' || p_local || '.' || p_table;
  end if;

  select string_agg(format('%I', c.column_name), ', ' order by c.ordinal_position)
  into v_cols
  from information_schema.columns c
  join information_schema.columns r
    on r.table_schema = p_remote
   and r.table_name = p_table
   and r.column_name = c.column_name
  where c.table_schema = p_local
    and c.table_name = p_table
    and c.is_generated = 'NEVER';

  if v_cols is null then
    raise exception 'No shared columns for %.%', p_local, p_table;
  end if;

  select coalesce(bool_or(is_identity = 'YES'), false)
  into v_identity
  from information_schema.columns
  where table_schema = p_local and table_name = p_table;

  v_sql := format(
    'insert into %I.%I (%s)%s select %s from %I.%I',
    p_local,
    p_table,
    v_cols,
    case when v_identity then ' overriding system value' else '' end,
    v_cols,
    p_remote,
    p_table
  );

  if p_conflict is not null and p_conflict <> '' then
    v_sql := v_sql || ' on conflict ' || p_conflict;
  end if;

  execute v_sql;
  return 'copied ' || p_local || '.' || p_table;
end $$;


-- =============================================================================
-- PART 3 — Copy the data. Run this whole block ONCE in the NEW project.
-- The new project must be empty; the cleanup below makes reruns safe.
-- =============================================================================

-- Empty local public tables and stop their triggers (FK-safe).
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('truncate table public.%I cascade', t);
    execute format('alter table public.%I disable trigger user', t);
  end loop;
end $$;

-- Remove the old-project trigger that auto-creates profiles; we copy profiles
-- directly. Re-run supabase/profiles-setup.sql after the copy to restore it.
drop trigger if exists on_auth_user_created on auth.users;

-- Do NOT delete from auth/storage tables: Supabase has protection triggers
-- (storage.protect_delete / auth protections) that reject direct DELETEs.
-- The inserts below use ON CONFLICT DO NOTHING, so reruns are still safe.

-- Auth first (password hashes are in auth.users.encrypted_password).
-- 'do nothing' makes reruns safe without deleting from protected auth tables.
select public._copy_from_old('auth', 'instances', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'users', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'identities', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'sessions', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'refresh_tokens', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'one_time_tokens', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'mfa_factors', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'mfa_challenges', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'mfa_recovery_codes', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'sso_providers', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'sso_domains', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'saml_providers', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'saml_relay_states', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'flow_state', 'old_auth', 'do nothing');
select public._copy_from_old('auth', 'oauth_clients', 'old_auth', 'do nothing');

-- Public tables, in foreign-key-safe order.
select public._copy_from_old('public', 'profiles', 'old_public');
select public._copy_from_old('public', 'branches', 'old_public');
select public._copy_from_old('public', 'staff', 'old_public');
select public._copy_from_old('public', 'branch_assignments', 'old_public');
select public._copy_from_old('public', 'members', 'old_public');
select public._copy_from_old('public', 'groups', 'old_public');
select public._copy_from_old('public', 'group_members', 'old_public');
select public._copy_from_old('public', 'savings_accounts', 'old_public');
select public._copy_from_old('public', 'savings_transactions', 'old_public');
select public._copy_from_old('public', 'loan_applications', 'old_public');
select public._copy_from_old('public', 'loan_repayments', 'old_public');
select public._copy_from_old('public', 'repayment_requests', 'old_public');
select public._copy_from_old('public', 'loan_schedule', 'old_public');
select public._copy_from_old('public', 'finance_transactions', 'old_public');
select public._copy_from_old('public', 'fund_requests', 'old_public');
select public._copy_from_old('public', 'salary_deductions', 'old_public');
select public._copy_from_old('public', 'leave_requests', 'old_public');
select public._copy_from_old('public', 'attendance', 'old_public');
select public._copy_from_old('public', 'messages', 'old_public');
select public._copy_from_old('public', 'sms_log', 'old_public');
select public._copy_from_old('public', 'audit_log', 'old_public');
select public._copy_from_old('public', 'org_settings', 'old_public');
select public._copy_from_old('public', 'notification_preferences', 'old_public');
select public._copy_from_old('public', 'notifications', 'old_public');
select public._copy_from_old('public', 'documents', 'old_public');
select public._copy_from_old('public', 'monthly_payments', 'old_public');
select public._copy_from_old('public', 'loan_rules', 'old_public');

-- Storage metadata (the actual FILE BYTES are copied separately — see guide).
select public._copy_from_old('storage', 'buckets', 'old_storage', 'do nothing');
select public._copy_from_old('storage', 'objects', 'old_storage', 'do nothing');

update storage.buckets b
set "public" = o."public"
from old_storage.buckets o
where b.id = o.id;

-- Turn triggers back on.
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table public.%I enable trigger user', t);
  end loop;
end $$;


-- =============================================================================
-- PART 4 — Verify old vs new counts (run before removing the FDW connection)
-- =============================================================================
select 'auth.users' as tbl,
       (select count(*) from old_auth.users) as old_count,
       (select count(*) from auth.users) as new_count
union all select 'public.profiles',
       (select count(*) from old_public.profiles),
       (select count(*) from public.profiles)
union all select 'public.members',
       (select count(*) from old_public.members),
       (select count(*) from public.members)
union all select 'public.loan_applications',
       (select count(*) from old_public.loan_applications),
       (select count(*) from public.loan_applications)
union all select 'storage.buckets',
       (select count(*) from old_storage.buckets),
       (select count(*) from storage.buckets)
union all select 'storage.objects',
       (select count(*) from old_storage.objects),
       (select count(*) from storage.objects);

-- After verification, re-run supabase/profiles-setup.sql in the NEW project
-- to restore the on_auth_user_created trigger, then clean up the connection:
--
-- drop schema old_public cascade;
-- drop schema old_auth cascade;
-- drop schema old_storage cascade;
-- drop user mapping for current_user server old_supabase;
-- drop server old_supabase;
-- drop function if exists public._copy_from_old(text, text, text, text);
-- drop extension if exists postgres_fdw;
