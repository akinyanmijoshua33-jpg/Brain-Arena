-- Remove duplicate payment-receipt storage policies without changing intended access.
-- Keep one admin-read policy and one upload policy; retain the existing
-- public-upload behavior because the legacy payment form currently permits
-- receipt submission without a signed-in student session.
DROP POLICY IF EXISTS "Admins can view Brain Arena receipts" ON storage.objects;
DROP POLICY IF EXISTS "Brain Arena admin receipt reads" ON storage.objects;
DROP POLICY IF EXISTS "Brain Arena public receipt uploads" ON storage.objects;
DROP POLICY IF EXISTS "Public upload payment receipts" ON storage.objects;
