-- Brain Arena: keep past-question IDs separate from academic question-bank IDs.
-- This migration is intentionally staged on a review branch; it has not been applied.

alter table public.question_attempts
  add column if not exists past_question_id uuid;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'question_attempts_past_question_id_fkey'
      and conrelid = 'public.question_attempts'::regclass
  ) then
    alter table public.question_attempts
      add constraint question_attempts_past_question_id_fkey
      foreign key (past_question_id)
      references public.past_questions(id)
      on delete cascade;
  end if;
end
$$;

drop index if exists public.question_attempts_one_answer_per_past_session_idx;

create unique index if not exists question_attempts_one_answer_per_past_session_idx
  on public.question_attempts (past_question_session_id, past_question_id)
  where past_question_session_id is not null;

create or replace function public.submit_past_question_answer(
  p_session_id uuid,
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
  attempted_at timestamptz
)
language plpgsql
security definer
set search_path to ''
as $function$
#variable_conflict use_column
declare
  v_user_id uuid;
  v_correct_option text;
  v_explanation text;
  v_attempt_id uuid;
  v_attempted_at timestamptz;
  v_saved_option text;
  v_saved_correct boolean;
  v_selected text;
  v_display_name text;
  v_new_attempt boolean := false;
  v_had_prior_attempt boolean := false;
begin
  v_user_id := auth.uid();

  if v_user_id is null then
    raise exception using errcode = '28000',
      message = 'Sign in before submitting an answer.';
  end if;

  if not public.connect_is_verified_unrestricted_student() then
    raise exception using errcode = '42501',
      message = 'Verified, unrestricted student access is required.';
  end if;

  v_selected := upper(btrim(coalesce(p_selected_option, '')));
  if v_selected not in ('A', 'B', 'C', 'D') then
    raise exception using errcode = '22023',
      message = 'Select one answer: A, B, C or D.';
  end if;

  if not exists (
    select 1
    from public.past_question_set_sessions s
    where s.session_id = p_session_id
      and s.user_id = v_user_id
      and p_question_id = any(s.question_ids)
  ) then
    raise exception using errcode = '42501',
      message = 'This question is not part of your question set.';
  end if;

  select upper(pq.correct_option), pq.explanation
    into v_correct_option, v_explanation
  from public.past_questions pq
  where pq.id = p_question_id
    and pq.is_published = true
    and (
      (pq.exam_board = 'School Practice'
        and pq.question_type = 'Original practice'
        and pq.source_verified = false)
      or
      (pq.exam_board in ('WAEC', 'JAMB', 'NECO')
        and pq.source_verified = true)
    );

  if not found then
    raise exception using errcode = 'P0002',
      message = 'This question is unavailable or not approved for delivery.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_user_id::text || '|' || p_question_id::text, 0)
  );

  select exists (
    select 1
    from public.question_attempts qa
    where qa.user_id = v_user_id
      and qa.past_question_id = p_question_id
  ) into v_had_prior_attempt;

  insert into public.question_attempts (
    user_id,
    question_id,
    past_question_id,
    selected_option,
    is_correct,
    past_question_session_id
  )
  values (
    v_user_id,
    null,
    p_question_id,
    v_selected,
    v_selected = v_correct_option,
    p_session_id
  )
  on conflict (past_question_session_id, past_question_id)
    where past_question_session_id is not null
  do nothing
  returning id, attempted_at, selected_option, is_correct
    into v_attempt_id, v_attempted_at, v_saved_option, v_saved_correct;

  if v_attempt_id is not null then
    v_new_attempt := true;
  else
    select qa.id, qa.attempted_at, qa.selected_option, qa.is_correct
      into v_attempt_id, v_attempted_at, v_saved_option, v_saved_correct
    from public.question_attempts qa
    where qa.user_id = v_user_id
      and qa.past_question_id = p_question_id
      and qa.past_question_session_id = p_session_id
    limit 1;

    if not found then
      raise exception using errcode = 'P0001',
        message = 'The answer could not be saved. Please try again.';
    end if;
  end if;

  if v_new_attempt and not v_had_prior_attempt then
    select coalesce(
      nullif(btrim(cp.display_name), ''),
      nullif(btrim(u.raw_user_meta_data->>'display_name'), ''),
      nullif(btrim(u.raw_user_meta_data->>'full_name'), ''),
      'Student ' || left(replace(v_user_id::text, '-', ''), 8)
    )
    into v_display_name
    from auth.users u
    left join public.connect_profiles cp on cp.user_id = u.id
    where u.id = v_user_id;

    insert into public.brain_arena_leaderboard (
      user_id,
      display_name,
      total_points,
      questions_answered,
      correct_answers,
      tracking_code,
      round_start,
      updated_at
    )
    values (
      v_user_id,
      coalesce(v_display_name, 'Brain Arena member'),
      case when v_saved_correct then 1 else 0 end,
      1,
      case when v_saved_correct then 1 else 0 end,
      gen_random_uuid()::text,
      date_trunc('week', now()),
      now()
    )
    on conflict (user_id, round_start) do update set
      display_name = excluded.display_name,
      total_points = public.brain_arena_leaderboard.total_points + excluded.total_points,
      questions_answered = public.brain_arena_leaderboard.questions_answered + 1,
      correct_answers = public.brain_arena_leaderboard.correct_answers + excluded.correct_answers,
      updated_at = now();
  end if;

  return query
  select v_attempt_id, p_question_id, v_saved_option,
    v_correct_option, v_saved_correct, v_explanation, v_attempted_at;
