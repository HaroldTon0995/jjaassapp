-- ==============================================================================
-- JJAASS WATER MARKET: CUSTOMER REFUND REQUEST & ADMIN REFUND FLOW
-- Allows customers to transition paymentStatus from 'Paid' -> 'Refund Pending'
-- ONLY on their own 'cancelled' order, while blocking any other payment tampering.
-- ==============================================================================

CREATE OR REPLACE FUNCTION public.enforce_order_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  min_catalog_price DOUBLE PRECISION := 0;
  is_free_swap BOOLEAN := false;
  is_collection BOOLEAN := false;
  allow_refund_request BOOLEAN := false;
BEGIN
  -- Allow Admin accounts, backend service_role / secret key (auth.uid() IS NULL), and SQL editor full control
  IF auth.role() = 'service_role'
     OR auth.uid() IS NULL
     OR current_user IN ('service_role', 'postgres', 'supabase_admin')
     OR public.is_admin() THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF COALESCE(NEW.quantity, 0) <= 0 OR COALESCE(NEW."totalAmount", -1) < 0 THEN
      RAISE EXCEPTION 'Invalid order quantity or totalAmount';
    END IF;

    is_free_swap := LOWER(COALESCE(NEW."waterType", '')) LIKE '%swap%';
    is_collection := COALESCE((to_jsonb(NEW)->>'isCollectionJob')::boolean, false);

    IF NOT is_free_swap AND NOT is_collection THEN
      SELECT COALESCE(MIN(price), 30) INTO min_catalog_price
      FROM public.inventory
      WHERE is_active = true AND price > 0;

      IF NEW."totalAmount" < min_catalog_price THEN
        RAISE EXCEPTION 'Order totalAmount (%) is below minimum catalog price (%)', NEW."totalAmount", min_catalog_price;
      END IF;
    END IF;

    -- Force initial statuses server-side so customers cannot forge Paid/Completed on insert
    NEW."customerId" := auth.uid()::text;
    NEW."orderStatus" := 'pending';
    NEW."paymentStatus" := 'Pending';
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    -- Drivers may update assigned/accepted delivery progress & COD payment status
    IF public.is_driver() THEN
      NEW."totalAmount" := OLD."totalAmount";
      NEW."pricePerUnit" := OLD."pricePerUnit";
      NEW.quantity := OLD.quantity;
      NEW."customerId" := OLD."customerId";
      RETURN NEW;
    END IF;

    -- Customers can only update delivery info, cancel their own pending order,
    -- or request a refund on their own cancelled Paid order.
    NEW."totalAmount" := OLD."totalAmount";
    NEW."pricePerUnit" := OLD."pricePerUnit";
    NEW.quantity := OLD.quantity;
    NEW."customerId" := OLD."customerId";
    NEW."driverId" := OLD."driverId";

    allow_refund_request := (
      OLD."orderStatus" = 'cancelled'
      AND NEW."orderStatus" = 'cancelled'
      AND OLD."paymentStatus" = 'Paid'
      AND NEW."paymentStatus" = 'Refund Pending'
    );

    IF NEW."orderStatus" IS DISTINCT FROM OLD."orderStatus" THEN
      IF NOT (OLD."orderStatus" = 'pending' AND NEW."orderStatus" = 'cancelled') THEN
        RAISE EXCEPTION 'Customers can only cancel pending orders';
      END IF;
      -- Automatically move Paid orders to Refund Pending when cancelled by customer
      IF OLD."paymentStatus" = 'Paid' THEN
        NEW."paymentStatus" := 'Refund Pending';
      ELSE
        NEW."paymentStatus" := OLD."paymentStatus";
      END IF;
    ELSIF NOT allow_refund_request THEN
      NEW."paymentStatus" := OLD."paymentStatus";
    END IF;

    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;
