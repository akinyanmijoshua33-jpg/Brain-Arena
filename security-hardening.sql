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

-- Additional legacy/trigger function lockdown.
REVOKE ALL ON FUNCTION public.check_payment_status(text)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.connect_add_community_creator()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.connect_add_conversation_creator()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.connect_join_default_rooms()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_new_connect_user()
  FROM PUBLIC, anon, authenticated;

-- Trigger functions execute through their attached triggers; clients do not
-- need direct EXECUTE permission.
REVOKE ALL ON FUNCTION public.connect_set_message_edited_at()
  FROM PUBLIC, anon, authenticated;

-- Keep these auth.uid()-scoped helpers available to authenticated RLS policies.
REVOKE ALL ON FUNCTION public.connect_is_community_admin(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.connect_is_community_admin(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.connect_is_community_member(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.connect_is_community_member(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.connect_is_conversation_admin(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.connect_is_conversation_admin(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.connect_is_conversation_member(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.connect_is_conversation_member(uuid) TO authenticated;

-- The public leaderboard is read-only. Future score writes must use a
-- server-verified scoring RPC; never accept browser-supplied totals.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.brain_arena_leaderboard
  FROM PUBLIC, anon, authenticated;
