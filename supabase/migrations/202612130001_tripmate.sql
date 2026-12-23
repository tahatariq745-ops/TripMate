-- TripMate V8: shared trips, private records, invitations and settlements.
-- Run once with the Supabase SQL editor as the project database owner.
-- Additive only: existing auth users and other application tables are untouched.
begin;

create schema if not exists tripmate_private;
revoke all on schema tripmate_private from public, anon, authenticated;

create table if not exists public.tm_trips (
  id text primary key check (id ~ '^[A-Za-z0-9_-]{1,100}$'),
  owner_id uuid not null references auth.users(id),
  document jsonb not null,
  revision bigint not null default 1 check (revision > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.tm_members (
  trip_id text not null references public.tm_trips(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','member')),
  joined_at timestamptz not null default now(),
  primary key (trip_id,user_id)
);
create unique index if not exists tm_members_one_owner on public.tm_members(trip_id) where role='owner';
create index if not exists tm_members_user on public.tm_members(user_id,trip_id);
create table if not exists public.tm_private_data (
  trip_id text not null,
  user_id uuid not null,
  document jsonb not null,
  revision bigint not null default 1 check (revision > 0),
  updated_at timestamptz not null default now(),
  primary key (trip_id,user_id),
  foreign key (trip_id,user_id) references public.tm_members(trip_id,user_id) on delete cascade
);
create table if not exists public.tm_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  document jsonb not null,
  revision bigint not null default 1 check (revision > 0),
  updated_at timestamptz not null default now()
);
create table if not exists public.tm_invitations (
  id uuid primary key default gen_random_uuid(),
  trip_id text not null references public.tm_trips(id) on delete cascade,
  email text not null check (email=lower(btrim(email)) and length(email)<=254),
  invited_by uuid not null references auth.users(id),
  status text not null default 'pending' check (status in ('pending','accepted','declined','revoked')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now()+interval '7 days'),
  updated_at timestamptz not null default now()
);
create unique index if not exists tm_invitations_pending on public.tm_invitations(trip_id,email) where status='pending';
create index if not exists tm_invitations_recipient on public.tm_invitations(email,status);
create table if not exists public.tm_settlements (
  id text primary key check (id ~ '^[A-Za-z0-9_-]{1,100}$'),
  trip_id text not null references public.tm_trips(id) on delete cascade,
  from_user_id uuid not null,
  to_user_id uuid not null,
  amount bigint not null check (amount between 1 and 9000000000000),
  status text not null check (status in ('pending','confirmed','rejected')),
  notes text not null default '' check (length(notes)<=500),
  expense_ids text[] not null default array[]::text[],
  created_by uuid not null references auth.users(id),
  confirmed_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  confirmed_at timestamptz,
  check (from_user_id<>to_user_id),
  foreign key (trip_id,from_user_id) references public.tm_members(trip_id,user_id),
  foreign key (trip_id,to_user_id) references public.tm_members(trip_id,user_id)
);
alter table public.tm_settlements add column if not exists expense_ids text[] not null default array[]::text[];
create index if not exists tm_settlements_trip on public.tm_settlements(trip_id,created_at);
create table if not exists public.tm_activity_log (
  id bigint generated always as identity primary key,
  trip_id text not null references public.tm_trips(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  event text not null,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists tm_activity_trip on public.tm_activity_log(trip_id,id desc);

create or replace function tripmate_private.require_user() returns uuid
language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
  if u is null or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null) then
    raise exception 'TM_AUTH_REQUIRED';
  end if;
  return u;
end $$;

create or replace function tripmate_private.is_member(p_trip_id text) returns boolean
language sql stable security definer set search_path='' as $$
  select auth.uid() is not null and exists(
    select 1 from public.tm_members where trip_id=p_trip_id and user_id=auth.uid()
  )
$$;
create or replace function tripmate_private.is_owner(p_trip_id text) returns boolean
language sql stable security definer set search_path='' as $$
  select auth.uid() is not null and exists(
    select 1 from public.tm_trips where id=p_trip_id and owner_id=auth.uid()
  )
$$;
create or replace function tripmate_private.my_email() returns text
language sql stable security definer set search_path='' as $$
  select lower(email) from auth.users where id=auth.uid() and email_confirmed_at is not null
$$;
create or replace function tripmate_private.log_event(p_trip_id text,p_event text,p_metadata jsonb default '{}'::jsonb)
returns void language sql security definer set search_path='' as $$
  insert into public.tm_activity_log(trip_id,actor_id,event,metadata)
  values(p_trip_id,auth.uid(),p_event,p_metadata)
$$;

-- Helpers reject malformed documents before a save reaches the tables.
create or replace function tripmate_private.keys_allowed(p_value jsonb,p_keys text[]) returns boolean
language sql immutable set search_path='' as $$
  select jsonb_typeof(p_value)='object' and not exists(
    select 1 from jsonb_object_keys(p_value) k where not (k=any(p_keys))
  )
$$;
create or replace function tripmate_private.valid_text(p_value jsonb,p_min int,p_max int) returns boolean
language sql immutable set search_path='' as $$
  select coalesce(jsonb_typeof(p_value)='string' and length(btrim(p_value#>>'{}')) between p_min and p_max,false)
$$;
create or replace function tripmate_private.valid_number(p_value jsonb,p_min numeric,p_max numeric,p_integer boolean default false)
returns boolean language plpgsql immutable set search_path='' as $$
declare n numeric;
begin
  if p_value is null or jsonb_typeof(p_value)<>'number' then return false; end if;
  n:=(p_value#>>'{}')::numeric;
  -- Integer fields use canonical JSON integers, never floating-point money.
  return n between p_min and p_max and (not p_integer or (p_value#>>'{}') ~ '^[0-9]+$');
exception when others then return false;
end $$;
create or replace function tripmate_private.valid_date(p_value jsonb) returns boolean
language plpgsql immutable set search_path='' as $$
declare d timestamptz;
begin
  if not tripmate_private.valid_text(p_value,10,40) or (p_value#>>'{}') !~ '^\d{4}-\d{2}-\d{2}' then return false; end if;
  d:=(p_value#>>'{}')::timestamptz;
  return d>='2000-01-01'::timestamptz and d<'2200-01-01'::timestamptz;
exception when others then return false;
end $$;
create or replace function tripmate_private.valid_destination(p_value jsonb) returns boolean
language plpgsql immutable set search_path='' as $$
begin
  return tripmate_private.keys_allowed(p_value,array['name','region','category','asset','lat','lng','description','photo','credit'])
    and tripmate_private.valid_text(p_value->'name',1,120)
    and tripmate_private.valid_text(p_value->'region',0,160)
    and tripmate_private.valid_text(p_value->'category',0,80)
    and tripmate_private.valid_text(p_value->'asset',0,100)
    and tripmate_private.valid_text(p_value->'description',0,2000)
    and tripmate_private.valid_number(p_value->'lat',-90,90)
    and tripmate_private.valid_number(p_value->'lng',-180,180)
    and (p_value->>'photo' is null or tripmate_private.valid_text(p_value->'photo',0,1000))
    and (p_value->>'credit' is null or tripmate_private.valid_text(p_value->'credit',0,1000));
exception when others then return false;
end $$;

create or replace function tripmate_private.validate_expenses(p_items jsonb,p_members text[],p_personal boolean,p_uid uuid)
returns void language plpgsql immutable set search_path='' as $$
declare e jsonb; ids text[]; item_ids text[]:=array[]::text[]; item_id text;
begin
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items)>1000 then raise exception 'TM_INVALID_EXPENSE'; end if;
  for e in select value from jsonb_array_elements(p_items) loop
    item_id:=e->>'id';
    if not tripmate_private.keys_allowed(e,array['id','title','category','amount','payer','participants','date','personal'])
      or not tripmate_private.valid_text(e->'id',1,100) or item_id=any(item_ids)
      or not tripmate_private.valid_text(e->'title',1,120)
      or not tripmate_private.valid_text(e->'category',1,80)
      or not tripmate_private.valid_number(e->'amount',1,9000000000000,true)
      or not tripmate_private.valid_date(e->'date')
      or jsonb_typeof(e->'personal') is distinct from 'boolean'
      or (e->>'personal')::boolean is distinct from p_personal
      or jsonb_typeof(e->'participants') is distinct from 'array'
      or jsonb_array_length(e->'participants') not between 1 and 30
      or not coalesce((e->>'payer')=any(p_members),false)
    then raise exception 'TM_INVALID_EXPENSE'; end if;
    select array_agg(value#>>'{}') into ids from jsonb_array_elements(e->'participants');
    if exists(select 1 from jsonb_array_elements(e->'participants') v where jsonb_typeof(v)<>'string')
      or exists(select 1 from unnest(ids) x where not (x=any(p_members)))
      or cardinality(ids)<>(select count(distinct x) from unnest(ids) x)
      or (p_personal and ((e->>'payer')<>p_uid::text or ids<>array[p_uid::text]))
    then raise exception 'TM_INVALID_EXPENSE'; end if;
    item_ids:=array_append(item_ids,item_id);
  end loop;
end $$;

create or replace function tripmate_private.validate_trip(p_id text,p_doc jsonb,p_members text[],p_uid uuid)
returns void language plpgsql immutable set search_path='' as $$
declare a jsonb; t jsonb; seen text[]:=array[]::text[]; first_day date; last_day date;
begin
  if p_id is null or p_id !~ '^[A-Za-z0-9_-]{1,100}$'
    or not tripmate_private.keys_allowed(p_doc,array['id','title','destination','start','end','budget','group','purpose','activities','tasks','expenses'])
    or octet_length(p_doc::text)>500000
    or (p_doc->>'id') is distinct from p_id
    or not tripmate_private.valid_text(p_doc->'title',1,60)
    or not tripmate_private.valid_text(p_doc->'purpose',1,80)
    or not tripmate_private.valid_destination(p_doc->'destination')
    or not tripmate_private.valid_date(p_doc->'start') or not tripmate_private.valid_date(p_doc->'end')
    or not tripmate_private.valid_text(p_doc->'start',10,10) or not tripmate_private.valid_text(p_doc->'end',10,10)
    or not tripmate_private.valid_number(p_doc->'budget',1,9000000000000,true)
    or jsonb_typeof(p_doc->'group') is distinct from 'boolean'
    or jsonb_typeof(p_doc->'activities') is distinct from 'array' or jsonb_array_length(p_doc->'activities')>1000
    or jsonb_typeof(p_doc->'tasks') is distinct from 'array' or jsonb_array_length(p_doc->'tasks')>1000
  then raise exception 'TM_INVALID_TRIP'; end if;
  first_day:=left(p_doc->>'start',10)::date; last_day:=left(p_doc->>'end',10)::date;
  if last_day<first_day or last_day-first_day>365 or (not (p_doc->>'group')::boolean and cardinality(p_members)>1) then raise exception 'TM_INVALID_TRIP'; end if;
  for a in select value from jsonb_array_elements(p_doc->'activities') loop
    if not tripmate_private.keys_allowed(a,array['id','title','date','place','notes','done'])
      or not tripmate_private.valid_text(a->'id',1,100) or (a->>'id')=any(seen)
      or not tripmate_private.valid_text(a->'title',1,120)
      or not tripmate_private.valid_text(a->'place',0,200)
      or not tripmate_private.valid_text(a->'notes',0,2000)
      or not tripmate_private.valid_date(a->'date')
      or jsonb_typeof(a->'done') is distinct from 'boolean'
    then raise exception 'TM_INVALID_ACTIVITY'; end if;
    -- All current catalogue destinations are in Pakistan.
    if ((a->>'date')::timestamptz at time zone 'Asia/Karachi')::date not between first_day and last_day then raise exception 'TM_INVALID_ACTIVITY'; end if;
    seen:=array_append(seen,a->>'id');
  end loop;
  seen:=array[]::text[];
  for t in select value from jsonb_array_elements(p_doc->'tasks') loop
    if not tripmate_private.keys_allowed(t,array['id','title','assignee','done'])
      or not tripmate_private.valid_text(t->'id',1,100) or (t->>'id')=any(seen)
      or not tripmate_private.valid_text(t->'title',1,120)
      or not coalesce((t->>'assignee')=any(p_members),false)
      or jsonb_typeof(t->'done') is distinct from 'boolean'
    then raise exception 'TM_INVALID_TASK'; end if;
    seen:=array_append(seen,t->>'id');
  end loop;
  perform tripmate_private.validate_expenses(p_doc->'expenses',p_members,false,p_uid);
end $$;

create or replace function tripmate_private.validate_private(p_doc jsonb,p_uid uuid,p_shared jsonb,p_existing jsonb default '{}'::jsonb)
returns void language plpgsql immutable set search_path='' as $$
declare r jsonb; seen text[]:=array[]::text[];
begin
  if not tripmate_private.keys_allowed(p_doc,array['expenses','reminders']) or octet_length(p_doc::text)>500000
    or jsonb_typeof(p_doc->'reminders') is distinct from 'array' or jsonb_array_length(p_doc->'reminders')>500
  then raise exception 'TM_INVALID_PRIVATE'; end if;
  perform tripmate_private.validate_expenses(p_doc->'expenses',array[p_uid::text],true,p_uid);
  for r in select value from jsonb_array_elements(p_doc->'reminders') loop
    if not tripmate_private.keys_allowed(r,array['id','title','kind','when','location','radius','activityId','minutesBefore','done'])
      or not tripmate_private.valid_text(r->'id',1,100) or (r->>'id')=any(seen)
      or not tripmate_private.valid_text(r->'title',1,120)
      or not coalesce((r->>'kind') in ('dateTime','location','activity'),false)
      or jsonb_typeof(r->'done') is distinct from 'boolean'
      or not tripmate_private.valid_number(r->'radius',50,100000,true)
      or not tripmate_private.valid_number(r->'minutesBefore',0,10080,true)
      or (r->>'when' is not null and not tripmate_private.valid_date(r->'when'))
      or (r->>'location' is not null and not tripmate_private.valid_destination(r->'location'))
      or (r->>'activityId' is not null and not tripmate_private.valid_text(r->'activityId',1,100))
    then raise exception 'TM_INVALID_REMINDER'; end if;
    if (r->>'kind'='dateTime' and r->>'when' is null)
      or (r->>'kind'='location' and r->>'location' is null)
      or (r->>'kind'='activity' and not exists(select 1 from jsonb_array_elements(p_shared->'activities') a where a->>'id'=r->>'activityId')
        and not exists(select 1 from jsonb_array_elements(p_existing->'reminders') old_reminder
          where old_reminder->>'id'=r->>'id' and old_reminder->>'kind'='activity' and old_reminder->>'activityId'=r->>'activityId'))
    then raise exception 'TM_INVALID_REMINDER'; end if;
    seen:=array_append(seen,r->>'id');
  end loop;
end $$;

create or replace function public.tm_save_trip(p_id text,p_document jsonb,p_expected_revision bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); t public.tm_trips; member_ids text[]; created boolean:=false;
begin
  if p_expected_revision is null or p_expected_revision<0 then raise exception 'TM_CONFLICT'; end if;
  -- Advisory lock also serializes creation of the same client ID and membership changes.
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||coalesce(p_id,''),0));
  select * into t from public.tm_trips where id=p_id for update;
  if not found then
    if p_expected_revision<>0 then raise exception 'TM_CONFLICT'; end if;
    member_ids:=array[u::text];
    perform tripmate_private.validate_trip(p_id,p_document,member_ids,u);
    insert into public.tm_trips(id,owner_id,document) values(p_id,u,p_document) returning * into t;
    insert into public.tm_members(trip_id,user_id,role) values(p_id,u,'owner');
    created:=true;
  else
    if not tripmate_private.is_member(p_id) then raise exception 'TM_NOT_MEMBER'; end if;
    if t.document=p_document then
      return jsonb_build_object('revision',t.revision,'updated_at',t.updated_at);
    end if;
    if t.revision<>p_expected_revision then raise exception 'TM_CONFLICT'; end if;
    if t.owner_id<>u and (t.document-array['activities','tasks','expenses']) is distinct from (p_document-array['activities','tasks','expenses']) then
      raise exception 'TM_OWNER_REQUIRED';
    end if;
    select array_agg(user_id::text) into member_ids from public.tm_members where trip_id=p_id;
    perform tripmate_private.validate_trip(p_id,p_document,member_ids,u);
    -- A confirmed transfer locks the expense records the receiver acknowledged.
    -- New expenses remain editable until a subsequent transfer covers them.
    if exists(
      select 1 from jsonb_array_elements(t.document->'expenses') old_expense
      where exists(select 1 from public.tm_settlements s where s.trip_id=p_id and s.status='confirmed' and (old_expense->>'id')=any(s.expense_ids))
        and not exists(select 1 from jsonb_array_elements(p_document->'expenses') new_expense where new_expense=old_expense)
    ) then raise exception 'TM_SETTLED_EXPENSE_LOCKED'; end if;
    update public.tm_trips set document=p_document,revision=revision+1,updated_at=now() where id=p_id returning * into t;
  end if;
  perform tripmate_private.log_event(p_id,case when created then 'trip_created' else 'trip_updated' end);
  return jsonb_build_object('revision',t.revision,'updated_at',t.updated_at);
end $$;

create or replace function public.tm_save_private(p_trip_id text,p_document jsonb,p_expected_revision bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); t public.tm_trips; p public.tm_private_data; existing boolean;
begin
  if p_expected_revision is null or p_expected_revision<0 then raise exception 'TM_CONFLICT'; end if;
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||coalesce(p_trip_id,''),0));
  select * into t from public.tm_trips where id=p_trip_id for update;
  if not found or not tripmate_private.is_member(p_trip_id) then raise exception 'TM_NOT_MEMBER'; end if;
  select * into p from public.tm_private_data where trip_id=p_trip_id and user_id=u for update;
  existing:=found;
  perform tripmate_private.validate_private(p_document,u,t.document,coalesce(p.document,'{}'::jsonb));
  if not existing then
    if p_expected_revision is distinct from 0 then raise exception 'TM_CONFLICT'; end if;
    insert into public.tm_private_data(trip_id,user_id,document) values(p_trip_id,u,p_document) returning * into p;
  else
    if p.document=p_document then return jsonb_build_object('revision',p.revision,'updated_at',p.updated_at); end if;
    if p.revision<>p_expected_revision then raise exception 'TM_CONFLICT'; end if;
    if p.document<>p_document then
      update public.tm_private_data set document=p_document,revision=revision+1,updated_at=now() where trip_id=p_trip_id and user_id=u returning * into p;
    end if;
  end if;
  -- No shared activity entry: private spending/reminder activity remains private.
  return jsonb_build_object('revision',p.revision,'updated_at',p.updated_at);
end $$;

create or replace function public.tm_save_preferences(p_document jsonb,p_expected_revision bigint)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); p public.tm_preferences; a jsonb; key text;
begin
  if p_expected_revision is null or p_expected_revision<0 then raise exception 'TM_CONFLICT'; end if;
  if not tripmate_private.keys_allowed(p_document,array['favorites','hiddenDestinations','darkMode'])
    or octet_length(p_document::text)>20000 or jsonb_typeof(p_document->'darkMode') is distinct from 'boolean'
  then raise exception 'TM_INVALID_PREFERENCES'; end if;
  foreach key in array array['favorites','hiddenDestinations'] loop
    if jsonb_typeof(p_document->key) is distinct from 'array' or jsonb_array_length(p_document->key)>200 then raise exception 'TM_INVALID_PREFERENCES'; end if;
    for a in select value from jsonb_array_elements(p_document->key) loop
      if not tripmate_private.valid_text(a,1,120) then raise exception 'TM_INVALID_PREFERENCES'; end if;
    end loop;
  end loop;
  perform pg_advisory_xact_lock(hashtextextended('tripmate-user:'||u::text,0));
  select * into p from public.tm_preferences where user_id=u for update;
  if not found then
    if p_expected_revision is distinct from 0 then raise exception 'TM_CONFLICT'; end if;
    insert into public.tm_preferences(user_id,document) values(u,p_document) returning * into p;
  else
    if p.document=p_document then return jsonb_build_object('revision',p.revision,'updated_at',p.updated_at); end if;
    if p.revision<>p_expected_revision then raise exception 'TM_CONFLICT'; end if;
    if p.document<>p_document then
      update public.tm_preferences set document=p_document,revision=revision+1,updated_at=now() where user_id=u returning * into p;
    end if;
  end if;
  return jsonb_build_object('revision',p.revision,'updated_at',p.updated_at);
end $$;

create or replace function public.tm_delete_trip(p_id text,p_expected_revision bigint)
returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); t public.tm_trips;
begin
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||coalesce(p_id,''),0));
  select * into t from public.tm_trips where id=p_id for update;
  if not found then return; end if;
  if t.owner_id<>u then raise exception 'TM_OWNER_REQUIRED'; end if;
  if t.revision is distinct from p_expected_revision then raise exception 'TM_CONFLICT'; end if;
  delete from public.tm_trips where id=p_id;
end $$;

create or replace function public.tm_invite_member(p_trip_id text,p_email text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); t public.tm_trips; e text:=lower(btrim(p_email)); i public.tm_invitations;
begin
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||coalesce(p_trip_id,''),0));
  select * into t from public.tm_trips where id=p_trip_id for update;
  if not found or t.owner_id<>u then raise exception 'TM_OWNER_REQUIRED'; end if;
  if not (t.document->>'group')::boolean then raise exception 'TM_GROUP_REQUIRED'; end if;
  if e is null or length(e)>254 or e !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then raise exception 'TM_INVALID_EMAIL'; end if;
  if e=tripmate_private.my_email() or exists(select 1 from public.tm_members m join auth.users a on a.id=m.user_id where m.trip_id=p_trip_id and lower(a.email)=e) then raise exception 'TM_ALREADY_MEMBER'; end if;
  if (select count(*) from public.tm_members where trip_id=p_trip_id)>=30 then raise exception 'TM_MEMBER_LIMIT'; end if;
  if (select count(*) from public.tm_invitations where trip_id=p_trip_id and status='pending' and expires_at>now())>=30 then raise exception 'TM_INVITATION_LIMIT'; end if;
  insert into public.tm_invitations(trip_id,email,invited_by) values(p_trip_id,e,u)
  on conflict (trip_id,email) where status='pending'
  do update set expires_at=now()+interval '7 days',updated_at=now() returning * into i;
  perform tripmate_private.log_event(p_trip_id,'member_invited',jsonb_build_object('invitation_id',i.id));
  return jsonb_build_object('id',i.id,'trip_id',i.trip_id,'email',i.email,'status',i.status,'expires_at',i.expires_at);
end $$;

create or replace function public.tm_accept_invite(p_invite_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); i public.tm_invitations; t public.tm_trips;
begin
  select * into i from public.tm_invitations where id=p_invite_id;
  if not found or i.email is distinct from tripmate_private.my_email() then raise exception 'TM_INVITATION_NOT_FOUND'; end if;
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||i.trip_id,0));
  select * into i from public.tm_invitations where id=p_invite_id for update;
  if i.status='accepted' and tripmate_private.is_member(i.trip_id) then return jsonb_build_object('trip_id',i.trip_id); end if;
  if i.status<>'pending' or i.expires_at<=now() then raise exception 'TM_INVITATION_EXPIRED'; end if;
  select * into t from public.tm_trips where id=i.trip_id for update;
  if not found or not (t.document->>'group')::boolean then raise exception 'TM_GROUP_REQUIRED'; end if;
  if (select count(*) from public.tm_members where trip_id=i.trip_id)>=30 then raise exception 'TM_MEMBER_LIMIT'; end if;
  insert into public.tm_members(trip_id,user_id,role) values(i.trip_id,u,'member') on conflict do nothing;
  update public.tm_invitations set status='accepted',updated_at=now() where id=i.id;
  update public.tm_trips set revision=revision+1,updated_at=now() where id=i.trip_id;
  perform tripmate_private.log_event(i.trip_id,'member_joined',jsonb_build_object('user_id',u));
  return jsonb_build_object('trip_id',i.trip_id);
