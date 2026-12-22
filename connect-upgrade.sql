-- Brain Arena Connect upgrade
-- Safe to re-run. Keeps existing conversation history while removing subject-room types.

begin;

update public.connect_conversations
set conversation_type='group',
    title='Group chat',
    subject_key=null,
    description=case when description='' then 'Converted from the legacy default-room setup.' else description end
where conversation_type='subject';

alter table public.connect_conversations
drop constraint if exists connect_conversations_conversation_type_check;
alter table public.connect_conversations
add constraint connect_conversations_conversation_type_check
check (conversation_type in ('direct','group'));

drop policy if exists connect_conversations_create_secure on public.connect_conversations;
create policy connect_conversations_create_secure
on public.connect_conversations for insert to authenticated
with check (
  created_by=auth.uid()
  and connect_is_verified_unrestricted_student()
  and conversation_type in ('direct','group')
);

commit;

create or replace function public.connect_open_direct_conversation(p_target_user_id uuid)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_uid uuid:=auth.uid(); v_id uuid;
begin
 if v_uid is null or p_target_user_id is null or p_target_user_id=v_uid then raise exception 'Choose another signed-in student.'; end if;
 if not public.connect_is_verified_unrestricted_student() then raise exception 'Verified unrestricted Connect access is required.'; end if;
 if not exists(select 1 from auth.users u where u.id=p_target_user_id and u.email_confirmed_at is not null and u.is_anonymous=false)
    or exists(select 1 from public.connect_user_restrictions r where r.user_id=p_target_user_id and (r.restricted_until is null or r.restricted_until>now())) then
   raise exception 'That account is not available on Connect.';
 end if;
 if exists(select 1 from public.connect_blocks b where (b.blocker_id=v_uid and b.blocked_id=p_target_user_id) or (b.blocker_id=p_target_user_id and b.blocked_id=v_uid)) then
   raise exception 'A direct conversation is unavailable because one account has blocked the other.';
 end if;
 select c.id into v_id from public.connect_conversations c
 where c.conversation_type='direct'
   and exists(select 1 from public.connect_conversation_members a where a.conversation_id=c.id and a.user_id=v_uid)
   and exists(select 1 from public.connect_conversation_members b where b.conversation_id=c.id and b.user_id=p_target_user_id)
   and (select count(*) from public.connect_conversation_members x where x.conversation_id=c.id)=2
 order by c.created_at desc limit 1;
 if v_id is not null then return v_id; end if;
 insert into public.connect_conversations(conversation_type,created_by) values('direct',v_uid) returning id into v_id;
 insert into public.connect_conversation_members(conversation_id,user_id,member_role) values(v_id,p_target_user_id,'member');
 return v_id;
end;
$function$;

create or replace function public.connect_add_group_member(p_conversation_id uuid,p_target_user_id uuid)
returns boolean language plpgsql security definer set search_path=''
as $function$
declare v_type text;
begin
 if auth.uid() is null or not public.connect_is_verified_unrestricted_student() then raise exception 'Verified unrestricted Connect access is required.'; end if;
 select conversation_type into v_type from public.connect_conversations where id=p_conversation_id;
 if v_type is distinct from 'group' then raise exception 'This is not a group conversation.'; end if;
 if not public.connect_is_conversation_admin(p_conversation_id) then raise exception 'Only group owners and admins can add members.'; end if;
 if not exists(select 1 from auth.users u where u.id=p_target_user_id and u.email_confirmed_at is not null and u.is_anonymous=false)
    or exists(select 1 from public.connect_user_restrictions r where r.user_id=p_target_user_id and (r.restricted_until is null or r.restricted_until>now())) then
   raise exception 'That account is not available on Connect.';
 end if;
 if exists(select 1 from public.connect_conversation_members m where m.conversation_id=p_conversation_id and m.user_id=p_target_user_id) then return true; end if;
 insert into public.connect_conversation_members(conversation_id,user_id,member_role) values(p_conversation_id,p_target_user_id,'member');
 return true;
end;
$function$;

