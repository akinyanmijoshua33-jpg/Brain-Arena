-- Keep Connect's live leaderboard in sync with server-side scoring and profile changes.
-- The 30-second refresh remains as a fallback; Realtime now receives both table streams.
ALTER PUBLICATION supabase_realtime ADD TABLE public.brain_arena_leaderboard;
ALTER PUBLICATION supabase_realtime ADD TABLE public.connect_profiles;
