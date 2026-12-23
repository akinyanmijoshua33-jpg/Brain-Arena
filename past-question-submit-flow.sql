-- Explicit, idempotent submission and server-side scoring for 80-question Past Questions sets.
alter table public.past_question_set_sessions
  add column if not exists completed_at timestamptz;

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
set search_path = ''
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
  select s.question_ids, s.completed_at into v_question_ids, v_completed_at
  from public.past_question_set_sessions s
  where s.session_id = p_session_id and s.user_id = v_user_id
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
  select count(distinct qa.question_id)::integer,
         count(*) filter (where qa.is_correct)::integer
    into v_answered, v_correct
  from public.question_attempts qa
  where qa.user_id = v_user_id
    and qa.past_question_session_id = p_session_id
    and qa.question_id = any(v_question_ids);
  if v_answered <> 80 then
    raise exception using errcode = 'P0001',
      message = format('Only %s of 80 answers are saved. Complete the remaining questions before submitting.', v_answered);
  end if;
  update public.past_question_set_sessions s
  set completed_at = coalesce(s.completed_at, now())
  where s.session_id = p_session_id and s.user_id = v_user_id
  returning s.completed_at into v_completed_at;
  return query select p_session_id,coalesce(v_correct,0),80-coalesce(v_correct,0),80,
    round((coalesce(v_correct,0)::numeric/80)*100,1),v_completed_at;
end;
$function$;
revoke all on function public.finish_past_question_set(uuid) from public, anon;
grant execute on function public.finish_past_question_set(uuid) to authenticated;
