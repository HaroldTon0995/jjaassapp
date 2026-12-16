-- ============================================================================
-- JJAASS Water Market: Real-Time Driver GPS Locations & Live ETA
-- Run this script in the Supabase SQL Editor.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.driver_locations (
  driver_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  driver_name TEXT NOT NULL DEFAULT '',
  lat DOUBLE PRECISION NOT NULL,
  lng DOUBLE PRECISION NOT NULL,
  heading DOUBLE PRECISION NOT NULL DEFAULT 0,
  speed DOUBLE PRECISION NOT NULL DEFAULT 0,
  is_online BOOLEAN NOT NULL DEFAULT true,
  active_order_id TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.driver_locations
  ADD COLUMN IF NOT EXISTS driver_name TEXT NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS heading DOUBLE PRECISION NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS speed DOUBLE PRECISION NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_online BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS active_order_id TEXT,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS idx_driver_locations_online
  ON public.driver_locations (is_online, updated_at DESC);

ALTER TABLE public.driver_locations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "driver_locations_select_authorized" ON public.driver_locations;
CREATE POLICY "driver_locations_select_authorized"
  ON public.driver_locations FOR SELECT
  TO authenticated
  USING (
    auth.uid()::text = driver_id::text
    OR public.is_admin()
    OR EXISTS (
      SELECT 1
      FROM public.orders o
      WHERE o."driverId"::text = driver_locations.driver_id::text
        AND o."customerId"::text = auth.uid()::text
        AND o."orderStatus" IN ('assigned', 'onDelivery')
    )
  );

DROP POLICY IF EXISTS "driver_locations_insert_own" ON public.driver_locations;
CREATE POLICY "driver_locations_insert_own"
  ON public.driver_locations FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid()::text = driver_id::text);

DROP POLICY IF EXISTS "driver_locations_update_own" ON public.driver_locations;
CREATE POLICY "driver_locations_update_own"
  ON public.driver_locations FOR UPDATE
  TO authenticated
  USING (auth.uid()::text = driver_id::text)
  WITH CHECK (auth.uid()::text = driver_id::text);

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.driver_locations;
EXCEPTION
  WHEN duplicate_object THEN NULL;
  WHEN undefined_object THEN NULL;
END $$;
