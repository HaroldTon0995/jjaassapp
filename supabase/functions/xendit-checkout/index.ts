// Supabase Edge Function: xendit-checkout
// Holds XENDIT_SECRET_KEY securely in Supabase Secrets.
// Uses Xendit E-Wallets API (PH_GCASH) directly, with Xendit Invoices API (GCASH) as fallback.

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function getAuthHeader(secretKey: string): string {
  return "Basic " + btoa(`${secretKey}:`);
}

function parseXenditError(status: number, rawText: string): string {
  try {
    const parsed = JSON.parse(rawText);
    const code = parsed?.error_code ? String(parsed.error_code) : "";
    const msg = parsed?.message ? String(parsed.message) : "";
    if (code && msg) return `HTTP ${status} (${code}): ${msg}`;
    if (msg) return `HTTP ${status}: ${msg}`;
    if (code) return `HTTP ${status} (${code})`;
  } catch {
    // Plain text fallback
  }
  const clean = rawText.trim().slice(0, 180);
  return clean ? `HTTP ${status}: ${clean}` : `HTTP ${status}`;
}

function appendDeliveryNote(existing: string | null | undefined, entry: string): string {
  const base = String(existing ?? "").trim();
  const addition = entry.trim();
  if (!addition) return base;
  if (base.includes(addition)) return base;
  return base ? `${base} | ${addition}` : addition;
}

async function insertRefundNotification(
  adminClient: ReturnType<typeof createClient>,
  params: {
    customerId: string;
    orderId: string;
    amount: number;
    confirmed: boolean;
    refundId?: string;
  }
) {
  const uid = params.customerId.trim();
  if (!uid) return;
  const cleanOrder = params.orderId.replace(/[^a-zA-Z0-9_-]/g, "");
  const notifId = params.confirmed
    ? `notif_refund_confirmed_${cleanOrder}`
    : `notif_refund_processing_${cleanOrder}`;
  const amountStr = `₱${Number(params.amount || 0).toFixed(2)}`;
  const refSuffix = params.refundId ? ` (Ref: ${params.refundId})` : "";
  const title = params.confirmed
    ? `GCash Refund Confirmed — ${params.orderId}`
    : `GCash Refund Processing — ${params.orderId}`;
  const message = params.confirmed
    ? `Xendit has confirmed your ${amountStr} refund for order ${params.orderId}${refSuffix}. Please check your GCash balance to confirm that the refund has been credited to your account.`
    : `Xendit is currently processing your ${amountStr} refund for order ${params.orderId}${refSuffix}. We will notify you again as soon as GCash confirms it.`;

  try {
    await adminClient.from("notifications").upsert(
      {
        id: notifId,
        user_id: uid,
        target_role: "customer",
        title,
        message,
        type: params.confirmed ? "refund_confirmed" : "refund_processing",
        order_id: params.orderId,
        is_read: false,
      },
      { onConflict: "id", ignoreDuplicates: true }
    );
  } catch (err) {
    console.error("insertRefundNotification error (non-fatal):", String(err));
  }
}

async function saveOrderTxnIdServerSide(
  supabaseUrl: string,
  orderId: string,
  identifier: string
) {
  const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  if (!serviceKey || !supabaseUrl || !orderId || !identifier) return;
  try {
    const adminClient = createClient(supabaseUrl, serviceKey);
    const { error } = await adminClient
      .from("orders")
      .update({ txnId: identifier.trim() })
      .eq("id", orderId);
    if (error) {
      console.error("saveOrderTxnIdServerSide error:", error.message);
    }
  } catch (err) {
    console.error("saveOrderTxnIdServerSide exception:", String(err));
  }
}