end $$;

create or replace function public.tm_decline_invite(p_invite_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); i public.tm_invitations;
begin
  select * into i from public.tm_invitations where id=p_invite_id for update;
  if not found or i.email is distinct from tripmate_private.my_email() then raise exception 'TM_INVITATION_NOT_FOUND'; end if;
  if i.status='declined' then return; end if;
  if i.status<>'pending' then raise exception 'TM_INVITATION_EXPIRED'; end if;
  update public.tm_invitations set status='declined',updated_at=now() where id=i.id;
end $$;
create or replace function public.tm_revoke_invite(p_invite_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); i public.tm_invitations;
begin
  select * into i from public.tm_invitations where id=p_invite_id;
  if not found then return; end if;
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||i.trip_id,0));
  if not tripmate_private.is_owner(i.trip_id) then raise exception 'TM_OWNER_REQUIRED'; end if;
  update public.tm_invitations set status='revoked',updated_at=now() where id=i.id and status='pending';
end $$;
create or replace function public.tm_remove_member(p_trip_id text,p_user_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); t public.tm_trips;
begin
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||coalesce(p_trip_id,''),0));
  select * into t from public.tm_trips where id=p_trip_id for update;
  if not found or t.owner_id<>u then raise exception 'TM_OWNER_REQUIRED'; end if;
  if p_user_id=t.owner_id then raise exception 'TM_CANNOT_REMOVE_OWNER'; end if;
  if exists(select 1 from jsonb_array_elements(t.document->'expenses') e where e->>'payer'=p_user_id::text or (e->'participants')?p_user_id::text)
    or exists(select 1 from jsonb_array_elements(t.document->'tasks') a where a->>'assignee'=p_user_id::text)
    or exists(select 1 from public.tm_settlements where trip_id=p_trip_id and (from_user_id=p_user_id or to_user_id=p_user_id))
  then raise exception 'TM_MEMBER_HAS_RECORDS'; end if;
  delete from public.tm_members where trip_id=p_trip_id and user_id=p_user_id;
  if found then
    update public.tm_trips set revision=revision+1,updated_at=now() where id=p_trip_id;
    perform tripmate_private.log_event(p_trip_id,'member_removed',jsonb_build_object('user_id',p_user_id));
  end if;
