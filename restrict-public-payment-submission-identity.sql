-- Anonymous/manual payment submissions must not claim an authenticated user identity.
DROP POLICY IF EXISTS "Allow public Brain Arena payment submissions" ON public.payment_submissions;
CREATE POLICY "Allow public Brain Arena payment submissions"
ON public.payment_submissions
FOR INSERT
TO anon, authenticated
WITH CHECK (
  user_id IS NULL
  AND status = 'pending'
  AND access_starts_at IS NULL
  AND access_expires_at IS NULL
  AND reviewed_by IS NULL
);
