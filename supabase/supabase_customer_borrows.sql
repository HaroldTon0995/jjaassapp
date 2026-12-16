-- ============================================================================
-- JJAASS Water Market: Manual Customer Borrowed Gallons Log
-- Run this script in the Supabase SQL Editor.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.customer_borrows (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  customer_name TEXT NOT NULL,
  customer_phone TEXT NOT NULL DEFAULT '',
  delivery_address TEXT NOT NULL DEFAULT '',
  slim_qty INTEGER NOT NULL DEFAULT 0 CHECK (slim_qty >= 0),
  round_qty INTEGER NOT NULL DEFAULT 0 CHECK (round_qty >= 0),
  notes TEXT NOT NULL DEFAULT '',
  is_returned BOOLEAN NOT NULL DEFAULT false,
  returned_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT customer_borrows_positive_qty CHECK (slim_qty > 0 OR round_qty > 0)
);

CREATE INDEX IF NOT EXISTS idx_customer_borrows_active_created
  ON public.customer_borrows (is_returned, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_customer_borrows_customer_id
  ON public.customer_borrows (customer_id);

ALTER TABLE public.customer_borrows ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "customer_borrows_select_admin_or_own" ON public.customer_borrows;
CREATE POLICY "customer_borrows_select_admin_or_own"
  ON public.customer_borrows FOR SELECT
  TO authenticated
  USING (public.is_admin() OR auth.uid() = customer_id);

DROP POLICY IF EXISTS "customer_borrows_insert_admin" ON public.customer_borrows;
CREATE POLICY "customer_borrows_insert_admin"
  ON public.customer_borrows FOR INSERT
  TO authenticated
  WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "customer_borrows_update_admin" ON public.customer_borrows;
CREATE POLICY "customer_borrows_update_admin"
  ON public.customer_borrows FOR UPDATE
  TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "customer_borrows_delete_admin" ON public.customer_borrows;
CREATE POLICY "customer_borrows_delete_admin"
  ON public.customer_borrows FOR DELETE
  TO authenticated
  USING (public.is_admin());