end $$;

-- Integer paisa split, with remainders allocated in the saved participant order.
create or replace function tripmate_private.member_net(p_trip_id text,p_user_id uuid)
returns bigint language plpgsql stable security definer set search_path='' as $$
declare e jsonb; n bigint:=0; amount bigint; count_members int; ordinal bigint; settled bigint;
begin
  for e in select value from jsonb_array_elements((select document->'expenses' from public.tm_trips where id=p_trip_id)) loop
    amount:=(e->>'amount')::bigint; count_members:=jsonb_array_length(e->'participants');
    if e->>'payer'=p_user_id::text then n:=n+amount; end if;
    select ord into ordinal from jsonb_array_elements_text(e->'participants') with ordinality x(member,ord) where member=p_user_id::text;
    if ordinal is not null then n:=n-(amount/count_members)-(case when ordinal<=amount%count_members then 1 else 0 end); end if;
  end loop;
  select coalesce(sum(case when s.from_user_id=p_user_id then s.amount else -s.amount end),0)::bigint into settled
  from public.tm_settlements s where s.trip_id=p_trip_id and s.status='confirmed' and (s.from_user_id=p_user_id or s.to_user_id=p_user_id);
  return n+settled;
end $$;
create or replace function tripmate_private.check_settlement(p_trip_id text,p_from uuid,p_to uuid,p_amount bigint)
returns void language plpgsql stable security definer set search_path='' as $$
declare debt bigint; credit bigint;
begin
  if p_from is null or p_to is null or p_from=p_to or p_amount is null or p_amount not between 1 and 9000000000000
    or not exists(select 1 from public.tm_members where trip_id=p_trip_id and user_id=p_from)
    or not exists(select 1 from public.tm_members where trip_id=p_trip_id and user_id=p_to)
  then raise exception 'TM_INVALID_SETTLEMENT'; end if;
  debt:=-tripmate_private.member_net(p_trip_id,p_from); credit:=tripmate_private.member_net(p_trip_id,p_to);
  if debt<=0 or credit<=0 or p_amount>least(debt,credit) then raise exception 'TM_BALANCE_CHANGED'; end if;
