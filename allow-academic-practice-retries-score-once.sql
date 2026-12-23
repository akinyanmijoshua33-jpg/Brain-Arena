-- Allow academic practice retries while awarding each question at most once.
DROP INDEX IF EXISTS public.question_attempts_one_academic_answer_per_question_idx;
CREATE INDEX IF NOT EXISTS question_attempts_academic_history_idx
ON public.question_attempts(user_id,question_id,attempted_at DESC)
WHERE past_question_session_id IS NULL;

CREATE OR REPLACE FUNCTION public.submit_academic_topic_answer(
  p_question_id uuid,
  p_selected_option text
)
RETURNS TABLE(
  attempt_id uuid,
  question_id uuid,
  selected_option text,
  correct_option text,
  is_correct boolean,
  explanation text,
  attempted_at timestamptz,
  newly_scored boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_selected text := upper(btrim(coalesce(p_selected_option,'')));
  v_correct text;
  v_explanation text;
  v_topic_id uuid;
  v_class text;
  v_term text;
  v_access jsonb;
  v_attempt_id uuid;
  v_attempted_at timestamptz;
  v_first_attempt boolean;
  v_prior_correct boolean;
  v_is_correct boolean;
  v_newly_scored boolean := false;
  v_display_name text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING errcode='28000',message='Sign in before submitting an answer.';
  END IF;
  IF v_selected NOT IN ('A','B','C','D') THEN
    RAISE EXCEPTION USING errcode='22023',message='Select one answer: A, B, C or D.';
  END IF;
  IF NOT public.connect_is_verified_unrestricted_student() THEN
    RAISE EXCEPTION USING errcode='42501',message='Verified, unrestricted student access is required.';
  END IF;

  SELECT q.topic_id,upper(q.correct_option),q.explanation,st.class_level,st.term
    INTO v_topic_id,v_correct,v_explanation,v_class,v_term
  FROM public.academic_topic_questions q
  JOIN public.syllabus_topics st ON st.id=q.topic_id
  WHERE q.id=p_question_id
    AND q.is_published=true
    AND st.is_published=true;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='P0002',message='This published practice question is unavailable.';
  END IF;

  v_access := public.academic_access_status(v_class,v_term,false);
  IF coalesce((v_access->>'allowed')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION USING errcode='42501',message='Your trial or Premium access for this class and term is not active.';
  END IF;

  -- Serialize attempts for this user/question so retries cannot double-score.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_uid::text || '|academic|' || p_question_id::text,0)
  );

  SELECT NOT EXISTS (
    SELECT 1 FROM public.question_attempts qa
    WHERE qa.user_id=v_uid AND qa.question_id=p_question_id
      AND qa.past_question_session_id IS NULL
  ) INTO v_first_attempt;

  SELECT EXISTS (
    SELECT 1 FROM public.question_attempts qa
    WHERE qa.user_id=v_uid AND qa.question_id=p_question_id
      AND qa.past_question_session_id IS NULL AND qa.is_correct=true
  ) INTO v_prior_correct;

  v_is_correct := (v_selected=v_correct);
  v_newly_scored := v_is_correct AND NOT v_prior_correct;

  INSERT INTO public.question_attempts(user_id,question_id,selected_option,is_correct,past_question_session_id)
  VALUES(v_uid,p_question_id,v_selected,v_is_correct,NULL)
  RETURNING id,attempted_at INTO v_attempt_id,v_attempted_at;

  IF v_first_attempt OR v_newly_scored THEN
    SELECT coalesce(
      nullif(btrim(cp.display_name),''),
      nullif(btrim(u.raw_user_meta_data->>'display_name'),''),
      nullif(btrim(u.raw_user_meta_data->>'full_name'),''),
      'Student '||left(replace(v_uid::text,'-',''),8)
    )
    INTO v_display_name
    FROM auth.users u LEFT JOIN public.connect_profiles cp ON cp.user_id=u.id
    WHERE u.id=v_uid;

    INSERT INTO public.brain_arena_leaderboard
      (user_id,display_name,total_points,questions_answered,correct_answers,tracking_code,round_start,updated_at)
    VALUES
      (v_uid,coalesce(v_display_name,'Brain Arena member'),
       CASE WHEN v_newly_scored THEN 1 ELSE 0 END,
       CASE WHEN v_first_attempt THEN 1 ELSE 0 END,
       CASE WHEN v_newly_scored THEN 1 ELSE 0 END,
       gen_random_uuid()::text,date_trunc('week',now()),now())
    ON CONFLICT(user_id,round_start)
    DO UPDATE SET
      display_name=EXCLUDED.display_name,
      total_points=public.brain_arena_leaderboard.total_points+EXCLUDED.total_points,
      questions_answered=public.brain_arena_leaderboard.questions_answered+EXCLUDED.questions_answered,
      correct_answers=public.brain_arena_leaderboard.correct_answers+EXCLUDED.correct_answers,
      updated_at=now();
  END IF;

  RETURN QUERY SELECT v_attempt_id,p_question_id,v_selected,v_correct,
    v_is_correct,v_explanation,v_attempted_at,v_newly_scored;
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_academic_topic_answer(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.submit_academic_topic_answer(uuid,text) TO authenticated;
