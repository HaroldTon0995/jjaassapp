-- ==============================================================================
-- JJAASS WATER MARKET: PROFILE AVATAR PHOTO SUPPORT
-- Run this in the Supabase SQL Editor (https://supabase.com/dashboard)
-- ==============================================================================

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS avatar_url TEXT;
