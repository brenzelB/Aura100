-- ═════════════════════════════════════════════════════════════════
--  AURA QUEST - join codes and the weekly friend league
--
--  * quest_join_codes: one shareable code per quest. Until now a quest
--    could only be entered through an invite to a known username, so a
--    group had to exchange usernames before it could play.
--  * get_friend_league: this week's XP for the caller and their accepted
--    friends. XP is capped at 500 per day by record_unit_xp, so the table
--    rewards showing up, not opening the most quests.
--
--  Additive only: no existing table, function or row is changed. Older
--  app builds never call any of this.
-- ═════════════════════════════════════════════════════════════════

-- ── 1. Codes ─────────────────────────────────────────────────────
create table public.quest_join_codes (
  challenge_id uuid primary key references public.challenges(id) on delete cascade,
  code         text not null unique check (code ~ '^[A-HJ-NP-Z2-9]{8}$'),
  created_at   timestamptz not null default now()
);
-- No policy on purpose: codes are only ever reached through the RPCs
-- below, so nobody can list them.
alter table public.quest_join_codes enable row level security;
revoke all on public.quest_join_codes from public, anon, authenticated;

-- 8 characters out of 32 (no I, O, 0, 1): 2^40 possibilities, taken from
-- the server's strong random source. Bytes 6 and 8 of a v4 UUID carry
-- fixed version bits and are skipped.
create function public.new_join_code()
returns text language sql volatile set search_path = '' as $$
  with r as (select uuid_send(gen_random_uuid()) as b)
  select string_agg(
    substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', (get_byte(r.b, i) % 32) + 1, 1), '')
  from r, unnest(array[0,1,2,3,4,5,9,10]) as i;
$$;
revoke all on function public.new_join_code() from public, anon, authenticated;

-- Why this quest cannot be entered right now; null when it can.
-- The same rules respond_to_invite applies.
create function public.quest_join_refusal(p_challenge public.challenges)
returns text language sql stable set search_path = '' as $$
  select case
    when p_challenge.lifecycle = 'finished' then 'This quest has already ended.'
    when p_challenge.mode = 'last_man_standing' and p_challenge.lifecycle <> 'lobby'
      then 'This Last Man Standing quest has already started.'
    when not p_challenge.is_endless
      and (now() at time zone 'utc')::date
          >= p_challenge.starts_on + p_challenge.duration_days
      then 'This quest has already ended.'
  end;
$$;
revoke all on function public.quest_join_refusal(public.challenges)
  from public, anon, authenticated;

-- The quest's code, created on first use. p_renew replaces it, which
-- makes a leaked code worthless; only the owner may do that.
create function public.get_quest_join_code(
  p_challenge_id uuid,
  p_renew boolean default false
)
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_user_id   uuid := (select auth.uid());
  v_challenge public.challenges%rowtype;
  v_code      text;
  v_refusal   text;
begin
  if v_user_id is null then
    raise exception 'Not signed in.';
  end if;
  if not exists (
    select 1 from public.challenge_participants
    where challenge_id = p_challenge_id
      and user_id = v_user_id and status = 'active'
  ) then
    raise exception 'You are not an active participant of this quest.';
  end if;

  -- Serialises two members opening the share sheet at the same moment.
  select * into v_challenge from public.challenges
  where id = p_challenge_id for update;
  v_refusal := public.quest_join_refusal(v_challenge);
  if v_refusal is not null then
    raise exception '%', v_refusal;
  end if;

  if coalesce(p_renew, false) then
    if v_challenge.creator_id <> v_user_id then
      raise exception 'Only the quest owner can renew the code.';
    end if;
    delete from public.quest_join_codes where challenge_id = p_challenge_id;
  end if;

  select code into v_code
  from public.quest_join_codes where challenge_id = p_challenge_id;
  if found then return v_code; end if;

  loop
    begin
      insert into public.quest_join_codes (challenge_id, code)
      values (p_challenge_id, public.new_join_code())
      returning code into v_code;
      return v_code;
    exception when unique_violation then
      null; -- astronomically rare; draw again
    end;
  end loop;
end;
$$;
revoke all on function public.get_quest_join_code(uuid, boolean) from public, anon;
grant execute on function public.get_quest_join_code(uuid, boolean) to authenticated;

-- Resolves what a player typed. Spaces, dashes and case do not matter.
create function public.quest_by_join_code(p_code text)
returns public.challenges
language plpgsql stable security definer set search_path = '' as $$
declare
  v_challenge public.challenges%rowtype;
begin
  select c.* into v_challenge
  from public.quest_join_codes j
  join public.challenges c on c.id = j.challenge_id
  where j.code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  -- One answer for "unknown" and "blocked", so a code never reveals that
  -- somebody blocked the player who typed it.
  if not found
     or public.is_blocked_pair((select auth.uid()), v_challenge.creator_id) then
    raise exception 'No quest found for this code.';
  end if;
  return v_challenge;
end;
$$;
revoke all on function public.quest_by_join_code(text)
  from public, anon, authenticated;

-- What a player is about to join, before they commit to penalties.
create function public.preview_quest_by_code(p_code text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_user_id   uuid := (select auth.uid());
  v_challenge public.challenges%rowtype;
begin
  if v_user_id is null then
    raise exception 'Not signed in.';
  end if;
  v_challenge := public.quest_by_join_code(p_code);
  return jsonb_build_object(
    -- The same names the quest list reads, so the app has one parser.
    'quest', jsonb_build_object(
      'id', v_challenge.id,
      'creator_id', v_challenge.creator_id,
      'title', v_challenge.title,
      'description', v_challenge.description,
      'duration_days', v_challenge.duration_days,
      'aura_gain', v_challenge.aura_gain,
      'aura_penalty', v_challenge.aura_penalty,
      'max_strikes', v_challenge.max_strikes,
      'starts_on', v_challenge.starts_on,
      'checkin_period', v_challenge.checkin_period,
      'checkins_per_period', v_challenge.checkins_per_period,
      'mode', v_challenge.mode,
      'goal_type', v_challenge.goal_type,
      'tracking', v_challenge.tracking,
      'target_value', v_challenge.target_value,
      'unit', v_challenge.unit,
      'daily_allowance', v_challenge.daily_allowance,
      'active_weekdays', v_challenge.active_weekdays,
      'attacks_enabled', v_challenge.attacks_enabled,
      'lifecycle', v_challenge.lifecycle,
      'is_endless', v_challenge.is_endless,
      'started_at', v_challenge.started_at,
      'created_at', v_challenge.created_at
    ),
    'owner', (select username from public.profiles where id = v_challenge.creator_id),
    'members', (select count(*) from public.challenge_participants
                where challenge_id = v_challenge.id and status = 'active'),
    'already_joined', exists (
      select 1 from public.challenge_participants
      where challenge_id = v_challenge.id and user_id = v_user_id),
    'refusal', public.quest_join_refusal(v_challenge)
  );
end;
$$;
revoke all on function public.preview_quest_by_code(text) from public, anon;
grant execute on function public.preview_quest_by_code(text) to authenticated;

create function public.join_quest_by_code(p_code text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_user_id   uuid := (select auth.uid());
  v_challenge public.challenges%rowtype;
  v_refusal   text;
  v_team      text;
begin
  if v_user_id is null then
    raise exception 'Not signed in.';
  end if;
  v_challenge := public.quest_by_join_code(p_code);

  -- Re-read under a lock: the team split and the lifecycle must not move
  -- between the check and the insert.
  select * into v_challenge from public.challenges
  where id = v_challenge.id for update;
  v_refusal := public.quest_join_refusal(v_challenge);
  if v_refusal is not null then
    raise exception '%', v_refusal;
  end if;
  if exists (
    select 1 from public.challenge_participants
    where challenge_id = v_challenge.id and user_id = v_user_id
  ) then
    raise exception 'You are already in this quest.';
  end if;

  if v_challenge.mode = 'versus' then
    select case when count(*) filter (where team = 'blue')
                   < count(*) filter (where team = 'red')
                then 'blue' else 'red' end
    into v_team
    from public.challenge_participants
    where challenge_id = v_challenge.id and status = 'active';
  end if;

  insert into public.challenge_participants (challenge_id, user_id, team)
  values (v_challenge.id, v_user_id, v_team);

  -- An open invite to the same quest is answered by this.
  update public.invites set status = 'accepted'
  where challenge_id = v_challenge.id and invitee_id = v_user_id
    and status = 'pending';

  return v_challenge.id;
end;
$$;
revoke all on function public.join_quest_by_code(text) from public, anon;
grant execute on function public.join_quest_by_code(text) to authenticated;

-- ── 2. The weekly league ─────────────────────────────────────────
-- Weeks run Monday to Sunday in UTC, like the weekly recap.
create function public.get_friend_league()
returns table (
  user_id uuid,
  username text,
  avatar_emoji text,
  xp integer,
  active_days integer,
  last_week_xp integer
)
language sql stable security definer set search_path = '' as $$
  with me as (select (select auth.uid()) as id),
  week as (
    select date_trunc('week', now() at time zone 'utc')::date as monday
  ),
  players as (
    select me.id from me where me.id is not null
    union
    select case when f.requester_id = me.id then f.addressee_id
                else f.requester_id end
    from public.friendships f, me
    where f.status = 'accepted' and me.id in (f.requester_id, f.addressee_id)
      and not public.is_blocked_pair(f.requester_id, f.addressee_id)
  )
  select p.id, p.username, p.avatar_emoji,
    coalesce(sum(e.xp) filter (where e.unit_on >= week.monday), 0)::integer,
    count(distinct e.unit_on) filter (where e.unit_on >= week.monday)::integer,
    coalesce(sum(e.xp) filter (where e.unit_on < week.monday), 0)::integer
  from players
  join public.profiles p on p.id = players.id
  cross join week
  left join public.player_xp_events e
    on e.user_id = p.id
   and e.unit_on >= week.monday - 7 and e.unit_on < week.monday + 7
  group by p.id, p.username, p.avatar_emoji
  order by 4 desc, 5 desc, lower(p.username);
$$;
revoke all on function public.get_friend_league() from public, anon;
grant execute on function public.get_friend_league() to authenticated;

notify pgrst, 'reload schema';
