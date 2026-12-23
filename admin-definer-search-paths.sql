-- Pin privileged administrative SECURITY DEFINER functions to an empty
-- search_path. Their relation and helper references are schema-qualified.
ALTER FUNCTION public.admin_confirm_weekly_airtime_award(uuid,text,text) SET search_path = '';
ALTER FUNCTION public.admin_finalize_weekly_airtime_award(date) SET search_path = '';
ALTER FUNCTION public.admin_review_payment(uuid,text) SET search_path = '';