end $$;
create or replace function public.tm_record_settlement(p_trip_id text,p_id text,p_from_user_id uuid,p_to_user_id uuid,p_amount bigint,p_notes text default '')
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); s public.tm_settlements; locked_ids text[]:=array[]::text[];
begin
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||coalesce(p_trip_id,''),0));
  if not tripmate_private.is_member(p_trip_id) then raise exception 'TM_NOT_MEMBER'; end if;
  if u<>p_from_user_id and u<>p_to_user_id then raise exception 'TM_SETTLEMENT_PARTY_REQUIRED'; end if;
  if p_id is null or p_id !~ '^[A-Za-z0-9_-]{1,100}$' or p_notes is null or length(p_notes)>500 then raise exception 'TM_INVALID_SETTLEMENT'; end if;
  select * into s from public.tm_settlements where id=p_id for update;
  if found then
    if s.trip_id=p_trip_id and s.created_by=u and s.from_user_id=p_from_user_id and s.to_user_id=p_to_user_id and s.amount=p_amount and s.notes=p_notes then return to_jsonb(s); end if;
    raise exception 'TM_CONFLICT';
  end if;
  perform tripmate_private.check_settlement(p_trip_id,p_from_user_id,p_to_user_id,p_amount);
  if u=p_to_user_id then
    select coalesce(array_agg(e->>'id'),array[]::text[]) into locked_ids
    from jsonb_array_elements((select document->'expenses' from public.tm_trips where id=p_trip_id)) e;
  end if;
  insert into public.tm_settlements(id,trip_id,from_user_id,to_user_id,amount,notes,created_by,status,confirmed_by,confirmed_at,expense_ids)
  values(p_id,p_trip_id,p_from_user_id,p_to_user_id,p_amount,p_notes,u,case when u=p_to_user_id then 'confirmed' else 'pending' end,
    case when u=p_to_user_id then u else null end,case when u=p_to_user_id then now() else null end,locked_ids) returning * into s;
  perform tripmate_private.log_event(p_trip_id,case when s.status='confirmed' then 'settlement_confirmed' else 'settlement_requested' end,jsonb_build_object('settlement_id',s.id));
  return to_jsonb(s);