create or replace function public.connect_set_my_display_name(p_display_name text)
returns boolean language plpgsql security definer set search_path=''
as $function$
declare v_uid uuid:=auth.uid(); v_name text:=btrim(coalesce(p_display_name,'')); v_username text;
begin
 if v_uid is null or not public.connect_is_verified_unrestricted_student() then raise exception 'Verified unrestricted Connect access is required.'; end if;
 if char_length(v_name)<2 or char_length(v_name)>40 then raise exception 'Display name must be 2 to 40 characters.'; end if;
 v_username:='user_'||substr(replace(v_uid::text,'-',''),1,12);
 insert into public.connect_profiles(user_id,username,display_name) values(v_uid,v_username,v_name)
 on conflict(user_id) do update set display_name=excluded.display_name,updated_at=now();
 update public.brain_arena_leaderboard set display_name=v_name,updated_at=now() where user_id=v_uid;
 return true;
end;
$function$;

create or replace function public.connect_student_directory()
returns table(user_id uuid,display_name text,username text,total_points integer,questions_answered integer,rank_position bigint)
language plpgsql stable security definer set search_path='public','auth'
as $function$
declare v_uid uuid:=auth.uid(); v_round timestamptz;
begin
 if v_uid is null or not public.connect_is_verified_unrestricted_student() then raise exception 'Verified, unrestricted student access required.'; end if;
 v_round:=date_trunc('week',now());
 return query
 with student_records as (
  select u.id as student_id,
   coalesce(nullif(btrim(cp.display_name),''),nullif(btrim(lb.display_name),''),nullif(btrim(u.raw_user_meta_data->>'display_name'),''),nullif(btrim(u.raw_user_meta_data->>'full_name'),'')) as student_name,
   cp.username as student_username,lb.total_points as points,lb.questions_answered as answered,
   lb.correct_answers as correct,lb.updated_at as score_updated
  from auth.users u
  left join public.connect_profiles cp on cp.user_id=u.id
  left join lateral (
   select b.display_name,b.total_points,b.questions_answered,b.correct_answers,b.updated_at
   from public.brain_arena_leaderboard b where b.user_id=u.id and b.round_start=v_round order by b.updated_at desc limit 1
  ) lb on true
  where u.is_anonymous=false and u.email_confirmed_at is not null
   and not exists(select 1 from public.connect_user_restrictions r where r.user_id=u.id and (r.restricted_until is null or r.restricted_until>now()))
 ),named_students as (
  select * from student_records where student_name is not null and char_length(student_name) between 2 and 40
 ),ranked_students as (
  select *,case when points is not null then rank() over(order by points desc nulls last,correct desc nulls last,score_updated asc nulls last) else null end as student_rank from named_students
 )
 select student_id,student_name,student_username,points,answered,student_rank from ranked_students order by (student_rank is null),student_rank,student_name;
end;
$function$;

revoke all on function public.connect_open_direct_conversation(uuid) from public,anon;
grant execute on function public.connect_open_direct_conversation(uuid) to authenticated;
revoke all on function public.connect_add_group_member(uuid,uuid) from public,anon;
grant execute on function public.connect_add_group_member(uuid,uuid) to authenticated;
revoke all on function public.connect_set_my_display_name(text) from public,anon;
grant execute on function public.connect_set_my_display_name(text) to authenticated;
revoke all on function public.connect_student_directory() from public,anon;
grant execute on function public.connect_student_directory() to authenticated;


-- =========================================================
-- WEEKLY ₦500 AIRTIME REWARD
-- One winner per completed Monday–Sunday round.
-- Students never receive direct access to award records.
-- =========================================================

create table if not exists public.weekly_airtime_awards (
  id uuid primary key default gen_random_uuid(),
  week_start date not null unique,
  winner_user_id uuid not null references auth.users(id) on delete restrict,
  winner_display_name text not null,
  amount_ngn integer not null default 500 check (amount_ngn=500),
  status text not null default 'pending' check (status in ('pending','sent')),
  selected_at timestamptz not null default now(),
  confirmed_by uuid references auth.users(id),
  confirmed_at timestamptz,
  delivery_reference text,
  admin_notes text
);

alter table public.weekly_airtime_awards enable row level security;
revoke all on public.weekly_airtime_awards from public, anon;
grant select on public.weekly_airtime_awards to authenticated;

drop policy if exists "Admins view weekly airtime awards" on public.weekly_airtime_awards;
create policy "Admins view weekly airtime awards"
on public.weekly_airtime_awards
for select to authenticated
using (public.connect_is_admin());

create or replace function public.admin_finalize_weekly_airtime_award(p_week_start date)
returns setof public.weekly_airtime_awards
language plpgsql
security definer
set search_path to 'public','auth'
as $function$
declare
  v_winner record;
  v_current_week date := date_trunc('week',now())::date;
