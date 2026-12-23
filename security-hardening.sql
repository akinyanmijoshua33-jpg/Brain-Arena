-- Brain Arena security hardening (2026-12-23)
-- Applied to Supabase project wgticiijleeurkhoztlf.
--
-- The current website does not call either legacy RPC. Both are disabled until
-- secure replacements are implemented:
-- 1. monthly_practice_set exposed correct answers through SECURITY DEFINER
--    without requiring a verified user or entitlement check.
-- 2. submit_score trusted score totals and correctness counts supplied by
--    the browser, allowing leaderboard manipulation.
--
-- Re-run safely:
REVOKE ALL ON FUNCTION public.brain_arena_monthly_practice_set(text,text,smallint)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.brain_arena_submit_score(text,integer,integer,integer,text)
  FROM PUBLIC, anon, authenticated;

-- Verification:
SELECT p.proname,
       has_function_privilege('anon',p.oid,'EXECUTE') AS anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') AS authenticated_execute
FROM pg_proc p
JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname='public'
  AND p.proname IN ('brain_arena_monthly_practice_set','brain_arena_submit_score')
ORDER BY p.proname;
