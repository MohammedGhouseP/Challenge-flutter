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
  challenge_id?: string | null;
  challenge_title?: string | null;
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

type PreferenceKey =
  | "push_notifications"
  | "likes"
  | "comments"
  | "follows"
  | "challenge_calls"
  | "challenge_updates"
  | "messages"
  | "challenge_winner";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const WEBHOOK_SECRET = Deno.env.get("PUSH_WEBHOOK_SECRET")!;
const SERVICE_ACCOUNT_JSON = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON")!;

const DEFAULT_NOTIFICATION_PREFERENCES: Record<PreferenceKey, boolean> = {
  push_notifications: true,
  likes: true,
  comments: true,
  follows: true,
  challenge_calls: true,
  challenge_updates: true,
  messages: true,
  challenge_winner: true,
};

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

function messageBody(record: NotificationRecord, username: string): string {
  const challengeTitle = record.challenge_title ?? "that challenge";
  switch (record.type) {
    case "like":
      return `@${username} liked your post`;
    case "comment":
      return `@${username} commented on your post`;
    case "comment_reply":
      return `@${username} replied to your comment`;
    case "follow":
      return `@${username} started following you`;
    case "challenge":
      return `@${username} joined a challenge`;
    case "share":
      return `@${username} shared your post`;
    case "post_tag":
      return `@${username} tagged you in a post`;
    case "challenge_winner":
      return `You won ${challengeTitle}!`;
    case "challenge_voting_started":
      return `Voting started for ${challengeTitle}`;
    case "challenge_ending_soon":
      return `24h left in ${challengeTitle}`;
    default:
      return "You have a new notification";
  }
}

function preferenceKeyFor(type: string): PreferenceKey | null {
  switch (type) {
    case "like":
    case "share":
    case "post_tag":
      return "likes";
    case "comment":
    case "comment_reply":
      return "comments";
    case "follow":
      return "follows";
    case "challenge_call":
    case "challenge_calls":
      return "challenge_calls";
    case "challenge":
    case "challenge_voting_started":
    case "challenge_ending_soon":
      return "challenge_updates";
    case "challenge_winner":
      return "challenge_winner";
    case "message":
      return "messages";
    default:
      return null;
  }
}

function notificationEnabled(
  rawPreferences: unknown,
  type: string,
): boolean {
  const key = preferenceKeyFor(type);
  if (key == null) return true;
  const preferences = { ...DEFAULT_NOTIFICATION_PREFERENCES };
  if (rawPreferences && typeof rawPreferences === "object") {
    for (const [rawKey, rawValue] of Object.entries(rawPreferences)) {
      if (rawKey in preferences && typeof rawValue === "boolean") {
        preferences[rawKey as PreferenceKey] = rawValue;
      }
    }
  }
  if (preferences.push_notifications === false) return false;
  return preferences[key] !== false;
}

function routeFor(record: NotificationRecord): string {
  if (record.type === "challenge_call") {
    return "/challenge-calls";
  }
  if (record.type === "follow" && record.sender_id) {
    return `/profile/${record.sender_id}`;
  }
  if (record.type === "challenge_voting_started" && record.challenge_id) {
    return `/challenges/${record.challenge_id}/vote`;
  }
  if (
    (record.type === "challenge_winner" ||
      record.type === "challenge_ending_soon") &&
    record.challenge_id
  ) {
    return `/challenges/${record.challenge_id}`;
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
  if (record.challenge_id) data.challenge_id = record.challenge_id;
  if (record.challenge_title) data.challenge_title = record.challenge_title;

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
            body: messageBody(record, username),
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
    const [
      { data: tokens, error: tokenError },
      { data: sender },
      { data: recipient, error: recipientError },
    ] = await Promise.all([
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
        admin
          .from("profiles")
          .select("notification_preferences")
          .eq("id", record.recipient_id)
          .maybeSingle(),
      ]);

    if (tokenError) throw tokenError;
    if (recipientError) throw recipientError;
    if (!notificationEnabled(recipient?.notification_preferences, record.type)) {
      return json({ ok: true, sent: 0, skipped: "preference_disabled" });
    }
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
