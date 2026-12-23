-- Aussteigen und Ausblenden, wenn man schon draußen ist.
--
-- 1. leave_challenge: In einer laufenden Last-Man-Standing-Quest behält der
--    Platz seine Zeile. Wer schon ausgeschieden war und "Stop watching"
--    wählte, wurde die Quest deshalb nie los und schrieb bei jedem Versuch
--    ein weiteres 'eliminated'-Ereignis. Jetzt wird die Quest für diesen
--    Spieler ausgeblendet, ohne neues Ereignis.
-- 2. hide_trophy: Auch ausgeschiedene Plätze lassen sich ausblenden, nicht
--    nur gewonnene und verlorene.

create or replace function public.hide_trophy(p_challenge_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_updated integer;
begin
  if v_user_id is null then
    raise exception 'Not signed in.';
  end if;

  update public.challenge_participants
  set trophy_hidden_at = now()
  where challenge_id = p_challenge_id
    and user_id = v_user_id
    and status in ('completed', 'failed', 'eliminated')
    and trophy_hidden_at is null;

  get diagnostics v_updated = row_count;
  if v_updated = 0 then
    raise exception 'No finished quest to remove here.';
  end if;
end;
$function$;

create or replace function public.leave_challenge(p_challenge_id uuid)
returns text
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_user_id        uuid := (select auth.uid());
  v_participant_id uuid;
  v_challenge      public.challenges%rowtype;
  v_successor      uuid;
  v_successor_name text;
begin
  perform public.lock_game_state();
  if v_user_id is null then
    raise exception 'Not signed in.';
  end if;

  select * into v_challenge
  from public.challenges where id = p_challenge_id for update;
  if not found then
    raise exception 'Quest not found.';
  end if;

  select id into v_participant_id
  from public.challenge_participants
  where challenge_id = p_challenge_id
    and user_id = v_user_id
  for update;
  if not found then
    raise exception 'You are not part of this quest.';
  end if;

  -- Quitting a RUNNING Last Man Standing quest is an elimination, not
  -- a clean exit: keep the row (roster + bonus stay intact) and let
  -- the settlement crown whoever is left.
  if v_challenge.mode = 'last_man_standing'
     and v_challenge.lifecycle = 'active' then
    update public.challenge_participants
    set status = 'eliminated', finished_at = now()
    where id = v_participant_id and status = 'active';
    if not found then
      -- Already out: nothing is lost any more, the player only stops
      -- watching. The row stays, the roster and the bonus depend on it.
      update public.challenge_participants
      set trophy_hidden_at = coalesce(trophy_hidden_at, now())
      where id = v_participant_id;
      return null;
    end if;
    insert into public.settlement_events
      (user_id, challenge_id, kind, amount)
    values (v_user_id, p_challenge_id, 'eliminated', null);
    perform public.settle_periods();
    return null;
  end if;

  delete from public.challenge_participants where id = v_participant_id;

  -- Only the owner needs a successor.
  if v_challenge.creator_id is distinct from v_user_id then
    return null;
  end if;

  select cp.user_id, p.username
  into v_successor, v_successor_name
  from public.challenge_participants cp
  join public.profiles p on p.id = cp.user_id
  where cp.challenge_id = p_challenge_id
    and cp.status = 'active'
  order by cp.created_at asc
  limit 1;

  if not found then
    return null;
  end if;

  update public.challenges
  set creator_id = v_successor
  where id = p_challenge_id;

  return v_successor_name;
end;
$function$;
