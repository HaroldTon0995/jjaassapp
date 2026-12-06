-- ==============================================================================
-- JJAASS WATER MARKET: AQUABOT AI 20-REQUEST / 24-HOUR RATE LIMIT PER USER
-- Run this in the Supabase SQL Editor (https://supabase.com/dashboard)
-- ==============================================================================

-- 1. Table to track per-user AI request counts in a 24-hour window
CREATE TABLE IF NOT EXISTS public.ai_usage_limits (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  request_count INTEGER NOT NULL DEFAULT 0,
  window_start TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 2. Enable Row Level Security (users can read only their own usage row)
ALTER TABLE public.ai_usage_limits ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "ai_usage_limits_select_own" ON public.ai_usage_limits;
CREATE POLICY "ai_usage_limits_select_own"
  ON public.ai_usage_limits FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

-- 3. Atomic check-and-increment function called by aquabot-chat Edge Function
CREATE OR REPLACE FUNCTION public.check_and_increment_ai_quota(
  target_user_id UUID,
  max_requests INTEGER DEFAULT 20,
  window_hours INTEGER DEFAULT 24
)
RETURNS TABLE (
  allowed BOOLEAN,
  remaining INTEGER,
  retry_after_seconds INTEGER,
  reset_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_now TIMESTAMPTZ := timezone('utc'::text, now());
  v_window INTERVAL := make_interval(hours => GREATEST(1, window_hours));
  v_row public.ai_usage_limits%ROWTYPE;
  v_reset_at TIMESTAMPTZ;
  v_wait_secs INTEGER;
BEGIN
  INSERT INTO public.ai_usage_limits (user_id, request_count, window_start, updated_at)
  VALUES (target_user_id, 0, v_now, v_now)
  ON CONFLICT (user_id) DO NOTHING;

  SELECT * INTO v_row
  FROM public.ai_usage_limits
  WHERE user_id = target_user_id
  FOR UPDATE;

  IF (v_now - v_row.window_start) >= v_window THEN
    v_row.request_count := 1;
    v_row.window_start := v_now;
    v_reset_at := v_now + v_window;

    UPDATE public.ai_usage_limits
    SET request_count = v_row.request_count,
        window_start = v_row.window_start,
        updated_at = v_now
    WHERE user_id = target_user_id;

    RETURN QUERY SELECT
      true,
      GREATEST(0, max_requests - v_row.request_count),
      0,
      v_reset_at;
    RETURN;
  END IF;

  v_reset_at := v_row.window_start + v_window;

  IF v_row.request_count >= max_requests THEN
    v_wait_secs := GREATEST(1, CEIL(EXTRACT(EPOCH FROM (v_reset_at - v_now)))::INTEGER);
    RETURN QUERY SELECT
      false,
      0,
      v_wait_secs,
      v_reset_at;
    RETURN;
  END IF;

  v_row.request_count := v_row.request_count + 1;
  UPDATE public.ai_usage_limits
  SET request_count = v_row.request_count,
      updated_at = v_now
  WHERE user_id = target_user_id;

  RETURN QUERY SELECT
    true,
    GREATEST(0, max_requests - v_row.request_count),
    0,
    v_reset_at;
END;
$$;

REVOKE ALL ON FUNCTION public.check_and_increment_ai_quota(UUID, INTEGER, INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_and_increment_ai_quota(UUID, INTEGER, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.check_and_increment_ai_quota(UUID, INTEGER, INTEGER) TO service_role;
