-- Optional post-install verification, run as the database owner in one execution.
-- Creates uniquely named synthetic auth rows directly in SQL, never sends email,
-- does not touch existing users, and ROLLS BACK all test records and helpers.
-- Do not remove BEGIN/ROLLBACK or execute only a selected middle section.
begin;
set local statement_timeout='60s';

create temporary table tm_qa_people(name text primary key,id uuid not null,email text not null);
insert into tm_qa_people(name,id,email)
select name,id,'tripmate-qa-'||id::text||'@example.invalid'
from (select name,gen_random_uuid() id from unnest(array['owner','member','outsider']) name) fixture;
create temporary table tm_qa_state(key text primary key,value jsonb not null);
create temporary table tm_qa_checks(message text);
grant select on tm_qa_people to authenticated,anon;
grant select,insert,update on tm_qa_state,tm_qa_checks to authenticated,anon;

insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data)
select id,email,now(),jsonb_build_object('full_name','TripMate SQL QA '||name) from tm_qa_people;

create function pg_temp.tm_qa_as(p_name text) returns void language plpgsql set search_path='' as $$
declare u uuid;
begin
  select id into strict u from pg_temp.tm_qa_people where name=p_name;
  perform set_config('request.jwt.claim.sub',u::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated')::text,true);
end $$;
create function pg_temp.tm_qa_check(p_condition boolean,p_message text) returns void language plpgsql set search_path='' as $$
begin
  if p_condition is distinct from true then raise exception 'QA FAILED: %',p_message; end if;
  insert into pg_temp.tm_qa_checks values(p_message);
end $$;
create function pg_temp.tm_qa_denied(p_sql text,p_expected text,p_message text) returns void language plpgsql set search_path='' as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlstate=p_expected or position(p_expected in sqlerrm)>0 then
      insert into pg_temp.tm_qa_checks values(p_message);
      return;
    end if;
    raise;
  end;
  raise exception 'QA FAILED: operation unexpectedly succeeded: %',p_message;
end $$;

insert into tm_qa_state values('document',jsonb_build_object(
  'id','qa_'||replace(gen_random_uuid()::text,'-',''),'title','Transactional QA trip',
  'destination',jsonb_build_object('name','Hunza','region','Gilgit-Baltistan','category','Valley','asset','hunza','lat',36.3167,'lng',74.65,'description','Synthetic QA fixture'),
  'start','2026-12-20','end','2026-12-23','budget',100000,'group',true,'purpose','Leisure',
  'activities','[]'::jsonb,'tasks','[]'::jsonb,'expenses','[]'::jsonb
));

set local role authenticated;
select pg_temp.tm_qa_as('owner');
select pg_temp.tm_qa_check((public.tm_save_trip(value->>'id',value,0)->>'revision')::int=1,'Owner can create a trip') from tm_qa_state where key='document';
select pg_temp.tm_qa_check((public.tm_save_trip(value->>'id',value,0)->>'revision')::int=1,'Retry of creation is idempotent') from tm_qa_state where key='document';
select pg_temp.tm_qa_denied(format('update public.tm_trips set revision=900 where id=%L',value->>'id'),'42501','Even an owner cannot write a table directly') from tm_qa_state where key='document';
select pg_temp.tm_qa_denied('select tripmate_private.member_net(''arbitrary'',''00000000-0000-0000-0000-000000000000'')','42501','Private helper is not exposed to clients');

insert into tm_qa_state
select 'invite',public.tm_invite_member(value->>'id',(select email from tm_qa_people where name='member')) from tm_qa_state where key='document';
select public.tm_save_private(value->>'id',jsonb_build_object('expenses',jsonb_build_array(jsonb_build_object(
  'id','qa_private','title','Private fixture','category','Other','amount',123,'payer',auth.uid(),'participants',jsonb_build_array(auth.uid()),'date','2026-12-20T10:00:00Z','personal',true)),
  'reminders','[]'::jsonb),0) from tm_qa_state where key='document';
select public.tm_save_preferences('{"favorites":["hunza"],"hiddenDestinations":[],"darkMode":true}',0);

select pg_temp.tm_qa_as('outsider');
select pg_temp.tm_qa_check(jsonb_array_length(public.tm_load()->'trips')=0,'Outsider cannot load another trip');
select pg_temp.tm_qa_check((select count(*) from public.tm_trips)=0,'Direct SELECT obeys trip RLS');
select pg_temp.tm_qa_check((select count(*) from public.tm_private_data)=0,'Direct SELECT hides private records');
select pg_temp.tm_qa_check((select count(*) from public.tm_preferences)=0,'Preferences stay account-specific');
select pg_temp.tm_qa_denied(format('select public.tm_accept_invite(%L)',value->>'id'),'TM_INVITATION_NOT_FOUND','Wrong account cannot accept an invitation') from tm_qa_state where key='invite';

select pg_temp.tm_qa_as('member');
select pg_temp.tm_qa_check(jsonb_array_length(public.tm_load()->'invitations')=1,'Exact invited email receives an in-app invitation');
select public.tm_accept_invite((value->>'id')::uuid) from tm_qa_state where key='invite';
select pg_temp.tm_qa_check(jsonb_array_length(public.tm_load()->'trips'->0->'members')=2,'Acceptance creates real membership');
select pg_temp.tm_qa_check(public.tm_load()->'trips'->0->'private_document'='{"expenses":[],"reminders":[]}'::jsonb,'Shared snapshot does not leak owner personal records');
select pg_temp.tm_qa_denied(format('select public.tm_delete_trip(%L,2)',value->>'id'),'TM_OWNER_REQUIRED','Member cannot delete the trip') from tm_qa_state where key='document';
select pg_temp.tm_qa_denied(format('select public.tm_save_trip(%L,%L::jsonb,2)',value->>'id',jsonb_set(value,'{budget}','200000')),'TM_OWNER_REQUIRED','Only the owner changes trip settings') from tm_qa_state where key='document';

update tm_qa_state set value=jsonb_set(value,'{expenses}',jsonb_build_array(jsonb_build_object(
  'id','qa_shared','title','Shared fixture','category','Food','amount',101,
  'payer',(select id from tm_qa_people where name='owner'),
  'participants',jsonb_build_array((select id from tm_qa_people where name='owner'),auth.uid()),
  'date','2026-12-20T10:00:00Z','personal',false))) where key='document';
select pg_temp.tm_qa_check((public.tm_save_trip(value->>'id',value,2)->>'revision')::int=3,'Member can add valid shared expenses') from tm_qa_state where key='document';
insert into tm_qa_state select 'settlement',public.tm_record_settlement(value->>'id','qa_'||replace(gen_random_uuid()::text,'-',''),auth.uid(),(select id from tm_qa_people where name='owner'),30,'Synthetic bookkeeping') from tm_qa_state where key='document';
select pg_temp.tm_qa_check(value->>'status'='pending','Debtor-submitted transfer starts pending') from tm_qa_state where key='settlement';
select pg_temp.tm_qa_denied(format('select public.tm_confirm_settlement(%L)',value->>'id'),'TM_RECIPIENT_REQUIRED','Sender cannot confirm receipt') from tm_qa_state where key='settlement';

select pg_temp.tm_qa_as('owner');
select pg_temp.tm_qa_denied(format('select public.tm_save_trip(%L,%L::jsonb,1)',value->>'id',jsonb_set(value,'{title}','"Stale edit"')),'TM_CONFLICT','Stale changed document is rejected') from tm_qa_state where key='document';
select pg_temp.tm_qa_check((public.tm_save_trip(value->>'id',value,1)->>'revision')::int=3,'Already-applied identical retry returns current revision') from tm_qa_state where key='document';
select public.tm_confirm_settlement(value->>'id') from tm_qa_state where key='settlement';
select pg_temp.tm_qa_check(public.tm_load()->'trips'->0->'settlements'->0->>'status'='confirmed','Recipient can confirm receipt');
select pg_temp.tm_qa_check(public.tm_load()->'trips'->0->'settlements'->0->'expense_ids'='["qa_shared"]'::jsonb,'Confirmation locks its expense history');
select pg_temp.tm_qa_denied(format('select public.tm_save_trip(%L,%L::jsonb,3)',value->>'id',jsonb_set(value,'{expenses,0,amount}','201')),'TM_SETTLED_EXPENSE_LOCKED','Settled expenses cannot be rewritten') from tm_qa_state where key='document';
select pg_temp.tm_qa_denied(format('select public.tm_record_settlement(%L,%L,%L,%L,21,'''')',value->>'id','qa_overpay_'||gen_random_uuid()::text,(select id from tm_qa_people where name='member'),auth.uid()),'TM_BALANCE_CHANGED','Paisa remainder and confirmed payments prevent overpayment') from tm_qa_state where key='document';
select pg_temp.tm_qa_denied(format('select public.tm_remove_member(%L,%L)',value->>'id',(select id from tm_qa_people where name='member')),'TM_MEMBER_HAS_RECORDS','Financially referenced members cannot be removed') from tm_qa_state where key='document';
select public.tm_delete_trip(value->>'id',3) from tm_qa_state where key='document';
select pg_temp.tm_qa_check(jsonb_array_length(public.tm_load()->'trips')=0,'Owner can delete the trip with its current revision');

set local role anon;
select pg_temp.tm_qa_denied('select public.tm_load()','42501','Anonymous callers cannot execute application RPCs');
select pg_temp.tm_qa_denied('select * from public.tm_trips','42501','Anonymous callers cannot read application tables');
reset role;
select 'PASS: '||count(*)||' transactional hosted smoke assertions; all synthetic users and records will now be rolled back.' as result from tm_qa_checks;
rollback;