end $$;
create or replace function public.tm_confirm_settlement(p_settlement_id text)
returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); s public.tm_settlements; locked_ids text[];
begin
  select * into s from public.tm_settlements where id=p_settlement_id;
  if not found or s.to_user_id<>u then raise exception 'TM_RECIPIENT_REQUIRED'; end if;
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||s.trip_id,0));
  select * into s from public.tm_settlements where id=p_settlement_id for update;
  if s.status='confirmed' then return; end if;
  if s.status<>'pending' then raise exception 'TM_INVALID_SETTLEMENT'; end if;
  perform tripmate_private.check_settlement(s.trip_id,s.from_user_id,s.to_user_id,s.amount);
  select coalesce(array_agg(e->>'id'),array[]::text[]) into locked_ids
  from jsonb_array_elements((select document->'expenses' from public.tm_trips where id=s.trip_id)) e;
  update public.tm_settlements set status='confirmed',confirmed_by=u,confirmed_at=now(),expense_ids=locked_ids where id=s.id;
  perform tripmate_private.log_event(s.trip_id,'settlement_confirmed',jsonb_build_object('settlement_id',s.id));
end $$;
create or replace function public.tm_reject_settlement(p_settlement_id text)
returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); s public.tm_settlements;
begin
  select * into s from public.tm_settlements where id=p_settlement_id;
  if not found or (u<>s.from_user_id and u<>s.to_user_id) then raise exception 'TM_SETTLEMENT_PARTY_REQUIRED'; end if;
  perform pg_advisory_xact_lock(hashtextextended('tripmate-trip:'||s.trip_id,0));
  select * into s from public.tm_settlements where id=p_settlement_id for update;
  if s.status='rejected' then return; end if;
  if s.status<>'pending' then raise exception 'TM_INVALID_SETTLEMENT'; end if;
  update public.tm_settlements set status='rejected' where id=s.id;
  perform tripmate_private.log_event(s.trip_id,'settlement_rejected',jsonb_build_object('settlement_id',s.id));
