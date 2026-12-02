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

      if (String(profile?.role ?? "").toLowerCase() !== "admin") {
        return jsonResponse({ error: "Forbidden: admin role required" }, 403);
      }

      const { data: orderRow, error: orderErr } = await adminClient
        .from("orders")
        .select('id, "txnId", "totalAmount", "paymentStatus", "orderStatus"')
        .eq("id", orderId)
        .maybeSingle();

      if (orderErr || !orderRow) {
        return jsonResponse({ error: "Order not found" }, 404);
      }

      const txnId = String(orderRow.txnId ?? "").trim();
      const amount = Number(orderRow.totalAmount ?? 0);
      let chargeId = txnId.startsWith("ewc:") ? txnId.slice(4) : "";
      let xenditDashboardUrl = "https://dashboard.xendit.co/transactions";

      // If paid via Invoice (inv:...), check invoice details for an underlying e-wallet charge ID
      if (!chargeId && txnId.startsWith("inv:")) {
        const invoiceId = txnId.slice(4);
        xenditDashboardUrl = `https://dashboard.xendit.co/invoices/${encodeURIComponent(invoiceId)}`;
        try {
          const invRes = await fetch(
            `https://api.xendit.co/v2/invoices/${encodeURIComponent(invoiceId)}`,
            { headers: { Authorization: getAuthHeader(secretKey) } }
          );
          if (invRes.ok) {
            const invJson = await invRes.json();
            const candidate = String(
              invJson?.ewallet_charge_id ??
                invJson?.payment_id ??
                invJson?.payments?.[0]?.payment_id ??
                ""
            ).trim();
            if (candidate.startsWith("ewc_")) {
              chargeId = candidate;
            }
          }
        } catch (invEx) {
          console.error("Xendit invoice lookup for refund failed:", String(invEx));
        }
      }

      if (!chargeId) {
        return jsonResponse({
          refunded: false,
          fallbackRequired: true,
          xenditDashboardUrl,
          reason:
            "This order does not have a direct Xendit E-Wallet charge ID (ewc:). Open Xendit Dashboard to issue the refund manually.",
        });
      }

      const refundRes = await fetch(
        `https://api.xendit.co/ewallets/charges/${encodeURIComponent(chargeId)}/refunds`,
        {
          method: "POST",
          headers: {
            Authorization: getAuthHeader(secretKey),
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            amount: Math.max(1, Math.round(amount)),
            reason: "REQUESTED_BY_CUSTOMER",
          }),
        }
      );

      if (refundRes.ok) {
        const refundJson = await refundRes.json();
        await adminClient
          .from("orders")
          .update({ paymentStatus: "Refunded" })
          .eq("id", orderId);
        return jsonResponse({
          refunded: true,
          method: "xendit",
          refundId: refundJson?.id ?? null,
        });
      }

      const errText = await refundRes.text();
      console.error("Xendit refund error:", refundRes.status, errText);
      return jsonResponse({
        refunded: false,
        fallbackRequired: true,
        xenditDashboardUrl: `https://dashboard.xendit.co/ewallets/charges/${encodeURIComponent(chargeId)}`,
        reason: `Xendit refund returned HTTP ${refundRes.status}. Open Xendit Dashboard or issue manual GCash refund.`,
      });
    }

    return jsonResponse({ error: "Unknown action" }, 400);
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
