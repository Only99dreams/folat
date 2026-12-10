-- ════════════════════════════════════════════
-- Disk I/O optimization
-- Run this in the Supabase SQL Editor.
-- Safe to re-run: every statement uses IF NOT EXISTS / OR REPLACE.
--
-- ORDER MATTERS WHEN DISK SPACE IS TIGHT:
--   SECTION 1 (RPCs) uses almost no space — required by the frontend.
--   SECTION 2 (indexes) needs free disk space — run after cleanup/upgrade.
-- ════════════════════════════════════════════


-- ════════════════════════════════════════════
-- SECTION 1 — Aggregate RPCs (run these first)
-- SECURITY INVOKER keeps existing RLS policies in force.
-- ════════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.get_finance_totals(p_branch_id uuid DEFAULT NULL)
RETURNS TABLE (total_income numeric, total_expenses numeric)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT
    COALESCE(SUM(amount) FILTER (WHERE type = 'income'), 0),
    COALESCE(SUM(amount) FILTER (WHERE type = 'expense'), 0)
  FROM public.finance_transactions
  WHERE p_branch_id IS NULL OR branch_id = p_branch_id;
$$;

CREATE OR REPLACE FUNCTION public.get_finance_monthly_totals(p_branch_id uuid DEFAULT NULL)
RETURNS TABLE (month_key text, month_label text, income numeric, expenses numeric)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT
    to_char(date_trunc('month', date), 'YYYY-Mon') AS month_key,
    to_char(date_trunc('month', date), 'Mon')      AS month_label,
    COALESCE(SUM(amount) FILTER (WHERE type = 'income'), 0)  AS income,
    COALESCE(SUM(amount) FILTER (WHERE type = 'expense'), 0) AS expenses
  FROM public.finance_transactions
  WHERE p_branch_id IS NULL OR branch_id = p_branch_id
  GROUP BY 1, 2
  ORDER BY 1;
$$;

GRANT EXECUTE ON FUNCTION public.get_finance_totals(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_finance_monthly_totals(uuid) TO authenticated;


-- ════════════════════════════════════════════
-- SECTION 2 — Indexes
-- ⚠️  DO NOT run this section while the disk is full or nearly full.
--     Run supabase/free_disk_space.sql first (or upgrade the plan).
-- ════════════════════════════════════════════

-- Notifications / messages (realtime + fallback poll)
CREATE INDEX IF NOT EXISTS idx_notifications_user_created
  ON public.notifications (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_user_unread
  ON public.notifications (user_id, is_read);
CREATE INDEX IF NOT EXISTS idx_messages_recipient_folder_created
  ON public.messages (recipient_id, folder, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_messages_sender_folder_created
  ON public.messages (sender_id, folder, created_at DESC);

-- Member / staff lookups used by almost every page
CREATE INDEX IF NOT EXISTS idx_branches_name
  ON public.branches (name);
CREATE INDEX IF NOT EXISTS idx_members_email
  ON public.members (email);
CREATE INDEX IF NOT EXISTS idx_staff_profile
  ON public.staff (profile_id);
CREATE INDEX IF NOT EXISTS idx_staff_email
  ON public.staff (email);

-- Ledger / reports (frequently scanned in full)
CREATE INDEX IF NOT EXISTS idx_savings_txn_member_created
  ON public.savings_transactions (member_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_savings_txn_branch_created
  ON public.savings_transactions (branch_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_savings_accounts_balance
  ON public.savings_accounts (balance DESC);
CREATE INDEX IF NOT EXISTS idx_loans_branch_created
  ON public.loan_applications (branch_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_loans_member_status
  ON public.loan_applications (member_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_loan_repayments_member_created
  ON public.loan_repayments (member_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_finance_type_date
  ON public.finance_transactions (type, date DESC);
CREATE INDEX IF NOT EXISTS idx_finance_branch_date
  ON public.finance_transactions (branch_id, date DESC);

-- Scheduled deduction / repayment jobs
CREATE INDEX IF NOT EXISTS idx_loan_schedule_loan_status_due
  ON public.loan_schedule (loan_id, status, due_date);
CREATE INDEX IF NOT EXISTS idx_loan_schedule_status_due
  ON public.loan_schedule (status, due_date);
CREATE INDEX IF NOT EXISTS idx_salary_deductions_staff_month
  ON public.salary_deductions (staff_id, month, status, deduction_type);
