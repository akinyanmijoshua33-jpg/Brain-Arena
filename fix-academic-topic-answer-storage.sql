-- Academic topic attempts use their own FK column.
-- question_id remains reserved for question_bank / past-question attempts.
-- This prevents academic topic UUIDs from violating question_attempts_question_id_fkey.
alter table public.question_attempts
  add column if not exists academic_topic_question_id uuid
  references public.academic_topic_questions(id) on delete cascade;

alter table public.question_attempts
  alter column question_id drop not null;

create index if not exists question_attempts_academic_history_idx
  on public.question_attempts(user_id, academic_topic_question_id, attempted_at desc)
  where academic_topic_question_id is not null;

create or replace function public.submit_academic_topic_answer(
  p_question_id uuid,
  p_selected_option text
)
returns table(
  attempt_id uuid,
  question_id uuid,
  selected_option text,
  correct_option text,
  is_correct boolean,
  explanation text,
  attempted_at timestamptz,
  newly_scored boolean
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_selected text := upper(btrim(coalesce(p_selected_option,'')));
  v_correct text;
  v_explanation text;
  v_topic_id uuid;
  v_class text;
  v_term text;
  v_access jsonb;
  v_attempt_id uuid;
  v_saved_at timestamptz;
  v_first_attempt boolean;
  v_prior_correct boolean;
  v_is_correct boolean;
  v_newly_scored boolean := false;
  v_display_name text;
begin
  if v_uid is null then
    raise exception using errcode='28000',message='Sign in before submitting an answer.';
  end if;
  if v_selected not in ('A','B','C','D') then
    raise exception using errcode='22023',message='Select one answer: A, B, C or D.';
  end if;
  if not public.connect_is_verified_unrestricted_student() then
    raise exception using errcode='42501',message='Verified, unrestricted student access is required.';
  end if;

  select q.topic_id,upper(q.correct_option),q.explanation,st.class_level,st.term
    into v_topic_id,v_correct,v_explanation,v_class,v_term
  from public.academic_topic_questions as q
  join public.syllabus_topics as st on st.id=q.topic_id
  where q.id=p_question_id
    and q.is_published=true
    and st.is_published=true;

  if not found then
    raise exception using errcode='P0002',message='This published practice question is unavailable.';
  end if;

  v_access := public.academic_access_status(v_class,v_term,false);
  if coalesce((v_access->>'allowed')::boolean,false) is not true then
    raise exception using errcode='42501',message='Your trial or Premium access for this class and term is not active.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_uid::text || '|academic|' || p_question_id::text,0)
  );

  select not exists (
    select 1 from public.question_attempts as qa
    where qa.user_id=v_uid
      and qa.academic_topic_question_id=p_question_id
  ) into v_first_attempt;

  select exists (
    select 1 from public.question_attempts as qa
    where qa.user_id=v_uid
      and qa.academic_topic_question_id=p_question_id
      and qa.is_correct=true
  ) into v_prior_correct;

  v_is_correct := (v_selected=v_correct);
  v_newly_scored := v_is_correct and not v_prior_correct;

  insert into public.question_attempts as inserted_attempt
    (user_id,question_id,academic_topic_question_id,selected_option,is_correct,past_question_session_id)
  values(v_uid,null,p_question_id,v_selected,v_is_correct,null)
  returning inserted_attempt.id,inserted_attempt.attempted_at
    into v_attempt_id,v_saved_at;

  if v_first_attempt or v_newly_scored then
    select coalesce(
      nullif(btrim(cp.display_name),''),
      nullif(btrim(u.raw_user_meta_data->>'display_name'),''),
      nullif(btrim(u.raw_user_meta_data->>'full_name'),''),
      'Student '||left(replace(v_uid::text,'-',''),8)
    )
    into v_display_name
    from auth.users as u
    left join public.connect_profiles as cp on cp.user_id=u.id
    where u.id=v_uid;

    insert into public.brain_arena_leaderboard
      (user_id,display_name,total_points,questions_answered,correct_answers,tracking_code,round_start,updated_at)
    values
      (v_uid,coalesce(v_display_name,'Brain Arena member'),
       case when v_newly_scored then 1 else 0 end,
       case when v_first_attempt then 1 else 0 end,
       case when v_newly_scored then 1 else 0 end,
       gen_random_uuid()::text,date_trunc('week',now()),now())
    on conflict(user_id,round_start)
    do update set
      display_name=excluded.display_name,
      total_points=public.brain_arena_leaderboard.total_points+excluded.total_points,
      questions_answered=public.brain_arena_leaderboard.questions_answered+excluded.questions_answered,
      correct_answers=public.brain_arena_leaderboard.correct_answers+excluded.correct_answers,
      updated_at=now();
  end if;

  return query select v_attempt_id,p_question_id,v_selected,v_correct,
    v_is_correct,v_explanation,v_saved_at,v_newly_scored;
end;
$function$;

revoke all on function public.submit_academic_topic_answer(uuid,text) from public, anon;
grant execute on function public.submit_academic_topic_answer(uuid,text) to authenticated;

-- Keep the history index aligned with the academic question foreign key.
drop index if exists public.question_attempts_academic_history_idx;
create index question_attempts_academic_history_idx
  on public.question_attempts(user_id,academic_topic_question_id,attempted_at desc)
  where academic_topic_question_id is not null;
