-- =========================================================================
-- JJAASS Water Market - Real-Time User Notifications Table (Refunds & Alerts)
-- Run once in Supabase Dashboard -> SQL Editor -> New Query
-- =========================================================================

CREATE TABLE IF NOT EXISTS public.notifications (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    target_role TEXT NOT NULL DEFAULT 'customer',
    title TEXT NOT NULL,
    message TEXT NOT NULL,
    type TEXT NOT NULL DEFAULT 'order_update',
    order_id TEXT,
    is_read BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_created
    ON public.notifications (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_unread
    ON public.notifications (user_id, is_read);

-- Enable Full Replica Identity & Supabase Realtime streaming
ALTER TABLE public.notifications REPLICA IDENTITY FULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'notifications'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
    END IF;
END $$;

-- Row Level Security: users can read & mark read ONLY their own notifications;
-- Admins and backend service_role Edge Functions can insert notifications.
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "notifications_select_own" ON public.notifications;
CREATE POLICY "notifications_select_own"
    ON public.notifications FOR SELECT
    TO authenticated
    USING (
        public.is_admin()
        OR user_id = auth.uid()::text
    );

DROP POLICY IF EXISTS "notifications_update_own" ON public.notifications;
CREATE POLICY "notifications_update_own"
    ON public.notifications FOR UPDATE
    TO authenticated
    USING (
        public.is_admin()
        OR user_id = auth.uid()::text
    )
    WITH CHECK (
        public.is_admin()
        OR user_id = auth.uid()::text
    );

DROP POLICY IF EXISTS "notifications_insert_admin" ON public.notifications;
CREATE POLICY "notifications_insert_admin"
    ON public.notifications FOR INSERT
    TO authenticated
    WITH CHECK (
        public.is_admin()
    );