end $$;

create or replace function public.tm_load() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare u uuid:=tripmate_private.require_user(); result jsonb;
begin
  select jsonb_build_object(
    'schema_version',1,
    'server_time',now(),
    'trips',coalesce((select jsonb_agg(jsonb_build_object(
      'id',t.id,'owner_id',t.owner_id,'my_role',me.role,'revision',t.revision,'document',t.document,'updated_at',t.updated_at,
      'members',(select coalesce(jsonb_agg(jsonb_build_object('user_id',m.user_id,'name',left(coalesce(nullif(btrim(a.raw_user_meta_data->>'full_name'),''),nullif(btrim(a.raw_user_meta_data->>'name'),''),'Traveller'),120),'role',m.role) order by m.joined_at,m.user_id),'[]'::jsonb) from public.tm_members m join auth.users a on a.id=m.user_id where m.trip_id=t.id),
      'private_document',coalesce(p.document,'{"expenses":[],"reminders":[]}'::jsonb),'private_revision',coalesce(p.revision,0),
      'settlements',(select coalesce(jsonb_agg(to_jsonb(s) order by s.created_at),'[]'::jsonb) from public.tm_settlements s where s.trip_id=t.id),
      'invitations',case when t.owner_id=u then (select coalesce(jsonb_agg(to_jsonb(i) order by i.created_at desc),'[]'::jsonb) from public.tm_invitations i where i.trip_id=t.id and i.status='pending') else '[]'::jsonb end,
      'activity',(select coalesce(jsonb_agg(to_jsonb(l) order by l.id desc),'[]'::jsonb) from (select id,actor_id,event,metadata,created_at from public.tm_activity_log where trip_id=t.id order by id desc limit 50) l)
    ) order by t.updated_at desc) from public.tm_members me join public.tm_trips t on t.id=me.trip_id left join public.tm_private_data p on p.trip_id=t.id and p.user_id=u where me.user_id=u),'[]'::jsonb),
    'preferences',coalesce((select jsonb_build_object('document',document,'revision',revision) from public.tm_preferences where user_id=u),'{"document":{"favorites":[],"hiddenDestinations":[],"darkMode":false},"revision":0}'::jsonb),
    'invitations',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'trip_id',i.trip_id,'trip_title',t.document->>'title','invited_by',i.invited_by,'inviter_name',left(coalesce(nullif(btrim(a.raw_user_meta_data->>'full_name'),''),'Traveller'),120),'status',i.status,'created_at',i.created_at,'expires_at',i.expires_at) order by i.created_at desc) from public.tm_invitations i join public.tm_trips t on t.id=i.trip_id join auth.users a on a.id=i.invited_by where i.email=tripmate_private.my_email() and i.status='pending' and i.expires_at>now()),'[]'::jsonb)
  ) into result;
  return result;
