-- ==============================================================================
-- JJAASS WATER MARKET: USER & PROFILE MANAGEMENT CONFIGURATION
-- Run this in the Supabase SQL Editor (https://supabase.com/dashboard)
-- ==============================================================================

-- 1. Ensure public.profiles table exists with all necessary columns
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  email TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'customer',
  phone TEXT,
  address TEXT,
  created_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 2. Enable Row Level Security (RLS) on profiles
-- Hardened RLS policies and delete_user_by_admin() are defined in supabase_security_hardening.sql
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- Drop legacy permissive policies if present
DROP POLICY IF EXISTS "Allow authenticated read profiles" ON public.profiles;
DROP POLICY IF EXISTS "Allow anon read profiles" ON public.profiles;
DROP POLICY IF EXISTS "Allow insert update profile" ON public.profiles;
DROP POLICY IF EXISTS "Allow anon insert profiles" ON public.profiles;

-- 4. Enable Realtime on profiles table so admin dashboard syncs live without refreshing
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'profiles'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.profiles;
  END IF;
END
$$;

