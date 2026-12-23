-- Practice retakes: save one answer per question per past-question session.
-- A student may practise the same question again in a later set, but receives
-- leaderboard credit for that question only on the first-ever attempt.
ALTER TABLE public.question_attempts
  DROP CONSTRAINT IF EXISTS question_attempts_user_id_question_id_key;

CREATE UNIQUE INDEX IF NOT EXISTS question_attempts_one_academic_answer_per_question_idx
  ON public.question_attempts(user_id, question_id)
  WHERE past_question_session_id IS NULL;

CREATE OR REPLACE FUNCTION public.submit_past_question_answer(
  p_session_id uuid, p_question_id uuid, p_selected_option text
)
RETURNS TABLE(
  attempt_id uuid, question_id uuid, selected_option text,
  correct_option text, is_correct boolean, explanation text,
  attempted_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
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
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION USING errcode='28000', message='Sign in before submitting an answer.';
  END IF;
  IF NOT public.connect_is_verified_unrestricted_student() THEN
    RAISE EXCEPTION USING errcode='42501', message='Verified, unrestricted student access is required.';
  END IF;
  v_selected := upper(btrim(coalesce(p_selected_option,'')));
  IF v_selected NOT IN ('A','B','C','D') THEN
    RAISE EXCEPTION USING errcode='22023', message='Select one answer: A, B, C or D.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.past_question_set_sessions s
    WHERE s.session_id=p_session_id AND s.user_id=v_user_id
      AND p_question_id=ANY(s.question_ids)
  ) THEN
    RAISE EXCEPTION USING errcode='42501', message='This question is not part of your question set.';
  END IF;
  SELECT upper(pq.correct_option),pq.explanation
    INTO v_correct_option,v_explanation
  FROM public.past_questions pq
  WHERE pq.id=p_question_id AND pq.is_published=true
    AND (
      (pq.exam_board='School Practice' AND pq.question_type='Original practice' AND pq.source_verified=false)
      OR (pq.exam_board IN ('WAEC','JAMB','NECO') AND pq.source_verified=true)
    );
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='P0002', message='This question is unavailable or not approved for delivery.';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_user_id::text || '|' || p_question_id::text, 0)
  );
  SELECT EXISTS (
    SELECT 1 FROM public.question_attempts qa
    WHERE qa.user_id=v_user_id AND qa.question_id=p_question_id
  ) INTO v_had_prior_attempt;

  INSERT INTO public.question_attempts(
    user_id,question_id,selected_option,is_correct,past_question_session_id
  )
  VALUES(v_user_id,p_question_id,v_selected,v_selected=v_correct_option,p_session_id)
  ON CONFLICT (past_question_session_id,question_id)
    WHERE past_question_session_id IS NOT NULL
  DO NOTHING
  RETURNING id,attempted_at,selected_option,is_correct
    INTO v_attempt_id,v_attempted_at,v_saved_option,v_saved_correct;

  IF v_attempt_id IS NOT NULL THEN
    v_new_attempt := true;
  ELSE
    SELECT qa.id,qa.attempted_at,qa.selected_option,qa.is_correct
      INTO v_attempt_id,v_attempted_at,v_saved_option,v_saved_correct
    FROM public.question_attempts qa
    WHERE qa.user_id=v_user_id AND qa.question_id=p_question_id
      AND qa.past_question_session_id=p_session_id
    LIMIT 1;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING errcode='P0001', message='The answer could not be saved. Please try again.';
    END IF;
  END IF;

  IF v_new_attempt AND NOT v_had_prior_attempt THEN
    SELECT coalesce(
      nullif(btrim(cp.display_name),''),
      nullif(btrim(u.raw_user_meta_data->>'display_name'),''),
      nullif(btrim(u.raw_user_meta_data->>'full_name'),''),
      'Student ' || left(replace(v_user_id::text,'-',''),8)
    ) INTO v_display_name
    FROM auth.users u
    LEFT JOIN public.connect_profiles cp ON cp.user_id=u.id
    WHERE u.id=v_user_id;

    INSERT INTO public.brain_arena_leaderboard(
      user_id,display_name,total_points,questions_answered,correct_answers,
      tracking_code,round_start,updated_at
    )
    VALUES(
      v_user_id,coalesce(v_display_name,'Brain Arena member'),
      CASE WHEN v_saved_correct THEN 1 ELSE 0 END,1,
      CASE WHEN v_saved_correct THEN 1 ELSE 0 END,
      gen_random_uuid()::text,date_trunc('week',now()),now()
    )
    ON CONFLICT(user_id,round_start) DO UPDATE SET
      display_name=EXCLUDED.display_name,
      total_points=public.brain_arena_leaderboard.total_points+EXCLUDED.total_points,
      questions_answered=public.brain_arena_leaderboard.questions_answered+1,
      correct_answers=public.brain_arena_leaderboard.correct_answers+EXCLUDED.correct_answers,
      updated_at=now();
  END IF;

  RETURN QUERY SELECT
    v_attempt_id,p_question_id,v_saved_option,v_correct_option,
    v_saved_correct,v_explanation,v_attempted_at;
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_past_question_answer(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_past_question_answer(uuid,uuid,text) TO authenticated;
