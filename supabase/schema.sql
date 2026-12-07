-- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FOLAT Cooperative Management System — Complete Database Schema  ║
-- ║  Run this SQL in your Supabase SQL Editor                        ║
-- ╚══════════════════════════════════════════════════════════════════╝

-- ────────────────────────────────────────────
-- 1. PROFILES (already exists — update to add 'unassigned' role)
-- ────────────────────────────────────────────
ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_role_check;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_role_check
  CHECK (role IN ('super_admin','branch_manager','finance_officer','loan_officer','staff_member','front_desk','auditor','hr_manager','secretary','officer','unassigned'));

-- Add status columns if missing`` 
DO $do1$ BEGIN
  ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'active';
  ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS last_login timestamptz;
EXCEPTION WHEN others THEN NULL;
END $do1$;

ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS verification_token_hash text;

-- ────────────────────────────────────────────
-- 2. BRANCHES
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.branches (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL,
  code text NOT NULL UNIQUE,
  address text NOT NULL DEFAULT '',
  city text NOT NULL DEFAULT '',
  state text NOT NULL DEFAULT '',
  phone text NOT NULL DEFAULT '',
  email text NOT NULL DEFAULT '',
  manager_id uuid REFERENCES public.profiles(id),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','inactive')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view branches" ON public.branches;
CREATE POLICY "Authenticated users can view branches" ON public.branches
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Super admin and branch managers can insert branches" ON public.branches;
CREATE POLICY "Super admin and branch managers can insert branches" ON public.branches
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Super admin and branch managers can update branches" ON public.branches;
CREATE POLICY "Super admin and branch managers can update branches" ON public.branches
  FOR UPDATE USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- BRANCH ASSIGNMENTS (Manager / Secretary)
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.branch_assignments (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE CASCADE,
  staff_id uuid NOT NULL,
  assignment_type text NOT NULL CHECK (assignment_type IN ('branch_manager','secretary','officer')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(branch_id, staff_id, assignment_type)
);

ALTER TABLE public.branch_assignments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view branch_assignments" ON public.branch_assignments;
CREATE POLICY "Authenticated users can view branch_assignments" ON public.branch_assignments
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "HR and admins can manage branch_assignments" ON public.branch_assignments;
CREATE POLICY "HR and admins can manage branch_assignments" ON public.branch_assignments
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 3. MEMBERS (cooperative members + external customers)
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.members (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  member_id text NOT NULL UNIQUE,  -- e.g. FOL-2024-001
  member_type text NOT NULL DEFAULT 'cooperative' CHECK (member_type IN ('cooperative','external')),
  first_name text NOT NULL,
  last_name text NOT NULL,
  other_names text DEFAULT '',
  gender text DEFAULT '' CHECK (gender IN ('','Male','Female','Other')),
  date_of_birth date,
  phone text NOT NULL DEFAULT '',
  email text DEFAULT '',
  address text DEFAULT '',
  city text DEFAULT '',
  state text DEFAULT '',
  national_id text DEFAULT '',
  id_document_url text DEFAULT '',
  branch_id uuid REFERENCES public.branches(id),
  group_id uuid,  -- FK added after groups table
  CONSTRAINT members_external_group_required
    CHECK (member_type <> 'external' OR group_id IS NOT NULL),
  join_date date NOT NULL DEFAULT CURRENT_DATE,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','inactive','suspended')),
  -- Cooperative-specific
  contribution_type text DEFAULT 'monthly' CHECK (contribution_type IN ('monthly','weekly','daily','')),
  initial_deposit numeric(15,2) DEFAULT 0,
  -- External-specific
  employment_status text DEFAULT '',
  employer text DEFAULT '',
  monthly_income numeric(15,2) DEFAULT 0,
  credit_score integer DEFAULT 0,
  -- Next of kin
  nok_name text DEFAULT '',
  nok_phone text DEFAULT '',
  nok_relationship text DEFAULT '',
  nok_address text DEFAULT '',
  -- Guarantor
  guarantor_name text DEFAULT '',
  guarantor_phone text DEFAULT '',
  guarantor_relationship text DEFAULT '',
  guarantor_address text DEFAULT '',
  -- Metadata
  created_by uuid REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view members" ON public.members;
CREATE POLICY "Authenticated users can view members" ON public.members
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert members" ON public.members;
CREATE POLICY "Authenticated users can insert members" ON public.members
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update members" ON public.members;
CREATE POLICY "Authenticated users can update members" ON public.members
  FOR UPDATE USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 4. GROUPS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.groups (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL,
  group_code text NOT NULL UNIQUE,
  branch_id uuid REFERENCES public.branches(id),
  leader_id uuid REFERENCES public.members(id),
  secretary_id uuid REFERENCES public.members(id),
  max_members integer DEFAULT 30,
  min_savings numeric(15,2) DEFAULT 0,
  loan_eligibility_rule text DEFAULT '',
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','inactive')),
  notes text DEFAULT '',
  created_by uuid REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view groups" ON public.groups;
CREATE POLICY "Authenticated users can view groups" ON public.groups
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert groups" ON public.groups;
CREATE POLICY "Authenticated users can insert groups" ON public.groups
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update groups" ON public.groups;
CREATE POLICY "Authenticated users can update groups" ON public.groups
  FOR UPDATE USING (auth.role() = 'authenticated');

-- Add FK to members
DO $do2$ BEGIN
  ALTER TABLE public.members
    ADD CONSTRAINT members_group_fk FOREIGN KEY (group_id) REFERENCES public.groups(id);
EXCEPTION WHEN duplicate_object THEN NULL;
END $do2$;

-- Group members junction table
CREATE TABLE IF NOT EXISTS public.group_members (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  group_id uuid NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  member_id uuid NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  joined_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(group_id, member_id)
);

ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can manage group_members" ON public.group_members;
CREATE POLICY "Authenticated users can manage group_members" ON public.group_members
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 5. SAVINGS ACCOUNTS & TRANSACTIONS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.savings_accounts (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  member_id uuid NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  account_number text NOT NULL UNIQUE,
  balance numeric(15,2) NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','frozen','closed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.savings_accounts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view savings_accounts" ON public.savings_accounts;
CREATE POLICY "Authenticated users can view savings_accounts" ON public.savings_accounts
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert savings_accounts" ON public.savings_accounts;
CREATE POLICY "Authenticated users can insert savings_accounts" ON public.savings_accounts
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update savings_accounts" ON public.savings_accounts;
CREATE POLICY "Authenticated users can update savings_accounts" ON public.savings_accounts
  FOR UPDATE USING (auth.role() = 'authenticated');

CREATE TABLE IF NOT EXISTS public.savings_transactions (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  transaction_id text NOT NULL UNIQUE,  -- e.g. TXN-20240101-001
  account_id uuid NOT NULL REFERENCES public.savings_accounts(id),
  member_id uuid NOT NULL REFERENCES public.members(id),
  type text NOT NULL CHECK (type IN ('deposit','withdrawal','adjustment')),
  amount numeric(15,2) NOT NULL,
  balance_after numeric(15,2) NOT NULL DEFAULT 0,
  payment_method text DEFAULT 'cash' CHECK (payment_method IN ('cash','bank_transfer','cheque','mobile_money','online')),
  reference text DEFAULT '',
  notes text DEFAULT '',
  recorded_by uuid REFERENCES public.profiles(id),
  branch_id uuid REFERENCES public.branches(id),
  savings_month date,  -- explicit month the deposit is for (used by count_savings_months)
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.savings_transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view savings_transactions" ON public.savings_transactions;
CREATE POLICY "Authenticated users can view savings_transactions" ON public.savings_transactions
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert savings_transactions" ON public.savings_transactions;
CREATE POLICY "Authenticated users can insert savings_transactions" ON public.savings_transactions
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 6. LOANS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.loan_applications (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  loan_id text NOT NULL UNIQUE,  -- e.g. LN-2024-001
  member_id uuid NOT NULL REFERENCES public.members(id),
  group_id uuid REFERENCES public.groups(id),
  branch_id uuid REFERENCES public.branches(id),
  loan_type text NOT NULL DEFAULT 'personal' CHECK (loan_type IN ('personal','business','mortgage','emergency','group','agriculture')),
  amount_requested numeric(15,2) NOT NULL,
  amount_approved numeric(15,2),
  interest_rate numeric(5,2) NOT NULL DEFAULT 15,
  duration_months integer NOT NULL DEFAULT 12,
  purpose text DEFAULT '',
  risk_premium numeric(5,2) DEFAULT 0,
  service_charge numeric(15,2) DEFAULT 0,
  loan_cycle integer DEFAULT 1,
   disbursement_date date,
  first_installment_date date,
  disbursed_by uuid REFERENCES public.profiles(id),
  monthly_repayment numeric(15,2) DEFAULT 0,
  total_repayable numeric(15,2) DEFAULT 0,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','under_review','approved','rejected','disbursed','active','completed','defaulted','written_off')),
  credit_officer_id uuid REFERENCES public.profiles(id),
  approved_by uuid REFERENCES public.profiles(id),
  approval_date timestamptz,
  approval_notes text DEFAULT '',
  co_recommendation text DEFAULT '',
  guarantor1_name text DEFAULT '',
  guarantor1_savings numeric(15,2) DEFAULT 0,
  guarantor1_status text DEFAULT '',
  guarantor1_phone text DEFAULT '',
  guarantor1_email text DEFAULT '',
  guarantor1_staff_id uuid,
  guarantor1_eligibility text DEFAULT 'not_eligible',
  guarantor1_approval_status text DEFAULT 'pending',
  guarantor1_approval_note text DEFAULT '',
  guarantor1_approved_at timestamptz,
  guarantor2_name text DEFAULT '',
  guarantor2_savings numeric(15,2) DEFAULT 0,
  guarantor2_status text DEFAULT '',
  guarantor2_phone text DEFAULT '',
  guarantor2_email text DEFAULT '',
  guarantor2_staff_id uuid,
  guarantor2_eligibility text DEFAULT 'not_eligible',
  guarantor2_approval_status text DEFAULT 'pending',
  guarantor2_approval_note text DEFAULT '',
  guarantor2_approved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.loan_applications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view loan_applications" ON public.loan_applications;
CREATE POLICY "Authenticated users can view loan_applications" ON public.loan_applications
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert loan_applications" ON public.loan_applications;
CREATE POLICY "Authenticated users can insert loan_applications" ON public.loan_applications
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update loan_applications" ON public.loan_applications;
CREATE POLICY "Authenticated users can update loan_applications" ON public.loan_applications
  FOR UPDATE USING (auth.role() = 'authenticated');

ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS outstanding_balance numeric(15,2) NOT NULL DEFAULT 0;

-- ────────────────────────────────────────────
-- 7. LOAN REPAYMENTS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.loan_repayments (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  repayment_id text NOT NULL UNIQUE,
  loan_id uuid NOT NULL REFERENCES public.loan_applications(id),
  member_id uuid NOT NULL REFERENCES public.members(id),
  amount numeric(15,2) NOT NULL,
  principal_portion numeric(15,2) DEFAULT 0,
  interest_portion numeric(15,2) DEFAULT 0,
  penalty numeric(15,2) DEFAULT 0,
  payment_method text DEFAULT 'cash',
  reference text DEFAULT '',
  notes text DEFAULT '',
  outstanding_after numeric(15,2) DEFAULT 0,
  installment_number integer DEFAULT 1,
  due_date date,
  paid_date date DEFAULT CURRENT_DATE,
  status text NOT NULL DEFAULT 'paid' CHECK (status IN ('paid','partial','pending','overdue')),
  recorded_by uuid REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.loan_repayments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view loan_repayments" ON public.loan_repayments;
CREATE POLICY "Authenticated users can view loan_repayments" ON public.loan_repayments
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert loan_repayments" ON public.loan_repayments;
CREATE POLICY "Authenticated users can insert loan_repayments" ON public.loan_repayments
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

CREATE TABLE IF NOT EXISTS public.repayment_requests (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  loan_id uuid NOT NULL REFERENCES public.loan_applications(id),
  member_id uuid NOT NULL REFERENCES public.members(id),
  amount numeric(15,2) NOT NULL,
  payment_method text DEFAULT 'cash',
  proof_url text DEFAULT '',
  reference text DEFAULT '',
  notes text DEFAULT '',
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  requested_by uuid REFERENCES public.profiles(id),
  approved_by uuid REFERENCES public.profiles(id),
  approval_notes text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.repayment_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view repayment_requests" ON public.repayment_requests;
CREATE POLICY "Authenticated users can view repayment_requests" ON public.repayment_requests
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert repayment_requests" ON public.repayment_requests;
CREATE POLICY "Authenticated users can insert repayment_requests" ON public.repayment_requests
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update repayment_requests" ON public.repayment_requests;
CREATE POLICY "Authenticated users can update repayment_requests" ON public.repayment_requests
  FOR UPDATE USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 8. LOAN REPAYMENT SCHEDULE
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.loan_schedule (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  loan_id uuid NOT NULL REFERENCES public.loan_applications(id) ON DELETE CASCADE,
  installment_number integer NOT NULL,
  due_date date NOT NULL,
  principal numeric(15,2) NOT NULL DEFAULT 0,
  interest numeric(15,2) NOT NULL DEFAULT 0,
  total_due numeric(15,2) NOT NULL DEFAULT 0,
  amount_paid numeric(15,2) NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','paid','partial','overdue')),
  paid_date date,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.loan_schedule ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can manage loan_schedule" ON public.loan_schedule;
CREATE POLICY "Authenticated users can manage loan_schedule" ON public.loan_schedule
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 9. FINANCE — INCOME & EXPENSES
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.finance_transactions (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  transaction_id text NOT NULL UNIQUE,
  type text NOT NULL CHECK (type IN ('income','expense')),
  category text NOT NULL DEFAULT '',
  description text NOT NULL DEFAULT '',
  amount numeric(15,2) NOT NULL,
  payment_method text DEFAULT 'cash',
  reference text DEFAULT '',
  branch_id uuid REFERENCES public.branches(id),
  date date NOT NULL DEFAULT CURRENT_DATE,
  recorded_by uuid REFERENCES public.profiles(id),
  approved_by uuid REFERENCES public.profiles(id),
  status text NOT NULL DEFAULT 'recorded' CHECK (status IN ('recorded','approved','voided')),
  receipt_url text DEFAULT '',
  notes text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.finance_transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view finance_transactions" ON public.finance_transactions;
CREATE POLICY "Authenticated users can view finance_transactions" ON public.finance_transactions
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert finance_transactions" ON public.finance_transactions;
CREATE POLICY "Authenticated users can insert finance_transactions" ON public.finance_transactions
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update finance_transactions" ON public.finance_transactions;
CREATE POLICY "Authenticated users can update finance_transactions" ON public.finance_transactions
  FOR UPDATE USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 10. FUND REQUESTS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.fund_requests (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  request_id text NOT NULL UNIQUE,
  branch_id uuid REFERENCES public.branches(id),
  requested_by uuid NOT NULL REFERENCES public.profiles(id),
  amount numeric(15,2) NOT NULL,
  purpose text NOT NULL DEFAULT '',
  category text NOT NULL DEFAULT '',
  urgency text DEFAULT 'normal' CHECK (urgency IN ('low','normal','high','critical')),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','disbursed')),
  reviewed_by uuid REFERENCES public.profiles(id),
  review_date timestamptz,
  review_notes text DEFAULT '',
  disbursed_date date,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.fund_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view fund_requests" ON public.fund_requests;
CREATE POLICY "Authenticated users can view fund_requests" ON public.fund_requests
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert fund_requests" ON public.fund_requests;
CREATE POLICY "Authenticated users can insert fund_requests" ON public.fund_requests
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update fund_requests" ON public.fund_requests;
CREATE POLICY "Authenticated users can update fund_requests" ON public.fund_requests
  FOR UPDATE USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 11. STAFF
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.staff (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  profile_id uuid REFERENCES public.profiles(id),
  staff_id text NOT NULL UNIQUE,
  first_name text NOT NULL,
  last_name text NOT NULL,
  gender text DEFAULT '',
  date_of_birth date,
  phone text NOT NULL DEFAULT '',
  email text NOT NULL DEFAULT '',
  address text DEFAULT '',
  branch_id uuid REFERENCES public.branches(id),
  job_role text NOT NULL DEFAULT '',
  department text DEFAULT '',
  date_joined date NOT NULL DEFAULT CURRENT_DATE,
  employment_status text NOT NULL DEFAULT 'active' CHECK (employment_status IN ('active','suspended','resigned','terminated')),
  employment_type text DEFAULT 'full_time' CHECK (employment_type IN ('full_time','part_time','contract')),
  basic_salary numeric(15,2) DEFAULT 0,
  housing_allowance numeric(15,2) DEFAULT 0,
  transport_allowance numeric(15,2) DEFAULT 0,
  other_allowances numeric(15,2) DEFAULT 0,
  is_cooperative_member boolean NOT NULL DEFAULT false,
  cooperative_savings_rate numeric(5,2) DEFAULT 0,
  cooperative_savings_amount numeric(15,2) DEFAULT 7000,
  loan_repayment_amount numeric(15,2) DEFAULT 0,
  photo_url text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.staff ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view staff" ON public.staff;
CREATE POLICY "Authenticated users can view staff" ON public.staff
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert staff" ON public.staff;
CREATE POLICY "Authenticated users can insert staff" ON public.staff
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update staff" ON public.staff;
CREATE POLICY "Authenticated users can update staff" ON public.staff
  FOR UPDATE USING (auth.role() = 'authenticated');

-- FKs to public.staff are added here, after the staff table exists.
-- This lets the whole file run on a brand-new project.
DO $staff_fk$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'branch_assignments' AND column_name = 'staff_id'
  ) AND NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'branch_assignments_staff_id_fkey'
      AND conrelid = 'public.branch_assignments'::regclass
  ) THEN
    ALTER TABLE public.branch_assignments
      ADD CONSTRAINT branch_assignments_staff_id_fkey
      FOREIGN KEY (staff_id) REFERENCES public.staff(id) ON DELETE CASCADE;
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'loan_applications' AND column_name = 'guarantor1_staff_id'
  ) AND NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'loan_applications_guarantor1_staff_id_fkey'
      AND conrelid = 'public.loan_applications'::regclass
  ) THEN
    ALTER TABLE public.loan_applications
      ADD CONSTRAINT loan_applications_guarantor1_staff_id_fkey
      FOREIGN KEY (guarantor1_staff_id) REFERENCES public.staff(id);
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'loan_applications' AND column_name = 'guarantor2_staff_id'
  ) AND NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'loan_applications_guarantor2_staff_id_fkey'
      AND conrelid = 'public.loan_applications'::regclass
  ) THEN
    ALTER TABLE public.loan_applications
      ADD CONSTRAINT loan_applications_guarantor2_staff_id_fkey
      FOREIGN KEY (guarantor2_staff_id) REFERENCES public.staff(id);
  END IF;
END $staff_fk$;

-- ────────────────────────────────────────────
-- SALARY DEDUCTIONS (savings + loan repayments)
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.salary_deductions (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  staff_id uuid NOT NULL REFERENCES public.staff(id) ON DELETE CASCADE,
  member_id uuid REFERENCES public.members(id),
  deduction_type text NOT NULL CHECK (deduction_type IN ('savings','loan_repayment')),
  amount numeric(15,2) NOT NULL,
  month date NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','processed','failed','cancelled')),
  processed_by uuid REFERENCES public.profiles(id),
  processed_at timestamptz,
  reference text DEFAULT '',
  notes text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.salary_deductions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view salary_deductions" ON public.salary_deductions;
CREATE POLICY "Authenticated users can view salary_deductions" ON public.salary_deductions
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "HR and admins can manage salary_deductions" ON public.salary_deductions;
CREATE POLICY "HR and admins can manage salary_deductions" ON public.salary_deductions
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 12. LEAVE REQUESTS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.leave_requests (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  staff_id uuid NOT NULL REFERENCES public.staff(id),
  leave_type text NOT NULL DEFAULT 'annual' CHECK (leave_type IN ('annual','sick','maternity','paternity','compassionate','unpaid','study')),
  start_date date NOT NULL,
  end_date date NOT NULL,
  days integer NOT NULL DEFAULT 1,
  reason text DEFAULT '',
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','cancelled')),
  approved_by uuid REFERENCES public.profiles(id),
  approval_date timestamptz,
  notes text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.leave_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can manage leave_requests" ON public.leave_requests;
CREATE POLICY "Authenticated users can manage leave_requests" ON public.leave_requests
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 13. ATTENDANCE
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.attendance (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  staff_id uuid NOT NULL REFERENCES public.staff(id),
  date date NOT NULL DEFAULT CURRENT_DATE,
  clock_in timestamptz,
  clock_out timestamptz,
  status text NOT NULL DEFAULT 'present' CHECK (status IN ('present','absent','late','half_day','leave')),
  notes text DEFAULT '',
  branch_id uuid REFERENCES public.branches(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(staff_id, date)
);

ALTER TABLE public.attendance ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can manage attendance" ON public.attendance;
CREATE POLICY "Authenticated users can manage attendance" ON public.attendance
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 14. MESSAGES (internal messaging)
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.messages (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  sender_id uuid NOT NULL REFERENCES public.profiles(id),
  recipient_id uuid REFERENCES public.profiles(id),
  subject text NOT NULL DEFAULT '',
  body text NOT NULL DEFAULT '',
  is_read boolean NOT NULL DEFAULT false,
  folder text NOT NULL DEFAULT 'inbox' CHECK (folder IN ('inbox','sent','drafts','trash')),
  parent_id uuid REFERENCES public.messages(id),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their messages" ON public.messages;
CREATE POLICY "Users can view their messages" ON public.messages
  FOR SELECT USING (auth.uid() = sender_id OR auth.uid() = recipient_id);

DROP POLICY IF EXISTS "Users can send messages" ON public.messages;
CREATE POLICY "Users can send messages" ON public.messages
  FOR INSERT WITH CHECK (auth.uid() = sender_id);

DROP POLICY IF EXISTS "Users can update their messages" ON public.messages;
CREATE POLICY "Users can update their messages" ON public.messages
  FOR UPDATE USING (auth.uid() = sender_id OR auth.uid() = recipient_id);

-- ────────────────────────────────────────────
-- 15. SMS LOG
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.sms_log (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  sent_by uuid NOT NULL REFERENCES public.profiles(id),
  recipients text NOT NULL DEFAULT '',  -- comma-separated or 'all_members', 'branch:xxx'
  message text NOT NULL DEFAULT '',
  recipient_count integer DEFAULT 0,
  status text NOT NULL DEFAULT 'sent' CHECK (status IN ('sent','failed','pending')),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.sms_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can manage sms_log" ON public.sms_log;
CREATE POLICY "Authenticated users can manage sms_log" ON public.sms_log
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 16. AUDIT LOG
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.audit_log (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid REFERENCES public.profiles(id),
  action text NOT NULL,
  entity_type text NOT NULL DEFAULT '',
  entity_id text DEFAULT '',
  details jsonb DEFAULT '{}',
  ip_address text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view audit_log" ON public.audit_log;
CREATE POLICY "Authenticated users can view audit_log" ON public.audit_log
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert audit_log" ON public.audit_log;
CREATE POLICY "Authenticated users can insert audit_log" ON public.audit_log
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 17. ORGANIZATION SETTINGS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.org_settings (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  key text NOT NULL UNIQUE,
  value jsonb NOT NULL DEFAULT '{}',
  updated_by uuid REFERENCES public.profiles(id),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.org_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view org_settings" ON public.org_settings;
CREATE POLICY "Authenticated users can view org_settings" ON public.org_settings
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can manage org_settings" ON public.org_settings;
CREATE POLICY "Authenticated users can manage org_settings" ON public.org_settings
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 18. NOTIFICATION PREFERENCES
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.notification_preferences (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE UNIQUE,
  email_notifications boolean NOT NULL DEFAULT true,
  sms_notifications boolean NOT NULL DEFAULT false,
  push_notifications boolean NOT NULL DEFAULT true,
  loan_alerts boolean NOT NULL DEFAULT true,
  deposit_alerts boolean NOT NULL DEFAULT true,
  system_alerts boolean NOT NULL DEFAULT true,
  marketing boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.notification_preferences ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can manage their notification preferences" ON public.notification_preferences;
CREATE POLICY "Users can manage their notification preferences" ON public.notification_preferences
  FOR ALL USING (auth.uid() = user_id);

-- ────────────────────────────────────────────
-- 19. IN-APP NOTIFICATIONS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.notifications (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  title text NOT NULL,
  body text NOT NULL DEFAULT '',
  type text NOT NULL DEFAULT 'info' CHECK (type IN ('info','warning','success','error')),
  link text DEFAULT '',
  is_read boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their notifications" ON public.notifications;
CREATE POLICY "Users can view their notifications" ON public.notifications
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Authenticated users can insert notifications" ON public.notifications;
CREATE POLICY "Authenticated users can insert notifications" ON public.notifications
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Users can update their notifications" ON public.notifications;
CREATE POLICY "Users can update their notifications" ON public.notifications
  FOR UPDATE USING (auth.uid() = user_id);

-- ────────────────────────────────────────────
-- 20. HELPER FUNCTIONS
-- ────────────────────────────────────────────
-- NOTE: PL/pgSQL functions are in a separate file: supabase/functions.sql
-- Run that file AFTER this schema file in the Supabase SQL Editor.

-- ────────────────────────────────────────────
-- 20b. PROFILES TABLE — allow super_admin to read all profiles
-- ────────────────────────────────────────────
-- Drop old restrictive policies
DROP POLICY IF EXISTS "Users can view own profile" ON public.profiles;
DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
DROP POLICY IF EXISTS "Users can insert own profile" ON public.profiles;

-- New policies: authenticated users can read all profiles, but only update own
DROP POLICY IF EXISTS "Authenticated users can view profiles" ON public.profiles;
CREATE POLICY "Authenticated users can view profiles"
  ON public.profiles FOR SELECT
  USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile"
  ON public.profiles FOR UPDATE
  USING (auth.uid() = id);

DROP POLICY IF EXISTS "Users can insert own profile" ON public.profiles;
CREATE POLICY "Users can insert own profile"
  ON public.profiles FOR INSERT
  WITH CHECK (auth.uid() = id);

-- Super admin can update any profile (for role assignments)
DROP POLICY IF EXISTS "Super admin can update any profile" ON public.profiles;
CREATE POLICY "Super admin can update any profile"
  ON public.profiles FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'super_admin'
    )
  );

-- HR manager can update profiles so staff edits (phone, branch, name) sync to dashboards
DROP POLICY IF EXISTS "HR manager can update any profile" ON public.profiles;
CREATE POLICY "HR manager can update any profile"
  ON public.profiles FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.role = 'hr_manager'
    )
  );

-- ────────────────────────────────────────────
-- 21. INDEXES
-- ────────────────────────────────────────────
CREATE INDEX IF NOT EXISTS idx_members_branch ON public.members(branch_id);
CREATE INDEX IF NOT EXISTS idx_members_status ON public.members(status);
CREATE INDEX IF NOT EXISTS idx_members_member_id ON public.members(member_id);
CREATE INDEX IF NOT EXISTS idx_savings_member ON public.savings_accounts(member_id);

-- ────────────────────────────────────────────
-- 28. DOCUMENTS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.documents (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  owner_type text NOT NULL CHECK (owner_type IN ('member','staff')),
  owner_id uuid NOT NULL,
  document_type text NOT NULL DEFAULT 'other' CHECK (document_type IN ('id_card','contract','resume','guarantor_form','loan_agreement','certificate','passport','other')),
  name text NOT NULL DEFAULT '',
  file_url text NOT NULL DEFAULT '',
  file_size bigint DEFAULT 0,
  mime_type text DEFAULT '',
  uploaded_by uuid REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.documents ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view documents" ON public.documents;
CREATE POLICY "Authenticated users can view documents" ON public.documents
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert documents" ON public.documents;
CREATE POLICY "Authenticated users can insert documents" ON public.documents
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can delete documents" ON public.documents;
CREATE POLICY "Authenticated users can delete documents" ON public.documents
  FOR DELETE USING (auth.role() = 'authenticated');

CREATE INDEX IF NOT EXISTS idx_documents_owner ON public.documents(owner_type, owner_id);
CREATE INDEX IF NOT EXISTS idx_savings_txn_account ON public.savings_transactions(account_id);
CREATE INDEX IF NOT EXISTS idx_savings_txn_member ON public.savings_transactions(member_id);
CREATE INDEX IF NOT EXISTS idx_loans_member ON public.loan_applications(member_id);
CREATE INDEX IF NOT EXISTS idx_loans_status ON public.loan_applications(status);
CREATE INDEX IF NOT EXISTS idx_loan_repayments_loan ON public.loan_repayments(loan_id);
CREATE INDEX IF NOT EXISTS idx_finance_type ON public.finance_transactions(type);
CREATE INDEX IF NOT EXISTS idx_finance_date ON public.finance_transactions(date);
CREATE INDEX IF NOT EXISTS idx_staff_branch ON public.staff(branch_id);
CREATE INDEX IF NOT EXISTS idx_audit_user ON public.audit_log(user_id);
CREATE INDEX IF NOT EXISTS idx_audit_created ON public.audit_log(created_at);
CREATE INDEX IF NOT EXISTS idx_messages_recipient ON public.messages(recipient_id);
CREATE INDEX IF NOT EXISTS idx_messages_sender ON public.messages(sender_id);

-- ────────────────────────────────────────────
-- 22. SCHEMA MIGRATIONS — Additional columns
-- ────────────────────────────────────────────
-- Signature URL for loan applications
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS signature_url text DEFAULT '';
-- Father name for loan applications
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS father_name text DEFAULT '';
-- Group ref for loan applications
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS group_id uuid REFERENCES public.groups(id);
-- Guarantor staff directory + approval workflow
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor1_staff_id uuid REFERENCES public.staff(id);
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor1_email text DEFAULT '';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor1_phone text DEFAULT '';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor1_eligibility text DEFAULT 'not_eligible';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor1_approval_status text DEFAULT 'pending';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor1_approval_note text DEFAULT '';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor1_approved_at timestamptz;
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor2_staff_id uuid REFERENCES public.staff(id);
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor2_email text DEFAULT '';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor2_phone text DEFAULT '';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor2_eligibility text DEFAULT 'not_eligible';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor2_approval_status text DEFAULT 'pending';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor2_approval_note text DEFAULT '';
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS guarantor2_approved_at timestamptz;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'loan_applications_guarantor1_approval_status_check'
      AND conrelid = 'public.loan_applications'::regclass
  ) THEN
    ALTER TABLE public.loan_applications
      ADD CONSTRAINT loan_applications_guarantor1_approval_status_check
      CHECK (guarantor1_approval_status IN ('pending','approved','rejected'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'loan_applications_guarantor2_approval_status_check'
      AND conrelid = 'public.loan_applications'::regclass
  ) THEN
    ALTER TABLE public.loan_applications
      ADD CONSTRAINT loan_applications_guarantor2_approval_status_check
      CHECK (guarantor2_approval_status IN ('pending','approved','rejected'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'loan_applications_guarantor1_eligibility_check'
      AND conrelid = 'public.loan_applications'::regclass
  ) THEN
    ALTER TABLE public.loan_applications
      ADD CONSTRAINT loan_applications_guarantor1_eligibility_check
      CHECK (guarantor1_eligibility IN ('eligible','not_eligible'));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'loan_applications_guarantor2_eligibility_check'
      AND conrelid = 'public.loan_applications'::regclass
  ) THEN
    ALTER TABLE public.loan_applications
      ADD CONSTRAINT loan_applications_guarantor2_eligibility_check
      CHECK (guarantor2_eligibility IN ('eligible','not_eligible'));
  END IF;
END
$$;

-- Document URL for fund requests
ALTER TABLE public.fund_requests ADD COLUMN IF NOT EXISTS document_url text DEFAULT '';
-- Justification for fund requests
ALTER TABLE public.fund_requests ADD COLUMN IF NOT EXISTS justification text DEFAULT '';

-- Monthly repayment amount for cooperative loans
ALTER TABLE public.loan_applications ADD COLUMN IF NOT EXISTS monthly_repayment_amount numeric(15,2) DEFAULT 0;

-- Avatar URL for profile photos
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS avatar_url text DEFAULT '';

-- Staff guarantor eligibility (set by backend rules only)
ALTER TABLE public.staff ADD COLUMN IF NOT EXISTS guarantor_eligible boolean NOT NULL DEFAULT false;

-- Manual "months saved" override used for cooperative loan eligibility.
-- NULL = derived from savings transaction history via count_savings_months.
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS savings_months integer;
ALTER TABLE public.staff ADD COLUMN IF NOT EXISTS savings_months integer;

-- ────────────────────────────────────────────
-- 24. MONTHLY PAYMENT TRACKING (booklet-to-digital workflow)
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.monthly_payments (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  member_id uuid NOT NULL REFERENCES public.members(id),
  group_id uuid REFERENCES public.groups(id),
  branch_id uuid REFERENCES public.branches(id),
  loan_id uuid REFERENCES public.loan_applications(id),
  month_number integer NOT NULL CHECK (month_number BETWEEN 1 AND 12),
  year integer NOT NULL,
  amount_due numeric(15,2) NOT NULL DEFAULT 0,
  amount_paid numeric(15,2) NOT NULL DEFAULT 0,
  outstanding numeric(15,2) NOT NULL DEFAULT 0,
  payment_method text DEFAULT 'cash' CHECK (payment_method IN ('cash','bank_transfer','mobile_money','cheque')),
  payment_date date,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','paid','partial','overdue','missed')),
  booklet_reference text DEFAULT '',      -- reference from physical booklet
  notes text DEFAULT '',
  recorded_by uuid REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(member_id, loan_id, year, month_number)
);

ALTER TABLE public.monthly_payments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view monthly_payments" ON public.monthly_payments;
CREATE POLICY "Authenticated users can view monthly_payments" ON public.monthly_payments
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can insert monthly_payments" ON public.monthly_payments;
CREATE POLICY "Authenticated users can insert monthly_payments" ON public.monthly_payments
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can update monthly_payments" ON public.monthly_payments;
CREATE POLICY "Authenticated users can update monthly_payments" ON public.monthly_payments
  FOR UPDATE USING (auth.role() = 'authenticated');

CREATE INDEX IF NOT EXISTS idx_monthly_payments_member ON public.monthly_payments(member_id);
CREATE INDEX IF NOT EXISTS idx_monthly_payments_group ON public.monthly_payments(group_id);
CREATE INDEX IF NOT EXISTS idx_monthly_payments_branch ON public.monthly_payments(branch_id);
CREATE INDEX IF NOT EXISTS idx_monthly_payments_month ON public.monthly_payments(year, month_number);
CREATE INDEX IF NOT EXISTS idx_monthly_payments_loan ON public.monthly_payments(loan_id);

-- Keep old weekly_payments table for backward compatibility during migration
-- New code should use monthly_payments exclusively

-- ────────────────────────────────────────────
-- 25. SAVINGS WITHDRAWALS TABLE (cooperative module)
-- ────────────────────────────────────────────
-- Withdrawals are already handled in savings_transactions with type='withdrawal'
-- No additional table needed, but add a withdrawal_reason field
ALTER TABLE public.savings_transactions ADD COLUMN IF NOT EXISTS withdrawal_reason text DEFAULT '';
ALTER TABLE public.savings_transactions ADD COLUMN IF NOT EXISTS savings_month date;

-- ────────────────────────────────────────────
-- 26. LOAN RULES & REGULATIONS
-- ────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.loan_rules (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  title text NOT NULL,
  content text NOT NULL,
  category text NOT NULL DEFAULT 'general' CHECK (category IN ('general','cooperative','external','staff')),
  display_order integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.loan_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view loan_rules" ON public.loan_rules;
CREATE POLICY "Authenticated users can view loan_rules" ON public.loan_rules
  FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated users can manage loan_rules" ON public.loan_rules;
CREATE POLICY "Authenticated users can manage loan_rules" ON public.loan_rules
  FOR ALL USING (auth.role() = 'authenticated');

-- ────────────────────────────────────────────
-- 27. STORAGE BUCKETS (run in Supabase dashboard or via API)
-- ────────────────────────────────────────────
-- INSERT INTO storage.buckets (id, name, public) VALUES ('documents', 'documents', true) ON CONFLICT DO NOTHING;

-- ────────────────────────────────────────────
-- 28. DELETE MEMBER CASCADING FUNCTION
-- ────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.delete_member(p_member_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- Delete child records that block deletion (no ON DELETE CASCADE)
  DELETE FROM public.monthly_payments WHERE member_id = p_member_id;
  DELETE FROM public.salary_deductions WHERE member_id = p_member_id;
  DELETE FROM public.repayment_requests WHERE member_id = p_member_id;
  DELETE FROM public.loan_repayments WHERE member_id = p_member_id;
  DELETE FROM public.loan_applications WHERE member_id = p_member_id;
  DELETE FROM public.savings_transactions WHERE member_id = p_member_id;

  -- Nullify group references that point to this member
  UPDATE public.groups SET leader_id = NULL WHERE leader_id = p_member_id;
  UPDATE public.groups SET secretary_id = NULL WHERE secretary_id = p_member_id;

  -- These cascade automatically (ON DELETE CASCADE):
  -- group_members, savings_accounts

  -- Delete the member
  DELETE FROM public.members WHERE id = p_member_id;
END;
$$;
