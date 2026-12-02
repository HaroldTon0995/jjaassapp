-- ==============================================================================
-- JJAASS WATER MARKET: IMMUTABLE TRANSACTION AUDIT LOGS
-- Automatically records every order & payment lifecycle event (INSERT/UPDATE/DELETE)
-- for Day, Week, Month, and Year auditing in the Admin Panel.
-- ==============================================================================

CREATE TABLE IF NOT EXISTS public.transaction_audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id text NOT NULL,
  txn_id text,
  action text NOT NULL, -- ORDER_PLACED, STATUS_CHANGED, PAYMENT_UPDATED, DRIVER_ASSIGNED, ORDER_CANCELLED, ORDER_DELETED
  actor_id text,
  actor_role text,
  actor_name text,
  customer_name text,
  driver_name text,
  amount double precision DEFAULT 0,
  payment_method text,
  old_status text,
  new_status text,
  old_payment_status text,
  new_payment_status text,
  details jsonb DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_txn_audit_created_at
  ON public.transaction_audit_logs (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_txn_audit_order_id
  ON public.transaction_audit_logs (order_id);

CREATE INDEX IF NOT EXISTS idx_txn_audit_action
  ON public.transaction_audit_logs (action);

ALTER TABLE public.transaction_audit_logs ENABLE ROW LEVEL SECURITY;

-- Only Admins can read transaction audit logs; no client INSERT/UPDATE/DELETE allowed
DROP POLICY IF EXISTS "Admins can read transaction audit logs" ON public.transaction_audit_logs;
CREATE POLICY "Admins can read transaction audit logs"
  ON public.transaction_audit_logs
  FOR SELECT
  TO authenticated
  USING (public.is_admin());

REVOKE INSERT, UPDATE, DELETE ON public.transaction_audit_logs FROM anon, authenticated;
GRANT SELECT ON public.transaction_audit_logs TO authenticated;

-- Trigger function to automatically log every order/payment transaction change
CREATE OR REPLACE FUNCTION public.log_order_transaction_audit()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor_id text;
  v_actor_role text := 'system';
  v_actor_name text := 'System';
  v_action text;
  v_details jsonb;
BEGIN
  v_actor_id := NULLIF(auth.uid()::text, '');

  IF v_actor_id IS NOT NULL THEN
    SELECT
      COALESCE(NULLIF(role, ''), 'customer'),
      COALESCE(NULLIF(name, ''), NULLIF(email, ''), v_actor_id)
    INTO v_actor_role, v_actor_name
    FROM public.profiles
    WHERE id::text = v_actor_id
    LIMIT 1;

    IF v_actor_role IS NULL THEN
      v_actor_role := 'authenticated';
      v_actor_name := v_actor_id;
    END IF;
  ELSIF auth.role() = 'service_role' THEN
    v_actor_role := 'webhook';
    v_actor_name := 'Payment Webhook / Server';
  END IF;

  IF TG_OP = 'INSERT' THEN
    v_action := 'ORDER_PLACED';
    v_details := jsonb_build_object(
      'waterType', NEW."waterType",
      'quantity', NEW.quantity,
      'deliveryAddress', NEW."deliveryAddress"
    );

    INSERT INTO public.transaction_audit_logs (
      order_id, txn_id, action, actor_id, actor_role, actor_name,
      customer_name, driver_name, amount, payment_method,
      old_status, new_status, old_payment_status, new_payment_status, details
    ) VALUES (
      NEW.id, NEW."txnId", v_action, v_actor_id, v_actor_role, v_actor_name,
      NEW."customerName", NEW."driverName", COALESCE(NEW."totalAmount", 0), NEW."paymentMethod",
      NULL, NEW."orderStatus", NULL, NEW."paymentStatus", v_details
    );
    RETURN NEW;
  END IF;

  IF TG_OP = 'DELETE' THEN
    v_action := 'ORDER_DELETED';
    v_details := jsonb_build_object(
      'waterType', OLD."waterType",
      'quantity', OLD.quantity,
      'deliveryAddress', OLD."deliveryAddress"
    );

    INSERT INTO public.transaction_audit_logs (
      order_id, txn_id, action, actor_id, actor_role, actor_name,
      customer_name, driver_name, amount, payment_method,
      old_status, new_status, old_payment_status, new_payment_status, details
    ) VALUES (
      OLD.id, OLD."txnId", v_action, v_actor_id, v_actor_role, v_actor_name,
      OLD."customerName", OLD."driverName", COALESCE(OLD."totalAmount", 0), OLD."paymentMethod",
      OLD."orderStatus", 'deleted', OLD."paymentStatus", OLD."paymentStatus", v_details
    );
    RETURN OLD;
  END IF;

  -- TG_OP = 'UPDATE'
  IF NEW."orderStatus" IS DISTINCT FROM OLD."orderStatus"
     OR NEW."paymentStatus" IS DISTINCT FROM OLD."paymentStatus"
     OR NEW."driverId" IS DISTINCT FROM OLD."driverId" THEN

    IF LOWER(COALESCE(NEW."orderStatus", '')) = 'cancelled'
       AND LOWER(COALESCE(OLD."orderStatus", '')) <> 'cancelled' THEN
      v_action := 'ORDER_CANCELLED';
    ELSIF NEW."paymentStatus" IS DISTINCT FROM OLD."paymentStatus"
          AND NEW."orderStatus" IS NOT DISTINCT FROM OLD."orderStatus" THEN
      v_action := 'PAYMENT_UPDATED';
    ELSIF NEW."driverId" IS DISTINCT FROM OLD."driverId"
          AND NEW."orderStatus" IS NOT DISTINCT FROM OLD."orderStatus" THEN
      v_action := 'DRIVER_ASSIGNED';
    ELSE
      v_action := 'STATUS_CHANGED';
    END IF;

    v_details := jsonb_build_object(
      'waterType', NEW."waterType",
      'quantity', NEW.quantity,
      'oldDriverName', OLD."driverName",
      'newDriverName', NEW."driverName",
      'cancellationReason', to_jsonb(NEW)->>'cancellationReason'
    );

    INSERT INTO public.transaction_audit_logs (
      order_id, txn_id, action, actor_id, actor_role, actor_name,
      customer_name, driver_name, amount, payment_method,
      old_status, new_status, old_payment_status, new_payment_status, details
    ) VALUES (
      NEW.id, NEW."txnId", v_action, v_actor_id, v_actor_role, v_actor_name,
      NEW."customerName", NEW."driverName", COALESCE(NEW."totalAmount", 0), NEW."paymentMethod",
      OLD."orderStatus", NEW."orderStatus", OLD."paymentStatus", NEW."paymentStatus", v_details
    );
  END IF;

  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.orders') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_log_order_transaction_audit ON public.orders;
    CREATE TRIGGER trg_log_order_transaction_audit
      AFTER INSERT OR UPDATE OR DELETE ON public.orders
      FOR EACH ROW
      EXECUTE FUNCTION public.log_order_transaction_audit();
  END IF;
END $$;
