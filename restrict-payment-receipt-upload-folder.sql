-- Limit public receipt uploads to a dedicated private bucket folder.
DROP POLICY IF EXISTS "Allow receipt uploads" ON storage.objects;
CREATE POLICY "Allow receipt uploads to submission folder"
ON storage.objects FOR INSERT TO anon, authenticated
WITH CHECK (
  bucket_id = 'payment-receipts'
  AND (storage.foldername(name))[1] = 'public-submissions'
);
