-- Harden Connect SECURITY DEFINER functions with schema-qualified references.
ALTER FUNCTION public.connect_admin_delete_message(uuid) SET search_path = '';
ALTER FUNCTION public.connect_admin_link_approval(uuid,text) SET search_path = '';
ALTER FUNCTION public.connect_can_send(uuid) SET search_path = '';
ALTER FUNCTION public.connect_claim_approval(text) SET search_path = '';
ALTER FUNCTION public.connect_claim_approval_by_email() SET search_path = '';
ALTER FUNCTION public.connect_delete_message_for_everyone(uuid) SET search_path = '';
ALTER FUNCTION public.connect_manage_group_member(uuid,uuid,text) SET search_path = '';
