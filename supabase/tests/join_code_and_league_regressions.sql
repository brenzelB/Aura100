begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as
$$ select ('b1223000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid $$;
create function pg_temp.q(n int) returns uuid language sql immutable as
$$ select ('b1223000-0000-0000-0001-'||lpad(n::text,12,'0'))::uuid $$;
create function pg_temp.login(n int) returns text language sql as
$$ select set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true) $$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users(id,email,raw_user_meta_data)
select pg_temp.u(n),'join'||n||'@example.invalid',jsonb_build_object('username','join_test_'||n)
from generate_series(1,6) n;

create function pg_temp.quest(n int, p_mode text, p_lifecycle text default 'active', p_start int default 1)
returns void language sql as $$
  insert into public.challenges(id,creator_id,title,starts_on,duration_days,aura_gain,aura_penalty,
    max_strikes,mode,lifecycle,is_endless)
  values(pg_temp.q(n),pg_temp.u(1),'Join '||p_mode,(now() at time zone 'utc')::date-p_start,10,100,25,3,
    p_mode,p_lifecycle,p_mode='last_man_standing');
  insert into public.challenge_participants(challenge_id,user_id,team)
  values(pg_temp.q(n),pg_temp.u(1),case when p_mode='versus' then 'red' end);
$$;
select pg_temp.quest(1,'solo'),pg_temp.quest(2,'versus'),
  pg_temp.quest(3,'last_man_standing','lobby'),pg_temp.quest(4,'last_man_standing'),
  pg_temp.quest(5,'solo','active',10);
insert into public.friendships(requester_id,addressee_id,status) values
 (pg_temp.u(1),pg_temp.u(2),'accepted'),(pg_temp.u(3),pg_temp.u(1),'accepted'),(pg_temp.u(4),pg_temp.u(1),'pending');
create temporary table codes(n int, code text); grant all on codes to authenticated;

select pg_temp.login(1);
set local role authenticated;
insert into codes values
 (1,public.get_quest_join_code(pg_temp.q(1))),(2,public.get_quest_join_code(pg_temp.q(2))),
 (3,public.get_quest_join_code(pg_temp.q(3)));
select matches(code,'^[A-HJ-NP-Z2-9]{8}$','code '||n||' uses the readable alphabet') from codes;
select is(public.get_quest_join_code(pg_temp.q(1)),(select code from codes where n=1),'the code is stable');
select throws_ok($$select public.get_quest_join_code(pg_temp.q(4))$$,'P0001','This Last Man Standing quest has already started.','a started LMS quest hands out no code');
select throws_ok($$select public.get_quest_join_code(pg_temp.q(5))$$,'P0001','This quest has already ended.','an ended quest hands out no code');
select throws_ok($$select * from public.quest_join_codes$$,'42501',null,'codes cannot be listed');
select throws_ok($$select public.join_quest_by_code((select code from codes where n=1))$$,'P0001','You are already in this quest.','members cannot join twice');

select pg_temp.login(2);
select throws_ok($$select public.get_quest_join_code(pg_temp.q(1))$$,'P0001','You are not an active participant of this quest.','outsiders get no code');
select throws_ok($$select public.preview_quest_by_code('ZZZZZZZZ')$$,'P0001','No quest found for this code.','unknown codes are refused');
select throws_ok($$select public.preview_quest_by_code(null)$$,'P0001','No quest found for this code.','an empty code is refused');
select is(public.preview_quest_by_code((select lower(left(code,4)||' - '||right(code,4)) from codes where n=1))->'quest'->>'title','Join solo','case, spaces and dashes do not matter');
select is(public.preview_quest_by_code((select code from codes where n=1))->>'already_joined','false','preview does not join');
select is(public.join_quest_by_code((select code from codes where n=1)),pg_temp.q(1),'joining returns the quest');
select throws_ok($$select public.get_quest_join_code(pg_temp.q(1),true)$$,'P0001','Only the quest owner can renew the code.','members cannot renew');
select is(public.join_quest_by_code((select code from codes where n=2)),pg_temp.q(2),'versus can be joined');
select is(public.join_quest_by_code((select code from codes where n=3)),pg_temp.q(3),'an LMS lobby can be joined');
reset role;
select is((select team from public.challenge_participants where challenge_id=pg_temp.q(2) and user_id=pg_temp.u(2)),'blue','joiners fill the smaller team');

-- An open invite is answered by joining through the code.
insert into public.invites(challenge_id,inviter_id,invitee_id) values(pg_temp.q(1),pg_temp.u(1),pg_temp.u(3));
select pg_temp.login(3);
set local role authenticated;
select lives_ok($$select public.join_quest_by_code((select code from codes where n=1))$$,'an invited player can use the code');
reset role;
select is((select status from public.invites where invitee_id=pg_temp.u(3)),'accepted','the invite is settled');

-- Renewing kills the old code.
select pg_temp.login(1);
set local role authenticated;
select isnt(public.get_quest_join_code(pg_temp.q(1),true),(select code from codes where n=1),'renewing changes the code');
select pg_temp.login(5);
select throws_ok($$select public.join_quest_by_code((select code from codes where n=1))$$,'P0001','No quest found for this code.','the old code is dead');
reset role;

-- A blocked player cannot tell the block from a wrong code.
insert into public.user_blocks(blocker_id,blocked_id) values(pg_temp.u(1),pg_temp.u(6));
select pg_temp.login(6);
set local role authenticated;
select throws_ok($$select public.preview_quest_by_code((select code from codes where n=2))$$,'P0001','No quest found for this code.','blocks look like unknown codes');
reset role;

-- League: self and accepted friends only, this week only, best first.
delete from public.player_xp_events where user_id::text like 'b1223000%';
insert into public.player_xp_events(user_id,challenge_id,unit_on,xp)
select pg_temp.u(u),pg_temp.q(1),date_trunc('week',now() at time zone 'utc')::date+d,x
from (values (1,0,40),(2,0,90),(2,-1,70),(3,-8,100),(4,0,100)) v(u,d,x);
select pg_temp.login(1);
set local role authenticated;
select results_eq($$select username,xp,active_days,last_week_xp from public.get_friend_league()$$,
 $$values ('join_test_2',90,1,70),('join_test_1',40,1,0),('join_test_3',0,0,0)$$,'league ranks me and accepted friends by this week');
reset role;
insert into public.user_blocks(blocker_id,blocked_id) values(pg_temp.u(2),pg_temp.u(1));
select pg_temp.login(1);
set local role authenticated;
select is((select count(*) from public.get_friend_league()),2::bigint,'blocked friends leave the league');
reset role;

set local role anon;
select throws_ok('select public.'||f,'42501',null,'anon cannot call '||f)
from unnest(array['get_friend_league()','join_quest_by_code(''x'')','preview_quest_by_code(''x'')','get_quest_join_code(null)','quest_by_join_code(''x'')','new_join_code()']) f;
reset role;
select * from finish();
rollback;
