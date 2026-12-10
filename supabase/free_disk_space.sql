-- Emergency disk-space cleanup for Supabase
-- Run only AFTER you have regained DB access (upgrade disk or support intervention).
--
-- The DELETEs below only touch disposable log/message data. They do NOT delete
-- members, loans, savings, staff, finance, or branch records.
--
-- If the disk is at 100%, DELETEs can also fail because WAL needs a little free
-- space. In that case upgrade the compute/disk plan first.

-- ────────────────────────────────────────────
-- 1. Find what is using the space
-- ────────────────────────────────────────────
SELECT
  relname AS table_name,
  n_live_tup AS approx_rows,
  pg_size_pretty(pg_total_relation_size(relid)) AS total_size
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC
LIMIT 25;

-- ────────────────────────────────────────────
-- 2. Delete old disposable rows in SMALL batches
--    Re-run each statement until it reports "DELETE 0".
--    Adjust the intervals if you need to keep more history.
-- ────────────────────────────────────────────

-- Audit trail (this app logs an entry for almost every action)
DELETE FROM public.audit_log
WHERE id IN (
  SELECT id FROM public.audit_log
  WHERE created_at < now() - interval '3 months'
  ORDER BY created_at
  LIMIT 5000
);

-- SMS send log
DELETE FROM public.sms_log
WHERE id IN (
  SELECT id FROM public.sms_log
  WHERE created_at < now() - interval '3 months'
  ORDER BY created_at
  LIMIT 5000
);

-- Old read notifications
DELETE FROM public.notifications
WHERE id IN (
  SELECT id FROM public.notifications
  WHERE is_read = true AND created_at < now() - interval '1 month'
  ORDER BY created_at
  LIMIT 5000
);

-- Old messages (review first if messages are business-critical)
DELETE FROM public.messages
WHERE id IN (
  SELECT id FROM public.messages
  WHERE created_at < now() - interval '6 months'
  ORDER BY created_at
  LIMIT 5000
);

-- ────────────────────────────────────────────
-- 3. Reclaim space for reuse (plain VACUUM; NOT VACUUM FULL)
-- ────────────────────────────────────────────
VACUUM (ANALYZE) public.audit_log;
VACUUM (ANALYZE) public.sms_log;
VACUUM (ANALYZE) public.notifications;
VACUUM (ANALYZE) public.messages;
