-- Academic Centre: keep answer keys server-side and score verified attempts.
-- Run against the Brain Arena Supabase project after reviewing the matching app commit.

CREATE OR REPLACE VIEW public.academic_topic_question_delivery
WITH (security_invoker = true)
AS
SELECT id,topic_id,question_text,option_a,option_b,option_c,option_d,difficulty,is_published,source_name,source_url,created_at
FROM public.academic_topic_questions;

REVOKE ALL ON public.academic_topic_question_delivery FROM PUBLIC, anon;
GRANT SELECT ON public.academic_topic_question_delivery TO authenticated;

REVOKE SELECT ON public.academic_topic_questions FROM PUBLIC, anon, authenticated;
GRANT SELECT (id,topic_id,question_text,option_a,option_b,option_c,option_d,difficulty,is_published,source_name,source_url,created_at)
ON public.academic_topic_questions TO authenticated;

CREATE OR REPLACE FUNCTION public.submit_academic_topic_answer(
  p_question_id uuid,
  p_selected_option text
)
RETURNS TABLE(
  attempt_id uuid, question_id uuid, selected_option text, correct_option text,
  is_correct boolean, explanation text, attempted_at timestamptz, newly_scored boolean
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_selected text := upper(btrim(coalesce(p_selected_option,'')));
  v_correct text; v_explanation text; v_topic_id uuid;
  v_class text; v_term text; v_access jsonb;
  v_attempt_id uuid; v_attempted_at timestamptz;
  v_saved_option text; v_saved_correct boolean;
  v_new boolean := false; v_display_name text;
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
  WHERE q.id=p_question_id AND q.is_published=true AND st.is_published=true;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING errcode='P0002',message='This published practice question is unavailable.';
  END IF;

  v_access := public.academic_access_status(v_class,v_term,false);
  IF coalesce((v_access->>'allowed')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION USING errcode='42501',message='Your trial or Premium access for this class and term is not active.';
  END IF;

  INSERT INTO public.question_attempts(user_id,question_id,selected_option,is_correct,past_question_session_id)
  VALUES(v_uid,p_question_id,v_selected,v_selected=v_correct,NULL)
  ON CONFLICT DO NOTHING
  RETURNING id,attempted_at,selected_option,is_correct
    INTO v_attempt_id,v_attempted_at,v_saved_option,v_saved_correct;

  IF v_attempt_id IS NOT NULL THEN
    v_new := true;
  ELSE
    SELECT qa.id,qa.attempted_at,qa.selected_option,qa.is_correct
      INTO v_attempt_id,v_attempted_at,v_saved_option,v_saved_correct
    FROM public.question_attempts qa
    WHERE qa.user_id=v_uid AND qa.question_id=p_question_id
    ORDER BY qa.attempted_at ASC LIMIT 1;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING errcode='P0001',message='Your answer could not be saved. Please try again.';
    END IF;
  END IF;

  IF v_new THEN
    SELECT coalesce(nullif(btrim(cp.display_name),''),nullif(btrim(u.raw_user_meta_data->>'display_name'),''),nullif(btrim(u.raw_user_meta_data->>'full_name'),''),'Student '||left(replace(v_uid::text,'-',''),8))
      INTO v_display_name
    FROM auth.users u LEFT JOIN public.connect_profiles cp ON cp.user_id=u.id
    WHERE u.id=v_uid;

    INSERT INTO public.brain_arena_leaderboard
      (user_id,display_name,total_points,questions_answered,correct_answers,tracking_code,round_start,updated_at)
    VALUES
      (v_uid,coalesce(v_display_name,'Brain Arena member'),
       CASE WHEN v_saved_correct THEN 1 ELSE 0 END,1,
       CASE WHEN v_saved_correct THEN 1 ELSE 0 END,
       gen_random_uuid()::text,date_trunc('week',now()),now())
    ON CONFLICT(user_id,round_start)
    DO UPDATE SET
      display_name=EXCLUDED.display_name,
      total_points=public.brain_arena_leaderboard.total_points+EXCLUDED.total_points,
      questions_answered=public.brain_arena_leaderboard.questions_answered+1,
      correct_answers=public.brain_arena_leaderboard.correct_answers+EXCLUDED.correct_answers,
      updated_at=now();
  END IF;

  RETURN QUERY SELECT v_attempt_id,p_question_id,v_saved_option,v_correct,v_saved_correct,v_explanation,v_attempted_at,v_new;
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_academic_topic_answer(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.submit_academic_topic_answer(uuid,text) TO authenticated;

-- Attempts are written only by server-verified SECURITY DEFINER RPCs.
REVOKE INSERT, UPDATE, DELETE ON public.question_attempts FROM PUBLIC,anon,authenticated;
DROP POLICY IF EXISTS "students insert own attempts" ON public.question_attempts;
REVOKE SELECT ON public.question_attempts FROM PUBLIC,anon;
