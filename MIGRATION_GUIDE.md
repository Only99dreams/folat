# FOLAT — moving everything to the new Supabase project

**Destination:** `https://lcmaldieqzafqcjisxbe.supabase.co` (project ref `lcmaldieqzafqcjisxbe`)
**Source:** `https://uhqzfhufqvrjmjdkrbhk.supabase.co`

The app's `.env`, `.env.local` and `.env.example` already point at the new project. This guide moves the data and settings into it.

> **Keep the old project running and untouched until you have verified everything.** Do not pause or delete it — you also need its database password and its JWT secret.

## What actually moves

| Item | How |
| --- | --- |
| Tables, rows, RLS policies, functions, triggers | SQL Editor (`supabase/migrate-from-old.sql` + repo schema files) |
| Auth users **with existing passwords**, sessions, identities | Same SQL — `auth.users.encrypted_password` is copied verbatim |
| Storage bucket definitions + file metadata | Same SQL |
| Storage **file bytes** | Dashboard download/upload, S3 client, or Supabase's Colab script |
| Edge functions | Dashboard download zip → deploy in new project |
| Function secrets, JWT secret, auth settings, extensions, cron, webhooks, realtime | Dashboard, manually (checklist below) |

The dashboard alone cannot copy `auth.users` or storage file bytes. The SQL Editor script below is the dashboard-only way to do the database part — no terminal/`psql` required.

---

## 0. Prepare (5 minutes)

1. Pick a short maintenance window and stop writes to the app (or accept losing writes made during the copy).
2. In the **old** project, open **Project Settings → Connect**, choose **Session pooler**, and copy the connection string. You need its host, user, and database password.
3. In the **new** project, make sure its database password is known/reset (**Database → Database Settings**).
4. In the new project's **Database → Extensions**, enable `pg_cron` (needed by `functions.sql`). Enable anything else that was enabled in the old project.

## 1. Settings and secrets (dashboard, new project)

Do these before or after the data copy — none of them touch table rows.

- **Project Settings → API → JWT Secret:** paste the old project's JWT secret into the new project. This keeps existing login sessions valid. (Changing it regenerates *legacy* anon/service keys; the app uses the new publishable key, which is unaffected.)
- **Authentication → Providers:** mirror Email (and any OAuth providers) from the old project.
- **Authentication → URL Configuration:** copy Site URL and all Redirect URLs.
- **Authentication → Email Templates / SMTP:** copy custom templates and SMTP settings.
- **Database → Webhooks:** re-create any webhooks.
- **Database → Publications:** enable Realtime publication for the tables that had it (likely `messages`, `notifications`).
- **Integrations:** re-connect any third-party integrations (Resend, etc.).

## 2. Schema + functions (SQL Editor, new project)

Run these files in the new project's SQL Editor **in this order** (paste the file contents and click *Run*):

1. `supabase/profiles-setup.sql`
2. `supabase/schema.sql`
3. `supabase/functions.sql`

Do **not** run `seed-branches.sql` or `seed-staff-users.sql` — the real data is copied from the old project, and seeds would create duplicates.

Do run `supabase/seed-storage-buckets.sql` **once the data copy is finished**. The SQL copy brings over bucket definitions and file records, but **not** storage RLS policies — without them, uploads fail with `new row violates row-level security policy`. The file is idempotent (it drops each policy before recreating it), so it is safe to re-run.

> **Fixed:** `schema.sql` originally referenced `public.staff` before creating it (it only worked on the old database because `staff` already existed there). That caused `ERROR: 42P01: relation "public.staff" does not exist` on a fresh project. The file now adds those foreign keys after `public.staff` is created. If you hit this error, simply re-run the **updated** `schema.sql` (it is idempotent), then continue with `functions.sql` and the migration SQL. You do not need to redo Part 1/2 of `migrate-from-old.sql`.

## 3. Copy the database (SQL Editor, new project)

Open `supabase/migrate-from-old.sql` and run it in four chunks, exactly as marked in that file:

1. **PART 1** — easiest: open the gitignored file `supabase/migrate-part1-local.sql`, copy **everything** in it, paste into the SQL Editor and run. It already has the old connection details filled in. (Alternatively, edit the three variables in the `DO` block at the top of Part 1 in `migrate-from-old.sql`; leaving a placeholder raises `EDIT PART 1 FIRST...`.) The two `count(*)` checks must return numbers from the old project (not zero/errors).
   - Old project ref: `uhqzfhufqvrjmjdkrbhk`
   - Session pooler user: `postgres.uhqzfhufqvrjmjdkrbhk`; direct-connection user: `postgres`
   - Session pooler host must be copied from the old project's **Connect** panel (it includes the region, e.g. `aws-0-us-east-1.pooler.supabase.com`). The direct host is `db.uhqzfhufqvrjmjdkrbhk.supabase.co`, but it requires IPv6 or the IPv4 add-on on your network.
