-- Brain Arena Academic Centre access and 3-day trial
-- Run once in the Supabase SQL editor. Re-running is safe.

create table if not exists public.academic_access_trials (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  class_level text not null check (class_level in ('SS1','SS2','SS3')),
  term text not null check (term in ('First Term','Second Term','Third Term')),
  started_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '3 days'),
  created_at timestamptz not null default now(),
  unique(user_id,class_level,term)
);

alter table public.academic_access_trials enable row level security;
revoke all on public.academic_access_trials from public,anon;
grant select on public.academic_access_trials to authenticated;

drop policy if exists "Users can read own academic trial" on public.academic_access_trials;
create policy "Users can read own academic trial"
on public.academic_access_trials
for select to authenticated
using ((select auth.uid())=user_id);

create or replace function public.academic_access_status(
  p_class_level text,
  p_term text,
  p_start_trial boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_trial public.academic_access_trials%rowtype;
  v_paid boolean;
begin
  if v_uid is null then
    raise exception 'Sign in to start your free trial.';
  end if;

  if not exists (
    select 1 from auth.users u
    where u.id=v_uid
      and u.email_confirmed_at is not null
      and u.is_anonymous=false
  ) then
    raise exception 'Confirm your email before accessing the Academic Centre.';
  end if;

  if p_class_level not in ('SS1','SS2','SS3')
     or p_term not in ('First Term','Second Term','Third Term') then
    raise exception 'Invalid class or term.';
  end if;

  select exists(
    select 1 from public.payment_submissions ps
    where coalesce(ps.user_id,ps.linked_user_id)=v_uid
      and ps.status='approved'
      and ps.access_starts_at<=now()
      and ps.access_expires_at>now()
  ) into v_paid;

  if v_paid then
    return jsonb_build_object('allowed',true,'reason','premium','price_ngn',1000,'duration_days',30);
  end if;

  select * into v_trial
  from public.academic_access_trials
  where user_id=v_uid and class_level=p_class_level and term=p_term;

  if not found then
    if not p_start_trial then
      return jsonb_build_object('allowed',false,'reason','trial_available','trial_days',3,'price_ngn',1000,'duration_days',30);
    end if;

    insert into public.academic_access_trials(user_id,class_level,term)
    values(v_uid,p_class_level,p_term)
    on conflict(user_id,class_level,term) do nothing
    returning * into v_trial;

    if v_trial.id is null then
      select * into v_trial
      from public.academic_access_trials
      where user_id=v_uid and class_level=p_class_level and term=p_term;
    end if;

    if v_trial.id is not null and v_trial.expires_at>now() then
      return jsonb_build_object('allowed',true,'reason','trial_started','started_at',v_trial.started_at,'expires_at',v_trial.expires_at,'trial_days',3);
    end if;
  end if;

  if v_trial.expires_at>now() then
    return jsonb_build_object('allowed',true,'reason','trial_active','started_at',v_trial.started_at,'expires_at',v_trial.expires_at,'trial_days',3);
  end if;

  return jsonb_build_object('allowed',false,'reason','trial_expired','expires_at',v_trial.expires_at,'price_ngn',1000,'duration_days',30);
end;
$function$;

revoke all on function public.academic_access_status(text,text,boolean) from public,anon;
grant execute on function public.academic_access_status(text,text,boolean) to authenticated;

drop policy if exists "Published syllabus readable" on public.syllabus_topics;
drop policy if exists "Published topic questions are readable" on public.academic_topic_questions;

revoke select on public.syllabus_topics from public,anon;
revoke select on public.academic_topic_questions from public,anon;
grant select on public.syllabus_topics to authenticated;
grant select on public.academic_topic_questions to authenticated;

create policy "Students access syllabus with class term entitlement"
on public.syllabus_topics
for select to authenticated
using (
  is_published=true
  and (
    public.connect_is_admin()
    or coalesce((public.academic_access_status(class_level,term,false)->>'allowed')::boolean,false)
  )
);

create policy "Students access topic questions with class term entitlement"
on public.academic_topic_questions
for select to authenticated
using (
  is_published=true
  and exists (
    select 1 from public.syllabus_topics st
    where st.id=topic_id
      and st.is_published=true
      and (
        public.connect_is_admin()
        or coalesce((public.academic_access_status(st.class_level,st.term,false)->>'allowed')::boolean,false)
      )
  )
);
