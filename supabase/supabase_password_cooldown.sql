-- ==============================================================================
-- JJAASS WATER MARKET: 30-DAY PASSWORD UPDATE COOLDOWN
-- Run this in the Supabase SQL Editor (https://supabase.com/dashboard)
-- ==============================================================================

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS password_updated_at TIMESTAMPTZ;

CREATE OR REPLACE FUNCTION public.check_password_update_eligibility()
RETURNS TABLE (
  allowed BOOLEAN,
  remaining_days INTEGER,
  next_allowed_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  last_updated TIMESTAMPTZ;
  unlock_at TIMESTAMPTZ;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;

  SELECT password_updated_at INTO last_updated
  FROM public.profiles
  WHERE id = auth.uid()
  LIMIT 1;

  IF last_updated IS NULL THEN
    RETURN QUERY SELECT true, 0, NULL::TIMESTAMPTZ;
    RETURN;
  END IF;

  unlock_at := last_updated + interval '30 days';
  IF now() >= unlock_at THEN
    RETURN QUERY SELECT true, 0, NULL::TIMESTAMPTZ;
  ELSE
    RETURN QUERY SELECT
      false,
      GREATEST(1, CEIL(EXTRACT(EPOCH FROM (unlock_at - now())) / 86400.0)::INTEGER),
      unlock_at;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.record_password_updated()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;

  UPDATE public.profiles
  SET password_updated_at = now()
  WHERE id = auth.uid();
END;
$$;

REVOKE ALL ON FUNCTION public.check_password_update_eligibility() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.record_password_updated() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_password_update_eligibility() TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_password_updated() TO authenticated;