2. **PART 2** — creates the copy helper.
3. **PART 3** — performs the copy. Easiest: open the gitignored `supabase/migrate-part3-local.sql` and paste **everything** in it — it is self-contained and does not need the `_copy_from_old` helper from Part 2. (The original Part 3 in `migrate-from-old.sql` also works if Part 2 was installed.) This empties the new project's public tables first, so it is safe to re-run. If a step errors, fix the cause and re-run it.

   > New Supabase projects reject direct `DELETE` from `storage.objects`/`storage.buckets` (`storage.protect_delete()`) and protect some `auth` tables too. The updated script therefore does **not** delete those rows; it uses `ON CONFLICT DO NOTHING` instead. If you get `42501: Direct deletion from storage tables is not allowed`, you're running an older copy of Part 3 — re-copy it from the updated `supabase/migrate-from-old.sql`.
4. **PART 4** — old vs new row counts. Every pair should match (except `storage.objects` if some files were never uploaded).

Then, in the new project's SQL Editor:

- Run `supabase/profiles-setup.sql` **again** to restore the `on_auth_user_created` trigger (Part 3 drops it so profiles aren't duplicated).
- Run the cleanup commands at the bottom of `supabase/migrate-from-old.sql` to remove the temporary old-project connection.

**If Part 1 fails** (network/pooler/FDW permissions), use the official dump/restore fallback at the bottom of this guide instead.

## 4. Storage files (file bytes)

The SQL copied the bucket and file *records*, not the files themselves. Choose one:

- **Few files:** New project → **Storage** → open each bucket → upload the downloaded files, keeping the exact same paths/filenames (the app's URLs depend on them). Download them from the old project's **Storage** page.
- **Many files:** Use an S3-compatible client (Cyberduck/rclone) with S3 access keys from each project's **Storage → S3 Access Keys** settings, and sync each bucket old → new.
- **Or** use Supabase's official [Colab storage migration notebook](https://colab.research.google.com/github/PLyn/supabase-storage-migrate/blob/main/Supabase_Storage_migration.ipynb).

Keep bucket names identical: `documents`, `staff-documents`, `leave-documents`.

Then run `supabase/seed-storage-buckets.sql` in the new project's SQL Editor and confirm uploads work (My Profile → camera icon). This installs the INSERT/SELECT/UPDATE/DELETE policies and grants that the data copy doesn't carry over.

## 5. Edge functions and secrets (dashboard, new project)

1. Old project → **Edge Functions** → download each function as a zip:
   `signup`, `verify-email`, `reset-password`, `create-staff-user`, `send-email`, `send-bulk-email`.
2. New project → **Edge Functions → Deploy a new function → Via Editor**, upload each zip, and use the **exact same function name**.
   (The source copies are also in this repo under `supabase/functions/` if you prefer deploying from there.)
3. New project → **Project Settings → Edge Functions → Secrets** — add these, using **new-project** values where marked:

   | Secret | Value |
   | --- | --- |
   | `SUPABASE_URL` | `https://lcmaldieqzafqcjisxbe.supabase.co` (new) |
   | `SUPABASE_SERVICE_ROLE_KEY` | new project's service role / secret key |
   | `SUPABASE_ANON_KEY` | `sb_publishable_32ZMF0Pldiv91K9Cc2kPqA_TiiA-gp1` (new publishable key) |
   | `RESEND_API_KEY` | copy from old project secrets |
   | `FROM_EMAIL` | `noreply@folat.org` |
   | `FROM_NAME` | `FOLAT Multipurpose Investment` |

   ⚠️ Never put the **old** service-role key in the new project's secrets — the functions would keep writing to the old database.

4. Functions that send links must use the new project URL. Redeploy/reset any stored redirect or site URLs in step 1.

## 6. Cron jobs

`supabase/functions.sql` schedules `month-end-loan-repayments` and `daily-overdue-loan-status`, so running it in step 2 covers these. The old `monthly-salary-deductions` job was intentionally disabled (`supabase/disable_auto_savings.sql`) — do not recreate it. Check **Database → Cron Jobs** in the new project.

## 7. Verify before switching traffic

In the new project's SQL Editor:

```sql
select
  (select count(*) from auth.users) as users,
  (select count(*) from public.profiles) as profiles,
  (select count(*) from public.branches) as branches,
  (select count(*) from public.staff) as staff,
  (select count(*) from public.members) as members,
  (select count(*) from public.loan_applications) as loans,
  (select count(*) from public.savings_accounts) as savings_accounts,
  (select count(*) from storage.objects) as storage_files;
```

Then, with the app running against the new project (`.env.local` is already updated):

- Log in with a real user's **existing password** (no reset needed).
- Open a member with a document and confirm the file opens.
- Trigger a notification/email and confirm an edge function runs.
- Check a loan repayment / savings page for expected data.

Keep the old project for at least a few days, then pause it (don't delete immediately).

---

## Fallback: official dump/restore (needs `psql` once)

If the FDW script is blocked, Supabase's documented route is:

1. Old project → **Database → Backups** → download the latest backup (or use `supabase db dump` with the old connection string).
2. New project → get its direct/session-pooler connection string (**Connect** panel).
3. Restore with `psql -d "NEW_CONNECTION_STRING" -f backup_name.backup` (gunzip the `.gz` first).
4. Expect "object already exists" errors for `auth`/`storage` objects — Supabase documents these as harmless skips.
5. Then continue with sections 4–7 above.

Docs: [Backup and Restore using the CLI](https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore) · [Restore Dashboard backup](https://supabase.com/docs/guides/platform/migrating-within-supabase/dashboard-restore) · [Download Objects](https://supabase.com/docs/guides/storage/management/download-objects)