begin
  if auth.uid() is null or not public.connect_is_admin() then
    raise exception 'Admin access required.';
  end if;
  if p_week_start is null
     or extract(isodow from p_week_start) <> 1
     or p_week_start >= v_current_week then
    raise exception 'Only a completed Monday-to-Sunday round can be finalized.';
  end if;

  select b.user_id,b.display_name
    into v_winner
  from public.brain_arena_leaderboard b
  where b.round_start >= p_week_start::timestamptz
    and b.round_start < (p_week_start + 7)::timestamptz
  order by b.total_points desc,
           b.correct_answers desc,
           b.updated_at asc,
           b.user_id asc
  limit 1;

  if v_winner.user_id is null then
    raise exception 'No leaderboard entries were found for that week.';
  end if;

  insert into public.weekly_airtime_awards
    (week_start,winner_user_id,winner_display_name,amount_ngn,status)
  values (p_week_start,v_winner.user_id,v_winner.display_name,500,'pending')
  on conflict (week_start) do nothing;

  return query
    select * from public.weekly_airtime_awards a
    where a.week_start=p_week_start;
end;
$function$;

create or replace function public.admin_confirm_weekly_airtime_award(
  p_award_id uuid,
  p_delivery_reference text default null,
  p_admin_notes text default null
)
returns setof public.weekly_airtime_awards
language plpgsql
security definer
set search_path to 'public','auth'
as $function$
begin
  if auth.uid() is null or not public.connect_is_admin() then
    raise exception 'Admin access required.';
  end if;

  update public.weekly_airtime_awards
  set status='sent',
      confirmed_by=auth.uid(),
      confirmed_at=now(),
      delivery_reference=nullif(left(trim(coalesce(p_delivery_reference,'')),160),''),
      admin_notes=nullif(left(trim(coalesce(p_admin_notes,'')),1000),'')
  where id=p_award_id and status='pending';

  if not found then
    raise exception 'Award not found or already processed.';
  end if;

  return query
    select * from public.weekly_airtime_awards
    where id=p_award_id;
end;
$function$;

revoke all on function public.admin_finalize_weekly_airtime_award(date) from public,anon;
grant execute on function public.admin_finalize_weekly_airtime_award(date) to authenticated;
revoke all on function public.admin_confirm_weekly_airtime_award(uuid,text,text) from public,anon;
grant execute on function public.admin_confirm_weekly_airtime_award(uuid,text,text) to authenticated;

-- The cron-only worker is kept in a non-exposed schema and cannot be
-- executed by anonymous or signed-in students.
create extension if not exists pg_cron with schema pg_catalog;
create schema if not exists brain_arena_internal;
revoke all on schema brain_arena_internal from public,anon,authenticated;

create or replace function brain_arena_internal.finalize_previous_weekly_airtime_award()
returns void
language plpgsql
security definer
set search_path = pg_catalog,public,pg_temp
as $function$
declare
  v_week_start date := (date_trunc('week',now())::date - 7);
  v_winner record;
begin
  select b.user_id,b.display_name
    into v_winner
  from public.brain_arena_leaderboard b
  where b.round_start >= v_week_start::timestamptz
    and b.round_start < (v_week_start + 7)::timestamptz
  order by b.total_points desc,
           b.correct_answers desc,
           b.updated_at asc,
           b.user_id asc
  limit 1;

  if v_winner.user_id is null then
    return;
  end if;

  insert into public.weekly_airtime_awards
    (week_start,winner_user_id,winner_display_name,amount_ngn,status)
  values (v_week_start,v_winner.user_id,v_winner.display_name,500,'pending')
  on conflict (week_start) do nothing;
end;
$function$;

revoke all on function brain_arena_internal.finalize_previous_weekly_airtime_award()
  from public,anon,authenticated;

do $schedule$
begin
  if exists (
    select 1 from cron.job
    where jobname='brain-arena-weekly-airtime-finalizer'
  ) then
    perform cron.unschedule(jobid)
    from cron.job
    where jobname='brain-arena-weekly-airtime-finalizer';
  end if;

  perform cron.schedule(
    'brain-arena-weekly-airtime-finalizer',
    '10 0 * * 1',
    'select brain_arena_internal.finalize_previous_weekly_airtime_award();'
  );
end;
$schedule$;
