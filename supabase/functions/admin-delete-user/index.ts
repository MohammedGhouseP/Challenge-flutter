// admin-delete-user — Supabase Edge Function (Deno)
// Deletes a user from auth.users (cascades to all their content).
// The SERVICE ROLE KEY is auto-injected by Supabase; it never leaves the function.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

interface DeleteUserBody {
  user_id?: string;
  reason?: string;
}

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;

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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  // 1. Extract caller's JWT.
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) {
    return json({ error: "Missing bearer token" }, 401);
  }
  const jwt = authHeader.slice("Bearer ".length);

  // 2. Verify caller is admin via fn_is_admin().
  const userClient = createClient(SUPABASE_URL, ANON_KEY, {
    global: { headers: { Authorization: `Bearer ${jwt}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: isAdmin, error: rpcErr } = await userClient.rpc("fn_is_admin");
  if (rpcErr) {
    return json({ error: `Auth check failed: ${rpcErr.message}` }, 401);
  }
  if (isAdmin !== true) {
    return json({ error: "Admin privileges required" }, 403);
  }

  // 3. Parse body.
  let body: DeleteUserBody;
  try {
    body = (await req.json()) as DeleteUserBody;
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }
  const targetUserId = body.user_id?.trim();
  const reason = body.reason?.trim() ?? null;
  if (!targetUserId) {
    return json({ error: "user_id is required" }, 400);
  }

  // 4. Resolve caller's UID for the audit log.
  const { data: callerUser } = await userClient.auth.getUser();
  const callerId = callerUser.user?.id;
  if (!callerId) {
    return json({ error: "Could not resolve caller" }, 401);
  }
  if (callerId === targetUserId) {
    return json({ error: "You cannot delete your own account here" }, 400);
  }

  // 5. Service-role client. Audit-log FIRST so we never silently delete.
  const adminClient = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { error: logErr } = await adminClient.from("admin_logs").insert({
    admin_id: callerId,
    action: "delete_user",
    target_type: "user",
    target_id: targetUserId,
    reason,
  });
  if (logErr) {
    return json({ error: `Could not write audit log: ${logErr.message}` }, 500);
  }

  // 6. Delete. Cascades remove profile, posts, etc.
  const { error: delErr } =
    await adminClient.auth.admin.deleteUser(targetUserId);
  if (delErr) {
    return json({ error: `Delete failed: ${delErr.message}` }, 500);
  }

  return json({ ok: true });
});