end $$;

-- Read policies support realtime; writes occur only through validated RPCs.
alter table public.tm_trips enable row level security;
alter table public.tm_members enable row level security;
alter table public.tm_private_data enable row level security;
alter table public.tm_preferences enable row level security;
alter table public.tm_invitations enable row level security;
alter table public.tm_settlements enable row level security;
alter table public.tm_activity_log enable row level security;
drop policy if exists tm_trips_read on public.tm_trips;
create policy tm_trips_read on public.tm_trips for select to authenticated using(tripmate_private.is_member(id));
drop policy if exists tm_members_read on public.tm_members;
create policy tm_members_read on public.tm_members for select to authenticated using(tripmate_private.is_member(trip_id));
drop policy if exists tm_private_read on public.tm_private_data;
create policy tm_private_read on public.tm_private_data for select to authenticated using(user_id=(select auth.uid()) and tripmate_private.is_member(trip_id));
drop policy if exists tm_preferences_read on public.tm_preferences;
create policy tm_preferences_read on public.tm_preferences for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists tm_invitations_read on public.tm_invitations;
create policy tm_invitations_read on public.tm_invitations for select to authenticated using(tripmate_private.is_owner(trip_id) or email=(select tripmate_private.my_email()));
drop policy if exists tm_settlements_read on public.tm_settlements;
create policy tm_settlements_read on public.tm_settlements for select to authenticated using(tripmate_private.is_member(trip_id));
drop policy if exists tm_activity_read on public.tm_activity_log;
create policy tm_activity_read on public.tm_activity_log for select to authenticated using(tripmate_private.is_member(trip_id));

