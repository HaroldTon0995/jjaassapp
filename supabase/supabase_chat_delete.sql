-- ==============================================================================
-- JJAASS WATER MARKET: ALLOW PARTICIPANTS & ADMINS TO DELETE CHAT MESSAGES
-- Enables deleting selected messages or clearing a conversation permanently
-- for Admin, Customer, and Driver.
-- ==============================================================================

DO $$
BEGIN
  IF to_regclass('public.chat_messages') IS NOT NULL THEN
    DROP POLICY IF EXISTS "chat_messages_delete_participants" ON public.chat_messages;
    CREATE POLICY "chat_messages_delete_participants"
      ON public.chat_messages
      FOR DELETE
      TO authenticated
      USING (
        public.is_admin()
        OR sender_id = auth.uid()::text
        OR receiver_id = auth.uid()::text
        OR conversation_id LIKE ('direct_' || auth.uid()::text || '_%')
        OR conversation_id LIKE ('direct_%_' || auth.uid()::text)
        OR conversation_id = ('support_' || auth.uid()::text)
      );
  END IF;
END $$;
