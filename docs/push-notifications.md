# Push notification setup

The app stores FCM registration tokens after login and removes the current
device token on logout. Keep the service-account JSON server-side only.

1. Register the Android and iOS apps in Firebase.
2. Add `google-services.json` at `android/app/google-services.json`.
3. Add `GoogleService-Info.plist` to the iOS Runner target through Xcode.
4. In Xcode, enable Push Notifications and the Remote notifications background mode.
5. Apply migrations through `supabase/migrations/0013_reports_blocks_push.sql`.
6. Store the FCM service-account JSON and a random webhook secret:

```bash
supabase secrets set FCM_SERVICE_ACCOUNT_JSON='<service-account-json>'
supabase secrets set PUSH_WEBHOOK_SECRET='<random-secret>'
supabase functions deploy send-push-notification --no-verify-jwt
```

In the Supabase Dashboard, create a Database Webhook for `public.notifications`
on `INSERT`. Point it at
`https://YOUR-PROJECT.supabase.co/functions/v1/send-push-notification` and add
an `x-webhook-secret` header matching `PUSH_WEBHOOK_SECRET`.
