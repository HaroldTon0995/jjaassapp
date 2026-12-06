// Supabase Edge Function: aquabot-chat
// Proxies Gemini API calls using server-side GEMINI_API_KEY secret.

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const GEMINI_MODELS = [
  "gemini-3.5-flash-lite",
  "gemini-2.5-flash",
  "gemini-3.6-flash",
  "gemini-3.8-flash",
];

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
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
          max_requests: 20,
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
              limit: 20,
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
      return jsonResponse({ error: "GEMINI_API_KEY secret is not configured" }, 503);
    }

    const payload = await req.json();
    const systemInstruction = String(payload.systemInstruction ?? "");
    const contents = payload.contents ?? [];

    const errors: string[] = [];

    for (const model of GEMINI_MODELS) {
      try {
        const url = `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`;
        const bodyPayload: Record<string, unknown> = {
          system_instruction: { parts: [{ text: systemInstruction }] },
          contents,
          generationConfig: {
            maxOutputTokens: 700,
          },
        };
        const res = await fetch(url, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": geminiApiKey,
          },
          body: JSON.stringify(bodyPayload),
          signal: AbortSignal.timeout(10000),
        });

        if (res.ok) {
          const data = await res.json();
          const text =
            data?.candidates?.[0]?.content?.parts?.[0]?.text ??
            data?.candidates?.[0]?.content?.[0]?.text ??
            "";
          const reply = String(text).trim();
          if (reply) {
            return jsonResponse({ reply, model, remaining: remainingQuota });
          }
          errors.push(`${model}: empty reply`);
        } else {
          const errText = await res.text();
          errors.push(`${model} (${res.status}): ${errText.slice(0, 180)}`);
        }
      } catch (modelErr) {
        errors.push(`${model}: ${String(modelErr)}`);
      }
    }

    console.error("aquabot-chat error:", errors.join(" | "));
    return jsonResponse({ error: "AI service unavailable" }, 502);
  } catch (err) {
    return jsonResponse({ error: String(err) }, 500);
  }
});
