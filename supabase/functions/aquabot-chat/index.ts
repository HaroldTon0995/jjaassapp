// Supabase Edge Function: aquabot-chat
// Proxies Gemini API calls using server-side GEMINI_API_KEY secret
// with ordered Free-Tier model fallback and graceful static fallback.

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const GEMINI_MODELS = [
  "gemini-3.8-flash",
  "gemini-3.5-flash-lite",
  "gemini-3.1-flash-lite",
];

const RETRYABLE_STATUSES = new Set([429, 500, 502, 503, 504]);
const NON_RETRYABLE_STATUSES = new Set([400, 401, 403]);

const STATIC_FALLBACK_REPLY =
  "AquaBot AI is currently experiencing high demand. Here is our quick station info:\n\n" +
  "- Station Hours: 7:00 AM – 6:00 PM daily (7R96+J8H, Bacacay, Albay)\n" +
  "- Water Refills: 5-Gallon Slim & Round Purified Water refills available for Cash on Delivery (COD) or GCash\n" +
  "- Need urgent help with an order, delivery, or gallon swap? Please send a direct message to our Station Admin in the chat desk and we will assist you right away.";

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function extractReplyText(data: Record<string, unknown>): string {
  const candidates = data?.candidates as Array<Record<string, unknown>> | undefined;
  const content = candidates?.[0]?.content as Record<string, unknown> | undefined;
  const parts = content?.parts as Array<Record<string, unknown>> | undefined;
  if (Array.isArray(parts) && parts.length > 0) {
    const visibleText = parts
      .filter((p) => !p?.thought && typeof p?.text === "string")
      .map((p) => String(p.text))
      .join("")
      .trim();
    if (visibleText) return visibleText;
    // Fallback if all parts lack thought flag or have text
    const anyText = parts
      .filter((p) => typeof p?.text === "string")
      .map((p) => String(p.text))
      .join("")
      .trim();
    if (anyText) return anyText;
  }
  const fallback =
    (candidates?.[0]?.content as Array<Record<string, unknown>> | undefined)?.[0]?.text ?? "";
  return String(fallback).trim();
}

serve(async (req) => {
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

    // Enforce 20-request / 24-hour quota per user (Customer, Driver, Admin)
    let remainingQuota: number | null = null;
    try {
      const { data: quotaData, error: quotaError } = await supabaseClient.rpc(
        "check_and_increment_ai_quota",
        {
          target_user_id: userData.user.id,
          max_requests: 25,
          window_hours: 24,
        },
      );
      if (!quotaError && Array.isArray(quotaData) && quotaData.length > 0) {
        const quotaRow = quotaData[0] as {
          allowed?: boolean;
          remaining?: number;
          retry_after_seconds?: number;
          reset_at?: string;
        };
        if (quotaRow.allowed === false) {
          return jsonResponse(
            {
              error: "ai_limit_reached",
              limit: 25,
              retryAfterSeconds: quotaRow.retry_after_seconds ?? 86400,
              resetAt: quotaRow.reset_at ?? null,
            },
            429,
          );
        }
        remainingQuota = quotaRow.remaining ?? null;
      } else if (quotaError) {
        console.warn("Quota check warning (proceeding):", quotaError.message);
      }
    } catch (quotaErr) {
      console.warn("Quota check exception (proceeding):", String(quotaErr));
    }

    const geminiApiKey = Deno.env.get("GEMINI_API_KEY") ?? "";
    if (!geminiApiKey) {
      console.error("GEMINI_API_KEY secret is not configured; returning static fallback.");
      return jsonResponse({
        reply: STATIC_FALLBACK_REPLY,
        model_used: "static-fallback",
        is_fallback: true,
        remaining: remainingQuota,
      });
    }

    const payload = await req.json();
    const systemInstruction = String(payload.systemInstruction ?? "");
    const contents = payload.contents ?? [];

    const errors: string[] = [];
    let clientErrorResponse: { status: number; message: string } | null = null;

    for (const model of GEMINI_MODELS) {
      try {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`;
        const callGemini = (includeThinkingConfig: boolean) => {
          const generationConfig: Record<string, unknown> = {
            maxOutputTokens: 2048,
          };
          if (includeThinkingConfig) {
            generationConfig.thinkingConfig = {
              thinkingLevel: "LOW",
              includeThoughts: false,
            };
          }
          const bodyPayload: Record<string, unknown> = {
            system_instruction: { parts: [{ text: systemInstruction }] },
            contents,
            generationConfig,
          };
          return fetch(url, {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              "x-goog-api-key": geminiApiKey,
            },
            body: JSON.stringify(bodyPayload),
            signal: AbortSignal.timeout(20000),
          });
        };

        let res = await callGemini(true);
        if (res.status === 400) {
          const probeErr = await res.clone().text();
          if (probeErr.toLowerCase().includes("thinking")) {
            console.warn(`aquabot-chat: ${model} rejected thinkingConfig, retrying without it.`);
            res = await callGemini(false);
          }
        }

        if (res.ok) {
          const data = (await res.json()) as Record<string, unknown>;
          const finishReason = String(
            ((data?.candidates as Array<Record<string, unknown>> | undefined)?.[0]?.finishReason) ?? "",
          );
          if (finishReason === "MAX_TOKENS") {
            console.warn(`aquabot-chat: ${model} hit MAX_TOKENS.`);
          }
          const reply = extractReplyText(data);
          if (reply) {
            return jsonResponse({
              reply,
              model_used: model,
              model,
              remaining: remainingQuota,
            });
          }
          console.warn(`aquabot-chat: ${model} returned empty reply, trying next model.`);
          errors.push(`${model}: empty reply`);
          continue;
        }

        const errText = await res.text();
        const snippet = errText.slice(0, 180);

        if (NON_RETRYABLE_STATUSES.has(res.status)) {
          console.error(`aquabot-chat: non-retryable ${res.status} from ${model}: ${snippet}`);
          clientErrorResponse = {
            status: res.status,
            message: `Gemini API error (${res.status}): ${snippet}`,
          };
          break;
        }

        if (RETRYABLE_STATUSES.has(res.status)) {
          console.warn(`aquabot-chat: ${model} failed with HTTP ${res.status}, falling back to next model.`);
          errors.push(`${model} (${res.status}): ${snippet}`);
          continue;
        }

        console.warn(`aquabot-chat: ${model} returned HTTP ${res.status}, trying next model.`);
        errors.push(`${model} (${res.status}): ${snippet}`);
      } catch (modelErr) {
        console.warn(`aquabot-chat: ${model} request exception: ${String(modelErr)}`);
        errors.push(`${model}: ${String(modelErr)}`);
      }
    }

    if (clientErrorResponse) {
      return jsonResponse(
        {
          error: clientErrorResponse.message,
          status: clientErrorResponse.status,
        },
        clientErrorResponse.status,
      );
    }

    console.error("aquabot-chat: all fallback models failed:", errors.join(" | "));
    return jsonResponse({
      reply: STATIC_FALLBACK_REPLY,
      model_used: "static-fallback",
      is_fallback: true,
      remaining: remainingQuota,
    });
  } catch (err) {
    console.error("aquabot-chat unhandled error:", String(err));
    return jsonResponse({ error: String(err) }, 500);
  }
});
