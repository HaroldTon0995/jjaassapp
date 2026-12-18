// Supabase Edge Function: xendit-webhook
// Handles asynchronous Xendit refund & void callbacks:
// - refund.succeeded / refund.failed (Unified Refunds API)
// - ewallet.voided / ewallet.refund.succeeded / ewallet.refund.failed (E-Wallets API)
//
// Configure in Xendit Dashboard -> Settings -> Webhooks:
//   URL: https://<project-ref>.supabase.co/functions/v1/xendit-webhook
//   Optional secret: set XENDIT_WEBHOOK_TOKEN in Supabase Secrets to match Xendit's Webhook Verification Token.

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-callback-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function appendDeliveryNote(existing: string | null | undefined, entry: string): string {
  const base = String(existing ?? "").trim();
  const addition = entry.trim();
  if (!addition) return base;
  if (base.includes(addition)) return base;
  return base ? `${base} | ${addition}` : addition;
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const expectedToken = (Deno.env.get("XENDIT_WEBHOOK_TOKEN") ?? "").trim();
    if (expectedToken) {
      const providedToken = (req.headers.get("x-callback-token") ?? "").trim();
      if (providedToken !== expectedToken) {
        return jsonResponse({ error: "Invalid x-callback-token" }, 401);
      }
    }

    const supabaseUrl = (Deno.env.get("SUPABASE_URL") ?? "").trim();
    const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
    if (!supabaseUrl || !serviceKey) {
      return jsonResponse({ error: "Supabase service credentials not configured" }, 500);
    }

    const body = (await req.json()) as Record<string, unknown>;
    const eventName = String(body.event ?? "").toLowerCase();
    const data = ((body.data ?? body) as Record<string, unknown>) || {};

    const refundId = String(data.id ?? "").trim();
    const chargeId = String(data.charge_id ?? "").trim();
    const invoiceId = String(data.invoice_id ?? "").trim();
    const referenceId = String(data.reference_id ?? "").trim();
    const rawStatus = String(data.status ?? "").toUpperCase();
    const failureCode = String(data.failure_code ?? "").trim();

    const isSuccessEvent =
      eventName === "refund.succeeded" ||
      eventName === "ewallet.voided" ||
      eventName === "ewallet.refund.succeeded" ||
      rawStatus === "SUCCEEDED" ||
      rawStatus === "VOIDED" ||
      rawStatus === "COMPLETED";

    const isFailEvent =
      eventName === "refund.failed" ||
      eventName === "ewallet.refund.failed" ||
      rawStatus === "FAILED";

    if (!isSuccessEvent && !isFailEvent) {
      return jsonResponse({ ok: true, ignored: true, event: eventName, status: rawStatus });
    }

    const adminClient = createClient(supabaseUrl, serviceKey);

    let matchedOrder: { id: string; paymentStatus?: string; deliveryNote?: string } | null = null;

    // 1. Match by [XENDIT_REFUND:<id>] tag in deliveryNote
    if (refundId) {
      const { data: rows } = await adminClient
        .from("orders")
        .select('id, "paymentStatus", "deliveryNote"')
        .ilike("deliveryNote", `%[XENDIT_REFUND:${refundId}]%`)
        .limit(1);
      if (rows && rows.length > 0) {
        matchedOrder = rows[0] as { id: string; paymentStatus?: string; deliveryNote?: string };
      }
    }

    // 2. Match by txnId (ewc:... or inv:...)
    if (!matchedOrder && chargeId) {
      const { data: rows } = await adminClient
        .from("orders")
        .select('id, "paymentStatus", "deliveryNote"')
        .or(`"txnId".eq.ewc:${chargeId},"txnId".eq.${chargeId}`)
        .limit(1);
      if (rows && rows.length > 0) {
        matchedOrder = rows[0] as { id: string; paymentStatus?: string; deliveryNote?: string };
      }
    }

    if (!matchedOrder && invoiceId) {
      const { data: rows } = await adminClient
        .from("orders")
        .select('id, "paymentStatus", "deliveryNote"')
        .eq("txnId", `inv:${invoiceId}`)
        .limit(1);
      if (rows && rows.length > 0) {
        matchedOrder = rows[0] as { id: string; paymentStatus?: string; deliveryNote?: string };
      }
    }

    // 3. Match by metadata.order_id or reference_id
    const metaOrderId = String(
      ((data.metadata as Record<string, unknown> | undefined)?.order_id) ?? ""
    ).trim();
    if (!matchedOrder && metaOrderId) {
      const { data: row } = await adminClient
        .from("orders")
        .select('id, "paymentStatus", "deliveryNote"')
        .eq("id", metaOrderId)
        .maybeSingle();
      if (row) {
        matchedOrder = row as { id: string; paymentStatus?: string; deliveryNote?: string };
      }
    }

    if (!matchedOrder && referenceId) {
      const match = referenceId.match(/^refund_([^_]+)_/);
      if (match?.[1]) {
        const { data: rows } = await adminClient
          .from("orders")
          .select('id, "paymentStatus", "deliveryNote"')
          .ilike("id", `%${match[1]}%`)
          .limit(1);
        if (rows && rows.length > 0) {
          matchedOrder = rows[0] as { id: string; paymentStatus?: string; deliveryNote?: string };
        }
      }
    }

    if (!matchedOrder) {
      return jsonResponse({
        ok: true,
        matched: false,
        event: eventName,
        refundId,
      });
    }

    const existingNote = String(matchedOrder.deliveryNote ?? "");
    if (isSuccessEvent) {
      const nextNote = appendDeliveryNote(
        existingNote,
        `Xendit Webhook Confirmed (${rawStatus || eventName}${refundId ? `: ${refundId}` : ""})`
      );
      await adminClient
        .from("orders")
        .update({
          paymentStatus: "Refunded",
          deliveryNote: nextNote,
        })
        .eq("id", matchedOrder.id);

      return jsonResponse({
        ok: true,
        matched: true,
        orderId: matchedOrder.id,
        paymentStatus: "Refunded",
      });
    }

    // Failed refund callback: revert to Refund Pending so Admin can retry or handle manually
    const failNote = appendDeliveryNote(
      existingNote,
      `Xendit Refund Failed${failureCode ? ` (${failureCode})` : ""}`
    );
    await adminClient
      .from("orders")
      .update({
        paymentStatus: "Refund Pending",
        deliveryNote: failNote,
      })
      .eq("id", matchedOrder.id);

    return jsonResponse({
      ok: true,
      matched: true,
      orderId: matchedOrder.id,
      paymentStatus: "Refund Pending",
      failureCode: failureCode || null,
    });
  } catch (err) {
    console.error("xendit-webhook error:", String(err));
    return jsonResponse({ error: String(err) }, 500);
  }
});
