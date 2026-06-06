-- =====================================================================
-- Part 27 - Push webhook: notifications INSERT -> send-push-notification
-- =====================================================================
-- Fires the deployed `send-push-notification` edge function whenever a row
-- is inserted into public.notifications, using pg_net.
--
-- SECURITY: the webhook secret is read from Supabase Vault, never hardcoded.
-- Before push will actually fire you must set THREE secrets:
--   1. Edge function secret  FCM_SERVICE_ACCOUNT_JSON  (Firebase SA json)
--   2. Edge function secret  PUSH_WEBHOOK_SECRET        (any long random str)
--        supabase secrets set PUSH_WEBHOOK_SECRET="<random>"
--   3. Vault secret with the SAME value so the DB can sign the call:
--        select vault.create_secret('<random>', 'push_webhook_secret');
--
-- The trigger is intentionally defensive: if pg_net / Vault is unavailable
-- or the secret is unset, it skips silently so a notification INSERT (which
-- backs likes / comments / follows) can never fail because of push.
-- =====================================================================

create extension if not exists pg_net;

create or replace function public.notify_push_on_notification()
returns trigger
language plpgsql
security definer
set search_path = public, net, vault, extensions
as $$
declare
  v_secret text;
  v_url text := 'https://ttzbvawuuhzqiizwkuyg.supabase.co/functions/v1/send-push-notification';
begin
  begin
    select decrypted_secret
      into v_secret
      from vault.decrypted_secrets
     where name = 'push_webhook_secret'
     limit 1;

    if v_secret is null then
      return new; -- push not configured yet; do nothing.
    end if;

    perform net.http_post(
      url     := v_url,
      headers := jsonb_build_object(
                   'Content-Type', 'application/json',
                   'x-webhook-secret', v_secret
                 ),
      body    := jsonb_build_object(
                   'type', 'INSERT',
                   'table', 'notifications',
                   'schema', 'public',
                   'record', to_jsonb(new),
                   'old_record', null
                 )
    );
  exception
    when others then
      -- Never block the INSERT on a push delivery problem.
      raise notice 'notify_push_on_notification skipped: %', sqlerrm;
  end;

  return new;
end;
$$;

revoke execute on function public.notify_push_on_notification()
  from public, anon, authenticated;

drop trigger if exists trg_notify_push on public.notifications;
create trigger trg_notify_push
  after insert on public.notifications
  for each row execute function public.notify_push_on_notification();
