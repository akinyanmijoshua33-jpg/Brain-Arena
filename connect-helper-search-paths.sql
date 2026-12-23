-- Pin remaining authenticated Connect SECURITY DEFINER helpers to empty search_path.
ALTER FUNCTION public.connect_direct_conversation_has_room(uuid) SET search_path = '';
ALTER FUNCTION public.connect_is_admin() SET search_path = '';
ALTER FUNCTION public.connect_is_approved() SET search_path = '';
ALTER FUNCTION public.connect_is_community_admin(uuid) SET search_path = '';
ALTER FUNCTION public.connect_is_community_member(uuid) SET search_path = '';
ALTER FUNCTION public.connect_is_conversation_admin(uuid) SET search_path = '';
ALTER FUNCTION public.connect_is_conversation_member(uuid) SET search_path = '';
ALTER FUNCTION public.connect_is_member(uuid,uuid) SET search_path = '';
ALTER FUNCTION public.connect_is_verified_unrestricted_student() SET search_path = '';
ALTER FUNCTION public.connect_student_directory() SET search_path = '';
