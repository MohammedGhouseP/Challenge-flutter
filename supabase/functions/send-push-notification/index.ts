// Sends an FCM HTTP v1 notification for a notifications table INSERT.
// Invoke from a Supabase Database Webhook with x-webhook-secret set.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

interface NotificationRecord {
  id: string;
  recipient_id: string;
  sender_id?: string | null;
  type: string;
  post_id?: string | null;
}

interface InsertPayload {
  type: "INSERT";
  table: "notifications";
  schema: "public";
  record: NotificationRecord;
  old_record: null;
}

interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id: string;
  token_uri?: string;
}

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const WEBHOOK_SECRET = Deno.env.get("PUSH_WEBHOOK_SECRET")!;
const SERVICE_ACCOUNT_JSON = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON")!;

const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function base64Url(value: string | Uint8Array): string {
  const bytes =
    typeof value === "string" ? new TextEncoder().encode(value) : value;
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary)
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "");
}

function pemBytes(pem: string): Uint8Array {
  const raw = pem
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replaceAll(/\s/g, "");
  const binary = atob(raw);
  return Uint8Array.from(binary, (char) => char.charCodeAt(0));
}

async function getAccessToken(account: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const encodedHeader = base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const encodedClaims = base64Url(
    JSON.stringify({
      iss: account.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: account.token_uri ?? "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsignedToken = `${encodedHeader}.${encodedClaims}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemBytes(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsignedToken),
  );
  const assertion = `${unsignedToken}.${base64Url(new Uint8Array(signature))}`;

  const response = await fetch(
    account.token_uri ?? "https://oauth2.googleapis.com/token",
    {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion,
      }),
    },
  );
  const body = await response.json();
  if (!response.ok || typeof body.access_token !== "string") {
    throw new Error(`Could not obtain FCM access token: ${JSON.stringify(body)}`);
  }
  return body.access_token;
}

function messageBody(type: string, username: string): string {
  switch (type) {
    case "like":
      return `@${username} liked your post`;
    case "comment":
      return `@${username} commented on your post`;
    case "follow":
      return `@${username} started following you`;
    case "challenge":
      return `@${username} joined a challenge`;
    case "share":
      return `@${username} shared your post`;
    default:
      return "You have a new notification";
  }
}

function routeFor(record: NotificationRecord): string {
  if (record.type === "follow" && record.sender_id) {
    return `/profile/${record.sender_id}`;
  }
  return "/notifications";
}

async function sendMessage(
  account: ServiceAccount,
  accessToken: string,
  token: string,
  record: NotificationRecord,
  username: string,
): Promise<{ token: string; remove: boolean; ok: boolean }> {
  const data: Record<string, string> = {
    notification_id: record.id,
    type: record.type,
    route: routeFor(record),
  };
  if (record.sender_id) data.sender_id = record.sender_id;
  if (record.post_id) data.post_id = record.post_id;

  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        message: {
          token,
          notification: {
            title: "DareDrop",
            body: messageBody(record.type, username),
          },
          data,
        },
      }),
    },
  );

  if (response.ok) return { token, remove: false, ok: true };

  const body = await response.json().catch(() => ({}));
  const details = Array.isArray(body?.error?.details) ? body.error.details : [];
  const fcmError = details.find(
    (detail: Record<string, unknown>) =>
      detail["@type"] === "type.googleapis.com/google.firebase.fcm.v1.FcmError",
  );
  return {
    token,
    ok: false,
    remove: response.status === 404 || fcmError?.errorCode === "UNREGISTERED",
  };
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!WEBHOOK_SECRET || req.headers.get("x-webhook-secret") !== WEBHOOK_SECRET) {
    return json({ error: "Invalid webhook secret" }, 401);
  }
  if (!SERVICE_ACCOUNT_JSON) {
    return json({ error: "FCM service account is not configured" }, 500);
  }

  let payload: InsertPayload;
  try {
    payload = (await req.json()) as InsertPayload;
  } catch {
    return json({ error: "Invalid JSON body" }, 400);
  }
  if (
    payload.type !== "INSERT" ||
    payload.schema !== "public" ||
    payload.table !== "notifications" ||
    !payload.record?.recipient_id
  ) {
    return json({ error: "Unsupported webhook payload" }, 400);
  }

  try {
    const record = payload.record;
    const account = JSON.parse(SERVICE_ACCOUNT_JSON) as ServiceAccount;
    const [{ data: tokens, error: tokenError }, { data: sender }] =
      await Promise.all([
        admin
          .from("device_tokens")
          .select("token")
          .eq("user_id", record.recipient_id),
        record.sender_id
          ? admin
              .from("profiles")
              .select("username")
              .eq("id", record.sender_id)
              .maybeSingle()
          : Promise.resolve({ data: null }),
      ]);

    if (tokenError) throw tokenError;
    if (!tokens?.length) return json({ ok: true, sent: 0 });

    const accessToken = await getAccessToken(account);
    const username = sender?.username ?? "someone";
    const results = await Promise.all(
      tokens.map(({ token }) =>
        sendMessage(account, accessToken, token, record, username)
      ),
    );
    const staleTokens = results.filter((result) => result.remove);
    if (staleTokens.length) {
      await admin
        .from("device_tokens")
        .delete()
        .eq("user_id", record.recipient_id)
        .in("token", staleTokens.map((result) => result.token));
    }

    return json({
      ok: true,
      sent: results.filter((result) => result.ok).length,
      removed: staleTokens.length,
    });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : `${error}` }, 500);
  }
});
