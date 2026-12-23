begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as
$$ select ('b1223000-0000-0000-0002-'||lpad(n::text,12,'0'))::uuid $$;
create function pg_temp.login(n int) returns text language sql as
$$ select set_config('request.jwt.claim.sub', pg_temp.u(n)::text, true) $$;
create function pg_temp.seat(n int, p_quest int) returns public.challenge_participants language sql as
$$ select p from public.challenge_participants p where user_id=pg_temp.u(n) and challenge_id=pg_temp.u(100+p_quest) $$;
create function pg_temp.outs(n int) returns bigint language sql as
$$ select count(*) from public.settlement_events where user_id=pg_temp.u(n) and kind='eliminated' $$;

insert into auth.users(id,email,raw_user_meta_data)
select pg_temp.u(n),'leave'||n||'@example.invalid',jsonb_build_object('username','leave_test_'||n)
from generate_series(1,4) n;
insert into public.challenges(id,creator_id,title,starts_on,duration_days,aura_gain,aura_penalty,max_strikes,mode,lifecycle,is_endless)
values (pg_temp.u(101),pg_temp.u(1),'Leave LMS',(now() at time zone 'utc')::date,10,100,25,3,'last_man_standing','active',true),
       (pg_temp.u(102),pg_temp.u(1),'Leave solo',(now() at time zone 'utc')::date,10,100,25,3,'solo','active',false);
insert into public.challenge_participants(challenge_id,user_id,created_at)
select pg_temp.u(100+q),pg_temp.u(n),now()-make_interval(mins=>100-n) from generate_series(1,4) n, generate_series(1,2) q;

select pg_temp.login(2);
select is(public.leave_challenge(pg_temp.u(101)),null,'quitting a running LMS quest names no successor');
select is((pg_temp.seat(2,1)).status,'eliminated','quitting eliminates');
select is((pg_temp.seat(2,1)).trophy_hidden_at,null,'the quest stays visible to watch');
select is(pg_temp.outs(2),1::bigint,'the elimination is recorded once');
select lives_ok($$select public.leave_challenge(pg_temp.u(101))$$,'an eliminated player can stop watching');
select isnt((pg_temp.seat(2,1)).trophy_hidden_at,null,'and the quest leaves their list');
select is((pg_temp.seat(2,1)).status,'eliminated','the seat stays on the roster');
select is(pg_temp.outs(2),1::bigint,'without a second elimination');
select lives_ok($$select public.leave_challenge(pg_temp.u(101))$$,'repeating it is harmless');
select is((select count(*) from public.challenge_participants where challenge_id=pg_temp.u(101) and status='active'),3::bigint,'nobody else is touched');

select pg_temp.login(3);
select throws_ok($$select public.hide_trophy(pg_temp.u(101))$$,'P0001','No finished quest to remove here.','a running seat cannot be hidden');
select public.leave_challenge(pg_temp.u(101));
select lives_ok($$select public.hide_trophy(pg_temp.u(101))$$,'an eliminated seat can be hidden');

select pg_temp.login(1);
select is(public.leave_challenge(pg_temp.u(102)),'leave_test_2','elsewhere the longest-standing player inherits');
select is(pg_temp.seat(1,2),null,'and the seat is gone');
select is(has_function_privilege('anon','public.leave_challenge(uuid)','execute'),false,'anon cannot leave');
select is(has_function_privilege('anon','public.hide_trophy(uuid)','execute'),false,'anon cannot hide');
select * from finish();
rollback;
