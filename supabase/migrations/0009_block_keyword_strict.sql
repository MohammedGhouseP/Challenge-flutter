-- =====================================================================
-- Part 11 — strict block-keyword validation
-- =====================================================================
-- fn_block_keyword used to silently upsert on conflict. The admin
-- panel spec requires "Validates keyword not already blocked", so the
-- RPC now RAISES when the keyword is already on the block list. The
-- caller should use unblock + block if they want to update the reason.
--
-- Note: the auto-stop behaviour added in 0008 is preserved.
-- =====================================================================

create or replace function public.fn_block_keyword(
  p_keyword text,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_keyword text;
begin
  perform public._require_admin();

  v_keyword := lower(trim(p_keyword));
  if v_keyword = '' then
    raise exception 'Keyword is required';
  end if;

  if exists (
    select 1 from public.blocked_keywords
    where lower(keyword) = v_keyword
  ) then
    raise exception '#% is already blocked', v_keyword
      using errcode = 'unique_violation';
  end if;

  insert into public.blocked_keywords (keyword, reason, blocked_by)
  values (v_keyword, p_reason, auth.uid());

  -- Auto-stop any existing challenge under this keyword (carried over
  -- from migration 0008).
  update public.challenges
     set is_stopped     = true,
         stopped_at     = now(),
         stopped_reason = coalesce(p_reason, 'keyword blocked')
   where lower(keyword) = v_keyword
     and is_stopped = false;

  insert into public.admin_logs (admin_id, action, target_type, target_id, reason)
  values (auth.uid(), 'block_keyword', 'keyword', v_keyword, p_reason);
end;
$$;

grant execute on function public.fn_block_keyword(text, text) to authenticated;
