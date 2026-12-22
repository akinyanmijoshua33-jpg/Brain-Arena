-- Brain Arena: past-question catalogue and retrieval RPCs.
-- Run after public.past_questions and its published/source constraints exist.
-- School Practice sets must contain exactly 80 original questions per difficulty.
-- WAEC/JAMB/NECO results are returned only when source_verified = true.

begin;

-- Public clients may read published questions through RLS, but must not
-- truncate the bank or create triggers / foreign-key references on it.
revoke truncate, references, trigger
on table public.past_questions
from anon, authenticated;

-- Prevent the same question from being published in multiple difficulty
-- levels for the same board, year and subject.
create unique index if not exists past_questions_no_cross_difficulty_duplicate_idx
on public.past_questions (
  exam_board,
  coalesce(exam_year, 0),
  subject_name,
  lower(regexp_replace(trim(question_text), '\s+', ' ', 'g'))
)
where is_published = true;

create or replace function public.get_past_question_catalog()
returns table (
  exam_board text,
  exam_year integer,
  subject_name text,
  difficulty text,
  question_type text,
  question_count integer,
  verified_count integer,
  all_source_verified boolean,
  exactly_80 boolean
)
language sql
stable
security invoker
set search_path = ''
as $function$
  select
    pq.exam_board,
    pq.exam_year,
    pq.subject_name,
    pq.difficulty,
    pq.question_type,
    count(*)::integer as question_count,
    count(*) filter (where pq.source_verified)::integer as verified_count,
    bool_and(pq.source_verified) as all_source_verified,
    (count(*) = 80) as exactly_80
  from public.past_questions as pq
  where pq.is_published = true
  group by
    pq.exam_board,
    pq.exam_year,
    pq.subject_name,
    pq.difficulty,
    pq.question_type
  order by
    pq.exam_board,
    pq.exam_year nulls first,
    pq.subject_name,
    case pq.difficulty
      when 'Foundation' then 1
      when 'Intermediate' then 2
      when 'Advanced' then 3
      else 4
    end,
    pq.question_type;
$function$;

create or replace function public.get_past_question_set(
  p_exam_board text,
  p_exam_year integer,
  p_subject_name text,
  p_difficulty text
)
returns table (
  id uuid,
  class_level text,
  exam_board text,
  exam_year integer,
  subject_name text,
  difficulty text,
  question_text text,
  option_a text,
  option_b text,
  option_c text,
  option_d text,
  correct_option text,
  explanation text,
  question_type text,
  source_verified boolean,
  source_name text,
  source_url text
)
language plpgsql
volatile
security invoker
set search_path = ''
as $function$
declare
  v_board text;
  v_difficulty text;
  v_count integer;
begin
  if p_exam_board is null or length(btrim(p_exam_board)) = 0 then
    raise exception using errcode = '22023', message = 'Choose an exam board.';
  end if;

  if p_subject_name is null or length(btrim(p_subject_name)) = 0 then
    raise exception using errcode = '22023', message = 'Choose a subject.';
  end if;

  v_board := case
    when lower(btrim(p_exam_board)) = 'school practice' then 'School Practice'
    else upper(btrim(p_exam_board))
  end;

  v_difficulty := case lower(btrim(coalesce(p_difficulty, '')))
    when 'foundation' then 'Foundation'
    when 'intermediate' then 'Intermediate'
    when 'advanced' then 'Advanced'
    else null
  end;

  if v_board not in ('School Practice', 'WAEC', 'JAMB', 'NECO') then
    raise exception using errcode = '22023', message = 'Unsupported exam board.';
  end if;

  if v_difficulty is null then
    raise exception using errcode = '22023', message = 'Difficulty must be Foundation, Intermediate or Advanced.';
  end if;

  if v_board = 'School Practice' then
    if p_exam_year is not null then
      raise exception using errcode = '22023', message = 'School Practice sets do not use an exam year.';
    end if;

    select count(*)::integer
      into v_count
    from public.past_questions as pq
    where pq.exam_board = v_board
      and pq.exam_year is null
      and pq.subject_name = btrim(p_subject_name)
      and pq.difficulty = v_difficulty
      and pq.question_type = 'Original practice'
      and pq.source_verified = false
      and pq.is_published = true;

    if v_count <> 80 then
      raise exception using
        errcode = 'P0001',
        message = format(
          'This %s %s practice set currently contains %s published questions; exactly 80 are required.',
          btrim(p_subject_name), v_difficulty, v_count
        );
    end if;
  else
    if p_exam_year is null then
      raise exception using errcode = '22023', message = 'Select an exam year for WAEC, JAMB or NECO.';
    end if;

    select count(*)::integer
      into v_count
    from public.past_questions as pq
    where pq.exam_board = v_board
      and pq.exam_year = p_exam_year
      and pq.subject_name = btrim(p_subject_name)
      and pq.difficulty = v_difficulty
      and pq.source_verified = true
      and pq.is_published = true;

    if v_count = 0 then
      raise exception using
        errcode = 'P0001',
        message = format(
          'No source-verified %s %s questions are available for %s at %s difficulty yet.',
          v_board, p_exam_year, btrim(p_subject_name), v_difficulty
        );
    end if;
  end if;

  return query
  select
    pq.id,
    pq.class_level,
    pq.exam_board,
    pq.exam_year,
    pq.subject_name,
    pq.difficulty,
    pq.question_text,
    pq.option_a,
    pq.option_b,
    pq.option_c,
    pq.option_d,
    pq.correct_option,
    pq.explanation,
    pq.question_type,
    pq.source_verified,
    pq.source_name,
    pq.source_url
  from public.past_questions as pq
  where pq.exam_board = v_board
    and pq.exam_year is not distinct from p_exam_year
    and pq.subject_name = btrim(p_subject_name)
    and pq.difficulty = v_difficulty
    and pq.is_published = true
    and (
      (v_board = 'School Practice'
        and pq.question_type = 'Original practice'
        and pq.source_verified = false)
      or
      (v_board <> 'School Practice'
        and pq.source_verified = true)
    )
  order by pq.created_at, pq.id;
end;
$function$;

revoke all on function public.get_past_question_catalog() from public;
revoke all on function public.get_past_question_set(text, integer, text, text) from public;

grant execute on function public.get_past_question_catalog() to anon, authenticated, service_role;
grant execute on function public.get_past_question_set(text, integer, text, text) to anon, authenticated, service_role;

commit;

-- Explicit post-creation grants (safe to run more than once).
grant execute on function public.get_past_question_catalog() to anon, authenticated, service_role;
grant execute on function public.get_past_question_set(text, integer, text, text) to anon, authenticated, service_role;
