-- Only verified, non-anonymous, unrestricted students can receive a weekly award.
CREATE OR REPLACE FUNCTION public.admin_finalize_weekly_airtime_award(p_week_start date)
RETURNS SETOF public.weekly_airtime_awards
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','auth'
AS $function$
DECLARE
  v_winner record;
  v_current_week date := date_trunc('week',now())::date;
BEGIN
  IF auth.uid() IS NULL OR NOT public.connect_is_admin() THEN
    RAISE EXCEPTION 'Admin access required.';
  END IF;
  IF p_week_start IS NULL OR extract(isodow from p_week_start)<>1 OR p_week_start>=v_current_week THEN
    RAISE EXCEPTION 'Only a completed Monday-to-Sunday round can be finalized.';
  END IF;

  SELECT b.user_id,b.display_name INTO v_winner
  FROM public.brain_arena_leaderboard b
  JOIN auth.users u ON u.id=b.user_id
  WHERE b.round_start>=p_week_start::timestamptz
    AND b.round_start<(p_week_start+7)::timestamptz
    AND u.email_confirmed_at IS NOT NULL
    AND u.is_anonymous=false
    AND NOT EXISTS(
      SELECT 1 FROM public.connect_user_restrictions r
      WHERE r.user_id=b.user_id
        AND (r.restricted_until IS NULL OR r.restricted_until>now())
    )
  ORDER BY b.total_points DESC,b.correct_answers DESC,b.updated_at ASC,b.user_id ASC
  LIMIT 1;

  IF v_winner.user_id IS NULL THEN
    RAISE EXCEPTION 'No eligible leaderboard entries were found for that week.';
  END IF;

  INSERT INTO public.weekly_airtime_awards(week_start,winner_user_id,winner_display_name)
  VALUES(p_week_start,v_winner.user_id,v_winner.display_name)
  ON CONFLICT(week_start) DO NOTHING;

  RETURN QUERY SELECT * FROM public.weekly_airtime_awards a WHERE a.week_start=p_week_start;
END;
$function$;