async function markOrderPaidServerSide(
  supabaseUrl: string,
  orderId: string,
  identifier?: string
): Promise<{ updated: boolean; error?: string }> {
  const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  if (!serviceKey || !supabaseUrl || !orderId) {
    return { updated: false, error: "Missing service key or orderId" };
  }
  try {
    const adminClient = createClient(supabaseUrl, serviceKey);
    const updatePayload: Record<string, unknown> = { paymentStatus: "Paid" };
    if (identifier && identifier.trim().length > 0) {
      updatePayload.txnId = identifier.trim();
    }
    const { data, error } = await adminClient
      .from("orders")
      .update(updatePayload)
      .eq("id", orderId)
      .select('id, "paymentStatus"')
      .maybeSingle();
    if (error) {
      console.error("markOrderPaidServerSide error:", error.message);
      return { updated: false, error: error.message };
    }
    const resultingStatus = String(data?.paymentStatus ?? "");
    if (resultingStatus !== "Paid") {
      return {
        updated: false,
        error: `Database kept paymentStatus="${resultingStatus}". Please run supabase_refund_flow.sql in Supabase SQL Editor.`,
      };
    }
    return { updated: true };
  } catch (err) {
    console.error("markOrderPaidServerSide exception:", String(err));
    return { updated: false, error: String(err) };
  }
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ error: "Missing Authorization header" }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const supabaseClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: userData, error: userError } = await supabaseClient.auth.getUser();
    if (userError || !userData?.user) {
      return jsonResponse({ error: "Unauthorized" }, 401);
    }

    const secretKey = (Deno.env.get("XENDIT_SECRET_KEY") ?? "").trim();
    if (!secretKey) {
      return jsonResponse({ error: "XENDIT_SECRET_KEY secret is not configured" }, 500);
    }

    const payload = await req.json();
    const action = String(payload.action ?? "");

    if (action === "initiate") {
      const orderId = String(payload.orderId ?? "");
      const amount = Number(payload.amount ?? 0);
      const role = String(payload.role ?? "customer");
      const successUrl = String(payload.successUrl ?? "");
      const cancelUrl = String(payload.cancelUrl ?? "");

      if (!orderId || amount <= 0) {
        return jsonResponse({ error: "Invalid orderId or amount" }, 400);
      }

      const phpAmount = Number(amount.toFixed(2));

      // 1. Primary: Xendit E-Wallets Charges API (PH_GCASH)
      try {
        const ewalletRes = await fetch("https://api.xendit.co/ewallets/charges", {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: getAuthHeader(secretKey),
          },
          body: JSON.stringify({
            reference_id: `${orderId}_${Date.now()}`,
            currency: "PHP",
            amount: phpAmount,
            checkout_method: "ONE_TIME_PAYMENT",
            channel_code: "PH_GCASH",
            channel_properties: {
              success_redirect_url: successUrl,
              failure_redirect_url: cancelUrl,
            },
            metadata: {
              order_id: orderId,
              role,
            },
          }),
        });

        if (ewalletRes.ok) {
          const ewJson = await ewalletRes.json();
          const chargeId = String(ewJson?.id ?? "");
          const actions = (ewJson?.actions ?? {}) as Record<string, unknown>;
          const checkoutUrl = String(
            actions.mobile_web_checkout_url ??
              actions.desktop_web_checkout_url ??
              actions.mobile_deeplink_checkout_url ??
              ""
          );
          const status = String(ewJson?.status ?? "PENDING");
          if (chargeId && checkoutUrl) {
            const intentId = `ewc:${chargeId}`;
            await saveOrderTxnIdServerSide(supabaseUrl, orderId, intentId);
            return jsonResponse({
              order_id: orderId,
              payment_intent_id: intentId,
              redirect_url: checkoutUrl,
              status,
            });
          }
        } else {
          const ewErr = await ewalletRes.text();
          console.error("Xendit ewallet error:", ewalletRes.status, ewErr);
        }
      } catch (ewEx) {
        console.error("Xendit ewallet exception:", String(ewEx));
        // Fall through to Xendit Invoices API
      }

      // 2. Fallback: Xendit Invoices API (GCASH)
      const invRes = await fetch("https://api.xendit.co/v2/invoices", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: getAuthHeader(secretKey),
        },
        body: JSON.stringify({
          external_id: `${orderId}_${Date.now()}`,
          amount: phpAmount,
          currency: "PHP",
          description: `JJAASS Water Order #${orderId}`,
          payment_methods: ["GCASH"],
          success_redirect_url: successUrl,
          failure_redirect_url: cancelUrl,
          metadata: {
            order_id: orderId,
            role,
          },
        }),
      });

      if (invRes.ok) {
        const invJson = await invRes.json();
        const invoiceId = String(invJson?.id ?? "");
        const invoiceUrl = String(invJson?.invoice_url ?? "");
        const status = String(invJson?.status ?? "PENDING");
        if (invoiceId && invoiceUrl) {
          const intentId = `inv:${invoiceId}`;
          await saveOrderTxnIdServerSide(supabaseUrl, orderId, intentId);
          return jsonResponse({
            order_id: orderId,
            payment_intent_id: intentId,
            redirect_url: invoiceUrl,
            status,
          });
        }
      } else {
        const invErr = await invRes.text();
        console.error("Xendit invoice error:", invRes.status, invErr);
      }

      return jsonResponse({ error: "Xendit GCash session creation failed" }, 502);
    }

    if (action === "check_status") {
      const identifier = String(payload.identifier ?? "");
      const orderId = String(payload.orderId ?? "").trim();
      if (!identifier) {
        return jsonResponse({ paid: false });
      }

      if (identifier.startsWith("ewc:")) {
        const chargeId = identifier.slice(4);
        const res = await fetch(
          `https://api.xendit.co/ewallets/charges/${encodeURIComponent(chargeId)}`,
          {
            headers: {
              Authorization: getAuthHeader(secretKey),
            },
          }
        );
        if (res.ok) {
          const json = await res.json();
          const paid = String(json?.status ?? "").toUpperCase() === "SUCCEEDED";
          let dbUpdated = false;
          let dbError: string | undefined;
          if (paid && orderId) {
            const resUpdate = await markOrderPaidServerSide(supabaseUrl, orderId, identifier);
            dbUpdated = resUpdate.updated;
            dbError = resUpdate.error;
          }
          return jsonResponse({ paid, dbUpdated, ...(dbError ? { dbError } : {}) });
        }
        return jsonResponse({ paid: false });
      }

      if (identifier.startsWith("inv:")) {
        const invoiceId = identifier.slice(4);
        const res = await fetch(
          `https://api.xendit.co/v2/invoices/${encodeURIComponent(invoiceId)}`,
          {
            headers: {
              Authorization: getAuthHeader(secretKey),
            },
          }
        );
        if (res.ok) {
          const json = await res.json();
          const status = String(json?.status ?? "").toUpperCase();
          const paid = status === "PAID" || status === "SETTLED";
          let dbUpdated = false;
          let dbError: string | undefined;
          if (paid && orderId) {
            const resUpdate = await markOrderPaidServerSide(supabaseUrl, orderId, identifier);
            dbUpdated = resUpdate.updated;
            dbError = resUpdate.error;
          }
          return jsonResponse({ paid, dbUpdated, ...(dbError ? { dbError } : {}) });
        }
        return jsonResponse({ paid: false });
      }

      return jsonResponse({ paid: false });
    }

    if (action === "refund") {
      const orderId = String(payload.orderId ?? "").trim();
      if (!orderId) {
        return jsonResponse({ error: "Missing orderId" }, 400);
      }

      const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
      if (!serviceKey) {
        return jsonResponse({ error: "Missing SUPABASE_SERVICE_ROLE_KEY" }, 500);
      }

      const adminClient = createClient(supabaseUrl, serviceKey);
      const { data: profile } = await adminClient
        .from("profiles")
        .select("role")
        .eq("id", userData.user.id)
        .maybeSingle();

      const isAdmin = String(profile?.role ?? "").toLowerCase() === "admin";

      const { data: orderRow, error: orderErr } = await adminClient
        .from("orders")
        .select('id, "customerId", "txnId", "totalAmount", "paymentStatus", "orderStatus", "deliveryNote"')
        .eq("id", orderId)
        .maybeSingle();

      if (orderErr || !orderRow) {
        return jsonResponse({ error: "Order not found" }, 404);
      }

      const isOwner =
        String(orderRow.customerId ?? "").trim() === String(userData.user.id).trim();
      if (!isAdmin && !isOwner) {
        return jsonResponse({ error: "Forbidden: not authorized for this order" }, 403);
      }

      const currentOrderStatus = String(orderRow.orderStatus ?? "").toLowerCase();
      const currentPaymentStatus = String(orderRow.paymentStatus ?? "");

      if (currentPaymentStatus === "Refunded") {
        return jsonResponse({
          refunded: true,
          status: "SUCCEEDED",
          method: "already_refunded",
          message: "Order is already marked as Refunded.",
        });
      }

      if (currentPaymentStatus === "Refund Processing") {
        return jsonResponse({
          refunded: false,
          processing: true,
          status: "PENDING",
          method: "already_processing",
          message: "Refund is already being processed by Xendit.",
        });
      }

      // Strict server-side guard for customer-initiated auto-refunds
      if (!isAdmin) {
        if (currentOrderStatus !== "cancelled") {
          return jsonResponse(
            {
              error: "Only cancelled orders are eligible for customer auto-refund.",
            },
            400
          );
        }
        if (
          currentPaymentStatus !== "Paid" &&
          currentPaymentStatus !== "Refund Pending"
        ) {
          return jsonResponse(
            {
              error: `Order paymentStatus (${currentPaymentStatus}) is not eligible for refund.`,
            },
            400
          );
        }
      }

      const txnId = String(orderRow.txnId ?? "").trim();
      const exactAmount = Number(Number(orderRow.totalAmount ?? 0).toFixed(2));
      const existingNote = String(orderRow.deliveryNote ?? "");
      if (exactAmount <= 0) {
        return jsonResponse({
          refunded: false,
          fallbackRequired: true,
          reason: "Order totalAmount is 0; nothing to refund on Xendit.",
        });
      }

      let chargeId = txnId.startsWith("ewc:")
        ? txnId.slice(4).trim()
        : txnId.startsWith("ewc_")
          ? txnId
          : "";
      let invoiceId = txnId.startsWith("inv:") ? txnId.slice(4).trim() : "";
      let paymentRequestId = txnId.startsWith("pr-") ? txnId : "";
      let paymentId = "";
      let xenditDashboardUrl = chargeId
        ? `https://dashboard.xendit.co/ewallets/charges/${encodeURIComponent(chargeId)}`
        : invoiceId
          ? `https://dashboard.xendit.co/invoices/${encodeURIComponent(invoiceId)}`
          : "https://dashboard.xendit.co/transactions";

      // If paid via Xendit Invoice (inv:...), fetch invoice metadata to resolve underlying charge/payment IDs
      if (invoiceId) {
        try {
          const invRes = await fetch(
            `https://api.xendit.co/v2/invoices/${encodeURIComponent(invoiceId)}`,
            { headers: { Authorization: getAuthHeader(secretKey) } }
          );
          if (invRes.ok) {
            const invJson = await invRes.json();
            const ewcCandidate = String(
              invJson?.ewallet_charge_id ??
                invJson?.payments?.[0]?.ewallet_charge_id ??
                ""
            ).trim();
            const prCandidate = String(
              invJson?.payment_request_id ??
                invJson?.payments?.[0]?.payment_request_id ??
                ""
            ).trim();
            const payCandidate = String(
              invJson?.payment_id ??
                invJson?.payments?.[0]?.payment_id ??
                ""
            ).trim();

            if (!chargeId && ewcCandidate.startsWith("ewc_")) {
              chargeId = ewcCandidate;
            } else if (!chargeId && payCandidate.startsWith("ewc_")) {
              chargeId = payCandidate;
            }
            if (!paymentRequestId && prCandidate) {
              paymentRequestId = prCandidate;
            }
            if (!paymentId && payCandidate) {
              paymentId = payCandidate;
            }
          }
        } catch (invEx) {
          console.error("Xendit invoice lookup for refund failed:", String(invEx));
        }
      }

      if (!chargeId && !invoiceId && !paymentRequestId) {
        return jsonResponse({
          refunded: false,
          fallbackRequired: true,
          xenditDashboardUrl,
          reason:
            "This order has no Xendit transaction ID (ewc: / inv:). Process the refund manually via GCash or Xendit Dashboard.",
        });
      }

      const attemptErrors: string[] = [];

      const finalizeRefundResponse = async (
        xenditStatus: string,
        refundId: string,
        method: string
      ) => {
        const normalized = xenditStatus.toUpperCase();
        const isDone =
          normalized === "SUCCEEDED" ||
          normalized === "VOIDED" ||
          normalized === "COMPLETED";
        const newPaymentStatus = isDone ? "Refunded" : "Refund Processing";
        const noteTag = refundId
          ? `[XENDIT_REFUND:${refundId}] (${method}: ${normalized})`
          : `(${method}: ${normalized})`;
        const updatedNote = appendDeliveryNote(existingNote, noteTag);

        const updatePayload: Record<string, unknown> = {
          paymentStatus: newPaymentStatus,
          deliveryNote: updatedNote,
        };
        const { error: updErr } = await adminClient
          .from("orders")
          .update(updatePayload)
          .eq("id", orderId);
        if (updErr) {
          await adminClient
            .from("orders")
            .update({ paymentStatus: newPaymentStatus })
            .eq("id", orderId);
        }

        await insertRefundNotification(adminClient, {
          customerId: String(orderRow.customerId ?? ""),
          orderId,
          amount: exactAmount,
          confirmed: isDone,
          refundId: refundId || undefined,
        });

        return jsonResponse({
          refunded: isDone,
          processing: !isDone,
          status: normalized,
          method,
          refundId: refundId || null,
          xenditDashboardUrl,
          message: isDone
            ? `Refund processed via Xendit (${method}${refundId ? `, ID: ${refundId}` : ""}).`
            : `Xendit accepted the refund (status: ${normalized}${refundId ? `, ID: ${refundId}` : ""}). It will auto-complete once GCash settles.`,
        });
      };

      // Path 1: Direct E-Wallet Charge Refund -> fallback to same-day (T+0) Void
      if (chargeId) {
        try {
          const ewcRefundRes = await fetch(
            `https://api.xendit.co/ewallets/charges/${encodeURIComponent(chargeId)}/refunds`,
            {
              method: "POST",
              headers: {
                Authorization: getAuthHeader(secretKey),
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                amount: exactAmount,
                reason: "REQUESTED_BY_CUSTOMER",
              }),
            }
          );

          if (ewcRefundRes.ok) {
            const refundJson = await ewcRefundRes.json();
            const refundId = String(refundJson?.id ?? "");
            const status = String(refundJson?.status ?? "PENDING");
            return await finalizeRefundResponse(status, refundId, "xendit_ewallet_refund");
          } else {
            const errText = await ewcRefundRes.text();
            const parsedErr = parseXenditError(ewcRefundRes.status, errText);
            console.error("Xendit ewallet refund error:", parsedErr);
            attemptErrors.push(`E-Wallet Refund: ${parsedErr}`);
          }
        } catch (ewRefEx) {
          attemptErrors.push(`E-Wallet Refund exception: ${String(ewRefEx)}`);
        }

        // Path 1b: Same-day (T+0) Full Void for PH_GCASH charges before settlement
        try {
          const voidRes = await fetch(
            `https://api.xendit.co/ewallets/charges/${encodeURIComponent(chargeId)}/void`,
            {
              method: "POST",
              headers: {
                Authorization: getAuthHeader(secretKey),
                "Content-Type": "application/json",
              },
            }
          );

          if (voidRes.ok) {
            const voidJson = await voidRes.json();
            const voidId = String(voidJson?.id ?? chargeId);
            const status = String(voidJson?.status ?? "VOIDED");
            return await finalizeRefundResponse(status, voidId, "xendit_ewallet_void");
          } else {
            const errText = await voidRes.text();
            const parsedErr = parseXenditError(voidRes.status, errText);
            console.error("Xendit ewallet void error:", parsedErr);
            attemptErrors.push(`E-Wallet Void: ${parsedErr}`);
          }
        } catch (voidEx) {
          attemptErrors.push(`E-Wallet Void exception: ${String(voidEx)}`);
        }
      }

      // Path 2: Unified Xendit Refunds API (POST /refunds) for Invoices & Payment Requests
      if (paymentRequestId || invoiceId || paymentId) {
        const refundBody: Record<string, unknown> = {
          reference_id: `refund_${orderId.replace(/[^a-zA-Z0-9_-]/g, "")}_${Date.now()}`,
          currency: "PHP",
          amount: exactAmount,
          reason: "REQUESTED_BY_CUSTOMER",
        };
        if (paymentRequestId) {
          refundBody.payment_request_id = paymentRequestId;
        } else if (invoiceId) {
          refundBody.invoice_id = invoiceId;
        } else if (paymentId) {
          refundBody.payment_id = paymentId;
        }

        try {
          const unifiedRes = await fetch("https://api.xendit.co/refunds", {
            method: "POST",
            headers: {
              Authorization: getAuthHeader(secretKey),
              "Content-Type": "application/json",
            },
            body: JSON.stringify(refundBody),
          });

          if (unifiedRes.ok) {
            const refundJson = await unifiedRes.json();
            const refundId = String(refundJson?.id ?? "");
            const status = String(refundJson?.status ?? "PENDING");
            return await finalizeRefundResponse(status, refundId, "xendit_unified_refund");
          } else {
            const errText = await unifiedRes.text();
            const parsedErr = parseXenditError(unifiedRes.status, errText);
            console.error("Xendit unified refund error:", parsedErr);
            attemptErrors.push(`Unified Refund: ${parsedErr}`);
          }
        } catch (uniEx) {
          attemptErrors.push(`Unified Refund exception: ${String(uniEx)}`);
        }
      }

      // If Xendit auto-refund could not complete, ensure status is queued as Refund Pending for Admin
      if (currentPaymentStatus === "Paid") {
        await adminClient
          .from("orders")
          .update({ paymentStatus: "Refund Pending" })
          .eq("id", orderId);
      }

      return jsonResponse({
        refunded: false,
        processing: false,
        fallbackRequired: true,
        xenditDashboardUrl,
        reason:
          attemptErrors.length > 0
            ? `Xendit auto-refund could not complete (${attemptErrors.join(" | ")}). Verify XENDIT_SECRET_KEY has Refunds: Write permission & sufficient balance, or complete manually.`
            : "Xendit auto-refund unavailable for this order. Open Xendit Dashboard or issue a manual GCash refund.",
      });
    }

    if (action === "check_refund_status") {
      const orderId = String(payload.orderId ?? "").trim();
      if (!orderId) {
        return jsonResponse({ error: "Missing orderId" }, 400);
      }

      const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
      if (!serviceKey) {
        return jsonResponse({ error: "Missing SUPABASE_SERVICE_ROLE_KEY" }, 500);
      }

      const adminClient = createClient(supabaseUrl, serviceKey);
      const { data: profile } = await adminClient
        .from("profiles")
        .select("role")
        .eq("id", userData.user.id)
        .maybeSingle();

      if (String(profile?.role ?? "").toLowerCase() !== "admin") {
        return jsonResponse({ error: "Forbidden: admin role required" }, 403);
      }

      const { data: orderRow, error: orderErr } = await adminClient
        .from("orders")
        .select('id, "customerId", "totalAmount", "txnId", "paymentStatus", "deliveryNote"')
        .eq("id", orderId)
        .maybeSingle();

      if (orderErr || !orderRow) {
        return jsonResponse({ error: "Order not found" }, 404);
      }

      if (String(orderRow.paymentStatus ?? "") === "Refunded") {
        return jsonResponse({
          refunded: true,
          processing: false,
          status: "SUCCEEDED",
          message: "Order is already Refunded.",
        });
      }

      const txnId = String(orderRow.txnId ?? "").trim();
      const existingNote = String(orderRow.deliveryNote ?? "");
      const tagMatch = existingNote.match(/\[XENDIT_REFUND:([^\]]+)\]/);
      const refundId = String(payload.refundId ?? tagMatch?.[1] ?? "").trim();
      const chargeId = txnId.startsWith("ewc:")
        ? txnId.slice(4).trim()
        : txnId.startsWith("ewc_")
          ? txnId
          : "";

      let xenditStatus = "";
      let failureCode = "";

      try {
        if (refundId.startsWith("rfd-")) {
          const res = await fetch(
            `https://api.xendit.co/refunds/${encodeURIComponent(refundId)}`,
            { headers: { Authorization: getAuthHeader(secretKey) } }
          );
          if (res.ok) {
            const j = await res.json();
            xenditStatus = String(j?.status ?? "").toUpperCase();
            failureCode = String(j?.failure_code ?? "");
          }
        } else if (chargeId && refundId.startsWith("ewr_")) {
          const res = await fetch(
            `https://api.xendit.co/ewallets/charges/${encodeURIComponent(chargeId)}/refunds/${encodeURIComponent(refundId)}`,
            { headers: { Authorization: getAuthHeader(secretKey) } }
          );
          if (res.ok) {
            const j = await res.json();
            xenditStatus = String(j?.status ?? "").toUpperCase();
            failureCode = String(j?.failure_code ?? "");
          }
        } else if (chargeId) {
          const res = await fetch(
            `https://api.xendit.co/ewallets/charges/${encodeURIComponent(chargeId)}`,
            { headers: { Authorization: getAuthHeader(secretKey) } }
          );
          if (res.ok) {
            const j = await res.json();
            const chStatus = String(j?.status ?? "").toUpperCase();
            if (chStatus === "VOIDED" || chStatus === "REFUNDED") {
              xenditStatus = chStatus;
            }
          }
        }
      } catch (pollEx) {
        console.error("Xendit check_refund_status error:", String(pollEx));
      }

      if (
        xenditStatus === "SUCCEEDED" ||
        xenditStatus === "VOIDED" ||
        xenditStatus === "REFUNDED" ||
        xenditStatus === "COMPLETED"
      ) {
        await adminClient
          .from("orders")
          .update({
            paymentStatus: "Refunded",
            deliveryNote: appendDeliveryNote(
              existingNote,
              `Xendit Refund Confirmed (${xenditStatus})`
            ),
          })
          .eq("id", orderId);

        await insertRefundNotification(adminClient, {
          customerId: String(orderRow.customerId ?? ""),
          orderId,
          amount: Number(orderRow.totalAmount ?? 0),
          confirmed: true,
          refundId: refundId || undefined,
        });

        return jsonResponse({
          refunded: true,
          processing: false,
          status: xenditStatus,
          refundId: refundId || null,
          message: `Xendit confirmed refund (${xenditStatus}). Order marked Refunded.`,
        });
      }

      if (xenditStatus === "FAILED") {
        await adminClient
          .from("orders")
          .update({
            paymentStatus: "Refund Pending",
            deliveryNote: appendDeliveryNote(
              existingNote,
              `Xendit Refund Failed${failureCode ? `: ${failureCode}` : ""}`
            ),
          })
          .eq("id", orderId);
        return jsonResponse({
          refunded: false,
          processing: false,
          failed: true,
          fallbackRequired: true,
          status: "FAILED",
          reason: `Xendit refund failed${failureCode ? ` (${failureCode})` : ""}. Please retry or use manual GCash refund.`,
        });
      }

      return jsonResponse({
        refunded: false,
        processing: true,
        status: xenditStatus || "PENDING",
        refundId: refundId || null,
        message: `Refund is still processing on Xendit/GCash (status: ${xenditStatus || "PENDING"}).`,
      });
    }

    return jsonResponse({ error: "Unknown action" }, 400);
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
