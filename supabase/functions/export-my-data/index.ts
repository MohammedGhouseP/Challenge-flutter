// export-my-data - GDPR Article 20 JSON export for the authenticated caller.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function selectOrThrow<T>(
  query: PromiseLike<{ data: T; error: { message: string } | null }>,
): Promise<T> {
  const { data, error } = await query;
  if (error) throw new Error(error.message);
  return data;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) {
    return json({ error: "Missing bearer token" }, 401);
  }
  const jwt = authHeader.slice("Bearer ".length);

  const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: authData, error: authError } = await admin.auth.getUser(jwt);
  if (authError || !authData.user) {
    return json({ error: "Invalid bearer token" }, 401);
  }
  const userId = authData.user.id;
  const ninetyDaysAgo = new Date(
    Date.now() - 90 * 24 * 60 * 60 * 1000,
  ).toISOString();

  try {
    const [
      profile,
      posts,
      comments,
      challengeParticipations,
      challengeSubmissions,
      notifications,
      chatMessages,
    ] = await Promise.all([
      selectOrThrow(
        admin
          .from("profiles")
          .select("*")
          .eq("id", userId)
          .maybeSingle(),
      ),
      selectOrThrow(
        admin
          .from("posts")
          .select("id, caption, created_at, media_urls")
          .eq("user_id", userId)
          .order("created_at", { ascending: false }),
      ),
      selectOrThrow(
        admin
          .from("comments")
          .select("*")
          .eq("user_id", userId)
          .order("created_at", { ascending: false }),
      ),
      selectOrThrow(
        admin
          .from("challenge_participants")
          .select("*")
          .eq("user_id", userId)
          .order("joined_at", { ascending: false }),
      ),
      selectOrThrow(
        admin
          .from("challenge_submissions")
          .select("*")
          .eq("user_id", userId)
          .order("submitted_at", { ascending: false }),
      ),
      selectOrThrow(
        admin
          .from("notifications")
          .select("*")
          .eq("recipient_id", userId)
          .gte("created_at", ninetyDaysAgo)
          .order("created_at", { ascending: false }),
      ),
      selectOrThrow(
        admin
          .from("messages")
          .select("id, chat_id, sender_id, type, shared_post_id, is_read, created_at")
          .eq("sender_id", userId)
          .order("created_at", { ascending: false }),
      ),
    ]);

    return json({
      exported_at: new Date().toISOString(),
      user_id: userId,
      profile,
      posts,
      comments,
      challenge_participations: challengeParticipations,
      challenge_submissions: challengeSubmissions,
      notifications_last_90_days: notifications,
      chat_messages_metadata: chatMessages,
    });
  } catch (error) {
    return json(
      { error: error instanceof Error ? error.message : `${error}` },
      500,
    );
  }
});