revoke all on public.tm_trips,public.tm_members,public.tm_private_data,public.tm_preferences,public.tm_invitations,public.tm_settlements,public.tm_activity_log from public,anon,authenticated;
grant select on public.tm_trips,public.tm_members,public.tm_private_data,public.tm_preferences,public.tm_invitations,public.tm_settlements,public.tm_activity_log to authenticated;
revoke all on all functions in schema tripmate_private from public,anon,authenticated;
grant usage on schema tripmate_private to authenticated;
grant execute on function tripmate_private.is_member(text),tripmate_private.is_owner(text),tripmate_private.my_email() to authenticated;

do $$
declare f record; table_name text;
begin
  for f in select p.oid::regprocedure as signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace
           where n.nspname='public' and p.proname in ('tm_load','tm_save_trip','tm_save_private','tm_save_preferences','tm_delete_trip','tm_invite_member','tm_accept_invite','tm_decline_invite','tm_revoke_invite','tm_remove_member','tm_record_settlement','tm_confirm_settlement','tm_reject_settlement') loop
    execute format('revoke all on function %s from public, anon, authenticated',f.signature);
    execute format('grant execute on function %s to authenticated',f.signature);
  end loop;
  -- The standard hosted Supabase publication is optional for local SQL tests.
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    -- Supabase does not apply RLS to DELETE payloads. Keep tables whose keys
    -- contain account IDs out of the publication; pull sync handles them.
    foreach table_name in array array['tm_members','tm_private_data','tm_preferences'] loop
      if exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=table_name) then
        execute format('alter publication supabase_realtime drop table public.%I',table_name);
      end if;
    end loop;
    foreach table_name in array array['tm_trips','tm_invitations','tm_settlements','tm_activity_log'] loop
      if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=table_name) then
        execute format('alter publication supabase_realtime add table public.%I',table_name);
      end if;
    end loop;
  end if;
end $$;

comment on table public.tm_private_data is 'Personal expenses and reminders. Readable only by their authenticated owner.';
comment on table public.tm_settlements is 'Bookkeeping acknowledgements only. No actual payment processor or transfer.';
comment on table public.tm_activity_log is 'Server-written shared-trip activity. Private records and credentials are never logged.';
commit;
