-- Run this in the NEW Supabase project's SQL Editor.
-- Safe to re-run: existing policies are dropped before being recreated.

insert into storage.buckets (id, name, public)
values
  ('documents', 'documents', true),
  ('staff-documents', 'staff-documents', true),
  ('leave-documents', 'leave-documents', true)
on conflict (id) do nothing;

-- NOTE: do NOT add `alter table storage.objects enable row level security`.
-- storage.objects is owned by supabase_storage_admin; since April 2025 Supabase
-- blocks ALTER TABLE on it from the SQL Editor (42501: must be owner of table
-- objects). RLS is already enabled by default. Creating policies is still allowed.

-- Drop earlier versions so re-running cannot fail with "policy already exists".
drop policy if exists "Authenticated users can upload documents" on storage.objects;
drop policy if exists "Authenticated users can read documents" on storage.objects;
drop policy if exists "Authenticated users can update documents" on storage.objects;
drop policy if exists "Authenticated users can delete documents" on storage.objects;

-- Uploads (including upserts used when replacing a profile picture).
create policy "Authenticated users can upload documents" on storage.objects
  for insert to authenticated
  with check (bucket_id in ('documents', 'staff-documents', 'leave-documents'));

create policy "Authenticated users can read documents" on storage.objects
  for select to authenticated
  using (bucket_id in ('documents', 'staff-documents', 'leave-documents'));

-- Upsert is INSERT ... ON CONFLICT DO UPDATE, so UPDATE needs WITH CHECK too.
create policy "Authenticated users can update documents" on storage.objects
  for update to authenticated
  using (bucket_id in ('documents', 'staff-documents', 'leave-documents'))
  with check (bucket_id in ('documents', 'staff-documents', 'leave-documents'));

create policy "Authenticated users can delete documents" on storage.objects
  for delete to authenticated
  using (bucket_id in ('documents', 'staff-documents', 'leave-documents'));

-- No GRANT needed: Supabase already grants anon/authenticated SELECT, INSERT,
-- UPDATE and DELETE on storage.objects. Only the policies decide what they can do.