end;
$function$;

create or replace function public.finish_past_question_set(p_session_id uuid)
returns table(
  session_id uuid,
  correct_count integer,
  wrong_count integer,
  total_questions integer,
  score_percent numeric,
  completed_at timestamptz
)
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_user_id uuid;
  v_question_ids uuid[];
  v_completed_at timestamptz;
  v_answered integer;
  v_correct integer;
  v_total integer;
begin
  v_user_id := auth.uid();

  if v_user_id is null then
    raise exception using errcode = '28000',
      message = 'Sign in before submitting this question set.';
  end if;

  if not public.connect_is_verified_unrestricted_student() then
    raise exception using errcode = '42501',
      message = 'Verified, unrestricted student access is required.';
  end if;

  select s.question_ids, s.completed_at
    into v_question_ids, v_completed_at
  from public.past_question_set_sessions s
  where s.session_id = p_session_id
    and s.user_id = v_user_id
  for update;

  if not found then
    raise exception using errcode = '42501',
      message = 'This question set does not belong to your account.';
  end if;

  v_total := coalesce(pg_catalog.cardinality(v_question_ids), 0);
  if v_total <> 80 then
    raise exception using errcode = 'P0001',
      message = 'This question set is not a complete 80-question set.';
  end if;

  select
    count(distinct qa.past_question_id)::integer,
    count(*) filter (where qa.is_correct)::integer
  into v_answered, v_correct
  from public.question_attempts qa
  where qa.user_id = v_user_id
    and qa.past_question_session_id = p_session_id
    and qa.past_question_id = any(v_question_ids);

  if v_answered <> 80 then
    raise exception using errcode = 'P0001',
      message = format(
        'Only %s of 80 answers are saved. Please return to unanswered questions before submitting.',
        v_answered
      );
  end if;

  update public.past_question_set_sessions s
  set completed_at = coalesce(s.completed_at, now())
  where s.session_id = p_session_id
    and s.user_id = v_user_id
  returning s.completed_at into v_completed_at;

  return query
  select
    p_session_id,
    coalesce(v_correct, 0),
    80 - coalesce(v_correct, 0),
    80,
    round((coalesce(v_correct, 0)::numeric / 80) * 100, 1),
    v_completed_at;
end;
$function$;

create or replace function public.get_my_past_question_review(p_session_id uuid)
returns table(
  attempt_id uuid,
  question_id uuid,
  question_text text,
  selected_option text,
  correct_option text,
  is_correct boolean,
  explanation text,
  attempted_at timestamptz
)
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_user_id uuid;
  v_question_ids uuid[];
begin
  v_user_id := auth.uid();

  if v_user_id is null then
    raise exception using errcode = '28000',
      message = 'Sign in to review your answers.';
  end if;

  select s.question_ids into v_question_ids
  from public.past_question_set_sessions s
  where s.session_id = p_session_id
    and s.user_id = v_user_id;

  if not found then
    raise exception using errcode = '42501',
      message = 'This question set does not belong to your account.';
  end if;

  return query
  select
    qa.id,
    pq.id,
    pq.question_text,
    qa.selected_option,
    pq.correct_option,
    qa.is_correct,
    pq.explanation,
    qa.attempted_at
  from public.question_attempts qa
  join public.past_questions pq on pq.id = qa.past_question_id
  where qa.user_id = v_user_id
    and qa.past_question_session_id = p_session_id
    and pq.id = any(v_question_ids)
    and pq.is_published = true
  order by pg_catalog.array_position(v_question_ids, pq.id);
end;
$function$;
