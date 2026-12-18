-- =========================================================================
-- JJAASS Water Market - Live Chat Timestamp & Realtime RLS Fix
-- Run once in Supabase SQL Editor (Dashboard -> SQL Editor -> New Query)
-- =========================================================================

-- 1. Clamp any existing future-dated chat rows caused by device clock skew
--    so all new server-stamped messages (DEFAULT NOW()) sort at the bottom.
UPDATE public.chat_messages
SET created_at = NOW() - INTERVAL '1 second'
WHERE created_at > NOW();

-- 2. Ensure created_at always defaults to authoritative server time
ALTER TABLE public.chat_messages
  ALTER COLUMN created_at SET DEFAULT NOW();

-- 3. Ensure Full Replica Identity & Realtime Publication
ALTER TABLE public.chat_messages REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'chat_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_messages;
  END IF;
END $$;

-- 4. Update SELECT and UPDATE RLS policies to also match conversation_id
--    so Supabase Realtime postgres_changes never drops live messages
--    for Customers or Drivers on support_<uid> or direct_<cust>_<driver>.
DO $$
BEGIN
  IF to_regclass('public.chat_messages') IS NOT NULL THEN
    ALTER TABLE public.chat_messages ENABLE ROW LEVEL SECURITY;

    DROP POLICY IF EXISTS "chat_messages_select_participants" ON public.chat_messages;
    CREATE POLICY "chat_messages_select_participants"
      ON public.chat_messages FOR SELECT
      TO authenticated
      USING (
        public.is_admin()
        OR sender_id = auth.uid()::text
        OR receiver_id = auth.uid()::text
        OR receiver_id IS NULL
        OR receiver_id = ''
        OR conversation_id = ('support_' || auth.uid()::text)
        OR conversation_id LIKE ('direct_' || auth.uid()::text || '_%')
        OR conversation_id LIKE ('direct_%_' || auth.uid()::text)
      );

    DROP POLICY IF EXISTS "chat_messages_update_participants" ON public.chat_messages;
    CREATE POLICY "chat_messages_update_participants"
      ON public.chat_messages FOR UPDATE
      TO authenticated
      USING (
        public.is_admin()
        OR sender_id = auth.uid()::text
        OR receiver_id = auth.uid()::text
        OR receiver_id IS NULL
        OR receiver_id = ''
        OR conversation_id = ('support_' || auth.uid()::text)
        OR conversation_id LIKE ('direct_' || auth.uid()::text || '_%')
        OR conversation_id LIKE ('direct_%_' || auth.uid()::text)
      );
  END IF;
END $$;
