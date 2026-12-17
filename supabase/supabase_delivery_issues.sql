-- =========================================================================
-- JJAASS Water Market - Delivery Issues & Replacement Claims Schema
-- =========================================================================

CREATE TABLE IF NOT EXISTS public.delivery_issues (
    id TEXT PRIMARY KEY,
    order_id TEXT NOT NULL,
    customer_id TEXT NOT NULL,
    customer_name TEXT NOT NULL,
    customer_phone TEXT,
    issue_type TEXT NOT NULL,
    affected_gallons_count INT NOT NULL DEFAULT 1,
    photo_url TEXT,
    photo_base64 TEXT,
    description TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined', 'redeemed', 'completed')),
    admin_feedback TEXT,
    is_transaction_done BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    resolved_at TIMESTAMPTZ
);

ALTER TABLE public.delivery_issues
    ADD COLUMN IF NOT EXISTS is_transaction_done BOOLEAN NOT NULL DEFAULT false;

DO $$
DECLARE
    chk_name TEXT;
BEGIN
    SELECT con.conname INTO chk_name
    FROM pg_constraint con
    JOIN pg_class rel ON rel.oid = con.conrelid
    JOIN pg_namespace nsp ON nsp.oid = rel.relnamespace
    WHERE nsp.nspname = 'public'
      AND rel.relname = 'delivery_issues'
      AND con.contype = 'c'
      AND pg_get_constraintdef(con.oid) ILIKE '%status%'
    LIMIT 1;
    IF chk_name IS NOT NULL THEN
        EXECUTE format('ALTER TABLE public.delivery_issues DROP CONSTRAINT %I', chk_name);
    END IF;
    ALTER TABLE public.delivery_issues
        ADD CONSTRAINT delivery_issues_status_check
        CHECK (status IN ('pending', 'accepted', 'declined', 'redeemed', 'completed'));
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- Indexes
CREATE INDEX IF NOT EXISTS idx_delivery_issues_order ON public.delivery_issues (order_id);
CREATE INDEX IF NOT EXISTS idx_delivery_issues_customer ON public.delivery_issues (customer_id);
CREATE INDEX IF NOT EXISTS idx_delivery_issues_status ON public.delivery_issues (status);

-- Realtime & Row Level Security (hardened policies are defined in supabase_security_hardening.sql)
ALTER TABLE public.delivery_issues REPLICA IDENTITY FULL;
ALTER TABLE public.delivery_issues ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow all users to read delivery issues" ON public.delivery_issues;
DROP POLICY IF EXISTS "Allow all users to insert delivery issues" ON public.delivery_issues;
DROP POLICY IF EXISTS "Allow all users to update delivery issues" ON public.delivery_issues;
DROP POLICY IF EXISTS "delivery_issues_select_own_or_admin" ON public.delivery_issues;
DROP POLICY IF EXISTS "delivery_issues_insert_own_or_admin" ON public.delivery_issues;
DROP POLICY IF EXISTS "delivery_issues_update_own_or_admin" ON public.delivery_issues;

CREATE POLICY "delivery_issues_select_own_or_admin"
    ON public.delivery_issues FOR SELECT
    TO authenticated
    USING (public.is_admin() OR customer_id = auth.uid()::text);

CREATE POLICY "delivery_issues_insert_own_or_admin"
    ON public.delivery_issues FOR INSERT
    TO authenticated
    WITH CHECK (public.is_admin() OR customer_id = auth.uid()::text);

CREATE POLICY "delivery_issues_update_own_or_admin"
    ON public.delivery_issues FOR UPDATE
    TO authenticated
    USING (public.is_admin() OR customer_id = auth.uid()::text);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND schemaname = 'public' 
        AND tablename = 'delivery_issues'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.delivery_issues;
    END IF;
END $$;
